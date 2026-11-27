import { useDeviceSource } from '../services/data-source.js';
import express from 'express';
import { query,queryOne } from '../db.js';
import { authenticate,requireAnyPermission,requirePermission,requireCareScope } from '../lib/auth.js';
import { requireScope } from '../lib/scope.js';
import { asyncHandler,sendOk } from '../lib/respond.js';
import { toDateKey } from '../lib/time.js';
import { getIotStatus,refreshNow } from '../services/ingest.js';
import { reportFresh,reportCounts,devicesForHome } from '../services/telemetry.js';
const router=express.Router();
// E 数据可见性：CARE 起步（MINIMAL 邻居拒收环境/实时数据）；原始高频读数与门窗出入明细再要求 FULL
router.use(authenticate,requireCareScope,requireScope('CARE'),useDeviceSource);
const live=requireAnyPermission('VIEW_REALTIME','VIEW_DEVICES');
const history=requireAnyPermission('VIEW_REALTIME','VIEW_STATS');
export function mapLatest(row) {
  const has=k=>row?.[k]!==null && row?.[k]!==undefined;
  const value=k=>has(k)?Number(row[k]):0;
  const flag=k=>value(k)===1;
  const reportMs=value('event_time_ms');
  return {temperature:value('temperature'),temperatureAvailable:has('temperature'),
    humidity:value('humidity'),humidityAvailable:has('humidity'),lastActivityMs:value('last_activity_ms'),
    motionTimestampAvailable:has('last_activity_ms'),motionDetected:flag('motion_detected'),motionStateAvailable:has('motion_detected'),
    doorFrontOpened:flag('door_front_opened'),doorFrontAvailable:has('door_front_opened'),
    doorKitchenOpened:flag('door_kitchen_opened'),doorKitchenAvailable:has('door_kitchen_opened'),
    sosPressed:flag('sos_pressed'),sosAvailable:has('sos_pressed'),smokeAlarm:flag('smoke_alarm'),smokeAlarmAvailable:has('smoke_alarm'),
    gasAlarm:flag('gas_alarm'),gasAlarmAvailable:has('gas_alarm'),sirenOn:flag('siren_on'),sirenAvailable:has('siren_on'),
    batteryPercent:value('battery_percent'),online:flag('online')&&reportFresh(reportMs),reportMs,
    eventTimeText:row?.event_time_text??'',reportAgeMs:reportMs>0?Math.max(0,Date.now()-reportMs):null,
    collectedAt:row?.collected_at?new Date(row.collected_at).getTime():null};
}
router.get('/latest',live,asyncHandler(async(req,res)=>{
  const data=mapLatest(await queryOne('SELECT * FROM sensor_latest WHERE home_id=?',[req.sourceHomeId]));
  const status=getIotStatus(req.sourceHomeId);
  data.cloud={...status,lastSyncAt:status.lastSuccessAt};
  sendOk(res,data);
}));
router.get('/readings',requireScope('FULL'),history,asyncHandler(async(req,res)=>{
  const to=Number(req.query.toMs)||Date.now(),from=Number(req.query.fromMs)||(to-3600000);
  const limit=Math.min(1000,Math.max(1,parseInt(req.query.limit??'500',10)||500));
  const rows=await query(`SELECT * FROM sensor_readings WHERE home_id=? AND collected_at BETWEEN FROM_UNIXTIME(?/1000) AND FROM_UNIXTIME(?/1000) ORDER BY reading_id DESC LIMIT ?`,[req.sourceHomeId,from,to,limit]);
  sendOk(res,rows.map(row=>({readingId:Number(row.reading_id),eventTimeMs:Number(row.event_time_ms),...mapLatest(row),changed:Number(row.changed)===1})));
}));
router.get('/status',live,asyncHandler(async(req,res)=>{
  const home=req.sourceHomeId;
  const counts=await queryOne(`SELECT COUNT(*) AS total_readings,
    SUM(collected_at>=DATE_SUB(NOW(3),INTERVAL 24 HOUR)) AS readings_24h,
    SUM(changed=1 AND collected_at>=DATE_SUB(NOW(3),INTERVAL 24 HOUR)) AS changed_24h
    FROM sensor_readings WHERE home_id=?`,[home]);
  const polls=await queryOne('SELECT COUNT(*) AS total,SUM(success=0) AS failed FROM iot_poll_log WHERE home_id=? AND polled_at>=DATE_SUB(NOW(3),INTERVAL 24 HOUR)',[home]);
  sendOk(res,{...getIotStatus(home),...await reportCounts(home),totalReadings:Number(counts.total_readings),
    readings24h:Number(counts.readings_24h??0),changed24h:Number(counts.changed_24h??0),polls24h:Number(polls.total),failedPolls24h:Number(polls.failed??0)});
}));
router.post('/refresh',requirePermission('MANAGE_ELDERS'),asyncHandler(async(req,res)=>sendOk(res,await refreshNow())));
router.get('/sources',live,asyncHandler(async(req,res)=>{
  const devices=await devicesForHome(req.sourceHomeId);
  const latest=await queryOne('SELECT raw_payload,event_time_ms FROM sensor_latest WHERE home_id=?',[req.sourceHomeId]);
  let raw=latest?.raw_payload??{};if(typeof raw==='string'){try{raw=JSON.parse(raw);}catch{raw={};}}
  sendOk(res,{totalLogicalDevices:devices.length,totalSensors:devices.filter(d=>d.kind!=='GATEWAY').length,
    realDataSensors:devices.filter(d=>d.realData&&d.kind!=='GATEWAY').length,
    realSensorIds:devices.filter(d=>d.realData&&d.kind!=='GATEWAY').map(d=>d.deviceId),
    reportedCloudProperties:Object.keys(raw),gateway:devices.find(d=>d.kind==='GATEWAY')??null,devices});
}));
router.get('/activity/today',history,asyncHandler(async(req,res)=>{
  const today=toDateKey(Date.now());
  const rows=await query('SELECT hour_index,COUNT(*) AS count FROM activity_events WHERE home_id=? AND activity_date=? GROUP BY hour_index',[req.sourceHomeId,today]);
  const hourlyCounts=new Array(24).fill(0);for(const row of rows)hourlyCounts[Number(row.hour_index)]=Number(row.count);
  const last=await queryOne('SELECT MAX(activity_ms) AS last FROM activity_events WHERE home_id=?',[req.sourceHomeId]);
  const latest=await queryOne('SELECT motion_detected FROM sensor_latest WHERE home_id=?',[req.sourceHomeId]);
  sendOk(res,{dateKey:today,todayActivityCount:hourlyCounts.reduce((a,b)=>a+b,0),hourlyCounts,
    lastActivityTime:Number(last?.last??0),motionDetected:latest?.motion_detected==null?null:Number(latest.motion_detected)===1});
}));
router.get('/activity/daily',history,asyncHandler(async(req,res)=>{
  const days=Math.min(90,Math.max(1,parseInt(req.query.days??'30',10)||30));
  const rows=await query('SELECT activity_date,COUNT(*) AS count FROM activity_events WHERE home_id=? AND activity_date>=? GROUP BY activity_date',[req.sourceHomeId,toDateKey(Date.now()-(days-1)*86400000)]);
  const map=new Map(rows.map(row=>[row.activity_date instanceof Date?toDateKey(row.activity_date.getTime()):String(row.activity_date).slice(0,10),Number(row.count)]));
  const data=[];for(let i=days-1;i>=0;i--){const key=toDateKey(Date.now()-i*86400000);data.push({dateKey:key,dateLabel:key.slice(5),count:map.get(key)??0});}
  sendOk(res,data);
}));
router.get('/door-events',requireScope('FULL'),history,asyncHandler(async(req,res)=>{
  const limit=Math.min(100,Math.max(1,parseInt(req.query.limit??'30',10)||30));
  const rows=await query('SELECT * FROM door_events WHERE home_id=? ORDER BY occur_ms DESC LIMIT ?',[req.sourceHomeId,limit]);
  sendOk(res,rows.map(row=>({recordId:`DE-${row.event_id}`,deviceId:row.device_id,doorName:row.door_name,openState:Number(row.open_state)===1,occurTime:Number(row.occur_ms)})));
}));
export default router;
