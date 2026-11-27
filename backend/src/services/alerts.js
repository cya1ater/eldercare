import config from '../config.js';
import { execute, query, queryOne, withTransaction } from '../db.js';
import { newId } from '../lib/ids.js';
import { toHour } from '../lib/time.js';

let cachedRules = null;
let cachedRulesAt = 0;
const RULE_CACHE_MS = 60 * 1000;

async function loadRules() {
  if (cachedRules !== null && Date.now() - cachedRulesAt < RULE_CACHE_MS) {
    return cachedRules;
  }
  cachedRules = await query(
    `SELECT rule_id, rule_name, alert_kind, alert_level, metric, operator,
            threshold, duration_minutes, cooldown_seconds
       FROM alert_rules
      WHERE enabled = 1
      ORDER BY rule_id`
  );
  cachedRulesAt = Date.now();
  return cachedRules;
}

export function invalidateRuleCache() {
  cachedRules = null;
  cachedRulesAt = 0;
}

function round1(value) {
  return Math.round(value * 10) / 10;
}

export function evaluateRule(rule, metrics) {
  const value = metrics[rule.metric];
  if (value === null || value === undefined) return false;
  const threshold = Number(rule.threshold);
  if(['no_activity_minutes','night_door_minutes'].includes(rule.metric)&&Number(rule.duration_minutes)>0&&value<Number(rule.duration_minutes))return false;
  switch (rule.operator) {
    case 'GT': return value > threshold;
    case 'GTE': return value >= threshold;
    case 'LT': return value < threshold;
    case 'LTE': return value <= threshold;
    case 'EQ': return value === threshold;
    case 'BOOL': return Boolean(value) === Boolean(threshold);
    default: return false;
  }
}

export function buildAlertContent(rule, metrics) {
  const comparison={GT:'大于',GTE:'大于或等于',LT:'小于',LTE:'小于或等于',EQ:'等于',BOOL:'等于'}[rule.operator]??'';
  const threshold=Number(rule.threshold);
  const duration=Number(rule.duration_minutes)>0?`，最短持续 ${Number(rule.duration_minutes)} 分钟`:'';
  // 通知文案以老人为中心：说明老人可能遇到的问题（风险解读）+ 触发事实 + 行动指引，
  // 而非「某某传感器被触发」的设备视角描述。
  switch(rule.metric){
    case 'temperature':{
      const tooHigh=rule.operator==='GT'||rule.operator==='GTE';
      return {
        title:tooHigh?'老人家中温度过高，老人可能中暑':'老人家中温度过低，老人可能受寒',
        detail:`老人家中室温 ${round1(metrics.temperature)}℃（规则条件：${comparison} ${threshold}℃），${tooHigh?'环境过热，老人可能中暑或身体不适':'环境过冷，老人可能受寒或体温偏低'}，请联系确认老人身体状况。`
      };
    }
    case 'humidity':{
      const tooHigh=rule.operator==='GT'||rule.operator==='GTE';
      return {
        title:'老人家中湿度异常，可能引起老人不适',
        detail:`老人家中湿度 ${round1(metrics.humidity)}%（规则条件：${comparison} ${threshold}%），空气${tooHigh?'过于潮湿，可能诱发老人呼吸道不适或关节疼痛':'较为干燥，可能引起老人呼吸道或皮肤不适'}，请确认老人身体状况。`
      };
    }
    case 'no_activity_minutes':return {
      title:'老人长时间没有活动迹象，可能跌倒或突发不适',
      detail:`老人已连续 ${Math.floor(metrics.no_activity_minutes)} 分钟没有活动迹象（规则条件：${comparison} ${threshold} 分钟${duration}），老人可能跌倒、突发疾病或身体不适无法活动，请尽快电话联系老人确认状况。`
    };
    case 'night_door_minutes':return {
      title:'老人家门深夜长时间敞开，老人可能有走失等风险',
      detail:`深夜时段老人家门已敞开 ${Math.floor(metrics.night_door_minutes)} 分钟未关闭（规则条件：${comparison} ${threshold} 分钟${duration}），老人可能走失或遭遇其他危险，请尽快确认老人是否安全在家。`
    };
    case 'smoke':return {
      title:'老人家中疑似发生火情，老人有被困风险',
      detail:'老人家中的烟雾报警器已触发，家中可能发生火灾，老人有被困危险。请立即电话确认老人安全，无人接听时请尽快赶往现场，或联系邻居、物业协助查看。'
    };
    case 'gas':return {
      title:'老人家中疑似燃气泄漏，老人有中毒风险',
      detail:'老人家中的燃气报警器已触发，可能发生燃气泄漏，老人有一氧化碳中毒风险。请立即电话确认，提醒老人开窗通风，切勿使用明火或电器开关。'
    };
    default:return {title:rule.rule_name,detail:rule.rule_name};
  }
}

