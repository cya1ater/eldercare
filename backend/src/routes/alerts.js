import { useDeviceSource } from '../services/data-source.js';
import express from 'express';
import { query, queryOne, withTransaction } from '../db.js';
import { authenticate, requirePermission, requireCareScope } from '../lib/auth.js';
import { ApiError } from '../lib/errors.js';
import { asyncHandler, sendOk } from '../lib/respond.js';
import { parsePaging, requireString, optionalString } from '../lib/validate.js';

const router = express.Router();
router.use(authenticate, requirePermission('VIEW_ALERTS'), requireCareScope,useDeviceSource);

const VALID_STATUS = ['PENDING', 'CONFIRMED', 'HANDLED'];
const VALID_LEVEL = ['EMERGENCY', 'HIGH', 'MEDIUM', 'LOW'];
const VALID_KIND = [
  'NO_ACTIVITY', 'TEMP_ABNORMAL', 'HUMIDITY_ABNORMAL', 'SMOKE_DETECTED',
  'GAS_LEAK', 'SOS_PRESSED', 'DOOR_ABNORMAL_OPEN'
];

function mapTarget(row) {
  return {
    contactName: row.contact_name,
    role: row.role_label,
    delivered: Number(row.delivered) === 1
  };
}

function mapAlert(row, targets = []) {
  return {
    alertId: row.alert_id,
    kind: row.kind,
    level: row.level,
    title: row.title,
    detail: row.detail,
    occurTime: Number(row.occur_ms),
    status: row.status,
    source: row.source,
    ruleId: row.rule_id,
    pushTargets: targets,
    handlerName: row.handler_name,
    handleTime: Number(row.handle_ms),
    handleResult: row.handle_result,
    handleNote: row.handle_note
  };
}

// 推送对象是预警自身的事实记录（快照存于 alert_push_targets），
// 直接按预警取全量，不按查看者所属居所过滤——否则跨居所查看预警时
// 会误显示“未匹配到推送联系人”（板子归属居所的联系人仍是真实触达对象）。
async function loadTargets(alertIds) {
  const grouped = new Map();
  if (alertIds.length === 0) return grouped;
  const rows = await query(
    `SELECT t.alert_id, t.contact_name, t.role_label, t.delivered
       FROM alert_push_targets t
       WHERE t.alert_id IN (?) ORDER BY t.target_id`,
    [alertIds]
  );
  for (const row of rows) {
    const list = grouped.get(row.alert_id) ?? [];
    list.push(mapTarget(row));
    grouped.set(row.alert_id, list);
  }
  return grouped;
}

router.get('/summary', asyncHandler(async (req, res) => {
  const statusRows = await query(
    "SELECT status, COUNT(*) AS cnt FROM alerts WHERE home_id=? AND source<>'DEMO' GROUP BY status", [req.sourceHomeId]
  );
  const byStatus = { PENDING: 0, CONFIRMED: 0, HANDLED: 0 };
  for (const row of statusRows) byStatus[row.status] = Number(row.cnt);
  const total = byStatus.PENDING + byStatus.CONFIRMED + byStatus.HANDLED;

  const latest = await queryOne(
    "SELECT alert_id FROM alerts WHERE home_id=? AND source<>'DEMO' ORDER BY occur_ms DESC LIMIT 1", [req.sourceHomeId]
  );
  const kindRows = await query(
    `SELECT kind, COUNT(*) AS cnt FROM alerts
      WHERE home_id=? AND source<>'DEMO' AND status <> 'HANDLED' GROUP BY kind ORDER BY cnt DESC`, [req.sourceHomeId]
  );
  sendOk(res, {
    total,
    pendingCount: byStatus.PENDING,
    confirmedCount: byStatus.CONFIRMED,
    handledCount: byStatus.HANDLED,
    unhandledCount: byStatus.PENDING + byStatus.CONFIRMED,
    closureRate: total === 0 ? 100 : Math.round((byStatus.HANDLED / total) * 100),
    latestAlertId: latest?.alert_id ?? '',
    openByKind: kindRows.map((row) => ({ kind: row.kind, count: Number(row.cnt) }))
  });
}));

