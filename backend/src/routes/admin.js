import express from 'express';
import { authenticate,requirePermission } from '../lib/auth.js';
import { query } from '../db.js';
import { asyncHandler,sendOk } from '../lib/respond.js';
import { listElders,listUsers,createElder,updateElder,setUserAccess } from '../services/admin.js';
import { ApiError } from '../lib/errors.js';
import dataRouter from './admin-data.js';
import { issueResetCode,resetWithMockCode } from '../services/password-reset.js';
import { withTransaction } from '../db.js';
const router=express.Router();
router.use(authenticate);
router.use((req,res,next)=>req.user.roleCode==='ADMIN'&&req.user.permissions.includes('MANAGE_USERS')?next():next(ApiError.forbidden('仅系统管理员可以管理后台数据')));
router.use('/data',dataRouter);
router.post('/users/:id/reset-code',asyncHandler(async(req,res)=>sendOk(res,await issueResetCode(req,id(req)))));
router.post('/users/:id/reset-password',asyncHandler(async(req,res)=>sendOk(res,await resetWithMockCode(req,id(req)))));
router.post('/sessions/:sessionId/revoke',asyncHandler(async(req,res)=>{
  await withTransaction(async c=>{
    const [r]=await c.execute('UPDATE user_sessions SET revoked_at=NOW(3) WHERE session_id=?',[req.params.sessionId]);
    if(!r.affectedRows)throw ApiError.notFound('会话不存在');
    await c.execute("INSERT INTO admin_audit(actor_user_id,action,detail) VALUES (?,'REVOKE_SESSION',?)",[req.user.userId,JSON.stringify({sessionId:req.params.sessionId})]);
  });sendOk(res,{revoked:true});
}));
router.post('/users/:id/unlock',asyncHandler(async(req,res)=>{
  await withTransaction(async c=>{
    const [rows]=await c.execute('SELECT account_name,phone_number FROM users WHERE user_id=? FOR UPDATE',[id(req)]);
    if(!rows.length)throw ApiError.notFound('账号不存在');
    for(const key of new Set([rows[0].account_name.toLowerCase(),rows[0].phone_number]))await c.execute('INSERT INTO login_attempts(login_key,success) VALUES (?,1)',[key]);
    await c.execute("INSERT INTO admin_audit(actor_user_id,action,target_id) VALUES (?,'UNLOCK_LOGIN',?)",[req.user.userId,id(req)]);
  });sendOk(res,{unlocked:true});
}));
function id(req) {
  const n=Number(req.params.id);
  if (!Number.isSafeInteger(n)||n<1) throw ApiError.badRequest('ID不合法');
  return n;
}
router.get('/elders',requirePermission('MANAGE_ELDERS'),asyncHandler(async(req,res)=>sendOk(res,await listElders())));
router.post('/elders',requirePermission('MANAGE_ELDERS'),asyncHandler(async(req,res)=>sendOk(res,await createElder(req.body,req.user.userId),201)));
router.patch('/elders/:id',requirePermission('MANAGE_ELDERS'),asyncHandler(async(req,res)=>sendOk(res,await updateElder(id(req),req.body,req.user.userId))));
router.get('/homes',requirePermission('MANAGE_ELDERS'),asyncHandler(async(req,res)=>sendOk(res,await query('SELECT home_id AS homeId,home_name AS homeName,address FROM homes ORDER BY home_id'))));
router.get('/users',requirePermission('MANAGE_USERS'),asyncHandler(async(req,res)=>sendOk(res,await listUsers())));
router.put('/users/:id/access',requirePermission('MANAGE_USERS'),asyncHandler(async(req,res)=>sendOk(res,await setUserAccess(id(req),req.body,req.user.userId))));
export default router;
