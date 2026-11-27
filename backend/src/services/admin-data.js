import crypto from 'node:crypto';
import { query,queryOne,withTransaction } from '../db.js';
import { ApiError } from '../lib/errors.js';
import { hashPassword } from '../lib/auth.js';
import { validateAccountName,validatePhone,validatePassword } from '../lib/validate.js';
import { newId } from '../lib/ids.js';
import { invalidateRuleCache } from './alerts.js';
import { resolveSourceHomeId } from './data-source.js';
import { createElder } from './admin.js';
import { DATA_TABLES,COLUMN_LABELS,FIELD_OPTIONS } from './admin-catalog.js';
import { toDateKey } from '../lib/time.js';

const schemas=new Map();
const quote=name=>'`'+name+'`';
export function tableDefinition(name){
  if(!Object.hasOwn(DATA_TABLES,name))throw ApiError.notFound('数据类别不存在');
  return DATA_TABLES[name];
}
async function schema(name){
  const definition=tableDefinition(name);
  if(!schemas.has(name)){
    const rows=await query('SHOW COLUMNS FROM '+quote(name));
    schemas.set(name,rows.filter(c=>!(definition.hidden??[]).includes(c.Field)).map(c=>({
      name:c.Field,label:COLUMN_LABELS[c.Field]??c.Field,type:c.Type,nullable:c.Null==='YES',
      default:c.Default,editable:definition.edit.includes(c.Field),
      options:FIELD_OPTIONS[name+'.'+c.Field]??FIELD_OPTIONS[c.Field]??null
    })));
  }
  return schemas.get(name);
}
function version(definition,row){
  return crypto.createHash('sha256').update(JSON.stringify(definition.edit.map(k=>[k,row[k]]))).digest('hex');
}
function primaryKey(definition,columns,key){
  if(!key||typeof key!=='object'||Array.isArray(key)||Object.keys(key).length!==definition.keys.length)throw ApiError.badRequest('记录编号不完整');
  const normalized={};
  for(const k of definition.keys){
    if(!Object.hasOwn(key,k))throw ApiError.badRequest('记录编号不完整');
    const col=columns.find(c=>c.name===k),value=key[k];
    if(/int/.test(col.type)){
      const n=Number(value);if(!Number.isSafeInteger(n)||n<0)throw ApiError.badRequest('记录编号不合法');normalized[k]=n;
    }else{
      if(typeof value!=='string'||!value||value.length>128)throw ApiError.badRequest('记录编号不合法');
      normalized[k]=col.type==='date'?value.slice(0,10):value;
      if(col.type==='date'&&!/^\d{4}-\d{2}-\d{2}$/.test(normalized[k]))throw ApiError.badRequest('日期编号不合法');
    }
  }
  return normalized;
}
function condition(key){return {sql:Object.keys(key).map(k=>quote(k)+'=?').join(' AND '),params:Object.values(key)};}
function valuesFor(name,definition,columns,input,create=false){
  if(!input||typeof input!=='object'||Array.isArray(input))throw ApiError.badRequest('请填写资料');
  const allowed=[...definition.edit,...(create?definition.createExtra??[]:[])];
  const result={};
  for(const [field,value] of Object.entries(input)){
    if(!allowed.includes(field))throw ApiError.badRequest('不能编辑字段：'+field);
    let col=columns.find(c=>c.name===field);
    if(!col&&field==='elder_id')col={type:'bigint unsigned',nullable:false,label:'老人编号'};
    if(!col&&field==='password')col={type:'varchar(64)',nullable:false,label:'新密码'};
    if(!col)throw ApiError.badRequest('字段不可用');
    if(value===null||value===''){
      if(col.nullable){result[field]=null;continue;}
      if(value===null)throw ApiError.badRequest(col.label+'不能为空');
    }
    if(/int|decimal|float|double/.test(col.type)){
      const n=Number(value);
      if(value===''||!Number.isFinite(n)||(/int/.test(col.type)&&!Number.isSafeInteger(n))||(/unsigned/.test(col.type)&&n<0)||(/tinyint/.test(col.type)&&(n<0||n>255)))throw ApiError.badRequest(col.label+'数值不合法');
      if(col.type==='tinyint(1)'&&n!==0&&n!==1)throw ApiError.badRequest(col.label+'只能为是或否');
      if(field==='elder_age'&&(n<0||n>130))throw ApiError.badRequest('年龄需为0-130');
      result[field]=n;
    }else{
      if(typeof value!=='string')throw ApiError.badRequest(col.label+'格式不合法');
      const limit=Number(col.type.match(/\((\d+)\)/)?.[1]??(col.type.includes('text')?10000:500));
      if(value.length>limit)throw ApiError.badRequest(col.label+'过长');
      result[field]=field==='password'?value:value.trim();
      if(/^(elder_name|real_name|account_name|contact_name|device_name|room_name|rule_name|title|content|note_text|rule_id)$/.test(field)&&!result[field])throw ApiError.badRequest(col.label+'不能为空');
    }
    if(col.options&&!col.options.includes(result[field]))throw ApiError.badRequest(col.label+'选项不合法');
    if(['role_color','role_chip_bg'].includes(field)&&!/^#[\da-f]{6}$/i.test(result[field]))throw ApiError.badRequest('颜色需为#RRGGBB格式');
    if(field==='timezone'){try{new Intl.DateTimeFormat('zh-CN',{timeZone:result[field]});}catch{throw ApiError.badRequest('时区不合法');}}
  }
  if(!Object.keys(result).length)throw ApiError.badRequest('没有需要保存的字段');
  return result;
}
async function audit(c,actor,name,key,fields,reason='',before,after){
  const safeFields=fields.filter(k=>!/password|token|secret|smsCode|devCode/i.test(k));
  const select=value=>value?Object.fromEntries(safeFields.filter(k=>Object.hasOwn(value,k)).map(k=>[k,value[k]])):undefined;
  await c.execute('INSERT INTO admin_audit(actor_user_id,action,detail) VALUES (?,?,?)',[actor.userId,'ADMIN_DATA_EDIT',JSON.stringify({table:name,key,fields:safeFields,reason,before:select(before),after:select(after)})]);
}
function conflict(error){
  if(error.code==='ER_DUP_ENTRY')throw ApiError.conflict('编号、账号或手机号已存在');
  if(error.code==='ER_NO_REFERENCED_ROW_2')throw ApiError.badRequest('关联记录不存在，请刷新后重试');
  throw error;
}
export async function dataCatalog(){
  return Promise.all(Object.entries(DATA_TABLES).map(async([name,d])=>{const {hidden,...publicDefinition}=d;return {name,...publicDefinition,columns:await schema(name)};}));
}
export async function listData(name,params){
  const d=tableDefinition(name),columns=await schema(name);
  const page=Math.max(1,parseInt(params.page??'1',10)||1),size=Math.min(100,Math.max(1,parseInt(params.pageSize??'20',10)||20));
  const search=typeof params.q==='string'?params.q.trim().slice(0,100):'';
  const searchColumns=columns.filter(c=>/char|text/.test(c.type));
  const where=search&&searchColumns.length?' WHERE '+searchColumns.map(c=>quote(c.name)+' LIKE ?').join(' OR '):'';
  const args=where?searchColumns.map(()=>'%'+search+'%'):[];
  const total=await queryOne('SELECT COUNT(*) AS count FROM '+quote(name)+where,args);
  const rows=await query('SELECT '+columns.map(c=>quote(c.name)).join(',')+' FROM '+quote(name)+where+' ORDER BY '+d.keys.map(k=>quote(k)+' DESC').join(',')+' LIMIT ? OFFSET ?',[...args,size,(page-1)*size]);
  return {page,pageSize:size,total:Number(total.count),rows:rows.map(row=>({values:row,key:Object.fromEntries(d.keys.map(k=>[k,row[k] instanceof Date?toDateKey(row[k].getTime()):row[k]])),version:version(d,row)}))};
}
export async function updateData(name,body,actor){
  const d=tableDefinition(name);if(!d.edit.length)throw ApiError.forbidden('该类原始记录只读，可以添加记录备注');
  const columns=await schema(name),key=primaryKey(d,columns,body.key),where=condition(key);
  const values=valuesFor(name,d,columns,body.values);
  if(typeof body.version!=='string')throw ApiError.badRequest('缺少记录版本，请刷新后重试');
  const reason=typeof body.reason==='string'?body.reason.trim().slice(0,300):'';
  if(name==='alerts'&&!reason)throw ApiError.badRequest('更正预警记录请填写原因');
  try{const saved=await withTransaction(async c=>{
    if(name==='users')await c.query("SELECT user_id FROM users WHERE role_code='ADMIN' AND status='ACTIVE' FOR UPDATE");
    const [rows]=await c.execute('SELECT '+columns.map(col=>quote(col.name)).join(',')+' FROM '+quote(name)+' WHERE '+where.sql+' FOR UPDATE',where.params);
    if(!rows.length)throw ApiError.notFound('记录不存在');
    const old=rows[0];if(version(d,old)!==body.version)throw ApiError.conflict('记录已被其他窗口修改，请刷新后重新编辑');
    if(name==='users'){
      if(values.account_name!==undefined&&values.account_name!==old.account_name){if(old.role_code==='ADMIN')throw ApiError.badRequest('管理员账号名不能直接修改');validateAccountName(values.account_name);}
      if(values.phone_number!==undefined&&values.phone_number!==old.phone_number)validatePhone(values.phone_number);
      if(values.status==='DISABLED'&&old.role_code==='ADMIN'){
        const [admins]=await c.query("SELECT user_id FROM users WHERE role_code='ADMIN' AND status='ACTIVE'");
        if(Number(old.user_id)===actor.userId||admins.length<=1)throw ApiError.badRequest('不能停用当前管理员或最后一位管理员');
      }
    }
    if(name==='identity_groups'&&old.role_code==='ADMIN'&&values.enabled===0)throw ApiError.badRequest('不能停用管理员角色');
    if(name==='contacts'&&values.phone_number!==undefined)validatePhone(values.phone_number);
    if(name==='alert_rules')validateRule({...old,...values});
    const fields=Object.keys(values);
    await c.execute('UPDATE '+quote(name)+' SET '+fields.map(k=>quote(k)+'=?').join(',')+' WHERE '+where.sql,[...Object.values(values),...where.params]);
    if(name==='elders'&&values.address!==undefined)await c.execute('UPDATE homes SET address=? WHERE home_id=?',[values.address,old.home_id]);
    if(name==='homes'&&values.address!==undefined)await c.execute('UPDATE elders SET address=? WHERE home_id=?',[values.address,old.home_id]);
    if(name==='users'&&(values.status==='DISABLED'||(values.phone_number!==undefined&&values.phone_number!==old.phone_number)||(values.account_name!==undefined&&values.account_name!==old.account_name)))await c.execute('UPDATE user_sessions SET revoked_at=NOW(3) WHERE user_id=?',[old.user_id]);
    if(name==='identity_groups'&&values.enabled===0)await c.execute('UPDATE user_sessions s JOIN users u ON u.user_id=s.user_id SET s.revoked_at=NOW(3) WHERE u.role_code=?',[old.role_code]);
    if(name==='alerts')await c.execute("INSERT INTO alert_events(alert_id,event_type,actor_name,detail,event_ms) VALUES (?,'NOTE',?,?,?)",[old.alert_id,actor.userName,'后台更正：'+reason,Date.now()]);
    await audit(c,actor,name,key,fields,reason,old,values);
    return {saved:true};
  });if(name==='alert_rules')invalidateRuleCache();return saved;}catch(error){conflict(error);}
}
function validateRule(row){
  if(row.cooldown_seconds<0||row.cooldown_seconds>604800||row.duration_minutes<0||row.duration_minutes>10080)throw ApiError.badRequest('规则持续时间或冷却时间超出范围');
  if(row.threshold===null||row.threshold===undefined)throw ApiError.badRequest('请填写规则阈值');
  const metrics={temperature:'TEMP_ABNORMAL',humidity:'HUMIDITY_ABNORMAL',no_activity_minutes:'NO_ACTIVITY',smoke:'SMOKE_DETECTED',gas:'GAS_LEAK',night_door_minutes:'DOOR_ABNORMAL_OPEN'};
  if(metrics[row.metric]!==row.alert_kind)throw ApiError.badRequest('指标与告警类型不匹配');
  if(['smoke','gas'].includes(row.metric)&&(row.operator!=='BOOL'||![0,1].includes(Number(row.threshold))))throw ApiError.badRequest('开关告警使用BOOL和0/1阈值');
  if(!['smoke','gas'].includes(row.metric)&&row.operator==='BOOL')throw ApiError.badRequest('数值指标不能使用开关比较方式');
  if(!['no_activity_minutes','night_door_minutes'].includes(row.metric)&&Number(row.duration_minutes)>0)throw ApiError.badRequest('该指标不使用最短持续分钟，请留空；此项仅用于未活动和夜间开门');
  if(['no_activity_minutes','night_door_minutes'].includes(row.metric)&&row.threshold<0)throw ApiError.badRequest('时间阈值不能为负数');
  if(row.metric==='humidity'&&(row.threshold<0||row.threshold>100))throw ApiError.badRequest('湿度阈值需为0-100');
}
export async function createData(name,input,actor){
  const d=tableDefinition(name);if(!d.create)throw ApiError.forbidden('该类记录由业务流程自动创建');
  const columns=await schema(name),v=valuesFor(name,d,columns,input,true);
  if(name==='elders')return createElder({elderName:v.elder_name,elderAge:v.elder_age??null,gender:v.gender,address:v.address,status:v.status},actor.userId);
  try{const saved=await withTransaction(async c=>{
    if(name==='users'){
      for(const f of ['account_name','real_name','phone_number','elder_id','password'])if(v[f]===undefined)throw ApiError.badRequest('账号资料不完整');
      validateAccountName(v.account_name);validatePhone(v.phone_number);validatePassword(v.password);
      const [elders]=await c.execute("SELECT elder_name,home_id FROM elders WHERE elder_id=? AND status='ACTIVE'",[v.elder_id]);
      if(!elders.length)throw ApiError.badRequest('请选择有效老人档案');
      Object.assign(v,{elder_name:elders[0].elder_name,home_id:elders[0].home_id,role_code:'OTHER',requested_role_code:'OTHER',binding_status:'PENDING',password_hash:hashPassword(v.password),status:v.status??'ACTIVE'});delete v.password;
    }
    if(name==='contacts'){
      if(!v.contact_name||!v.phone_number||!v.elder_id)throw ApiError.badRequest('请填写老人、联系人姓名和手机');validatePhone(v.phone_number);
      const [elders]=await c.execute("SELECT home_id FROM elders WHERE elder_id=? AND status='ACTIVE'",[v.elder_id]);
      if(!elders.length)throw ApiError.badRequest('老人档案不存在');v.home_id=elders[0].home_id;delete v.elder_id;
    }
    if(name==='devices'){
      v.home_id=await resolveSourceHomeId();if(!v.home_id)throw ApiError.badRequest('设备接入尚未配置');
      if(!v.device_name||!v.room_name||!v.device_kind)throw ApiError.badRequest('请填写设备名称、位置及类型');
      v.device_id=newId('DEV');v.online=0;v.data_source='UNREPORTED';v.cloud_bound=0;
    }
    if(name==='alert_rules'){
      if(!v.rule_id||!v.rule_name||!v.metric||!v.operator||!v.alert_kind||!v.alert_level)throw ApiError.badRequest('规则资料不完整');
      Object.assign(v,{cooldown_seconds:v.cooldown_seconds??480,enabled:v.enabled??1});validateRule(v);
    }
    if(['community_posts','community_comments'].includes(name)&&!v.content)throw ApiError.badRequest('请填写内容');
    if(name==='community_posts')Object.assign(v,{post_id:newId('POST'),author_user_id:actor.userId,author_name:actor.userName,author_role_label:actor.roleLabel,publish_ms:Date.now(),topic_kind:v.topic_kind??'notice'});
    if(name==='community_comments'){
      if(!v.post_id||!(await c.execute('SELECT post_id FROM community_posts WHERE post_id=?',[v.post_id]))[0].length)throw ApiError.badRequest('帖子不存在');
      Object.assign(v,{comment_id:newId('COMMENT'),author_user_id:actor.userId,author_name:actor.userName,created_ms:Date.now()});
    }
    const fields=Object.keys(v);
    const [result]=await c.execute('INSERT INTO '+quote(name)+' ('+fields.map(quote).join(',')+') VALUES ('+fields.map(()=>'?').join(',')+')',Object.values(v));
    await audit(c,actor,name,{id:result.insertId||v[d.keys[0]]},fields,'',undefined,v);
    return {created:true};
  });if(name==='alert_rules')invalidateRuleCache();return saved;}catch(error){conflict(error);}
}
export async function recordNotes(name,key){
  const d=tableDefinition(name),columns=await schema(name),normalized=primaryKey(d,columns,key);
  if(d.annotate===false)throw ApiError.forbidden('此类系统记录不提供备注');
  return query('SELECT note_id,note_text,created_by,created_at,updated_at FROM admin_record_notes WHERE table_name=? AND record_key=? ORDER BY note_id DESC',[name,JSON.stringify(normalized)]);
}
export async function addRecordNote(name,body,actor){
  const d=tableDefinition(name),columns=await schema(name),key=primaryKey(d,columns,body.key),where=condition(key);
  if(d.annotate===false)throw ApiError.forbidden('此类系统记录不提供备注');
  const text=typeof body.note==='string'?body.note.trim():'';if(!text||text.length>2000)throw ApiError.badRequest('备注需为1-2000字');
  return withTransaction(async c=>{
    if(!(await c.execute('SELECT '+quote(d.keys[0])+' FROM '+quote(name)+' WHERE '+where.sql,where.params))[0].length)throw ApiError.notFound('原记录不存在');
    const [r]=await c.execute('INSERT INTO admin_record_notes(table_name,record_key,note_text,created_by) VALUES (?,?,?,?)',[name,JSON.stringify(key),text,actor.userId]);
    await audit(c,actor,name,key,['note_text']);return {noteId:Number(r.insertId)};
  });
}
