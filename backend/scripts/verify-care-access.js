import { spawn,spawnSync } from 'node:child_process';
import net from 'node:net';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
// 在本机后端创建独立 QA 居所/账号；finally 只清理本次记录，不修改现有业务档案。
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { query,queryOne,closePool } from '../src/db.js';
import { hashPassword } from '../src/lib/auth.js';
import { toDateKey,toHour } from '../src/lib/time.js';
import { verifyAdminData } from './verify-admin-data.js';
let base='',testServer;
let testServerLogs='';
const privateFiles=[];
const tag=`qa${Date.now()}`;
const homes=[],elders=[],users=[],loginKeys=[];
let passed=0,seq=0;
const password=crypto.randomBytes(18).toString('base64url');
async function api(path,token='',method='GET',body,status=200){
  const response=await fetch(base+path,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},...(body?{body:JSON.stringify(body)}:{}),signal:AbortSignal.timeout(10000)});
  const result=await response.json();
  assert.equal(response.status,status,`${method} ${path}: ${response.status} ${result.message}`);
  return result.data;
}
function check(name,fn){fn();passed++;console.log(`PASS ${name}`);}
async function fixtureElder(name){
  const h=await query('INSERT INTO homes(home_code,home_name) VALUES (?,?)',[`${tag}-${++seq}`,name]);homes.push(Number(h.insertId));
  const e=await query('INSERT INTO elders(home_id,elder_name,elder_age) VALUES (?,?,75)',[h.insertId,name]);elders.push(Number(e.insertId));
  return {homeId:Number(h.insertId),elderId:Number(e.insertId),name};
}
async function fixtureUser(role,elder){
  const name=`${tag}${++seq}`,phone=`19${String(Date.now()+seq).slice(-9)}`;
  const u=await query(`INSERT INTO users(account_name,real_name,elder_name,relation,role_code,requested_role_code,
    phone_number,password_hash,home_id,elder_id,binding_status) VALUES (?,? ,?,'亲属',?,?,?,?,?,?,'APPROVED')`,
    [name,'验收账号',elder.name,role,role,phone,hashPassword(password),elder.homeId,elder.elderId]);
  users.push(Number(u.insertId));loginKeys.push(name);
  const login=await api('/api/auth/login','','POST',{login:name,password});
  return {id:Number(u.insertId),name,phone,token:login.token,user:login.user};
}
try{
  const a=await fixtureElder(`${tag}甲`),b=await fixtureElder(`${tag}乙`);
  await query('UPDATE homes SET iot_device_id=? WHERE home_id=?',[tag,a.homeId]);
  const probe=net.createServer();await new Promise(resolve=>probe.listen(0,'127.0.0.1',resolve));
  const port=probe.address().port;await new Promise(resolve=>probe.close(resolve));
  base=`http://127.0.0.1:${port}`;
  testServer=spawn(process.execPath,['src/server.js'],{env:{...process.env,PORT:String(port),HOST:'127.0.0.1',IOTDA_ENABLED:'false',IOTDA_DEVICE_ID:tag},stdio:['ignore','pipe','ignore'],windowsHide:true});
  testServer.stdout.on('data',chunk=>{testServerLogs=(testServerLogs+chunk).slice(-300000);});
  let ready=false;
  for(let i=0;i<100;i++){try{if((await fetch(base+'/health',{signal:AbortSignal.timeout(300)})).ok){ready=true;break;}}catch{}await new Promise(resolve=>setTimeout(resolve,50));}
  assert(ready,'隔离验收服务启动失败');
  const admin=await fixtureUser('ADMIN',a),kin=await fixtureUser('KINSMAN',a),property=await fixtureUser('PROPERTY',a),other=await fixtureUser('OTHER',a);
  const disabled=await fixtureUser('OTHER',a);
  await query("UPDATE users SET status='DISABLED' WHERE user_id=?",[disabled.id]);
  const secretFile=path.join(os.tmpdir(),`${tag}.credentials.json`);
  const rejected=spawnSync(process.execPath,['scripts/admin.js','bootstrap','--user-id',String(disabled.id),'--credentials-file',secretFile],{encoding:'utf8',windowsHide:true});
  check('禁止初始化禁用管理员，且不遗留凭据文件',()=>{assert.notEqual(rejected.status,0);assert.match(rejected.stderr,/目标账号必须有效/);assert.equal(fs.existsSync(secretFile),false);});
  const now=Date.now(),today=toDateKey(now),start=Date.parse(`${today}T00:00:00+08:00`);
  const ids={fresh:`${tag}-fresh`,stale:`${tag}-stale`,unknown:`${tag}-unknown`,foreign:`${tag}-foreign`};
  for(const [id,home,bound,ms] of [[ids.fresh,a.homeId,1,now],[ids.stale,a.homeId,1,now-300000],[ids.unknown,a.homeId,0,now],[ids.foreign,b.homeId,1,now]]){
    await query(`INSERT INTO devices(device_id,home_id,device_name,room_name,device_kind,online,
      cloud_bound,data_source,last_report_ms,battery_percent,signal_bars) VALUES (?,?,'验收设备','验收居所','PIR',1,?,'HUAWEI_IOTDA',?,NULL,NULL)`,[id,home,bound,ms]);
  }
  for(const ms of [now,now,now-1000,start-1000])await query('INSERT INTO sensor_readings(home_id,event_time_ms) VALUES (?,?)',[a.homeId,ms]);
  await query('INSERT INTO activity_events VALUES (?,?,?,?)',[a.homeId,now,today,toHour(now)]);
  for(let i=0;i<7;i++)await query('INSERT INTO activity_events VALUES (?,?,?,?)',[b.homeId,now+i,today,toHour(now)]);
  const foreignAlert=`${tag}-alert`;
  await query("INSERT INTO alerts(alert_id,home_id,kind,level,title,occur_ms) VALUES (?,?,'SOS_PRESSED','EMERGENCY','验收告警',?)",[foreignAlert,b.homeId,now]);
  const contact=await query("INSERT INTO contacts(home_id,contact_name,role_label,phone_number) VALUES (?,'验收联系人','亲属','10000000009')",[b.homeId]);
  await api('/api/auth/password/reset-code','','POST',{phoneNumber:admin.phone},403);passed++;
  await api('/api/auth/password/reset','','POST',{phoneNumber:admin.phone,smsCode:'000000',newPassword:'not-used-password'},403);passed++;
  await api('/api/auth/sms-code','','POST',{phoneNumber:admin.phone,purpose:'reset'},403);passed++;
  const deviceList=await api('/api/devices',property.token);
  check('物业恰好两个只读权限',()=>assert.deepEqual(property.user.permissions.sort(),['VIEW_COMMUNITY','VIEW_DEVICES']));
  check('实时/过期/未上报设备判定',()=>assert.deepEqual(deviceList.devices.map(d=>[d.deviceId,d.online]).sort(),[[ids.fresh,true],[ids.stale,false],[ids.unknown,false]].sort()));
  check('不制造电量值',()=>assert(deviceList.devices.every(d=>!d.batteryAvailable)));
  check('今日按板端事件去重且排除昨日',()=>assert.equal(deviceList.todayReportCount,2));
  await api('/api/community/posts',property.token);
  await api('/api/sensors/latest',property.token);
  for(const path of ['/api/stats/overview','/api/stats/weekly','/api/stats/monthly','/api/alerts','/api/alerts/summary','/api/contacts','/api/sensors/readings','/api/sensors/activity/today','/api/sensors/activity/daily','/api/sensors/door-events','/api/admin/elders','/api/admin/users']){
    await api(path,property.token,'GET',undefined,403);passed++;
  }
  console.log('PASS 物业不能读取监护、预警、统计、联系人或后台');
  for(const [path,method,body] of [
    ['/api/community/posts','POST',{content:'越权内容',topicKind:'share'}],
    ['/api/community/posts/missing/like','POST',{}],['/api/community/posts/missing/comments','POST',{content:'越权评论'}],
    ['/api/community/posts/missing','DELETE',undefined],['/api/contacts','POST',{contactName:'越权'}],
    [`/api/contacts/${contact.insertId}`,'PATCH',{notifyEnabled:false}],[`/api/contacts/${contact.insertId}`,'PUT',{notifyEnabled:false}],
    [`/api/contacts/${contact.insertId}`,'DELETE',undefined],[`/api/alerts/${foreignAlert}/confirm`,'POST',{}],
    [`/api/alerts/${foreignAlert}/handle`,'POST',{handleResult:'越权'}],['/api/sensors/refresh','POST',{}]]){
    await api(path,property.token,method,body,403);passed++;
  }
  console.log('PASS 物业所有社区、联系人、预警及刷新写操作均拒绝');
  await api('/api/devices',other.token,'GET',undefined,403);passed++;
  const own=await api(`/api/devices?homeId=${b.homeId}`,kin.token);
  check('调用者不能通过homeId参数更换设备数据源',()=>assert.deepEqual(own.devices.map(d=>d.deviceId),deviceList.devices.map(d=>d.deviceId)));
  await api(`/api/devices/${ids.foreign}`,kin.token,'GET',undefined,404);passed++;
  await api(`/api/alerts/${foreignAlert}`,kin.token,'GET',undefined,404);passed++;
  await api(`/api/alerts/${foreignAlert}/confirm`,kin.token,'POST',{},404);passed++;
  await api(`/api/contacts/${contact.insertId}`,kin.token,'PUT',{notifyEnabled:false},404);passed++;
  const overview=await api('/api/stats/overview',kin.token),weekly=await api('/api/stats/weekly',kin.token),activity=await api('/api/sensors/activity/today',kin.token);
  check('统计读取统一设备来源的真实活动事件',()=>{assert.equal(overview.activity.todayActivityCount,1);assert.equal(activity.todayActivityCount,1);assert.equal(weekly.alertTotal,0);});
  const newElder=await api('/api/admin/elders',admin.token,'POST',{elderName:`${tag}新增老人`,elderAge:82,address:'验收地址'},201);
  elders.push(newElder.elderId);homes.push(newElder.homeId);
  await api('/api/admin/elders',property.token,'POST',{elderName:'非法',elderAge:90},403);passed++;
  await api('/api/admin/elders',admin.token,'POST',{elderName:'无效年龄',elderAge:-1},400);passed++;
  const payload={accountName:`${tag}reg`,realName:'验收注册',elderName:`${tag}新增老人`,relation:'亲属',roleCode:'GRID_WORKER',phoneNumber:`18${String(Date.now()).slice(-9)}`,password};
  const registration=await api('/api/auth/register','','POST',payload,201);users.push(registration.user.userId);loginKeys.push(payload.accountName);
  const pending=await api('/api/auth/login','','POST',{login:payload.accountName,password});
  check('申请高权限角色不立即授权',()=>{assert.equal(pending.user.roleCode,'OTHER');assert.equal(pending.user.bindingStatus,'PENDING');assert.deepEqual(pending.user.permissions,['VIEW_COMMUNITY']);});
  await api('/api/devices',pending.token,'GET',undefined,403);passed++;
  await api('/api/stats/overview',pending.token,'GET',undefined,403);passed++;
  await api('/api/auth/register','','POST',{...payload,roleCode:'ADMIN'},400);passed++;
  await api(`/api/admin/users/${registration.user.userId}/access`,property.token,'PUT',{elderId:newElder.elderId,roleCode:'KINSMAN'},403);passed++;
  await api(`/api/admin/users/${registration.user.userId}/access`,admin.token,'PUT',{elderId:newElder.elderId,roleCode:'KINSMAN'});
  const approved=await api('/api/auth/me',pending.token),empty=await api('/api/devices',pending.token);
  check('新地址账号审批后旧token立即授权且设备数据一致',()=>{assert.equal(approved.roleCode,'KINSMAN');assert.equal(approved.bindingStatus,'APPROVED');assert.deepEqual(empty.devices,deviceList.devices);assert.equal(empty.todayReportCount,2);});
  await api(`/api/admin/elders/${newElder.elderId}`,admin.token,'PATCH',{elderName:`${tag}已改名`,elderAge:83});
  const updated=await api('/api/stats/overview',pending.token),noCloud=await api('/api/sensors/latest',pending.token);
  check('姓名年龄从关联档案动态更新',()=>{assert.equal(updated.elder.elderName,`${tag}已改名`);assert.equal(updated.elder.elderAge,83);assert.equal(noCloud.cloud.configured,false);assert.equal(noCloud.temperatureAvailable,false);});
  const duplicate=await api('/api/admin/elders',admin.token,'POST',{elderName:a.name,elderAge:70},201);elders.push(duplicate.elderId);homes.push(duplicate.homeId);
  await api('/api/auth/register','','POST',{...payload,accountName:`${tag}dup`,elderName:a.name,phoneNumber:`17${String(Date.now()).slice(-9)}`},400);passed++;
  await api(`/api/admin/users/${kin.id}/access`,admin.token,'PUT',{elderId:b.elderId,roleCode:'PROPERTY'});
  await api('/api/stats/overview',kin.token,'GET',undefined,403);passed++;
  const rebound=await api('/api/devices',kin.token);
  check('旧会话降权立即生效，换地址仍读取相同设备',()=>assert.deepEqual(rebound.devices,deviceList.devices));
  await api(`/api/admin/users/${admin.id}/access`,admin.token,'PUT',{elderId:a.elderId,roleCode:'KINSMAN'},400);passed++;
  await api(`/api/admin/users/${admin.id}/access`,admin.token,'PUT',{elderId:b.elderId,roleCode:'ADMIN'});
  const selfBound=await api('/api/auth/me',admin.token);
  check('当前管理员可保留管理权限并立即保存老人关联',()=>{assert.equal(selfBound.elderId,b.elderId);assert(selfBound.permissions.includes('MANAGE_USERS'));});
  const demo=await fixtureUser('OTHER',a);
  await query("UPDATE users SET is_demo=1,role_code='OTHER',binding_status='PENDING' WHERE user_id=?",[demo.id]);
  await api(`/api/admin/users/${demo.id}/access`,admin.token,'PUT',{elderId:a.elderId,roleCode:'KINSMAN'},400);passed++;
  const file=path.join(os.tmpdir(),`${tag}-reset.credentials.json`);privateFiles.push(file);
  const reset=spawnSync(process.execPath,['scripts/admin.js','reset-password','--user-id',String(demo.id),'--credentials-file',file],{encoding:'utf8',windowsHide:true});
  assert.equal(reset.status,0,reset.stderr);
  await api('/api/devices',demo.token,'GET',undefined,401);passed++;
  const credential=JSON.parse(fs.readFileSync(file,'utf8'));
  const rotated=await api('/api/auth/login','','POST',{login:demo.name,password:credential.password});
  const demoRow=await queryOne('SELECT is_demo FROM users WHERE user_id=?',[demo.id]);
  check('本机重置演示密码后仍须审批',()=>{assert.equal(demoRow.is_demo,0);assert.equal(rotated.user.bindingStatus,'PENDING');assert.deepEqual(rotated.user.permissions,['VIEW_COMMUNITY']);});
  await api(`/api/admin/users/${demo.id}/access`,admin.token,'PUT',{elderId:a.elderId,roleCode:'KINSMAN'});
  await api('/api/devices',rotated.token);passed++;
  const peer=await api('/api/stats/overview',rotated.token);
  check('个人老人资料与公共设备统计分别正确',()=>{assert.equal(peer.elder.elderName,a.name);assert.equal(peer.activity.todayActivityCount,1);});
  const ownContact=await query("INSERT INTO contacts(home_id,contact_name,role_label,phone_number) VALUES (?,'甲方联系人','亲属','10000000010')",[a.homeId]);
  const commonAlert=`${tag}-common-alert`;
  await query("INSERT INTO alerts(alert_id,home_id,kind,level,title,occur_ms) VALUES (?,?,'SOS_PRESSED','EMERGENCY','公共设备验收告警',?)",[commonAlert,a.homeId,Date.now()]);
  for(const [id,name] of [[ownContact.insertId,'甲方联系人'],[contact.insertId,'乙方联系人']])await query("INSERT INTO alert_push_targets(alert_id,contact_id,contact_name,role_label,delivered) VALUES (?,?,?,'亲属',0)",[commonAlert,id,name]);
  const alertA=await api(`/api/alerts/${commonAlert}`,rotated.token),alertB=await api(`/api/alerts/${commonAlert}`,admin.token);
  check('公共告警只显示各自老人的联系人',()=>{assert.deepEqual(alertA.pushTargets.map(t=>t.contactName),['甲方联系人']);assert.deepEqual(alertB.pushTargets.map(t=>t.contactName),['乙方联系人']);});
  await api(`/api/alerts/${commonAlert}/confirm`,rotated.token,'POST',{});
  const confirmed=await api(`/api/alerts/${commonAlert}`,admin.token);
  check('公共设备告警确认状态同步其他账号',()=>assert.equal(confirmed.status,'CONFIRMED'));
  await api(`/api/alerts/${commonAlert}/handle`,admin.token,'POST',{handleResult:'验收处置'});
  const handled=await api(`/api/alerts/${commonAlert}`,rotated.token);
  check('公共设备告警处置状态同步其他账号',()=>assert.equal(handled.status,'HANDLED'));
  passed+=await verifyAdminData({api,base,admin,property,other,a,ids,tag,users,loginKeys,serverLogs:()=>testServerLogs});
  console.log(`RESULT ${passed} checks passed`);
}catch(error){console.error('FAIL',error.message);process.exitCode=1;}
finally{
  if(testServer)testServer.kill();
  for(const file of privateFiles)if(fs.existsSync(file))fs.unlinkSync(file);
  // 保留可追溯证据，同时明确标识验收产生的审计行，避免被当作真实审批。
  if(users.length)await query("UPDATE admin_audit SET detail=JSON_SET(COALESCE(detail,JSON_OBJECT()),'$.qaRun',?) WHERE actor_user_id IN (?)",[tag,users]);
  if(users.length)await query('DELETE FROM users WHERE user_id IN (?)',[users]);
  if(loginKeys.length)await query('DELETE FROM login_attempts WHERE login_key IN (?)',[loginKeys]);
  if(homes.length){
    for(const table of ['alerts','contacts','door_events','devices','sensor_latest','sensor_readings','activity_events','activity_daily','activity_hourly','iot_poll_log'])await query(`DELETE FROM ${table} WHERE home_id IN (?)`,[homes]);
    await query('DELETE FROM elders WHERE elder_id IN (?)',[elders]);
    await query('DELETE FROM homes WHERE home_id IN (?)',[homes]);
  }
  await closePool();
  console.log('QA fixtures cleaned; administrative audit retained');
}
