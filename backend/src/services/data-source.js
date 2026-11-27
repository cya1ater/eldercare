import config from '../config.js';
import { query } from '../db.js';

// 个人档案与设备数据来源分开：所有获授权账号读取同一块板，地址不决定设备来源。
export async function resolveSourceHomeId() {
  if (!config.iotda.deviceId) return 0;
  const rows=await query('SELECT home_id FROM homes WHERE iot_device_id=?',[config.iotda.deviceId]);
  return rows.length===1 ? Number(rows[0].home_id) : 0;
}

export async function useDeviceSource(req,res,next) {
  try { req.sourceHomeId=await resolveSourceHomeId(); next(); } catch(error) { next(error); }
}
