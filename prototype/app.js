const app = document.getElementById('app');

const state = {
  view: 'home',
  alertFilter: 'all',
  communityFilter: 'all',
  statsPeriod: 'week',
  reportPeriod: 'week',
  composeOpen: false,
  targets: [
    {name:'张丽', role:'子女 · 监护人', phone:'10000000006', enabled:true},
    {name:'王强', role:'社区网格员', phone:'10000000007', enabled:true},
    {name:'李明', role:'物业值班人员', phone:'10000000004', enabled:true}
  ],
  posts: [
    {name:'王敏', role:'社区网格员', time:'2小时前', topic:'社区公告', tone:'green', text:'本周六上午9点，社区活动中心有免费健康讲座和血压测量，欢迎家中老人参加，子女可在评论区留言代为报名。', comments:1, likes:18},
    {name:'刘建国', role:'邻居 · 3号楼', time:'5小时前', topic:'经验分享', tone:'warm', text:'我爸一开始也排斥装这些设备，后来跟他说这能帮他记录每天在家散步的次数，现在天天主动看数据。关键是耐心沟通，别硬来。', comments:1, likes:26},
    {name:'陈阿姨', role:'邻居 · 5号楼', time:'1天前', topic:'求助问答', tone:'warm', text:'请问门窗传感器灵敏吗？老人半夜总起夜，担心一开门就触发预警，反而吓到她。', comments:1, likes:6}
  ],
  sensors: [
    ['红外人体传感器','客厅','person'],
    ['门窗磁传感器','入户门','home'],
    ['温湿度传感器','客厅','thermometer'],
    ['紧急求助按钮','随身佩戴','bell'],
    ['烟雾传感器','厨房','flame'],
    ['燃气传感器','厨房','droplet'],
    ['声光报警器','客厅','speaker']
  ]
};

const iconPaths = {
  home:'<path d="M3 10.5 12 3l9 7.5"/><path d="M5.5 9.5V20h13V9.5"/><path d="M9.5 20v-6h5v6"/>',
  bell:'<path d="M18 9a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9Z"/><path d="M10 21h4"/>',
  person:'<circle cx="12" cy="7" r="3.5"/><path d="M4.5 21c.7-4.2 3.2-6.3 7.5-6.3s6.8 2.1 7.5 6.3"/>',
  doc:'<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v5h5"/><path d="M9 13h6M9 17h6"/>',
  device:'<path d="M5 7h14v11H5z"/><path d="M8 7V5h8v2M8 12h.01M12 12h.01M16 12h.01"/><path d="M12 18v3"/>',
  alert:'<path d="M12 3 3 20h18L12 3Z"/><path d="M12 9v5M12 17h.01"/>',
  chart:'<path d="M4 19V5M4 19h16"/><path d="m7 15 3-4 3 2 4-6"/>',
  check:'<circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16 9"/>',
  calendar:'<rect x="4" y="5" width="16" height="15" rx="2"/><path d="M8 3v4M16 3v4M4 10h16M8 14h.01M12 14h.01M16 14h.01"/>',
  thermometer:'<path d="M10 13.5V5a2 2 0 1 1 4 0v8.5a4 4 0 1 1-4 0Z"/><path d="M12 7v8"/>',
  droplet:'<path d="M12 3s6 6.3 6 11a6 6 0 0 1-12 0c0-4.7 6-11 6-11Z"/>',
  flame:'<path d="M12 21c4 0 6-2.8 6-6.1 0-3.1-2.2-5.6-4.2-7.6-.2 2-1.4 3.2-2.5 3.8.2-2.6-1.1-5.1-3.5-7.1.1 3.6-3.8 6.1-3.8 10.1C4 18.1 7.2 21 12 21Z"/>',
  speaker:'<path d="M4 10v4h4l5 4V6l-5 4H4Z"/><path d="M17 9a4 4 0 0 1 0 6M19.5 6.5a8 8 0 0 1 0 11"/>',
  menu:'<path d="M4 6h16M4 12h16M4 18h16"/>',
  back:'<path d="m15 18-6-6 6-6"/>',
  plus:'<path d="M12 5v14M5 12h14"/>',
  comment:'<path d="M4 5h16v11H8l-4 3V5Z"/>',
  heart:'<path d="M20.8 8.6c0 5.2-8.8 10.3-8.8 10.3S3.2 13.8 3.2 8.6A4.6 4.6 0 0 1 12 6.2a4.6 4.6 0 0 1 8.8 2.4Z"/>',
  wifi:'<path d="M3 9a14 14 0 0 1 18 0M6 12a9 9 0 0 1 12 0M9 15a5 5 0 0 1 6 0M12 19h.01"/>'
};

