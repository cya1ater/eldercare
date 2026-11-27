import { useDeviceSource } from '../services/data-source.js';
import express from 'express';
import { queryOne } from '../db.js';
import { authenticate,requirePermission,requireCareScope } from '../lib/auth.js';
import { ApiError } from '../lib/errors.js';
import { asyncHandler,sendOk } from '../lib/respond.js';
import { devicesForHome,reportCounts } from '../services/telemetry.js';
import { requireScope } from '../lib/scope.js';
const router=express.Router();
// E 数据可见性：设备清单/状态 CARE 起步（MINIMAL 不见家庭设备部署细节）
router.use(authenticate,requirePermission('VIEW_DEVICES'),requireCareScope,requireScope('CARE'),useDeviceSource);
router.get('/',asyncHandler(async(req,res)=>{
  const devices=await devicesForHome(req.sourceHomeId);
  const latest=await queryOne('SELECT event_time_ms FROM sensor_latest WHERE home_id=?',[req.sourceHomeId]);
  sendOk(res,{cloudEventTimeMs:Number(latest?.event_time_ms??0),
    serverUptimeMs:Math.round(process.uptime()*1000),...await reportCounts(req.sourceHomeId),devices});
}));
router.get('/:deviceId',asyncHandler(async(req,res)=>{
  const device=(await devicesForHome(req.sourceHomeId)).find(x=>x.deviceId===req.params.deviceId);
  if(!device)throw ApiError.notFound('设备不存在');
  sendOk(res,device);
}));
export default router;
