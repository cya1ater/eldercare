import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import config from '../config.js';
import { resolveSourceHomeId } from './data-source.js';
import { query, queryOne, withTransaction } from '../db.js';
import { toDateKey, toHour } from '../lib/time.js';
import { iotda } from './iotda.js';
import { reportFresh } from './telemetry.js';
import { evaluateAlerts } from './alerts.js';

const DATA_DIR = fileURLToPath(new URL('../../data/', import.meta.url));
const SNAPSHOT_DIR = path.join(DATA_DIR, 'sensor-snapshots');
const LATEST_FILE = path.join(DATA_DIR, 'latest.json');

const state = {
  homeId: 0,
  configured: config.iotda.configured,
  enabled: config.iotda.enabled,
  running: false,
  busy: false,
  lastPollAt: 0,
  lastSuccessAt: 0,
  lastError: '',
  lastEventTimeMs: 0,
  lastEventTimeText: '',
  lastCollectedAt: 0,
  lastReadingSavedAt: 0,
  consecutiveFailures: 0,
  lastReadingId: 0,
  pollCount: 0,
  successCount: 0,
  failureCount: 0,
  timer: null
};

function nullable(available, value) {
  return available ? value : null;
}

function boolInt(available, value) {
  return available ? (value ? 1 : 0) : null;
}

function fingerprint(props) {
  return JSON.stringify([
    props.eventTimeText,
    props.temperatureAvailable ? Number(props.temperature) : null,
    props.humidityAvailable ? Number(props.humidity) : null,
    props.motionTimestampAvailable ? Number(props.lastActivityMs) : null,
    props.motionStateAvailable ? (props.motionDetected ? 1 : 0) : null,
    props.doorFrontAvailable ? (props.doorFrontOpened ? 1 : 0) : null,
    props.doorKitchenAvailable ? (props.doorKitchenOpened ? 1 : 0) : null,
    props.sosAvailable ? (props.sosPressed ? 1 : 0) : null,
    props.smokeAvailable ? (props.smokeAlarm ? 1 : 0) : null,
    props.gasAvailable ? (props.gasAlarm ? 1 : 0) : null,
    props.sirenAvailable ? (props.sirenOn ? 1 : 0) : null,
    Math.round(props.batteryPercent),
    props.online ? 1 : 0
  ]);
}

async function ensureDirs() {
  await fs.mkdir(SNAPSHOT_DIR, { recursive: true });
}

async function appendLocalSnapshot(record) {
  await ensureDirs();
  const dateKey = toDateKey(record.collectedAtMs);
  const file = path.join(SNAPSHOT_DIR, `${dateKey}.jsonl`);
  await fs.appendFile(file, `${JSON.stringify(record)}\n`, 'utf8');
  const tmp = `${LATEST_FILE}.tmp`;
  await fs.writeFile(tmp, JSON.stringify(record, null, 2), 'utf8');
  await fs.rename(tmp, LATEST_FILE);
}

export function getIotStatus(homeId) {
  if(homeId!==undefined && Number(homeId)!==state.homeId) return {
    configured:false,enabled:false,running:false,online:false,pollIntervalMs:config.iotda.pollIntervalMs,
    lastPollAt:0,lastSuccessAt:0,lastError:'此居所尚未接入开发板',consecutiveFailures:0,
    lastEventTimeMs:0,lastEventTimeText:'',lastCollectedAt:0,pollCount:0,successCount:0,failureCount:0
  };
  const staleAfter = Math.max(config.iotda.pollIntervalMs * 3, 10000);
  return {
    configured: state.configured,
    enabled: state.enabled,
    running: state.running,
    online: state.lastSuccessAt > 0 && Date.now() - state.lastSuccessAt <= staleAfter,
    pollIntervalMs: config.iotda.pollIntervalMs,
    lastPollAt: state.lastPollAt,
    lastSuccessAt: state.lastSuccessAt,
    lastError: state.lastError,
    consecutiveFailures: state.consecutiveFailures,
    lastEventTimeMs: state.lastEventTimeMs,
    lastEventTimeText: state.lastEventTimeText,
    lastCollectedAt: state.lastCollectedAt,
    pollCount: state.pollCount,
    successCount: state.successCount,
    failureCount: state.failureCount
  };
}

