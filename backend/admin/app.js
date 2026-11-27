let token=sessionStorage.getItem('careAdminToken')??'';
const $=id=>document.getElementById(id);
let currentUserId=0;
const roles={ADMIN:'系统管理员',GRID_WORKER:'社区网格员',KINSMAN:'亲属',PROPERTY:'物业（只读）',OTHER:'其他（社区只读）'};
function message(value){$('message').textContent=value;}
async function api(path,method='GET',body){
  const tokenAtStart=token;
  const response=await fetch(path,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},...(body?{body:JSON.stringify(body)}:{})});
  const result=await response.json();
  if(tokenAtStart!==token&&path!=='/api/auth/login')throw Object.assign(new Error('登录状态已改变，已丢弃旧响应'),{staleSession:true});
  if(!response.ok){if(response.status===401){token='';sessionStorage.removeItem('careAdminToken');show(false);}throw new Error(result.message??'请求失败');}
  return result.data;
}
function show(logged){$('login').hidden=logged;$('workspace').hidden=!logged;$('actions').hidden=!logged;if(!logged&&typeof clearDataManagement==='function')clearDataManagement();}
function node(tag,text){const n=document.createElement(tag);if(text!==undefined)n.textContent=text;return n;}
function option(value,label){const o=node('option',label);o.value=value;return o;}
function input(value,type='text'){const n=node('input');n.type=type;n.value=value??'';if(type==='number'){n.min='0';n.max='130';n.className='age';}return n;}
async function action(button,work){button.disabled=true;message('');try{await work();message('已保存，后端立即生效，前端自动同步。');}catch(e){message(e.message);}finally{button.disabled=false;}}
async function load(){
  const user=await api('/api/auth/me');
  currentUserId=user.userId;
  if(user.roleCode!=='ADMIN'||!user.permissions.includes('MANAGE_ELDERS')||!user.permissions.includes('MANAGE_USERS'))throw new Error('该账号没有后台管理权限');
  const [elders,users,roleData]=await Promise.all([api('/api/admin/elders'),api('/api/admin/users'),api('/api/admin/data/identity_groups?pageSize=100')]);
  for(const row of roleData.rows)roles[row.values.role_code]=row.values.role_label;
  show(true);
  $('elders').replaceChildren();
  for(const elder of elders){
    const row=node('tr'),name=input(elder.elderName),age=input(elder.elderAge,'number'),address=input(elder.address);
    const info=node('td',`#${elder.elderId}`);info.append(node('small',`${elder.linkedAccounts} 个关联账号`));row.append(info);
    for(const field of [name,age,address]){const cell=node('td');cell.append(field);row.append(cell);}
    const cell=node('td'),save=node('button','保存');save.onclick=()=>action(save,()=>api(`/api/admin/elders/${elder.elderId}`,'PATCH',{elderName:name.value,elderAge:age.value,address:address.value}));cell.append(save);row.append(cell);$('elders').append(row);
  }
  $('users').replaceChildren();
  for(const user of users){
    const row=node('tr'),info=node('td',`${user.accountName} · ${user.userName}`);
    info.append(node('small',user.accountName==='admin'?'本机管理员':`登记手机：${user.maskedPhone??'暂无'}（需线下核验）`));
    if(user.isDemo)info.append(node('small','旧演示账号：请先在本机重置密码，再审批。'));
    info.append(node('small',`${user.bindingStatus==='APPROVED'?'已批准':'待审核'} · 申请老人：${user.requestedElderName} · 申请角色：${roles[user.requestedRoleCode]??user.requestedRoleCode??''}`));row.append(info);
    const elderSelect=node('select');elderSelect.append(option('','请选择老人'),...elders.filter(e=>e.status==='ACTIVE').map(e=>option(e.elderId,`#${e.elderId} ${e.elderName}`)));elderSelect.value=String(user.elderId??'');
    const roleSelect=node('select');roleSelect.append(...Object.entries(roles).map(([code,label])=>option(code,label)));roleSelect.value=user.bindingStatus==='APPROVED'?user.roleCode:(user.requestedRoleCode??user.roleCode);
    const selfAdmin=user.userId===currentUserId&&user.roleCode==='ADMIN';
    if(selfAdmin){roleSelect.value='ADMIN';roleSelect.disabled=true;}
    for(const field of [elderSelect,roleSelect]){const cell=node('td');cell.append(field);row.append(cell);}
    const cell=node('td'),approve=node('button',selfAdmin?'保存老人关联':(user.bindingStatus==='APPROVED'?'保存权限':'批准并保存'));approve.onclick=()=>action(approve,async()=>{await api(`/api/admin/users/${user.userId}/access`,'PUT',{elderId:Number(elderSelect.value),roleCode:roleSelect.value});await load();});cell.append(approve);const reset=node('button','重置密码');reset.className='secondary';reset.onclick=()=>openPasswordReset(user.userId,user.accountName);cell.append(reset);row.append(cell);$('users').append(row);
  }
  await initializeDataManagement();
}
$('loginForm').onsubmit=async event=>{event.preventDefault();const button=event.submitter;await action(button,async()=>{
  const data=Object.fromEntries(new FormData(event.target));const result=await api('/api/auth/login','POST',data);
  token=result.token;
  try{await load();sessionStorage.setItem('careAdminToken',token);event.target.reset();}catch(error){await api('/api/auth/logout','POST').catch(()=>{});token='';throw error;}
});};
$('elderForm').onsubmit=async event=>{event.preventDefault();await action(event.submitter,async()=>{await api('/api/admin/elders','POST',Object.fromEntries(new FormData(event.target)));event.target.reset();await load();});};
$('refresh').onclick=event=>action(event.target,load);
$('logout').onclick=async()=>{await api('/api/auth/logout','POST').catch(()=>{});token='';sessionStorage.removeItem('careAdminToken');show(false);message('已退出');};
if(token)load().catch(error=>{if(error.staleSession)return;token='';sessionStorage.removeItem('careAdminToken');show(false);message(error.message);});