async function hasBlockingAlert(kind, cooldownSeconds, homeId) {
  if (config.alerts.oneOpenPerKind) {
    const row = await queryOne(
      `SELECT alert_id FROM alerts
        WHERE home_id = ? AND kind = ? AND status IN ('PENDING','CONFIRMED') AND source <> 'DEMO'
        LIMIT 1`,
      [homeId, kind]
    );
    if (row !== null) return true;
  }
  const recent = await queryOne(
    `SELECT alert_id FROM alerts
      WHERE home_id = ? AND kind = ? AND source <> 'DEMO'
        AND occur_ms > ?
      LIMIT 1`,
    [homeId, kind, Date.now() - cooldownSeconds * 1000]
  );
  return recent !== null;
}

async function createAlert({ homeId, kind, level, title, detail, occurMs, source, ruleId, readingId }) {
  const alertId = newId('AL');
  await withTransaction(async (connection) => {
    await connection.execute(
      `INSERT INTO alerts
         (alert_id, home_id, kind, level, title, detail, occur_ms, status, source, rule_id, reading_id)
       VALUES (?, ?, ?, ?, ?, ?, ?, 'PENDING', ?, ?, ?)`,
      [alertId, homeId, kind, level, title, detail, occurMs, source, ruleId, readingId]
    );
    await connection.execute(
      `INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
       VALUES (?, 'CREATED', '系统', ?, ?)`,
      [alertId, `触发预警：${title}`, occurMs]
    );
    // 推送范围过滤：ALL=1 全部预警；HIGH_UP=2 高危及以上；EMERGENCY_ONLY=3 仅紧急事件。
    // 预警等级换算同刻度：EMERGENCY=3、HIGH=2、其余=1，仅推送 等级刻度 >= 联系人范围刻度 的联系人。
    const alertTier = level === 'EMERGENCY' ? 3 : (level === 'HIGH' ? 2 : 1);
    const [contacts] = await connection.query(
      `SELECT c.contact_id,c.contact_name,c.role_label,c.phone_number FROM contacts c
        WHERE c.home_id=? AND c.notify_enabled=1
          AND ? >= CASE COALESCE(c.push_levels,'ALL') WHEN 'EMERGENCY_ONLY' THEN 3 WHEN 'HIGH_UP' THEN 2 ELSE 1 END
          AND EXISTS (
          SELECT 1 FROM users u JOIN elders e ON e.elder_id=u.elder_id
          JOIN identity_group_permissions p ON p.role_code=u.role_code
          WHERE u.home_id=c.home_id AND e.home_id=c.home_id AND e.status='ACTIVE'
            AND u.status='ACTIVE' AND u.binding_status='APPROVED' AND p.permission_code='VIEW_ALERTS')
        ORDER BY c.sort_order,c.contact_id`,
      [homeId, alertTier]
    );
    let notifiedAccounts = 0;
    for (const contact of contacts) {
      await connection.execute(
        `INSERT INTO alert_push_targets (alert_id, contact_id, contact_name, role_label, delivered)
         VALUES (?, ?, ?, ?, 0)`,
        [alertId, contact.contact_id, contact.contact_name, contact.role_label]
      );
      // 真实推送：联系人手机号匹配注册账号（ACTIVE）即落账号通知，
      // 对应账号的 App 轮询拉取后发布系统通知并回执已读（联动 delivered 置 1）。
      if (contact.phone_number) {
        const [notifResult] = await connection.execute(
          `INSERT INTO user_notifications
             (user_id, alert_id, kind, level, title, detail, occur_ms, read_ms, created_ms)
           SELECT u.user_id, ?, ?, ?, ?, ?, ?, NULL, ?
             FROM users u
            WHERE u.phone_number = ? AND u.status = 'ACTIVE'`,
          [alertId, kind, level, title, detail, occurMs, Date.now(), contact.phone_number]
        );
        notifiedAccounts += Number(notifResult.affectedRows ?? 0);
      }
    }
    await connection.execute(
      `INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
       VALUES (?, 'NOTIFY_PENDING', '系统', ?, ?)`,
      [alertId, `已记录预警，${contacts.length} 位联系人待通知，${notifiedAccounts} 个账号已入推送队列`, occurMs + 2000]
    );
  });
  return { alertId, pushTargetCount: (await queryOne(
    'SELECT COUNT(*) AS cnt FROM alert_push_targets WHERE alert_id = ?', [alertId]
  ))?.cnt ?? 0 };
}

/**
 * 新活动发生时间晚于旧 NO_ACTIVITY 预警时，旧预警已不属于当前静默周期，
 * 自动闭环，避免 oneOpenPerKind 永久阻塞后续长时间无活动预警。
 */
