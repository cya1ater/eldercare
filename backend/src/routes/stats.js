import { useDeviceSource } from '../services/data-source.js';
import express from 'express';
import { queryOne } from '../db.js';
import { authenticate,requirePermission,requireCareScope } from '../lib/auth.js';
import { requireScope,scopeRank,SCOPE_RANK,logAccess } from '../lib/scope.js';
import { asyncHandler, sendOk } from '../lib/respond.js';
import { toHour,toDateKey } from '../lib/time.js';
import { devicesForHome } from '../services/telemetry.js';
import { getIotStatus } from '../services/ingest.js';
import { alertStats, buildMonthlyReport, buildWeeklyReport } from '../services/reports.js';

const router = express.Router();
// E 数据可见性：统计/概览需要 CARE 起步（MINIMAL 拒绝）
router.use(authenticate,requireCareScope,requireScope('CARE'),useDeviceSource);

// 周报/月报的全部指标、趋势、结论和处置记录均由 reports 服务计算，前端只负责渲染。
router.get('/weekly', requirePermission('VIEW_STATS'), asyncHandler(async (req, res) => {
  sendOk(res, await buildWeeklyReport(req.sourceHomeId));
}));

router.get('/monthly', requirePermission('VIEW_STATS'), asyncHandler(async (req, res) => {
  sendOk(res, await buildMonthlyReport(req.sourceHomeId));
}));

router.get('/overview', requirePermission('VIEW_REALTIME'), asyncHandler(async (req, res) => {
  const elder = await queryOne(
    `SELECT e.elder_name, e.elder_age, e.address, h.home_name
       FROM elders e JOIN homes h ON h.home_id = e.home_id
      WHERE e.elder_id = ? AND e.home_id = ?`, [req.user.elderId,req.user.homeId]
  );
  const latest = await queryOne('SELECT * FROM sensor_latest WHERE home_id = ?', [req.sourceHomeId]);
  const alertSummary = await alertStats(0, req.sourceHomeId);
  const devices=await devicesForHome(req.sourceHomeId);
  const deviceStats={total:devices.length,online:devices.filter(d=>d.online).length,
    min_battery:devices.filter(d=>d.batteryAvailable).length?Math.min(...devices.filter(d=>d.batteryAvailable).map(d=>d.batteryPercent)):null};
  const today = await queryOne(
    'SELECT COUNT(*) AS activity_count FROM activity_events WHERE home_id=? AND activity_date=?',
    [req.sourceHomeId,toDateKey(Date.now())]);
  const currentUserRow = await queryOne(
    `SELECT u.real_name, u.relation, g.role_label
       FROM users u JOIN identity_groups g ON g.role_code = u.role_code
      WHERE u.user_id = ?`,
    [req.user.userId]
  );
  const status = getIotStatus(req.sourceHomeId);
  // E 数据可见性：住址属敏感定位信息，仅 FULL 可见；CARE 降级为空并审计留痕
  const addressAllowed = scopeRank(req.user?.dataScope) >= SCOPE_RANK.FULL;
  const elderAddress = elder?.address ?? '';
  if (!addressAllowed && elderAddress) {
    logAccess(req, 'DEGRADE');
  }
  sendOk(res, {
    elder: {
      elderName: elder?.elder_name ?? '',
      elderAge: Number(elder?.elder_age ?? 0),
      ageAvailable: elder?.elder_age !== null && elder?.elder_age !== undefined,
      address: addressAllowed ? elderAddress : '',
      homeName: elder?.home_name ?? ''
    },
    guardian: {
      userName: currentUserRow?.real_name ?? req.user.userName,
      roleLabel: currentUserRow?.relation
        ? `${currentUserRow.role_label} · ${currentUserRow.relation}`
        : (currentUserRow?.role_label ?? req.user.roleLabel)
    },
    sensor: latest === null ? null : {
      temperature: latest.temperature === null ? null : Number(latest.temperature),
      humidity: latest.humidity === null ? null : Number(latest.humidity),
      lastActivityMs: latest.last_activity_ms === null ? null : Number(latest.last_activity_ms),
      smokeAlarm: latest.smoke_alarm === null ? null : Number(latest.smoke_alarm) === 1,
      gasAlarm: latest.gas_alarm === null ? null : Number(latest.gas_alarm) === 1,
      doorFrontOpened: latest.door_front_opened === null ? null : Number(latest.door_front_opened) === 1,
      sirenOn: latest.siren_on === null ? null : Number(latest.siren_on) === 1,
      batteryPercent: latest.battery_percent === null ? null : Number(latest.battery_percent),
      online: latest.online === null ? null : Number(latest.online) === 1,
      reportMs: Number(latest.event_time_ms ?? 0),
      reportAgeMs: Number(latest.event_time_ms ?? 0) > 0 ? Date.now() - Number(latest.event_time_ms) : null
    },
    activity: {
      todayActivityCount: Number(today?.activity_count ?? 0),
      currentHour: toHour(Date.now())
    },
    devices: {
      total: Number(deviceStats?.total ?? 0),
      online: Number(deviceStats?.online ?? 0),
      minBattery: deviceStats?.min_battery === null ? null : Number(deviceStats?.min_battery ?? 0)
    },
    alerts: alertSummary,
    cloud: {
      configured: status.configured,
      online: status.online,
      lastSyncAt: status.lastSuccessAt,
      lastError: status.lastError
    }
  });
}));

export default router;