async function recordPollFailure(err, startedAt) {
  const collectedAtMs = Date.now();
  const message = String(err?.message ?? err).slice(0, 255);
  state.lastError = message;
  state.consecutiveFailures += 1;
  state.failureCount += 1;
  state.lastCollectedAt = collectedAtMs;
  await appendLocalSnapshot({
    schemaVersion: 1,
    collectedAtMs,
    collectedAt: new Date(collectedAtMs).toISOString(),
    success: false,
    error: message,
    deviceId: config.iotda.deviceId,
    serviceId: config.iotda.serviceId
  }).catch(() => {});
  try {
    await withTransaction(async (connection) => {
      await connection.execute(
        `INSERT INTO iot_poll_log
           (home_id, success, http_status, event_time_text, event_time_ms, latency_ms, message)
         VALUES (?, 0, 0, '', 0, ?, ?)`,
        [state.homeId, Date.now() - startedAt, message]
      );
    });
  } catch (dbError) {
    console.error('[iot] 记录轮询失败日志时出错:', dbError.message);
  }
}

/**
 * 一次完整的云端拉取：
 * 1) IAM 取 token -> 设备影子 GET
 * 2) 本地 JSONL 追加 + latest.json 原子覆盖
 * 3) MySQL：轮询日志、sensor_latest、sensor_readings、devices、activity、door_events
 * 4) 预警规则评估（同一事务外，逐条告警各自事务）
 */