async function closeStaleNoActivityAlerts(activityMs, homeId) {
  const rows = await query(
    `SELECT alert_id FROM alerts
      WHERE home_id = ? AND source<>'DEMO' AND kind = 'NO_ACTIVITY'
        AND status IN ('PENDING','CONFIRMED')
        AND occur_ms < ?`,
    [homeId,activityMs]
  );
  if (rows.length === 0) return;
  const now = Date.now();
  await withTransaction(async (connection) => {
    for (const row of rows) {
      await connection.execute(
        `UPDATE alerts
            SET status = 'HANDLED', handler_name = '系统', handle_ms = ?,
                handle_result = ?, handle_note = ?
          WHERE alert_id = ?`,
        [now, '检测到新的人体活动，自动关闭', '后台根据最新活动时间自动闭环', row.alert_id]
      );
      await connection.execute(
        `INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
         VALUES (?, 'HANDLED', '系统', ?, ?)`,
        [row.alert_id, '检测到新的人体活动，自动关闭', now]
      );
    }
  });
}

/**
 * 基于最新快照评估预警规则。
 * @param {object} params
 * @param {object} params.props 解析后的影子属性
 * @param {object|null} params.previous 上一轮 sensor_latest
 * @param {number} params.readingId 本次落库的 sensor_readings 主键（可为 0）
 * @param {{openedAtMs:number}} params.door 入户门状态
 * @returns {Promise<Array<{alertId:string, kind:string}>>}
 */
export async function evaluateAlerts({ homeId, props, previous, readingId, door }) {
  const now = Date.now();
  const created = [];
  const rules = await loadRules();

  // 先清理“最后一次活动之前”的旧无活动预警，否则它会阻塞当前静默周期的新预警
  if (props.motionTimestampAvailable && props.lastActivityMs > 0) {
    await closeStaleNoActivityAlerts(props.lastActivityMs, homeId);
  }

  const metrics = {
    temperature: props.temperatureAvailable ? props.temperature : null,
    humidity: props.humidityAvailable ? props.humidity : null,
    no_activity_minutes: props.motionTimestampAvailable && props.lastActivityMs > 0
      ? (now - props.lastActivityMs) / 60000
      : null,
    smoke: props.smokeAvailable ? (props.smokeAlarm ? 1 : 0) : null,
    gas: props.gasAvailable ? (props.gasAlarm ? 1 : 0) : null,
    night_door_minutes: null
  };

  const hour = toHour(now);
  const isNight = hour >= 22 || hour < 6;
  if (isNight && props.doorFrontAvailable && props.doorFrontOpened && door?.openedAtMs > 0) {
    metrics.night_door_minutes = (now - door.openedAtMs) / 60000;
  }

  for (const rule of rules) {
    if (!evaluateRule(rule, metrics)) continue;
    if (await hasBlockingAlert(rule.alert_kind, Number(rule.cooldown_seconds), homeId)) continue;
    const content = buildAlertContent(rule, metrics);
    const result = await createAlert({
      homeId, kind: rule.alert_kind,
      level: rule.alert_level,
      title: content.title,
      detail: content.detail,
      occurMs: now,
      source: 'HUAWEI_IOTDA',
      ruleId: rule.rule_id,
      readingId: readingId || null
    });
    created.push({ alertId: result.alertId, kind: rule.alert_kind });
  }

  // SOS：只要本次采集到 sosHelper=true，且当前没有未处置的真实 SOS，
  // 就立即生成一条预警；不再依赖 event_time 前进或 false→true 边沿。
  // 处置完成后，下一次采集到 true 会再次生成。
  const sosActive = props.sosAvailable && props.sosPressed;
  if (sosActive) {
    const openSos = await queryOne(
      `SELECT alert_id FROM alerts
        WHERE home_id = ? AND kind = 'SOS_PRESSED' AND source <> 'DEMO'
          AND status IN ('PENDING','CONFIRMED')
        LIMIT 1`,
      [homeId]
    );
    if (openSos === null) {
      const result = await createAlert({
        homeId, kind: 'SOS_PRESSED',
        level: 'EMERGENCY',
        title: '老人按下紧急求助按钮，可能遇到突发状况',
        detail: '老人主动按下随身佩戴的紧急求助按钮，可能遇到跌倒、突发疾病或其他需要帮助的状况，请立即电话联系老人确认情况，必要时赶往现场。',
        occurMs: now,
        source: 'HUAWEI_IOTDA',
        ruleId: null,
        readingId: readingId || null
      });
      created.push({ alertId: result.alertId, kind: 'SOS_PRESSED' });
    }
  }

  return created;
}

export async function countOpenAlerts() {
  const row = await queryOne(
    `SELECT COUNT(*) AS cnt FROM alerts WHERE status IN ('PENDING','CONFIRMED')`
  );
  return Number(row?.cnt ?? 0);
}