router.get('/', asyncHandler(async (req, res) => {
  const { page, pageSize, offset } = parsePaging(req.query, 20, 100);
  const conditions = ["home_id = ?", "source <> 'DEMO'"];
  const params = [req.sourceHomeId];
  const status = String(req.query.status ?? '').toUpperCase();
  if (VALID_STATUS.includes(status)) {
    conditions.push('status = ?');
    params.push(status);
  }
  const level = String(req.query.level ?? '').toUpperCase();
  if (VALID_LEVEL.includes(level)) {
    conditions.push('level = ?');
    params.push(level);
  }
  const kind = String(req.query.kind ?? '').toUpperCase();
  if (VALID_KIND.includes(kind)) {
    conditions.push('kind = ?');
    params.push(kind);
  }
  const where = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
  const totalRow = await queryOne(`SELECT COUNT(*) AS cnt FROM alerts ${where}`, params);
  const rows = await query(
    `SELECT * FROM alerts ${where} ORDER BY occur_ms DESC LIMIT ? OFFSET ?`,
    [...params, pageSize, offset]
  );
  const targets = await loadTargets(rows.map((row) => row.alert_id));
  sendOk(res, {
    total: Number(totalRow?.cnt ?? 0),
    page,
    pageSize,
    alerts: rows.map((row) => mapAlert(row, targets.get(row.alert_id) ?? []))
  });
}));

router.get('/:alertId', asyncHandler(async (req, res) => {
  const row = await queryOne("SELECT * FROM alerts WHERE home_id=? AND alert_id = ? AND source<>'DEMO'", [req.sourceHomeId, req.params.alertId]);
  if (row === null) throw ApiError.notFound('预警不存在');
  const targets = await loadTargets([row.alert_id]);
  const events = await query(
    `SELECT event_type, actor_name, detail, event_ms
       FROM alert_events WHERE alert_id = ? ORDER BY event_ms ASC, event_id ASC`,
    [row.alert_id]
  );
  const data = mapAlert(row, targets.get(row.alert_id) ?? []);
  data.events = events.map((event) => ({
    type: event.event_type,
    actorName: event.actor_name,
    detail: event.detail,
    time: Number(event.event_ms)
  }));
  sendOk(res, data);
}));

router.post('/:alertId/confirm', requirePermission('HANDLE_ALERTS'), asyncHandler(async (req, res) => {
  const result = await withTransaction(async (connection) => {
    const [rows] = await connection.query(
      "SELECT status FROM alerts WHERE home_id=? AND alert_id = ? AND source<>'DEMO' FOR UPDATE",
      [req.sourceHomeId, req.params.alertId]
    );
    if (rows.length === 0) throw ApiError.notFound('预警不存在');
    if (rows[0].status === 'HANDLED') {
      throw ApiError.conflict('该预警已处置完成，无法再次确认', 40910);
    }
    if (rows[0].status === 'PENDING') {
      await connection.execute(
        'UPDATE alerts SET status = \'CONFIRMED\' WHERE alert_id = ?',
        [req.params.alertId]
      );
      await connection.execute(
        `INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
         VALUES (?, 'CONFIRMED', ?, '已确认预警，开始处置', ?)`,
        [req.params.alertId, req.user.userName, Date.now()]
      );
    }
    return { alertId: req.params.alertId, status: 'CONFIRMED' };
  });
  sendOk(res, result);
}));

router.post('/:alertId/handle', requirePermission('HANDLE_ALERTS'), asyncHandler(async (req, res) => {
  const body = req.body ?? {};
  const handleResult = requireString(body.handleResult ?? body.result, '处置结果', 1, 200);
  const handleNote = optionalString(body.handleNote ?? body.note, '处置备注', 500);
  const result = await withTransaction(async (connection) => {
    const [rows] = await connection.query(
      "SELECT status FROM alerts WHERE home_id=? AND alert_id = ? AND source<>'DEMO' FOR UPDATE",
      [req.sourceHomeId, req.params.alertId]
    );
    if (rows.length === 0) throw ApiError.notFound('预警不存在');
    if (rows[0].status === 'PENDING') {
      throw ApiError.conflict('请先确认预警，再提交处置结果', 40911);
    }
    if (rows[0].status === 'HANDLED') {
      throw ApiError.conflict('该预警已处置完成', 40912);
    }
    const handleMs = Date.now();
    await connection.execute(
      `UPDATE alerts
          SET status = 'HANDLED', handler_user_id = ?, handler_name = ?, handle_ms = ?,
              handle_result = ?, handle_note = ?
        WHERE alert_id = ?`,
      [req.user.userId, req.user.userName, handleMs, handleResult, handleNote, req.params.alertId]
    );
    await connection.execute(
      `INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
       VALUES (?, 'HANDLED', ?, ?, ?)`,
      [req.params.alertId, req.user.userName, `处置完成：${handleResult}`, handleMs]
    );
    return {
      alertId: req.params.alertId,
      status: 'HANDLED',
      handlerName: req.user.userName,
      handleTime: handleMs,
      handleResult,
      handleNote
    };
  });
  sendOk(res, result);
}));

export default router;
