import { queryOne,withTransaction } from '../db.js';
import { ApiError } from '../lib/errors.js';
import { hashPassword } from '../lib/auth.js';
import { validateCode,validatePassword,validatePhone } from '../lib/validate.js';
import { requireMockReset,mockResetCodes } from './mock-reset.js';

async function targetFor(req,adminTarget){
  requireMockReset(req);
  const admin=adminTarget!==undefined;
  const phone=admin?null:validatePhone(req.body?.phoneNumber??req.body?.phone);
  const user=await queryOne('SELECT user_id,role_code,status,password_hash,phone_number FROM users WHERE '+(admin?'user_id=?':'phone_number=?'),[admin?adminTarget:phone]);
  if(!user||user.status!=='ACTIVE')throw ApiError.badRequest('账号不存在或已停用');
  if(!admin&&user.role_code==='ADMIN')throw ApiError.forbidden('管理员密码请登录管理后台重置');
  return {user,admin,purpose:admin?'admin-reset:'+req.user.userId:'password-reset'};
}
export async function issueResetCode(req,adminTarget){
  const {user,purpose}=await targetFor(req,adminTarget);
  return mockResetCodes.issue(user,purpose,req.socket.remoteAddress);
}
export async function resetWithMockCode(req,adminTarget){
  const {user,admin,purpose}=await targetFor(req,adminTarget);
  const code=validateCode(req.body?.smsCode),password=validatePassword(req.body?.newPassword);
  return withTransaction(async c=>{
    const [rows]=await c.execute('SELECT user_id,role_code,status,password_hash,phone_number FROM users WHERE user_id=? FOR UPDATE',[user.user_id]);
    const current=rows[0];
    if(!current||current.status!=='ACTIVE'||(!admin&&current.role_code==='ADMIN'))throw ApiError.forbidden('账号状态已改变，请重新核验');
    mockResetCodes.consume(current,purpose,code);
    await c.execute('UPDATE users SET password_hash=? WHERE user_id=?',[hashPassword(password),user.user_id]);
    await c.execute('UPDATE user_sessions SET revoked_at=NOW(3) WHERE user_id=?',[user.user_id]);
    await c.execute('INSERT INTO admin_audit(actor_user_id,action,target_id) VALUES (?,?,?)',[admin?req.user.userId:user.user_id,admin?'ADMIN_MOCK_RESET':'LOCAL_MOCK_RESET',user.user_id]);
    return {reset:true,loggedOut:true};
  });
}
