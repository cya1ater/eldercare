import crypto from 'node:crypto';
import { withTransaction, query } from '../db.js';
import { ApiError } from '../lib/errors.js';
import { ROLE_PERMISSIONS } from '../policies.js';

function ageValue(value) {
  if (value === null || value === '') return null;
  const n=Number(value);
  if (!Number.isInteger(n) || n<0 || n>130) throw ApiError.badRequest('年龄需为0至130的整数');
  return n;
}
function text(value, name, max) {
  if (typeof value!=='string' || !value.trim() || value.trim().length>max) throw ApiError.badRequest(`${name}不合法`);
  return value.trim();
}
async function audit(c,actor,action,id,detail) {
  await c.execute('INSERT INTO admin_audit(actor_user_id,action,target_id,detail) VALUES (?,?,?,?)',[actor,action,id,JSON.stringify(detail)]);
}
export async function listElders() {
  return query(`SELECT e.elder_id AS elderId,e.elder_name AS elderName,e.elder_age AS elderAge,
    e.gender,e.address,e.home_id AS homeId,h.home_name AS homeName,e.status,
    (SELECT COUNT(*) FROM users u WHERE u.elder_id=e.elder_id) AS linkedAccounts
    FROM elders e JOIN homes h ON h.home_id=e.home_id ORDER BY e.elder_id`);
}
export async function listUsers() {
  return query(`SELECT u.user_id AS userId,u.account_name AS accountName,u.real_name AS userName,
    CONCAT(LEFT(u.phone_number,3),'****',RIGHT(u.phone_number,4)) AS maskedPhone,
    u.elder_name AS requestedElderName,u.role_code AS roleCode,u.requested_role_code AS requestedRoleCode,
    u.affiliation AS affiliation,
    u.elder_id AS elderId,e.elder_name AS elderName,u.binding_status AS bindingStatus,u.status,u.is_demo AS isDemo
    FROM users u LEFT JOIN elders e ON e.elder_id=u.elder_id ORDER BY u.user_id DESC`);
}
export async function createElder(body, actor) {
  const name=text(body.elderName,'老人姓名',50), age=ageValue(body.elderAge);
  const status=body.status??'ACTIVE';if(!['ACTIVE','ARCHIVED'].includes(status))throw ApiError.badRequest('档案状态不合法');
  const address=typeof body.address==='string'?body.address.trim().slice(0,200):'';
  return withTransaction(async c=>{
    const [h]=await c.execute('INSERT INTO homes(home_code,home_name,address) VALUES (?,?,?)',[`HOME-${crypto.randomUUID().replaceAll('-','').slice(0,24)}`,`${name}家`,address]);
    const homeId=Number(h.insertId);
    const [r]=await c.execute('INSERT INTO elders(home_id,elder_name,elder_age,gender,address,status) VALUES (?,?,?,?,?,?)',[homeId,name,age,String(body.gender??'').slice(0,10),address,status]);
    await audit(c,actor,'CREATE_ELDER',Number(r.insertId),{homeId,after:{elderName:name,elderAge:age,gender:String(body.gender??'').slice(0,10),address,status}});
    return {elderId:Number(r.insertId),homeId};
  });
}
export async function updateElder(id,body,actor) {
  return withTransaction(async c=>{
    const [rows]=await c.execute('SELECT * FROM elders WHERE elder_id=? FOR UPDATE',[id]);
    if (!rows.length) throw ApiError.notFound('老人档案不存在');
    const e=rows[0];
    const name=body.elderName===undefined?e.elder_name:text(body.elderName,'老人姓名',50);
    const age=body.elderAge===undefined?e.elder_age:ageValue(body.elderAge);
    const address=body.address===undefined?e.address:String(body.address).trim().slice(0,200);
    await c.execute('UPDATE elders SET elder_name=?,elder_age=?,address=? WHERE elder_id=?',[name,age,address,id]);
    await c.execute('UPDATE homes SET address=? WHERE home_id=?',[address,e.home_id]);
    await audit(c,actor,'UPDATE_ELDER',id,{fields:Object.keys(body).filter(x=>['elderName','elderAge','address'].includes(x)),before:{elderName:e.elder_name,elderAge:e.elder_age,address:e.address},after:{elderName:name,elderAge:age,address}});
    return {elderId:id};
  });
}
export async function setUserAccess(id,body,actor) {
  const role=body.roleCode;
  if (!Object.hasOwn(ROLE_PERMISSIONS,role)) throw ApiError.badRequest('角色不合法');
  const elderId=Number(body.elderId);
  if (!Number.isSafeInteger(elderId) || elderId<1) throw ApiError.badRequest('请选择老人档案');
  return withTransaction(async c=>{
    // 序列化授权操作，防止并发降权删除最后一位管理员。
    const [admins]=await c.query("SELECT user_id FROM users WHERE role_code='ADMIN' AND status='ACTIVE' FOR UPDATE");
    const [users]=await c.execute('SELECT user_id,role_code,is_demo,elder_id,home_id,binding_status FROM users WHERE user_id=? FOR UPDATE',[id]);
    if (!users.length) throw ApiError.notFound('账号不存在');
    if (users[0].is_demo) throw ApiError.badRequest('旧演示账号需先由本机管理员重置密码，再审批角色');
    if (users[0].role_code==='ADMIN' && role!=='ADMIN' && (admins.length<=1 || id===actor)) throw ApiError.badRequest('不能降权当前账号或最后一位管理员');
    const [elders]=await c.execute("SELECT home_id FROM elders WHERE elder_id=? AND status='ACTIVE'",[elderId]);
    if (!elders.length) throw ApiError.badRequest('老人档案不存在或已归档');
    await c.execute("UPDATE users SET elder_id=?,home_id=?,role_code=?,requested_role_code=?,binding_status='APPROVED' WHERE user_id=?",[elderId,elders[0].home_id,role,role,id]);
    await audit(c,actor,'APPROVE_USER_ACCESS',id,{before:{elderId:users[0].elder_id,homeId:users[0].home_id,roleCode:users[0].role_code,bindingStatus:users[0].binding_status},after:{elderId,homeId:elders[0].home_id,roleCode:role,bindingStatus:'APPROVED'}});
    return {userId:id,elderId,roleCode:role,bindingStatus:'APPROVED'};
  });
}