function icon(name, cls) {
  return '<svg class="'+(cls || '')+'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+(iconPaths[name] || iconPaths.doc)+'</svg>';
}
function esc(value) {
  return String(value).replace(/[&<>"]/g, function(ch){ return ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'})[ch]; });
}
function pageHeader(title, subtitle, kicker) {
  return '<header class="page-header">'+(kicker ? '<div class="page-kicker">'+esc(kicker)+'</div>' : '')+
    '<h1 class="page-title">'+esc(title)+'</h1><p class="page-subtitle">'+esc(subtitle)+'</p></header>';
}
function sectionLabel(title, iconName, warm) {
  return '<div class="section-label"><span class="section-icon '+(warm ? 'warm' : '')+'">'+icon(iconName)+'</span><span>'+esc(title)+'</span></div>';
}
function statusPill(text) { return '<span class="status-pill offline">'+esc(text)+'</span>'; }
function nav(active) {
  const items = [
    ['home','首页','home'],['alerts','预警','bell'],['community','社区','person'],['stats','统计','doc'],['devices','设备','device'],['mine','我的','person']
  ];
  return '<nav class="bottom-nav" aria-label="主导航">'+items.map(function(item){
    return '<button class="nav-item '+(active===item[0]?'active':'')+'" data-nav="'+item[0]+'">'+icon(item[2])+ '<span>'+item[1]+'</span></button>';
  }).join('')+'</nav>';
}
function shell(content, active) {
  return content + nav(active) + '<div class="toast" id="toast"></div>';
}
function activityBars(labels, values, color) {
  return '<div class="activity-bars">'+labels.map(function(label, idx){
    const v = values[idx] || 0;
    return '<div class="activity-col"><span class="count">'+v+'</span><div class="bar '+(v===0?'zero':'')+'" style="background:'+(v===0?'#d9e5dd':(color || '#a8d2bd'))+'"></div><span class="caption">'+label+'</span></div>';
  }).join('')+'</div>';
}
function targetRows() {
  return state.targets.map(function(target){
    return '<div class="list-row"><div class="target-avatar">'+esc(target.name.charAt(0))+'</div><div class="row-main"><div class="row-title">'+esc(target.name)+'</div><div class="row-sub">'+esc(target.role)+' · '+esc(target.phone)+'</div></div><button class="switch '+(target.enabled?'on':'')+'" data-toggle-target="'+esc(target.phone)+'" aria-label="'+(target.enabled?'关闭':'开启')+esc(target.name)+'推送"></button></div>';
  }).join('');
}
function targetCard() {
  return '<section class="card list-card"><div class="card-heading"><h2>'+icon('bell','inline-icon')+'预警推送对象</h2><button class="button ghost" data-action="edit-targets">编辑</button></div><div class="target-list">'+targetRows()+'</div><button class="button outline" data-action="add-target">'+icon('plus')+'添加推送对象</button></section>';
}
function renderHome() {
  return shell('<div class="page">'+
    '<div class="topbar"><div><div class="page-kicker">11月1日 · 周日</div><div class="topbar-title">下午好，家属</div></div><div class="button secondary">'+icon('thermometer')+'室内 28.5℃</div></div>'+
    '<div class="hero-card"><div class="hero-top"><div class="avatar">王</div><div><div class="hero-name">王秀英 <span class="age-chip">78岁</span></div><div class="hero-note">已 15570 分钟无活动，建议关注</div></div></div><div class="hero-stats"><div class="hero-stat"><div class="label">最近一次活动</div><div class="value">10天前</div><div class="foot">11天前 21:37</div></div><div class="hero-stat"><div class="label">今日活动</div><div class="value">0 次</div><div class="foot">活动高峰 暂无活动记录</div></div></div></div>'+
    '<div class="card activity-card"><div class="card-heading"><h2>'+icon('person','inline-icon')+'今日活动概览</h2></div>'+activityBars(['凌晨','上午','下午','晚上'],[0,0,0,0])+'<p class="activity-copy">今日已记录活动 0 次，与昨日基本持平，老人生活规律稳定</p></div>'+
    sectionLabel('环境安全','check',false)+
    '<div class="env-grid"><div class="card env-card"><div class="env-label">'+icon('thermometer')+'室内温度</div><div class="env-value">28.5<span style="font-size:16px">℃</span></div></div><div class="card env-card"><div class="env-label">'+icon('droplet')+'室内湿度</div><div class="env-value">39<span style="font-size:16px">%</span></div></div><div class="card env-card"><div class="env-label">'+icon('flame')+'烟雾燃气</div><div class="env-value safe">安全</div></div><div class="card env-card"><div class="env-label">'+icon('home')+'门窗状态</div><div class="env-value offline">设备离线</div></div></div>'+
    '<div class="status-strip"><div>'+icon('alert')+'</div><div><strong>环境安全状态异常，请及时确认</strong><span>烟雾 · 燃气 <b style="color:var(--brand)">安全</b>　门窗状态 <b>设备离线</b></span></div></div>'+
  '</div>','home');
}
function renderAlerts() {
  return shell('<div class="page">'+pageHeader('预警记录','预警发生后将实时推送至子女、社区网格员、物业值班人员')+
    '<div class="segment">'+['all','pending','handled'].map(function(k,i){return '<button data-filter-alert="'+k+'" class="'+(state.alertFilter===k?'active':'')+'">'+['全部 0','未处置 0','已处置 0'][i]+'</button>';}).join('')+'</div>'+
    '<div class="empty-state"><div><div class="empty-icon">'+icon('doc')+'</div><div class="empty-title">暂无预警记录，老人居家状态正常</div></div></div>'+
  '</div>','alerts');
}
function communityTabs() {
  const tabs = [['all','全部 5'],['share','经验分享 2'],['help','求助问答 1'],['notice','社区公告 2']];
  return '<div class="segment">'+tabs.map(function(t){return '<button data-filter-community="'+t[0]+'" class="'+(state.communityFilter===t[0]?'active':'')+'">'+t[1]+'</button>';}).join('')+'</div>';
}
function postItem(post) {
  return '<article class="post"><div class="post-head"><div class="post-avatar '+(post.tone==='warm'?'warm':'')+'">'+esc(post.name.charAt(0))+'</div><div><div class="post-author">'+esc(post.name)+'</div><div class="post-meta">'+esc(post.role)+' · '+esc(post.time)+'</div></div></div><div class="post-body">'+esc(post.text)+'</div><div class="post-foot"><span class="post-topic">'+esc(post.topic)+'</span><div class="post-actions"><span>'+icon('comment','inline-icon')+'评论 '+post.comments+'</span><span>'+icon('heart','inline-icon')+'点赞 '+post.likes+'</span></div></div></article>';
}
function renderCommunity() {
  const visible = state.communityFilter==='all' ? state.posts : state.posts.filter(function(p){
    return (state.communityFilter==='share' && p.topic==='经验分享') || (state.communityFilter==='help' && p.topic==='求助问答') || (state.communityFilter==='notice' && p.topic==='社区公告');
  });
  return shell('<div class="page">'+pageHeader('社区','与邻居、社区网格员一起交流照护经验')+
    communityTabs()+
    '<section class="card composer"><div class="composer-copy">和大家分享照护经验，或向邻居求助…</div><button class="button primary" data-action="toggle-compose">发布</button></section>'+
    '<section class="card compose-form '+(state.composeOpen?'open':'')+'"><textarea id="composeText" placeholder="写下你想分享的内容"></textarea><div class="compose-actions"><button class="button secondary" data-action="toggle-compose">取消</button><button class="button primary" data-action="publish-post">发布</button></div></section>'+
    '<section style="margin-top:18px">'+visible.map(postItem).join('')+'</section>'+
  '</div>','community');
}
function statOverview(period) {
  const range = period==='week' ? '10月26日 - 11月1日' : '10月1日 - 11月1日';
  return '<section class="card chart-card"><div class="card-heading"><h2>'+icon('calendar','inline-icon')+'今日活动时段分布</h2></div>'+activityBars(['凌晨','上午','下午','晚上'],[0,0,0,0],'#2f8065')+'</section>'+
    '<section class="card chart-card"><div class="mini-label">统计日期：'+range+'</div><div class="metric-grid" style="margin-top:16px"><div class="metric"><div class="metric-label">日均活动</div><div class="metric-value brand">0 <span style="font-size:15px;font-weight:600">次</span></div><div class="metric-sub">较上周 0%</div></div><div class="metric-stack"><div><span>期间预警</span><strong>0 起</strong></div><div><span>闭环率</span><strong>100%</strong></div><div><span>最活跃</span><strong>暂无记录</strong></div></div></div><div class="week-bars">'+['周一','周二','周三','周四','周五','周六','今天'].map(function(label){return '<div class="week-col"><div class="bar zero" style="height:5px"></div><span>'+label+'</span></div>';}).join('')+'</div><button class="button primary report-cta" data-action="open-report">查看完整'+(period==='week'?'周报':'月报')+'</button></section>'+
    '<div class="section-label" style="margin-top:24px"><span class="section-icon">'+icon('check')+'</span><span>最近处置记录</span></div><p class="muted" style="font-size:14px">暂无已处置的预警记录</p>';
}
function renderStats() {
  return shell('<div class="page">'+pageHeader('统计分析','周报/月报由后端计算，前端只展示结果')+
    '<div class="segment">'+['week','month'].map(function(k){return '<button data-filter-period="'+k+'" class="'+(state.statsPeriod===k?'active':'')+'">'+(k==='week'?'周报':'月报')+'</button>';}).join('')+'</div>'+
    statOverview(state.statsPeriod)+'</div>','stats');
}
function sensorRow(item) {
  return '<div class="list-row"><div class="row-icon">'+icon(item[2])+'</div><div class="row-main"><div class="row-title">'+esc(item[0])+'</div><div class="row-sub">'+esc(item[1])+' · 尚未接入真实数据</div></div><div><div>'+statusPill('未接入')+'</div><div class="row-sub" style="text-align:right;margin-top:6px">'+(item[0]==='声光报警器'?'市电供电':'电量未上报')+'</div></div></div>';
}
function renderDevices() {
  return shell('<div class="page">'+pageHeader('设备管理','网关与传感设备运行状态实时监测')+
    '<section class="card gateway-card"><div class="gateway-top"><div class="gateway-icon">'+icon('device')+'</div><div><div class="gateway-name">星闪网关 · 主控开发板</div><div class="gateway-state">离线</div><div class="gateway-sub">实时采集传感器数据 · 阈值计算…</div></div></div><div class="gateway-metrics"><div>在线设备<strong>0/8</strong></div><div>今日上报<strong>0</strong></div><div>服务运行<strong>23分钟</strong></div></div><div class="gateway-note">'+icon('wifi','inline-icon')+'开发板未在线或上报已过期，等待新数据</div></section>'+
    '<section class="card list-card"><div class="card-heading"><h2>'+icon('device','inline-icon')+'传感设备</h2><span class="muted">0/7 台已连接</span></div>'+state.sensors.map(sensorRow).join('')+'</section>'+
    targetCard()+
  '</div>','devices');
}
function renderMine() {
  return shell('<div class="page">'+pageHeader('我的','账号登录登出与预警推送对象管理')+
    '<section class="card account-card"><div class="account-top"><div class="account-avatar">S</div><div><div class="account-name">sdsdsdsdd</div><div class="account-meta"><span class="role-chip">亲属 · 父女</span><span>10000000008</span></div></div></div><div class="account-actions"><button class="button secondary" data-action="switch-account">切换账号</button><button class="button danger" data-action="logout">退出登录</button></div></section>'+
    targetCard()+
  '</div>','mine');
}
function reportBars() {
  return '<div class="week-bars">'+['周一','周二','周三','周四','周五','周六','今天'].map(function(label){return '<div class="week-col"><div class="bar zero" style="height:5px"></div><span>'+label+'</span></div>';}).join('')+'</div>';
}
function renderReport() {
  const month = state.reportPeriod==='month';
  return '<div class="page detail-page"><div class="topbar"><div class="topbar-left"><button class="icon-button" data-action="back">'+icon('back')+'</button><div class="topbar-title">本'+(month?'月安全月报':'周安全周报')+'</div></div></div><div class="detail-intro"><button class="button secondary switch-report" data-action="toggle-report">'+icon('calendar')+'切换'+(month?'周报':'月报')+'</button><h1>本'+(month?'月居家安全月报':'周居家安全周报')+' · 王秀英</h1><p>统计周期：'+(month?'10月1日 - 11月1日':'10月26日 - 11月1日')+'</p><p>报告生成时间：2026-11-01 17:12</p></div><section class="card detail-card"><div class="metric-grid"><div class="metric"><div class="metric-label">日均活动次数</div><div class="metric-value brand">0 <span style="font-size:15px;font-weight:600">次</span></div><div class="metric-sub">较上周 0%</div></div><div class="metric-stack"><div><span>活动高峰</span><strong>暂无记录</strong></div><div><span>夜间静默</span><strong>约 0 小时</strong></div><div><span>期间预警</span><strong>0 起 · 闭环率 100%</strong></div></div></div></section><section class="card detail-card"><h2>'+icon('calendar','inline-icon')+'近'+(month?'30日':'7日')+'活动频次趋势</h2>'+reportBars()+'<p class="detail-copy">每个柱子为当天的活动次数，橙色柱为活动最多的一天</p></section><section class="card detail-card"><h2>'+icon('doc','inline-icon')+'综合研判与建议</h2><p class="detail-copy">统计期暂无真实活动记录，等待设备上报后生成分析。</p></section></div>';
}
function render() {
  if (state.view==='home') app.innerHTML=renderHome();
  else if (state.view==='alerts') app.innerHTML=renderAlerts();
  else if (state.view==='community') app.innerHTML=renderCommunity();
  else if (state.view==='stats') app.innerHTML=renderStats();
  else if (state.view==='devices') app.innerHTML=renderDevices();
  else if (state.view==='mine') app.innerHTML=renderMine();
  else if (state.view==='report') app.innerHTML=renderReport();
}
function toast(message) {
  const node = document.getElementById('toast');
  if (!node) return;
  node.textContent=message; node.classList.add('show');
  window.clearTimeout(toast.timer);
  toast.timer=window.setTimeout(function(){node.classList.remove('show');},1800);
}
app.addEventListener('click', function(event) {
  const navBtn = event.target.closest('[data-nav]');
  if (navBtn) { state.view=navBtn.getAttribute('data-nav'); state.composeOpen=false; render(); return; }
  const alertFilter = event.target.closest('[data-filter-alert]');
  if (alertFilter) { state.alertFilter=alertFilter.getAttribute('data-filter-alert'); render(); return; }
  const communityFilter = event.target.closest('[data-filter-community]');
  if (communityFilter) { state.communityFilter=communityFilter.getAttribute('data-filter-community'); render(); return; }
  const period = event.target.closest('[data-filter-period]');
  if (period) { state.statsPeriod=period.getAttribute('data-filter-period'); render(); return; }
  const toggleTarget = event.target.closest('[data-toggle-target]');
  if (toggleTarget) { const phone=toggleTarget.getAttribute('data-toggle-target'); state.targets=state.targets.map(function(t){return t.phone===phone?Object.assign({},t,{enabled:!t.enabled}):t;}); render(); toast('推送对象状态已更新'); return; }
  const action = event.target.closest('[data-action]');
  if (!action) return;
  const name = action.getAttribute('data-action');
  if (name==='open-report') { state.reportPeriod=state.statsPeriod; state.view='report'; render(); }
  else if (name==='back') { state.view='stats'; render(); }
  else if (name==='toggle-report') { state.reportPeriod=state.reportPeriod==='week'?'month':'week'; render(); }
  else if (name==='toggle-compose') { state.composeOpen=!state.composeOpen; render(); }
  else if (name==='publish-post') {
    const input=document.getElementById('composeText'); const text=input ? input.value.trim() : '';
    if (!text) { toast('请先写下想分享的内容'); return; }
    state.posts.unshift({name:'我',role:'亲属 · 父女',time:'刚刚',topic:'经验分享',tone:'green',text:text,comments:0,likes:0});
    state.composeOpen=false; render(); toast('已发布到社区');
  }
  else if (name==='edit-targets') { toast('已进入推送对象编辑状态'); }
  else if (name==='add-target') { toast('新增推送对象入口已保留'); }
  else if (name==='switch-account') { toast('切换账号仅作前端演示'); }
  else if (name==='logout') { toast('退出登录仅作前端演示'); }
});
render();