export async function pollOnce({ force = false } = {}) {
  if (!config.iotda.enabled) {
    return { ok: false, skipped: true, reason: 'disabled' };
  }
  if (!config.iotda.configured) {
    state.configured = false;
    state.lastError = '华为云 IoTDA 未配置';
    return { ok: false, skipped: true, reason: 'not_configured' };
  }
  if (state.busy) {
    return { ok: false, skipped: true, reason: 'busy' };
  }
  const homeId=await resolveSourceHomeId();
  if(!homeId){state.lastError='设备数据源尚未就绪';return {ok:false,skipped:true,reason:'unassigned_source'};}
  state.homeId=homeId;
  state.busy = true;
  state.pollCount += 1;
  const startedAt = Date.now();
  try {
    const { props, payload, status } = await iotda.fetchShadow();
    const collectedAtMs = Date.now();
    const latencyMs = collectedAtMs - startedAt;
    state.lastError = '';

    const localRecord = {
      schemaVersion: 1,
      collectedAtMs,
      collectedAt: new Date(collectedAtMs).toISOString(),
      success: true,
      httpStatus: status,
      deviceId: config.iotda.deviceId,
      serviceId: config.iotda.serviceId,
      eventTimeText: props.eventTimeText,
      eventTimeMs: props.reportMs,
      props,
      reported: payload
    };
    await appendLocalSnapshot(localRecord);

    const result = await withTransaction(async (connection) => {
      await connection.execute(
        `INSERT INTO iot_poll_log
           (home_id, success, http_status, event_time_text, event_time_ms, latency_ms, message)
         VALUES (?, 1, ?, ?, ?, ?, '')`,
        [homeId, status, props.eventTimeText, props.reportMs, latencyMs]
      );

      const [prevRows] = await connection.query(
        'SELECT * FROM sensor_latest WHERE home_id = ? FOR UPDATE', [homeId]
      );
      const previous = prevRows.length > 0 ? prevRows[0] : null;
      const changed = previous === null || fingerprintOfRow(previous) !== fingerprint(props);
      const heartbeatDue = collectedAtMs - state.lastReadingSavedAt >= config.sensor.heartbeatMs;
      const shouldInsert = previous === null || changed || heartbeatDue || force;

      const rawJson = JSON.stringify(props.rawProperties);
      const temperature = nullable(props.temperatureAvailable, props.temperature);
      const humidity = nullable(props.humidityAvailable, props.humidity);
      const lastActivity = props.motionTimestampAvailable ? props.lastActivityMs : null;
      const motion = boolInt(props.motionStateAvailable, props.motionDetected);
      const doorFront = boolInt(props.doorFrontAvailable, props.doorFrontOpened);
      const doorKitchen = boolInt(props.doorKitchenAvailable, props.doorKitchenOpened);
      const sos = boolInt(props.sosAvailable, props.sosPressed);
      const smoke = boolInt(props.smokeAvailable, props.smokeAlarm);
      const gas = boolInt(props.gasAvailable, props.gasAlarm);
      // 声光报警器状态与燃气报警绑定：燃气报警时亮起，恢复正常时关闭；
      // 没有 gas 属性时才回退到影子里的 siren 属性。
      const siren = props.gasAvailable
        ? (props.gasAlarm ? 1 : 0)
        : boolInt(props.sirenAvailable, props.sirenOn);
      const online = props.onlineAvailable ? (props.online ? 1 : 0) : 1;

      await connection.execute(
        `INSERT INTO sensor_latest
           (home_id, event_time_ms, event_time_text, temperature, humidity, last_activity_ms,
            motion_detected, door_front_opened, door_kitchen_opened, sos_pressed, smoke_alarm,
            gas_alarm, siren_on, battery_percent, online, raw_payload, collected_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(3))
         ON DUPLICATE KEY UPDATE
           event_time_ms = VALUES(event_time_ms), event_time_text = VALUES(event_time_text),
           temperature = VALUES(temperature), humidity = VALUES(humidity),
           last_activity_ms = VALUES(last_activity_ms), motion_detected = VALUES(motion_detected),
           door_front_opened = VALUES(door_front_opened),
           door_kitchen_opened = VALUES(door_kitchen_opened),
           sos_pressed = VALUES(sos_pressed), smoke_alarm = VALUES(smoke_alarm),
           gas_alarm = VALUES(gas_alarm), siren_on = VALUES(siren_on),
           battery_percent = VALUES(battery_percent), online = VALUES(online),
           raw_payload = VALUES(raw_payload), collected_at = NOW(3)`,
        [homeId, props.reportMs, props.eventTimeText, temperature, humidity, lastActivity,
          motion, doorFront, doorKitchen, sos, smoke, gas, siren,
          (Object.hasOwn(props.rawProperties,'battery')?Math.round(props.batteryPercent):null), online, rawJson]
      );

      let readingId = 0;
      if (shouldInsert) {
        const [insertResult] = await connection.execute(
          `INSERT INTO sensor_readings
             (home_id, source, event_time_ms, event_time_text, temperature, humidity,
              last_activity_ms, motion_detected, door_front_opened, door_kitchen_opened,
              sos_pressed, smoke_alarm, gas_alarm, siren_on, battery_percent, online,
              changed, raw_payload)
           VALUES (?, 'HUAWEI_IOTDA', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [homeId, props.reportMs, props.eventTimeText, temperature, humidity, lastActivity,
            motion, doorFront, doorKitchen, sos, smoke, gas, siren,
            (Object.hasOwn(props.rawProperties,'battery')?Math.round(props.batteryPercent):null), online, changed ? 1 : 0, rawJson]
        );
        readingId = Number(insertResult.insertId);
      }

      await updateDevices(connection, props, homeId);

      if (props.motionTimestampAvailable && props.lastActivityMs > 0) {
        const previousActivity = Number(previous?.last_activity_ms ?? 0);
        if (props.lastActivityMs > previousActivity) {
          const activityDate = toDateKey(props.lastActivityMs);
          const hour = toHour(props.lastActivityMs);
          await connection.execute('INSERT IGNORE INTO activity_events(home_id,activity_ms,activity_date,hour_index) VALUES (?,?,?,?)',
            [homeId,props.lastActivityMs,activityDate,hour]);
          await connection.execute(
            `INSERT INTO activity_daily (home_id, activity_date, activity_count)
             VALUES (?, ?, 1)
             ON DUPLICATE KEY UPDATE activity_count = activity_count + 1`,
            [homeId, activityDate]
          );
          await connection.execute(
            `INSERT INTO activity_hourly (home_id, activity_date, hour_index, activity_count)
             VALUES (?, ?, ?, 1)
             ON DUPLICATE KEY UPDATE activity_count = activity_count + 1`,
            [homeId, activityDate, hour]
          );
        }
      }

      const [doorRows] = await connection.query(
        `SELECT device_id, opened_state, opened_at_ms FROM devices WHERE home_id=? AND device_kind='DOOR' LIMIT 1`, [homeId]
      );
      let door = { openedAtMs: 0 };
      if (doorRows.length > 0) {
        const doorRow = doorRows[0];
        const previousDoorState = Number(doorRow.opened_state);
        const nextDoorState = props.doorFrontAvailable ? (props.doorFrontOpened ? 1 : 0) : previousDoorState;
        if (props.doorFrontAvailable && previousDoorState !== nextDoorState) {
          await connection.execute(
            `UPDATE devices
                SET opened_state = ?, opened_at_ms = ?, last_report_ms = ?
              WHERE device_id = ? AND home_id=?`,
            [nextDoorState, collectedAtMs, props.reportMs, doorRow.device_id, homeId]
          );
          await connection.execute(
            `INSERT INTO door_events (home_id, device_id, door_name, open_state, occur_ms)
             VALUES (?, ?, '入户门（门窗磁传感器）', ?, ?)`,
            [homeId, doorRow.device_id, nextDoorState, collectedAtMs]
          );
          door = { openedAtMs: nextDoorState === 1 ? collectedAtMs : 0 };
        } else {
          door = { openedAtMs: Number(doorRow.opened_at_ms) };
        }
      }

      return { readingId, previous, door, changed, shouldInsert };
    });

    state.lastPollAt = collectedAtMs;
    state.lastSuccessAt = collectedAtMs;
    state.lastCollectedAt = collectedAtMs;
    state.lastEventTimeMs = props.reportMs;
    state.lastEventTimeText = props.eventTimeText;
    state.lastReadingId = result.readingId;
    state.successCount += 1;
    state.consecutiveFailures = 0;
    if (result.shouldInsert) {
      state.lastReadingSavedAt = collectedAtMs;
    }

    const alerts = reportFresh(props.reportMs) && props.online ? await evaluateAlerts({
      homeId, props,
      previous: result.previous,
      readingId: result.readingId,
      door: result.door
    }) : [];
    return {
      ok: true,
      readingId: result.readingId,
      changed: result.changed,
      insertedReading: result.shouldInsert,
      alertsCreated: alerts
    };
  } catch (err) {
    await recordPollFailure(err, startedAt);
    state.lastPollAt = Date.now();
    return { ok: false, error: String(err?.message ?? err) };
  } finally {
    state.busy = false;
  }
}

function fingerprintOfRow(row) {
  return JSON.stringify([
    row.event_time_text ?? '',
    row.temperature === null ? null : Number(row.temperature),
    row.humidity === null ? null : Number(row.humidity),
    row.last_activity_ms === null ? null : Number(row.last_activity_ms),
    row.motion_detected === null ? null : Number(row.motion_detected),
    row.door_front_opened === null ? null : Number(row.door_front_opened),
    row.door_kitchen_opened === null ? null : Number(row.door_kitchen_opened),
    row.sos_pressed === null ? null : Number(row.sos_pressed),
    row.smoke_alarm === null ? null : Number(row.smoke_alarm),
    row.gas_alarm === null ? null : Number(row.gas_alarm),
    row.siren_on === null ? null : Number(row.siren_on),
    Number(row.battery_percent ?? 100),
    Number(row.online ?? 1)
  ]);
}

// 在线依据板端上报时间；没有该设备属性时不制造在线、电量或信号值。
async function updateDevices(connection,props,homeId) {
  const [rows]=await connection.execute('SELECT device_id,device_kind FROM devices WHERE home_id=?',[homeId]);
  const sources={
    GATEWAY:['reported'],TEMP_HUMIDITY:[...(props.temperatureAvailable?['temperature']:[]),...(props.humidityAvailable?['humidity']:[])],
    PIR:props.motionStateAvailable||props.motionTimestampAvailable?['motionDetected']:[],
    DOOR:[...(props.doorFrontAvailable?['doorOpen']:[]),...(props.doorBatteryAvailable?[props.doorBatteryProperty]:[])],
    SOS_BUTTON:[...(props.sosAvailable?['sosHelper']:[]),...(props.sosBatteryAvailable?[props.sosBatteryProperty]:[])],
    SMOKE:[...(props.smokeAvailable?[props.smokeProperty]:[]),...(props.smokeBatteryAvailable?[props.smokeBatteryProperty]:[])],
    GAS:props.gasAvailable?['gasDetected']:[],
    SIREN:props.gasAvailable?['gasAlarm']:(props.sirenAvailable?['siren']:[])
  };
  for(const row of rows){
    const properties=sources[row.device_kind]??[];
    const bound=properties.length>0;
    // 网关电量取 battery 属性；烟感电量取 SmokeBattary / SmokeBattery；
    // 门磁电量取 DoorBattary / DoorBattery；求助按钮电量取 SosBattary / SosBattery；
    // 其余设备不虚构电量。
    const battery=row.device_kind==='GATEWAY'&&Object.hasOwn(props.rawProperties,'battery')?Math.round(props.batteryPercent)
      :row.device_kind==='SMOKE'&&props.smokeBatteryAvailable?Math.round(props.smokeBatteryPercent)
      :row.device_kind==='DOOR'&&props.doorBatteryAvailable?Math.round(props.doorBatteryPercent)
      :row.device_kind==='SOS_BUTTON'&&props.sosBatteryAvailable?Math.round(props.sosBatteryPercent):null;
    await connection.execute(`UPDATE devices SET online=?,cloud_bound=?,data_source=?,reported_properties=?,
      last_report_ms=?,battery_percent=?,signal_bars=NULL WHERE device_id=? AND home_id=?`,
      [bound&&reportFresh(props.reportMs)&&props.online?1:0,bound?1:0,bound?'HUAWEI_IOTDA':'UNREPORTED',
        properties.join(','),bound?props.reportMs:0,battery,row.device_id,homeId]);
  }
}

export function startPoller() {
  if (!config.iotda.enabled) {
    console.warn('[iot] IOTDA_ENABLED=false，跳过云端轮询');
    return;
  }
  if (state.timer !== null) return;
  state.running = true;
  console.log(`[iot] 启动 IoTDA 轮询，间隔 ${config.iotda.pollIntervalMs}ms`);
  pollOnce({ force: true }).catch((err) => console.error('[iot] 首次轮询异常:', err.message));
  state.timer = setInterval(() => {
    pollOnce().catch((err) => console.error('[iot] 轮询异常:', err.message));
  }, config.iotda.pollIntervalMs);
}

export function stopPoller() {
  if (state.timer !== null) {
    clearInterval(state.timer);
    state.timer = null;
  }
  state.running = false;
}

export async function cleanupRetention() {
  try {
    const sensorCutoff = new Date(Date.now() - config.sensor.retentionDays * 86400000);
    const pollCutoff = new Date(Date.now() - config.sensor.pollLogRetentionDays * 86400000);
    await withTransaction(async (connection) => {
      await connection.execute('DELETE FROM sensor_readings WHERE collected_at < ?', [sensorCutoff]);
      await connection.execute('DELETE FROM iot_poll_log WHERE polled_at < ?', [pollCutoff]);
      await connection.execute('DELETE FROM user_sessions WHERE expires_at < NOW(3)');
    });
    await cleanupLocalSnapshots();
  } catch (err) {
    console.error('[retention] 清理失败:', err.message);
  }
}

async function cleanupLocalSnapshots() {
  await ensureDirs();
  const files = await fs.readdir(SNAPSHOT_DIR);
  const cutoff = Date.now() - config.sensor.pollLogRetentionDays * 86400000;
  for (const file of files) {
    if (!file.endsWith('.jsonl')) continue;
    const full = path.join(SNAPSHOT_DIR, file);
    const stat = await fs.stat(full);
    if (stat.mtimeMs < cutoff) {
      await fs.unlink(full);
    }
  }
}

export async function latestReadingId() {
  const row = await queryOne(
    'SELECT reading_id FROM sensor_readings ORDER BY reading_id DESC LIMIT 1'
  );
  return Number(row?.reading_id ?? 0);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// 手动刷新：若后台轮询正在执行，先等它结束（最多等一个轮询周期 + 5 秒），再强制拉取一次
export async function refreshNow() {
  const deadline = Date.now() + config.iotda.pollIntervalMs + 5000;
  while (state.busy && Date.now() < deadline) {
    await sleep(100);
  }
  return pollOnce({ force: true });
}
