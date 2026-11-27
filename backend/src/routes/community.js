import express from 'express';
import { query, queryOne, withTransaction } from '../db.js';
import { authenticate, requirePermission } from '../lib/auth.js';
import { ApiError } from '../lib/errors.js';
import { newId } from '../lib/ids.js';
import { asyncHandler, sendOk } from '../lib/respond.js';
import { parsePaging, requireString, validateTopic } from '../lib/validate.js';

const router = express.Router();
router.use(authenticate, requirePermission('VIEW_COMMUNITY'));

function mapComment(row) {
  return {
    commentId: row.comment_id,
    authorName: row.author_name,
    content: row.content,
    createdTime: Number(row.created_ms)
  };
}

function mapPost(row, comments) {
  return {
    postId: row.post_id,
    authorName: row.author_name,
    authorRole: row.author_role_label,
    topicKind: row.topic_kind,
    content: row.content,
    publishTime: Number(row.publish_ms),
    likeCount: Number(row.like_count),
    likedByMe: Number(row.liked_by_me ?? 0) === 1,
    comments
  };
}

async function loadComments(postIds) {
  const grouped = new Map();
  if (postIds.length === 0) return grouped;
  const rows = await query(
    `SELECT comment_id, post_id, author_name, content, created_ms
       FROM community_comments
      WHERE post_id IN (?) AND status = 'PUBLISHED'
      ORDER BY created_ms ASC`,
    [postIds]
  );
  for (const row of rows) {
    const list = grouped.get(row.post_id) ?? [];
    list.push(mapComment(row));
    grouped.set(row.post_id, list);
  }
  return grouped;
}

router.get('/posts', asyncHandler(async (req, res) => {
  const { page, pageSize, offset } = parsePaging(req.query, 20, 100);
  const topic = req.query.topic ?? 'all';
  const topicFilter = ['share', 'help', 'notice'].includes(topic) ? topic : 'all';
  const where = topicFilter === 'all'
    ? `p.status = 'PUBLISHED'`
    : `p.status = 'PUBLISHED' AND p.topic_kind = ?`;
  const params = topicFilter === 'all' ? [] : [topicFilter];

  const totalRow = await queryOne(`SELECT COUNT(*) AS cnt FROM community_posts p WHERE ${where}`, params);
  const rows = await query(
    `SELECT p.*,
            EXISTS(SELECT 1 FROM community_likes l
                    WHERE l.post_id = p.post_id AND l.user_id = ?) AS liked_by_me
       FROM community_posts p
      WHERE ${where}
      ORDER BY p.publish_ms DESC
      LIMIT ? OFFSET ?`,
    [req.user.userId, ...params, pageSize, offset]
  );
  const comments = await loadComments(rows.map((row) => row.post_id));
  sendOk(res, {
    total: Number(totalRow?.cnt ?? 0),
    page,
    pageSize,
    posts: rows.map((row) => mapPost(row, comments.get(row.post_id) ?? []))
  });
}));

router.get('/counts', asyncHandler(async (req, res) => {
  const rows = await query(
    `SELECT topic_kind, COUNT(*) AS cnt
       FROM community_posts WHERE status = 'PUBLISHED'
      GROUP BY topic_kind`
  );
  const counts = { all: 0, share: 0, help: 0, notice: 0 };
  for (const row of rows) {
    counts[row.topic_kind] = Number(row.cnt);
    counts.all += Number(row.cnt);
  }
  sendOk(res, counts);
}));

router.get('/posts/:postId', asyncHandler(async (req, res) => {
  const row = await queryOne(
    `SELECT p.*,
            EXISTS(SELECT 1 FROM community_likes l
                    WHERE l.post_id = p.post_id AND l.user_id = ?) AS liked_by_me
       FROM community_posts p
      WHERE p.post_id = ? AND p.status = 'PUBLISHED'`,
    [req.user.userId, req.params.postId]
  );
  if (row === null) throw ApiError.notFound('帖子不存在或已删除');
  const comments = await loadComments([row.post_id]);
  sendOk(res, mapPost(row, comments.get(row.post_id) ?? []));
}));

