import config from '../config.js';
import { query,queryOne } from '../db.js';
import { toDateKey } from '../lib/time.js';
export function reportFresh(ms,now=Date.now()) {
  return Number(ms)>0 && now-Number(ms)>=-5000 && now-Number(ms)<=config.sensor.staleAfterMs;
}
export function mapDevice(row,now=Date.now()) {
  const bound=Number(row.cloud_bound)===1;
  return {
    deviceId:row.device_id,name:row.device_name,roomName:row.room_name,kind:row.device_kind,
    online:bound && Number(row.online)===1 && reportFresh(row.last_report_ms,now),
    batteryPercent:row.battery_percent===null?0:Number(row.battery_percent),batteryAvailable:row.battery_percent!==null,
    signalBars:row.signal_bars===null?0:Number(row.signal_bars),signalAvailable:row.signal_bars!==null,
    lastReportTime:Number(row.last_report_ms),mainsPowered:Number(row.mains_powered)===1,
    openedState:Number(row.opened_state)===1,openedAt:Number(row.opened_at_ms),
    dataSource:row.data_source,cloudBound:bound,reportedProperties:row.reported_properties,
    realData:bound,powerType:Number(row.mains_powered)===1?'MAINS':'UNKNOWN',
    freshness:!bound?'UNREPORTED':reportFresh(row.last_report_ms,now)?'FRESH':'STALE'
  };
}
export async function reportCounts(homeId) {
  const start=Date.parse(`${toDateKey(Date.now())}T00:00:00+08:00`);
  const row=await queryOne(`SELECT COUNT(DISTINCT event_time_ms) AS total,
    COUNT(DISTINCT CASE WHEN event_time_ms>=? AND event_time_ms<? THEN event_time_ms END) AS today
    FROM sensor_readings WHERE home_id=? AND event_time_ms>0`,[start,start+86400000,homeId]);
  return {totalReports:Number(row.total),todayReportCount:Number(row.today)};
}
export async function devicesForHome(homeId) {
  const rows=await query('SELECT * FROM devices WHERE home_id=? ORDER BY sort_order,device_id',[homeId]);
  return rows.map(row=>mapDevice(row));
}
