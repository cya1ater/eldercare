import express from 'express';
import { query,queryOne } from '../db.js';
import { authenticate,requirePermission,requireAnyPermission,requireCareScope } from '../lib/auth.js';
import { ApiError } from '../lib/errors.js';
import { asyncHandler,sendOk } from '../lib/respond.js';
import { maskPhone,optionalString,requireString,validatePhone } from '../lib/validate.js';
import { requireScope,scopeRank,SCOPE_RANK,logAccess } from '../lib/scope.js';
const router=express.Router();
// E 数据可见性：联系人列表 CARE 起步；明文手机号仅 FULL 可见；增删改（影响预警通知链）仅 FULL
router.use(authenticate,requireCareScope,requireScope('CARE'),requireAnyPermission('VIEW_CONTACTS','MANAGE_CONTACTS'));
const PUSH_LEVELS=new Set(['ALL','HIGH_UP','EMERGENCY_ONLY']);
function normalizePushLevels(value,fallback='ALL') {
  return typeof value==='string'&&PUSH_LEVELS.has(value)?value:fallback;
}
function mapContact(row,user) {
  // 无 VIEW_CONTACTS 权限或数据范围不足 FULL → 手机号掩码
  const masked=!user.permissions.includes('VIEW_CONTACTS')||scopeRank(user.dataScope)<SCOPE_RANK.FULL;
  return {contactId:Number(row.contact_id),contactName:row.contact_name,role:row.role_label,
    phoneNumber:masked?maskPhone(row.phone_number):row.phone_number,notifyEnabled:Number(row.notify_enabled)===1,masked,
    pushLevels:normalizePushLevels(row.push_levels),sortOrder:Number(row.sort_order)};
}
router.get('/',asyncHandler(async(req,res)=>{
  const rows=await query('SELECT * FROM contacts WHERE home_id=? ORDER BY sort_order,contact_id',[req.user.homeId]);
  // 有权看联系人但数据范围不足 FULL：明文手机号降级为掩码并审计留痕
  if(req.user.permissions.includes('VIEW_CONTACTS')&&scopeRank(req.user.dataScope)<SCOPE_RANK.FULL)logAccess(req,'DEGRADE');
  sendOk(res,rows.map(row=>mapContact(row,req.user)));
}));
router.post('/',requirePermission('MANAGE_CONTACTS'),requireScope('FULL'),asyncHandler(async(req,res)=>{
  const body=req.body??{},name=requireString(body.contactName,'联系人姓名',1,50),role=optionalString(body.role,'联系人角色',50)||'紧急联系人',phone=validatePhone(body.phoneNumber);
  const pushLevels=normalizePushLevels(body.pushLevels);
  if(await queryOne('SELECT contact_id FROM contacts WHERE home_id=? AND phone_number=?',[req.user.homeId,phone]))throw ApiError.conflict('该手机号已在联系人列表中');
  const max=await queryOne('SELECT MAX(sort_order) AS maxOrder FROM contacts WHERE home_id=?',[req.user.homeId]);
  const nextSort=Number(max?.maxOrder??0)+1;
  const result=await query('INSERT INTO contacts(home_id,contact_name,role_label,phone_number,notify_enabled,push_levels,sort_order) VALUES (?,?,?,?,1,?,?)',[req.user.homeId,name,role,phone,pushLevels,nextSort]);
  sendOk(res,mapContact(await queryOne('SELECT * FROM contacts WHERE contact_id=?',[result.insertId]),req.user),201);
}));
// 顺位调整：必须给出全部联系人的完整新顺序（注册在 /:contactId 之前）。
router.put('/reorder',requirePermission('MANAGE_CONTACTS'),requireScope('FULL'),asyncHandler(async(req,res)=>{
  const ids=Array.isArray(req.body?.contactIds)?req.body.contactIds.map(Number).filter(x=>Number.isSafeInteger(x)&&x>0):[];
  const rows=await query('SELECT contact_id FROM contacts WHERE home_id=?',[req.user.homeId]);
  const known=new Set(rows.map(x=>Number(x.contact_id)));
  if(!ids.length||ids.length!==rows.length||new Set(ids).size!==ids.length||ids.some(x=>!known.has(x)))throw ApiError.badRequest('顺位列表必须是全部联系人的完整排列');
  for(let i=0;i<ids.length;i++)await query('UPDATE contacts SET sort_order=? WHERE home_id=? AND contact_id=?',[i+1,req.user.homeId,ids[i]]);
  const list=await query('SELECT * FROM contacts WHERE home_id=? ORDER BY sort_order,contact_id',[req.user.homeId]);
  sendOk(res,list.map(row=>mapContact(row,req.user)));
}));
const update=asyncHandler(async(req,res)=>{
  const id=Number(req.params.contactId),body=req.body??{};
  if(!Number.isSafeInteger(id)||id<1)throw ApiError.badRequest('联系人ID不合法');
  const row=await queryOne('SELECT * FROM contacts WHERE home_id=? AND contact_id=?',[req.user.homeId,id]);
  if(!row)throw ApiError.notFound('联系人不存在');
  if(body.notifyEnabled!==undefined && typeof body.notifyEnabled!=='boolean')throw ApiError.badRequest('通知开关必须是布尔值');
  if(body.pushLevels!==undefined && typeof body.pushLevels!=='string')throw ApiError.badRequest('推送范围不合法');
  const name=body.contactName===undefined?row.contact_name:requireString(body.contactName,'姓名',1,50);
  const phone=body.phoneNumber===undefined?row.phone_number:validatePhone(body.phoneNumber);
  const role=body.role===undefined?row.role_label:optionalString(body.role,'角色',50);
  const enabled=body.notifyEnabled===undefined?row.notify_enabled:Number(body.notifyEnabled);
  const pushLevels=body.pushLevels===undefined?normalizePushLevels(row.push_levels):normalizePushLevels(body.pushLevels);
  await query('UPDATE contacts SET contact_name=?,phone_number=?,role_label=?,notify_enabled=?,push_levels=? WHERE contact_id=? AND home_id=?',[name,phone,role,enabled,pushLevels,id,req.user.homeId]);
  sendOk(res,mapContact(await queryOne('SELECT * FROM contacts WHERE home_id=? AND contact_id=?',[req.user.homeId,id]),req.user));
});
router.patch('/:contactId',requirePermission('MANAGE_CONTACTS'),requireScope('FULL'),update);
router.put('/:contactId',requirePermission('MANAGE_CONTACTS'),requireScope('FULL'),update);
router.delete('/:contactId',requirePermission('MANAGE_CONTACTS'),requireScope('FULL'),asyncHandler(async(req,res)=>{
  const id=Number(req.params.contactId);
  const result=await query('DELETE FROM contacts WHERE home_id=? AND contact_id=?',[req.user.homeId,id]);
  if(!result.affectedRows)throw ApiError.notFound('联系人不存在');
  sendOk(res,{deleted:true,contactId:id});
}));
export default router;