router.post('/posts', requirePermission('POST_COMMUNITY'), asyncHandler(async (req, res) => {
  const body = req.body ?? {};
  const content = requireString(body.content, '帖子内容', 1, 1000);
  const topicKind = validateTopic(body.topicKind, ['GRID_WORKER','ADMIN','PROPERTY'].includes(req.user.roleCode));
  const postId = newId('CP');
  const publishMs = Date.now();
  await query(
    `INSERT INTO community_posts
       (post_id, author_user_id, author_name, author_role_label, topic_kind, content, publish_ms, like_count, status)
     VALUES (?, ?, ?, ?, ?, ?, ?, 0, 'PUBLISHED')`,
    [postId, req.user.userId, req.user.userName, req.user.roleLabel, topicKind, content, publishMs]
  );
  sendOk(res, {
    postId,
    authorName: req.user.userName,
    authorRole: req.user.roleLabel,
    topicKind,
    content,
    publishTime: publishMs,
    likeCount: 0,
    likedByMe: false,
    comments: []
  }, 201);
}));

router.post('/posts/:postId/like', requirePermission('POST_COMMUNITY'), asyncHandler(async (req, res) => {
  const result = await withTransaction(async (connection) => {
    const [postRows] = await connection.query(
      'SELECT like_count FROM community_posts WHERE post_id = ? AND status = \'PUBLISHED\' FOR UPDATE',
      [req.params.postId]
    );
    if (postRows.length === 0) throw ApiError.notFound('帖子不存在或已删除');
    const [likeRows] = await connection.query(
      'SELECT 1 FROM community_likes WHERE post_id = ? AND user_id = ?',
      [req.params.postId, req.user.userId]
    );
    if (likeRows.length > 0) {
      await connection.execute(
        'DELETE FROM community_likes WHERE post_id = ? AND user_id = ?',
        [req.params.postId, req.user.userId]
      );
      await connection.execute(
        'UPDATE community_posts SET like_count = GREATEST(like_count - 1, 0) WHERE post_id = ?',
        [req.params.postId]
      );
      return { likedByMe: false, likeCount: Math.max(0, Number(postRows[0].like_count) - 1) };
    }
    await connection.execute(
      'INSERT INTO community_likes (post_id, user_id, created_ms) VALUES (?, ?, ?)',
      [req.params.postId, req.user.userId, Date.now()]
    );
    await connection.execute(
      'UPDATE community_posts SET like_count = like_count + 1 WHERE post_id = ?',
      [req.params.postId]
    );
    return { likedByMe: true, likeCount: Number(postRows[0].like_count) + 1 };
  });
  sendOk(res, { postId: req.params.postId, ...result });
}));

router.post('/posts/:postId/comments', requirePermission('POST_COMMUNITY'), asyncHandler(async (req, res) => {
  const content = requireString(req.body?.content, '评论内容', 1, 500);
  const post = await queryOne(
    'SELECT post_id FROM community_posts WHERE post_id = ? AND status = \'PUBLISHED\'',
    [req.params.postId]
  );
  if (post === null) throw ApiError.notFound('帖子不存在或已删除');
  const commentId = newId('PC');
  const createdMs = Date.now();
  await query(
    `INSERT INTO community_comments
       (comment_id, post_id, author_user_id, author_name, content, created_ms, status)
     VALUES (?, ?, ?, ?, ?, ?, 'PUBLISHED')`,
    [commentId, req.params.postId, req.user.userId, req.user.userName, content, createdMs]
  );
  sendOk(res, {
    commentId,
    postId: req.params.postId,
    authorName: req.user.userName,
    content,
    createdTime: createdMs
  }, 201);
}));

router.delete('/posts/:postId', requirePermission('POST_COMMUNITY'), asyncHandler(async (req, res) => {
  const post = await queryOne(
    'SELECT post_id, author_user_id FROM community_posts WHERE post_id = ? AND status = \'PUBLISHED\'',
    [req.params.postId]
  );
  if (post === null) throw ApiError.notFound('帖子不存在或已删除');
  const isAuthor = Number(post.author_user_id) === req.user.userId;
  if (!isAuthor && !['GRID_WORKER','ADMIN'].includes(req.user.roleCode)) {
    throw ApiError.forbidden('只有作者或社区网格员可以删除帖子');
  }
  await query('UPDATE community_posts SET status = \'DELETED\' WHERE post_id = ?', [req.params.postId]);
  sendOk(res, { deleted: true, postId: req.params.postId });
}));

export default router;
