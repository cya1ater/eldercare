import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import config from '../src/config.js';
import { query,queryOne } from '../src/db.js';
import { MockResetCodes,requireMockReset } from '../src/services/mock-reset.js';
import { clientIp } from '../src/lib/auth.js';
import { evaluateRule,buildAlertContent } from '../src/services/alerts.js';

export async function verifyAdminData({api,base,admin,property,other,a,ids,tag,users,loginKeys,serverLogs}){
  let passed=0;const ruleId='QA-'+Date.now(),postIds=[];
  const check=(name,fn)=>{fn();passed++;console.log('PASS '+name);};
  const list=async(table,q='')=>(await api(`/api/admin/data/${table}?q=${encodeURIComponent(q)}`,admin.token)).rows;
  try{
    const catalog=await api('/api/admin/data/catalog',admin.token);
    const tables=(await query('SHOW FULL TABLES')).map(t=>Object.values(t)[0]);
    check('管理目录覆盖全部表及视图',()=>assert.deepEqual(catalog.map(t=>t.name).sort(),tables.sort()));
    for(const table of catalog){const data=await api(`/api/admin/data/${table.name}?pageSize=1`,admin.token);assert(data.rows.length<=1);passed++;}
    check('账号及会话不下发密码哈希和令牌哈希',()=>{for(const table of catalog)for(const col of table.columns)assert(!['password_hash','token_hash','password_algo'].includes(col.name));});
    for(const user of [property,other]){await api('/api/admin/data/catalog',user.token,'GET',undefined,403);passed++;}
    await api('/api/admin/data/not_a_table',admin.token,'GET',undefined,404);passed++;
    const device=(await list('devices',ids.fresh)).find(r=>r.values.device_id===ids.fresh);
    await api('/api/admin/data/devices',admin.token,'PATCH',{key:device.key,version:device.version,values:{device_name:'不应写入',online:0}},400);passed++;
    const declined=(await list('devices',ids.fresh)).find(r=>r.values.device_id===ids.fresh);
    check('只读字段混入写入时整批拒绝',()=>assert.notEqual(declined.values.device_name,'不应写入'));
    await api('/api/admin/data/devices',admin.token,'PATCH',{key:device.key,version:device.version,values:{device_name:'后台改名设备'}});passed++;
    await api('/api/admin/data/devices',admin.token,'PATCH',{key:device.key,version:device.version,values:{device_name:'旧窗口写入'}},409);passed++;
    const changed=(await list('devices',ids.fresh)).find(r=>r.values.device_id===ids.fresh);
    check('设备资料编辑不改变实时在线值',()=>{assert.equal(changed.values.device_name,'后台改名设备');assert.equal(changed.values.online,1);});
    for(const table of ['sensor_latest','sensor_readings','admin_audit','app_migrations','identity_group_permissions']){await api('/api/admin/data/'+table,admin.token,'PATCH',{key:{},version:'anything',values:{online:0}},403);passed++;}
    await api('/api/admin/data/user_sessions',admin.token,'POST',{values:{user_id:admin.id}},403);passed++;
    const adminRow=(await list('users',admin.name)).find(r=>Number(r.values.user_id)===admin.id);
    await api('/api/admin/data/users',admin.token,'PATCH',{key:adminRow.key,version:adminRow.version,values:{status:'DISABLED'}},400);passed++;
    await api('/api/admin/data/users',admin.token,'PATCH',{key:adminRow.key,version:adminRow.version,values:{role_code:'OTHER'}},400);passed++;
    const reading=await queryOne('SELECT reading_id,event_time_ms FROM sensor_readings WHERE home_id=? LIMIT 1',[a.homeId]);
    await api('/api/admin/data/sensor_readings/notes',admin.token,'POST',{key:{reading_id:reading.reading_id},note:'验收历史备注'},201);passed++;
    const notes=await api('/api/admin/data/sensor_readings/notes?key='+encodeURIComponent(JSON.stringify({reading_id:reading.reading_id})),admin.token);
    const after=await queryOne('SELECT event_time_ms FROM sensor_readings WHERE reading_id=?',[reading.reading_id]);
    check('历史备注保存且原始读数保持不变',()=>{assert.equal(notes[0].note_text,'验收历史备注');assert.equal(after.event_time_ms,reading.event_time_ms);});
    await api('/api/admin/data/alert_rules',admin.token,'POST',{values:{rule_id:ruleId,rule_name:'后台规则验收',alert_kind:'TEMP_ABNORMAL',alert_level:'HIGH',metric:'temperature',operator:'GT',threshold:45,cooldown_seconds:480,enabled:0}},201);passed++;
    const rule=(await list('alert_rules',ruleId))[0];
    await api('/api/admin/data/alert_rules',admin.token,'PATCH',{key:rule.key,version:rule.version,values:{threshold:46}});passed++;
    await api('/api/admin/data/alert_rules',admin.token,'PATCH',{key:rule.key,version:(await list('alert_rules',ruleId))[0].version,values:{metric:'gas'}},400);passed++;
    await api('/api/admin/data/alert_rules',admin.token,'PATCH',{key:rule.key,version:(await list('alert_rules',ruleId))[0].version,values:{operator:'BOOL'}},400);passed++;
    await api('/api/admin/data/alert_rules',admin.token,'PATCH',{key:rule.key,version:(await list('alert_rules',ruleId))[0].version,values:{duration_minutes:5}},400);passed++;
    check('时间规则最短持续时间参与判断',()=>{const r={metric:'no_activity_minutes',operator:'GT',threshold:30,duration_minutes:60};assert.equal(evaluateRule(r,{no_activity_minutes:45}),false);assert.equal(evaluateRule(r,{no_activity_minutes:61}),true);});
    check('预警内容使用修改后的阈值',()=>{const content=buildAlertContent({metric:'temperature',operator:'GT',threshold:46,rule_name:'自定义温度规则'},{temperature:50});assert.equal(content.title,'自定义温度规则');assert(content.detail.includes('46℃'));assert(!content.detail.includes('32℃'));});
    await api('/api/admin/data/contacts',admin.token,'POST',{values:{elder_id:a.elderId,contact_name:tag+'后台联系人',role_label:'亲属',phone_number:'19'+String(Date.now()).slice(-9)}},201);passed++;
    const contact=await queryOne('SELECT home_id FROM contacts WHERE contact_name=?',[tag+'后台联系人']);
    check('联系人按选择老人绑定',()=>assert.equal(Number(contact.home_id),a.homeId));
    await api('/api/admin/data/community_posts',admin.token,'POST',{values:{content:tag+'后台公告',topic_kind:'notice'}},201);passed++;
    const post=await queryOne('SELECT post_id FROM community_posts WHERE content=?',[tag+'后台公告']);postIds.push(post.post_id);
    const published=(await list('community_posts',tag+'后台公告'))[0];
    await api('/api/admin/data/community_posts',admin.token,'PATCH',{key:published.key,version:published.version,values:{status:'HIDDEN'}});passed++;
    const hidden=(await list('community_posts',tag+'后台公告'))[0];
    await api('/api/admin/data/community_posts',admin.token,'PATCH',{key:hidden.key,version:hidden.version,values:{content:tag+'修改后的后台公告'}});passed++;
    check('隐藏帖子编辑保留隐藏状态',()=>assert.equal(hidden.values.status,'HIDDEN'));
    const audit=await queryOne("SELECT detail FROM admin_audit WHERE actor_user_id=? AND action='ADMIN_DATA_EDIT' ORDER BY audit_id DESC LIMIT 1",[admin.id]);
    const detail=typeof audit.detail==='string'?JSON.parse(audit.detail):audit.detail;
    check('管理审计保留修改前后业务值',()=>{assert.equal(detail.before.content,tag+'后台公告');assert.equal(detail.after.content,tag+'修改后的后台公告');});
    const accountName=tag+'crud',phone='15'+String(Date.now()).slice(-9),initial=crypto.randomBytes(14).toString('base64url');
    await api('/api/admin/data/users',admin.token,'POST',{values:{account_name:accountName,real_name:'后台新增用户',phone_number:phone,relation:'亲属',elder_id:a.elderId,password:initial}},201);passed++;
    const user=await queryOne('SELECT user_id,status,role_code,binding_status FROM users WHERE account_name=?',[accountName]);users.push(Number(user.user_id));loginKeys.push(accountName);
    const creationAudit=await queryOne("SELECT detail FROM admin_audit WHERE actor_user_id=? AND action='ADMIN_DATA_EDIT' ORDER BY audit_id DESC LIMIT 1",[admin.id]);
    const creation=typeof creationAudit.detail==='string'?JSON.parse(creationAudit.detail):creationAudit.detail;
    check('新增账号审计保留业务值但不记录密码',()=>{assert.equal(creation.after.account_name,accountName);assert(!Object.hasOwn(creation.after,'password_hash'));assert(!Object.hasOwn(creation.after,'password'));});
    check('后台新增账号不跳过角色审批',()=>{assert.equal(user.role_code,'OTHER');assert.equal(user.binding_status,'PENDING');});
    const login=await api('/api/auth/login','','POST',{login:accountName,password:initial});
    const code=await api('/api/auth/password/reset-code','','POST',{phoneNumber:phone});
    check('普通账号取得后端生成的mock验证码',()=>assert.match(code.devCode,/^[1-9]\d{5}$/));
    await api('/api/auth/password/reset-code','','POST',{phoneNumber:phone},429);passed++;
    await api('/api/auth/password/reset','','POST',{phoneNumber:phone,smsCode:'000000',newPassword:'not-used-123'},400);passed++;
    const newPassword=crypto.randomBytes(14).toString('base64url');
    await api('/api/auth/password/reset','','POST',{phoneNumber:phone,smsCode:code.devCode,newPassword});passed++;
    await api('/api/auth/me',login.token,'GET',undefined,401);passed++;
    await api('/api/auth/password/reset','','POST',{phoneNumber:phone,smsCode:code.devCode,newPassword:initial},400);passed++;
    const current=await api('/api/auth/login','','POST',{login:accountName,password:newPassword});
    check('mock重置密码生效但不更改角色和绑定',()=>{assert.equal(current.user.roleCode,'OTHER');assert.equal(current.user.bindingStatus,'PENDING');});
    const badOrigin=await fetch(base+`/api/admin/users/${user.user_id}/reset-code`,{method:'POST',headers:{Authorization:'Bearer '+admin.token,'Content-Type':'application/json',Origin:'https://untrusted.invalid'},body:'{}'});
    check('不可信网页不能获取mock验证码',()=>assert.equal(badOrigin.status,403));
    const adminCode=await api(`/api/admin/users/${user.user_id}/reset-code`,admin.token,'POST',{});
    await api(`/api/admin/users/${user.user_id}/reset-password`,admin.token,'POST',{smsCode:adminCode.devCode,newPassword:initial});passed++;
    const restored=await api('/api/auth/login','','POST',{login:accountName,password:initial});
    const session=await queryOne('SELECT session_id FROM user_sessions WHERE user_id=? AND revoked_at IS NULL ORDER BY issued_at DESC LIMIT 1',[user.user_id]);
    await api(`/api/admin/sessions/${session.session_id}/revoke`,admin.token,'POST',{});passed++;
    await api('/api/auth/me',restored.token,'GET',undefined,401);passed++;
    await api(`/api/admin/users/${user.user_id}/unlock`,admin.token,'POST',{});passed++;
    const sentinel=tag+'private-check';
    await api('/api/auth/check?accountName='+sentinel+'&phone='+'19'+String(Date.now()).slice(-9));
    for(let i=0;i<20&&!serverLogs().includes('GET /api/auth/check');i++)await new Promise(resolve=>setTimeout(resolve,10));
    check('HTTP日志不记录账号检查查询参数',()=>{assert(serverLogs().includes('GET /api/auth/check'));assert(!serverLogs().includes(sentinel));});
    check('会话IP记录真实socket来源而不信任伪造转发头',()=>assert.equal(clientIp({socket:{remoteAddress:'192.0.2.1'},headers:{'x-forwarded-for':'127.0.0.1'}}),'192.0.2.1'));
    let now=0;const store=new MockResetCodes(()=>now),identity={user_id:1,password_hash:'first'};
    const first=store.issue(identity,'reset','peer');
    assert.throws(()=>store.consume(identity,'register',first.devCode));passed++;
    now=300001;assert.throws(()=>store.consume(identity,'reset',first.devCode));passed++;
    const second=store.issue(identity,'reset','peer');for(let i=0;i<5;i++)assert.throws(()=>store.consume(identity,'reset','000000'));assert.throws(()=>store.consume(identity,'reset',second.devCode));passed++;
    const originalEnv=config.env,originalFlag=config.auth.mockPasswordResetEnabled;
    try{
      config.auth.mockPasswordResetEnabled=true;
      assert.throws(()=>requireMockReset({socket:{remoteAddress:'192.0.2.1'},headers:{'x-forwarded-for':'127.0.0.1'}}));passed++;
      config.env='production';assert.throws(()=>requireMockReset({socket:{remoteAddress:'127.0.0.1'},headers:{}}));passed++;
      config.env='development';config.auth.mockPasswordResetEnabled=false;assert.throws(()=>requireMockReset({socket:{remoteAddress:'127.0.0.1'},headers:{}}));passed++;
    }finally{config.env=originalEnv;config.auth.mockPasswordResetEnabled=originalFlag;}
    console.log(`PASS 管理台与mock密码重置 ${passed} 项检查`);
    return passed;
  }finally{
    await query('DELETE FROM admin_record_notes WHERE created_by=?',[admin.id]);
    await query('DELETE FROM alert_rules WHERE rule_id=?',[ruleId]);
    if(postIds.length)await query('DELETE FROM community_posts WHERE post_id IN (?)',[postIds]);
  }
}
