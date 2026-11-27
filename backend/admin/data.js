let dataCatalog=[],selectedTable='devices',dataPage=1,dataTotal=0,dataRows=[],loadSequence=0,editing=null;
let resetTarget=null,resetTimer=null;
const resetCodes=new Map();
const valueLabels={ACTIVE:'正常',ARCHIVED:'已归档',DISABLED:'已停用',PUBLISHED:'已发布',HIDDEN:'已隐藏',DELETED:'已删除',PENDING:'待处理',CONFIRMED:'已确认',HANDLED:'已处置',APPROVED:'已批准',EMERGENCY:'紧急',HIGH:'高',MEDIUM:'中',LOW:'低',share:'分享',help:'求助',notice:'公告',GT:'大于',GTE:'大于或等于',LT:'小于',LTE:'小于或等于',EQ:'等于',BOOL:'开关触发',temperature:'温度',humidity:'湿度',no_activity_minutes:'未活动分钟',smoke:'烟雾',gas:'燃气',night_door_minutes:'夜间开门分钟'};
function tableInfo(){return dataCatalog.find(t=>t.name===selectedTable);}
function activatePanel(data){$('dataPanel').hidden=!data;$('profilePanel').hidden=data;$('dataTab').setAttribute('aria-selected',String(data));$('profileTab').setAttribute('aria-selected',String(!data));if(data)loadDataPage().catch(error=>message(error.message));}
async function initializeDataManagement(){
  if(dataCatalog.length)return;
  dataCatalog=await api('/api/admin/data/catalog');
  const groups=new Map();
  for(const table of dataCatalog){if(!groups.has(table.group)){const group=node('optgroup');group.label=table.group;groups.set(table.group,group);}$('tablePicker');groups.get(table.group).append(option(table.name,table.title+(table.edit.length?'':' · 只读')));}
  $('tablePicker').replaceChildren(...groups.values());$('tablePicker').value=selectedTable;
  $('profileTab').setAttribute('aria-selected','true');
}
function clearDataManagement(){
  loadSequence++;dataCatalog=[];dataRows=[];editing=null;resetTarget=null;resetCodes.clear();
  if(resetTimer)clearInterval(resetTimer);resetTimer=null;
  for(const id of ['recordDialog','passwordDialog'])if($(id).open)$(id).close();
  $('passwordForm').reset();$('mockCode').textContent='';$('tablePicker').replaceChildren();$('dataTable').querySelector('tbody').replaceChildren();
  $('profilePanel').hidden=false;$('dataPanel').hidden=true;
}
function display(value,col){
  if(value===null||value===undefined)return '未提供';
  if(col?.type==='tinyint(1)')return Number(value)===1?'是':'否';
  if(col?.type==='date')return new Date(value).toLocaleDateString('zh-CN',{timeZone:'Asia/Shanghai'});
  if(col?.type.startsWith('datetime'))return new Date(value).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai'});
  if(typeof value==='object')return JSON.stringify(value,null,2);
  return roles[value]??valueLabels[value]??String(value);
}
function visibleColumns(table){
  const preferred={sensor_latest:['home_id','temperature','humidity','motion_detected','gas_alarm','online','event_time_text'],sensor_readings:['reading_id','temperature','humidity','online','source','event_time_text'],users:['user_id','account_name','real_name','phone_number','role_code','binding_status','status'],alerts:['alert_id','title','level','status','occur_ms'],devices:['device_id','device_name','room_name','device_kind','online','last_report_ms'],iot_poll_log:['poll_id','polled_at','success','http_status','message']};
  const names=preferred[table.name]??[...table.keys,...table.edit,...table.columns.map(c=>c.name)];
  return [...new Set(names)].slice(0,7).map(name=>table.columns.find(c=>c.name===name)).filter(Boolean);
}
async function loadDataPage(){
  const table=tableInfo();if(!table)return;
  const sequence=++loadSequence;
  $('pageStatus').textContent='正在读取…';$('tableHint').textContent=table.note??(table.edit.length?'选择记录编辑，保存后自动同步业务数据。':'原始记录只读，可打开详情查看。');$('newRecord').hidden=!table.create;
  const result=await api(`/api/admin/data/${table.name}?page=${dataPage}&pageSize=20&q=${encodeURIComponent($('queryText').value)}`);
  if(sequence!==loadSequence)return;
  dataRows=result.rows;dataTotal=result.total;
  const columns=visibleColumns(table),head=node('tr');for(const col of columns)head.append(node('th',col.label));head.append(node('th','操作'));
  $('dataTable').querySelector('thead').replaceChildren(head);
  const rows=[];
  for(const record of dataRows){
    const row=node('tr');
    for(const col of columns){const full=display(record.values[col.name],col),cell=node('td',full.length>100?full.slice(0,100)+'…':full);cell.title=full.slice(0,500);row.append(cell);}
    const actions=node('td'),buttons=node('div');buttons.className='row-actions';
    const edit=node('button',table.edit.length?'编辑':'查看 / 备注');edit.type='button';edit.onclick=()=>openRecord(record).catch(error=>message(error.message));buttons.append(edit);
    if(table.name==='users'){
      const reset=node('button','重置密码');reset.onclick=()=>openPasswordReset(record.values.user_id,record.values.account_name);buttons.append(reset);
      const unlock=node('button','解除锁定');unlock.onclick=()=>action(unlock,()=>api(`/api/admin/users/${record.values.user_id}/unlock`,'POST',{}));buttons.append(unlock);
    }
    if(table.name==='user_sessions'&&!record.values.revoked_at){const revoke=node('button','撤销会话');revoke.onclick=()=>action(revoke,async()=>{await api(`/api/admin/sessions/${encodeURIComponent(record.values.session_id)}/revoke`,'POST',{});await loadDataPage();});buttons.append(revoke);}
    if(table.name==='alerts'&&record.values.source!=='DEMO'){
      if(record.values.status==='PENDING'){const confirm=node('button','确认预警');confirm.onclick=()=>action(confirm,async()=>{await api(`/api/alerts/${encodeURIComponent(record.values.alert_id)}/confirm`,'POST',{});await loadDataPage();});buttons.append(confirm);}
      if(record.values.status==='CONFIRMED'){const handle=node('button','提交处置');handle.onclick=()=>openHandling(record);buttons.append(handle);}
    }
    actions.append(buttons);row.append(actions);rows.push(row);
  }
  if(!rows.length){const row=node('tr'),cell=node('td','暂无符合条件的记录');cell.colSpan=columns.length+1;row.append(cell);rows.push(row);}
  $('dataTable').querySelector('tbody').replaceChildren(...rows);
  $('pageStatus').textContent=`第 ${dataPage} / ${Math.max(1,Math.ceil(dataTotal/20))} 页 · 共 ${dataTotal} 条`;
  $('previousPage').disabled=dataPage<=1;$('nextPage').disabled=dataPage*20>=dataTotal;
}
function editorField(col,value,editable){
  const label=node('label',col.label);if(col.type==='text'||col.type==='json')label.className='wide';
  if(!editable){const element=node(col.type==='json'?'pre':'div',display(value,col));element.className=col.type==='json'?'':'readonly-value';label.append(element);return label;}
  let element;
  if(col.options||col.type==='tinyint(1)'){
    element=node('select');element.append(option('',col.nullable?'未设置':'请选择'));
    for(const val of col.options??[0,1])element.append(option(val,col.type==='tinyint(1)'?(val?'是':'否'):(valueLabels[val]??val)));
  }else if(col.type.includes('text'))element=node('textarea');
  else{element=node('input');element.type=col.name==='password'?'password':(/int|decimal|float|double/.test(col.type)?'number':'text');if(element.type==='number'){element.step=col.type.includes('int')?'1':'any';if(col.type.includes('unsigned'))element.min='0';}if(col.name==='password'){element.autocomplete='new-password';element.minLength=6;}}
  element.dataset.field=col.name;element.value=value??'';
  if(!col.nullable&&col.default===null)element.required=true;
  const max=Number(col.type.match(/\((\d+)\)/)?.[1]);if(max&&['text','password'].includes(element.type))element.maxLength=max;
  label.append(element);return label;
}
async function openRecord(record=null){
  const table=tableInfo();if(!table)return;
  editing={table,record,mode:'record'};
  $('recordTitle').textContent=(record?(table.edit.length?'编辑':'查看'):'新增')+table.title;
  $('recordError').textContent='';$('changeReason').value='';$('noteText').value='';$('recordNotes').replaceChildren();
  $('reasonLabel').hidden=table.name!=='alerts'||!record;$('changeReason').required=table.name==='alerts'&&!!record;
  $('notesPanel').hidden=!record||table.annotate===false;
  $('saveRecord').hidden=!!record&&!table.edit.length;$('saveRecord').textContent='保存修改';
  let columns=record?table.columns:[...table.edit,...table.createExtra??[]].map(name=>table.columns.find(c=>c.name===name)??{name,label:name==='password'?'初始密码':'关联老人',type:name==='password'?'varchar(64)':'bigint unsigned',nullable:false,default:null});
  columns=[...new Map(columns.map(c=>[c.name,c])).values()];
  const fields=[];
  for(const col of columns){
    const editable=!record||table.edit.includes(col.name);
    const value=record?record.values[col.name]:(col.default==='CURRENT_TIMESTAMP(3)'?'':col.default);
    if(!record&&col.name==='elder_id'){
      const label=node('label','关联老人'),select=node('select');select.dataset.field='elder_id';select.required=true;
      const elders=await api('/api/admin/elders');select.append(option('','请选择老人'),...elders.filter(e=>e.status==='ACTIVE').map(e=>option(e.elderId,`#${e.elderId} ${e.elderName}`)));label.append(select);fields.push(label);
    }else fields.push(editorField(col,value,editable));
  }
  $('recordFields').replaceChildren(...fields);$('recordDialog').showModal();
  if(record&&table.annotate!==false)await loadRecordNotes();
}
async function loadRecordNotes(){
  const context=editing;if(!context?.record)return;
  const notes=await api(`/api/admin/data/${context.table.name}/notes?key=${encodeURIComponent(JSON.stringify(context.record.key))}`);
  if(editing!==context)return;
  $('recordNotes').replaceChildren(...notes.map(note=>{const item=node('div',note.note_text);item.className='note-item';item.append(node('small',`${new Date(note.created_at).toLocaleString()} · 账号 #${note.created_by??'已注销'}`));return item;}));
  if(!notes.length)$('recordNotes').append(node('p','暂无备注'));
}
function openHandling(record){
  editing={table:tableInfo(),record,mode:'handle'};$('recordTitle').textContent='提交预警处置';$('recordError').textContent='';$('reasonLabel').hidden=true;$('changeReason').required=false;$('notesPanel').hidden=true;$('saveRecord').hidden=false;$('saveRecord').textContent='提交处置';
  $('recordFields').replaceChildren(editorField({name:'handleResult',label:'处置结果',type:'varchar(200)',nullable:false,default:null},'',true),editorField({name:'handleNote',label:'补充说明',type:'text',nullable:false,default:''},'',true));$('recordDialog').showModal();
}
$('recordForm').onsubmit=async event=>{
  event.preventDefault();const context=editing;if(!context)return;const button=event.submitter;button.disabled=true;$('recordError').textContent='';
  try{
    const values={};
    for(const input of $('recordFields').querySelectorAll('[data-field]')){
      const name=input.dataset.field,col=context.table.columns.find(c=>c.name===name);
      const value=input.value===''&&col?.nullable?null:input.value;
      if(!context.record||context.mode==='handle'||String(value??'')!==String(context.record.values[name]??''))values[name]=value;
    }
    if(context.mode==='handle')await api(`/api/alerts/${encodeURIComponent(context.record.values.alert_id)}/handle`,'POST',values);
    else if(context.record){if(!Object.keys(values).length)throw new Error('没有修改字段');await api(`/api/admin/data/${context.table.name}`,'PATCH',{key:context.record.key,version:context.record.version,values,reason:$('changeReason').value});}
    else await api(`/api/admin/data/${context.table.name}`,'POST',{values});
    $('recordDialog').close();message('已保存，业务数据已更新。');await loadDataPage();
    if(['users','elders','homes','identity_groups'].includes(context.table.name))await load();
  }catch(error){$('recordError').textContent=error.message;}finally{button.disabled=false;}
};
$('noteForm').onsubmit=async event=>{event.preventDefault();const context=editing;if(!context?.record)return;await action(event.submitter,async()=>{await api(`/api/admin/data/${context.table.name}/notes`,'POST',{key:context.record.key,note:$('noteText').value});$('noteText').value='';await loadRecordNotes();});};
function updateResetCooldown(){const item=resetCodes.get(resetTarget),seconds=Math.max(0,Math.ceil(((item?.until??0)-Date.now())/1000));$('getResetCode').disabled=seconds>0;$('getResetCode').textContent=seconds?`${seconds}秒后可重新获取`:'获取模拟验证码';}
function openPasswordReset(userId,account){
  resetTarget=Number(userId);$('passwordForm').reset();$('passwordError').textContent='';$('resetAccount').textContent='账号：'+account;
  const item=resetCodes.get(resetTarget);$('mockCode').textContent=item&&item.expiresAt>Date.now()?'本次模拟验证码：'+item.code:'';
  updateResetCooldown();if(resetTimer)clearInterval(resetTimer);resetTimer=setInterval(updateResetCooldown,1000);$('passwordDialog').showModal();
}
$('getResetCode').onclick=async()=>{
  const target=resetTarget;$('getResetCode').disabled=true;$('passwordError').textContent='';
  try{const result=await api(`/api/admin/users/${target}/reset-code`,'POST',{});if(resetTarget!==target)return;resetCodes.set(target,{code:result.devCode,until:Date.now()+60000,expiresAt:Date.now()+300000});$('mockCode').textContent='本次模拟验证码：'+result.devCode;updateResetCooldown();}catch(error){$('passwordError').textContent=error.message;$('getResetCode').disabled=false;}
};
$('passwordForm').onsubmit=async event=>{
  event.preventDefault();const values=Object.fromEntries(new FormData(event.target));$('passwordError').textContent='';if(values.newPassword!==values.confirmation){$('passwordError').textContent='两次新密码不一致';return;}
  const target=resetTarget,button=event.submitter;button.disabled=true;
  try{await api(`/api/admin/users/${target}/reset-password`,'POST',{smsCode:values.smsCode,newPassword:values.newPassword});resetCodes.delete(target);$('passwordForm').reset();$('passwordDialog').close();if(target===currentUserId){token='';sessionStorage.removeItem('careAdminToken');show(false);message('密码已重置，请使用新密码登录。');}else message('密码已重置，旧登录会话已失效。');}catch(error){$('passwordError').textContent=error.message;}finally{button.disabled=false;}
};
for(const button of document.querySelectorAll('[data-close]'))button.onclick=()=>$(button.dataset.close).close();
$('passwordDialog').addEventListener('close',()=>{if(resetTimer)clearInterval(resetTimer);resetTimer=null;$('passwordForm').reset();$('mockCode').textContent='';resetTarget=null;});
$('recordDialog').addEventListener('close',()=>{editing=null;$('recordFields').replaceChildren();$('noteText').value='';});
$('profileTab').onclick=()=>activatePanel(false);$('dataTab').onclick=()=>activatePanel(true);
$('tablePicker').onchange=()=>{selectedTable=$('tablePicker').value;dataPage=1;$('queryText').value='';loadDataPage().catch(error=>message(error.message));};
$('dataSearch').onsubmit=event=>{event.preventDefault();dataPage=1;loadDataPage().catch(error=>message(error.message));};
$('reloadData').onclick=()=>loadDataPage().catch(error=>message(error.message));
$('previousPage').onclick=()=>{if(dataPage>1){dataPage--;loadDataPage().catch(error=>message(error.message));}};
$('nextPage').onclick=()=>{if(dataPage*20<dataTotal){dataPage++;loadDataPage().catch(error=>message(error.message));}};
$('newRecord').onclick=()=>openRecord().catch(error=>message(error.message));
