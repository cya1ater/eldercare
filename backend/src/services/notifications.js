import { query } from '../db.js';

/**
 * 真实推送·账号通知
 * 预警创建时按推送联系人手机号匹配注册账号（users.phone_number），为每个匹配账号
 * 落一条 user_notifications；对应账号的 App 轮询拉取后发布系统通知并回执已读，
 * 已读回执同时将该联系人名下的 alert_push_targets.delivered 置 1（通知触达状态）。
 */

export async function listUnread(userId, limit = 30) {
  const rows = await query(
    `SELECT notification_id, alert_id, kind, level, title, detail, occur_ms
       FROM user_notifications
      WHERE user_id = ? AND read_ms IS NULL
      ORDER BY notification_id DESC
      LIMIT ?`,
    [userId, limit]
  );
  return rows.map((row) => ({
    id: Number(row.notification_id),
    alertId: row.alert_id,
    kind: row.kind,
    level: row.level,
    title: row.title,
    detail: row.detail,
    occurTime: Number(row.occur_ms)
  }));
}

export async function markRead(userId, notificationIds) {
  if (!Array.isArray(notificationIds) || notificationIds.length === 0) {
    return { updated: 0 };
  }
  const ids = notificationIds.map((value) => Number(value)).filter((value) => Number.isInteger(value) && value > 0);
  if (ids.length === 0) {
    return { updated: 0 };
  }
  const now = Date.now();
  const result = await query(
    `UPDATE user_notifications SET read_ms = ?
      WHERE user_id = ? AND notification_id IN (?) AND read_ms IS NULL`,
    [now, userId, ids]
  );
  const updated = Number(result.affectedRows ?? 0);
  if (updated > 0) {
    await markTargetsDelivered(userId, ids, now);
  }
  return { updated };
}

// 已读回执联动：该账号手机号对应的联系人名下、本次涉及预警的推送目标标记已送达
async function markTargetsDelivered(userId, notificationIds, readMs) {
  const [userRow] = await query('SELECT phone_number FROM users WHERE user_id = ?', [userId]);
  if (!userRow || !userRow.phone_number) {
    return;
  }
  const phone = userRow.phone_number;
  const alertRows = await query(
    `SELECT DISTINCT alert_id FROM user_notifications
      WHERE user_id = ? AND notification_id IN (?)`,
    [userId, notificationIds]
  );
  for (const alertRow of alertRows) {
    await query(
      `UPDATE alert_push_targets t
          JOIN contacts c ON c.contact_id = t.contact_id
          SET t.delivered = 1
        WHERE t.alert_id = ? AND c.phone_number = ? AND t.delivered = 0`,
      [alertRow.alert_id, phone]
    );
  }
  void readMs;
}
