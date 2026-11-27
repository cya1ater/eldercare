> 历史接入记录：2026-10-23 已改为老人档案关联、人工审批、逐接口权限与居所隔离。旧弱密码、旧矩阵、共享 home_id=1 和种子统计描述不适用于当前版本；以 [当前验收说明](实时数据与账号权限改造验收.md) 和 ../README.md 为准。

# 后端 API接口 文档

> 服务：`eldercare-backend` 1.0.0
> 地址：`http://127.0.0.1:8080`（本机）｜模拟器访问宿主机：`http://10.0.2.2:8080`
> 数据库：MySQL 8.4.13 `eldercare_db`
> 鉴权：`Authorization: Bearer <token>`（除公开接口外全部需要）
> 时间：所有时间字段均为 **epoch 毫秒（number）**，服务器时区 `Asia/Shanghai`

---

## 一、通用约定

### 1.1 响应格式

成功（HTTP 200/201）：

```json
{
  "code": 0,
  "message": "ok",
  "data": { }
}
```

失败（HTTP 4xx/5xx）：

```json
{
  "code": 40102,
  "message": "登录密码错误，还可尝试 4 次机会",
  "details": { "remainingAttempts": 4 }
}
```

### 1.2 鉴权

登录成功后返回 `token`，后续请求加：

```
Authorization: Bearer <token>
```

会话有效期 7 天；登出或改密后旧 token 立即失效。

### 1.3 权限点

| 权限 | 社区网格员 | 亲属 | 物业 | 其他 |
| --- | :-: | :-: | :-: | :-: |
| `VIEW_REALTIME` 实时监测 | ✓ | ✓ | ✓ | ✓ |
| `VIEW_ALERTS` 查看预警 | ✓ | ✓ | ✓ | ✓ |
| `HANDLE_ALERTS` 处置预警 | ✓ | ✓ | ✓ | ✗ |
| `VIEW_CONTACTS` 完整电话 | ✓ | ✓ | ✗（脱敏） | ✗（脱敏） |
| `POST_COMMUNITY` 社区互动 | ✓ | ✓ | ✓ | ✓ |
| `VIEW_STATS` 统计页 | ✓ | ✓ | ✗ | ✗ |
| `VIEW_DEVICES` 设备页 | ✓ | ✓ | ✓ | ✗ |

### 1.4 错误码

| code | HTTP | 含义 |
| --- | --- | --- |
| 40000 | 400 | 参数缺失/格式错误 |
| 40001 | 400 | 字段长度/格式错误 |
| 40002 | 400 | 手机号格式错误 |
| 40003 | 400 | 密码长度不合规 |
| 40004 | 400 | 验证码错误/过期 |
| 40005 | 400 | 话题类型非法 |
| 40006 | 400 | 身份组不存在/停用 |
| 40100 | 401 | 缺少或失效的登录令牌 |
| 40102 | 401 | 密码错误（附剩余次数） |
| 40300 | 403 | 当前身份组无权操作 |
| 40400 | 404 | 资源不存在 |
| 40410 | 404 | 手机号尚未注册 |
| 40901 | 409 | 账户名已占用 |
| 40902 | 409 | 手机号已注册 |
| 40910/40911/40912 | 409 | 预警状态不允许该操作 |
| 40920 | 409 | 联系人手机号重复 |
| 42901 | 429 | 登录失败次数过多，临时锁定 |
| 50000 | 500 | 服务器内部错误 |
| 50201 | 502 | 华为云命令下发失败 |

---

## 二、账号与身份组

### 2.1 获取身份组（公开）

```
GET /api/roles
```

响应 `data`：

```json
[
  {
    "roleCode": "GRID_WORKER",
    "roleLabel": "社区网格员",
    "roleDesc": "社区网格 · 全量监测与预警处置",
    "roleColor": "#3E9E6E",
    "roleChipBg": "#E3EFE8",
    "sortOrder": 1,
    "permissions": [
      "DISARM_SIREN", "HANDLE_ALERTS", "POST_COMMUNITY", "VIEW_ALERTS",
      "VIEW_CONTACTS", "VIEW_DEVICES", "VIEW_REALTIME", "VIEW_STATS"
    ]
  }
]
```

注册页下拉直接使用该接口；注册时提交 `roleCode`，后端自动匹配权限。

### 2.2 唯一性预校验（公开）

```
GET /api/auth/check?accountName=xxx&phone=10000000006
```

```json
{ "accountNameTaken": false, "phoneTaken": true }
```

### 2.3 发送验证码（mock）

```
POST /api/auth/sms-code
Content-Type: application/json

{ "phoneNumber": "10000000006", "purpose": "register" }
```

`purpose`：`register`（默认）/ `reset`。开发环境 `SMS_DEV_MODE=true` 时响应直接带 `devCode`：

```json
{ "sent": true, "phoneNumber": "10000000006", "expiresInSeconds": 300, "devCode": "483920" }
```

> `REQUIRE_SMS_CODE=false`（当前默认）时，注册接口**忽略** `smsCode`，便于前端沿用现有 mock 流程；生产环境请置为 `true`。

### 2.4 注册（公开）

```
POST /api/auth/register
```

请求：

```json
{
  "accountName": "zhangli2026",
  "realName": "张丽",
  "elderName": "王秀英",
  "relation": "女儿",
  "roleCode": "KINSMAN",
  "phoneNumber": "10000000006",
  "password": "YOUR_LOCAL_PASSWORD",
  "smsCode": "YOUR_SMS_CODE"
}
```

校验：账户名 4-20 位且不含空格；真实姓名/被监护人姓名 1-50 字；关系 1-12 位汉字或中文标点；手机号 `1[3-9]xxxxxxxxx`；密码 6-64 位；`roleCode` 必须在启用的身份组中。

响应 `201`：

```json
{
  "code": 0,
  "message": "ok",
  "data": {
    "user": {
      "userId": 7,
      "accountName": "zhangli2026",
      "userName": "张丽",
      "phoneNumber": "10000000006",
      "elderName": "王秀英",
      "relation": "女儿",
      "roleCode": "KINSMAN",
      "roleLabel": "亲属 · 女儿",
      "homeId": 1,
      "permissions": ["DISARM_SIREN", "HANDLE_ALERTS", "..."]
    },
    "matchedRole": {
      "roleCode": "KINSMAN",
      "roleLabel": "亲属",
      "roleDesc": "家属监护 · 全权限实时守护",
      "permissions": ["..."]
    }
  }
}
```

**自动匹配逻辑**：`roleCode` 外键 → `identity_group_permissions` → `permissions`；`roleLabel` 由身份组中文名 + 用户关系拼接。

### 2.5 登录

```
POST /api/auth/login
```

请求（`login` 可为手机号或 `admin`，大小写不敏感）：

```json
{ "login": "10000000006", "password": "YOUR_LOCAL_PASSWORD" }
```

成功：

```json
{
  "code": 0,
  "message": "ok",
  "data": {
    "token": "64位十六进制字符串",
    "expiresAt": 1793260540000,
    "user": {
      "userId": 4,
      "accountName": "张丽",
      "userName": "张丽",
      "phoneNumber": "10000000006",
      "elderName": "王秀英",
      "relation": "",
      "roleCode": "KINSMAN",
      "roleLabel": "亲属",
      "homeId": 1,
      "permissions": ["..."]
    }
  }
}
```

失败：

- 未注册：`404 / 40410`；
- 密码错误：`401 / 40102`，`details.remainingAttempts` 为剩余次数；
- 连续 5 次失败：`429 / 42901`，锁定 30 秒。

### 2.6 当前登录用户

```
GET /api/auth/me
Authorization: Bearer <token>
```

响应 `data` 与登录返回的 `user` 相同。

### 2.7 登出

```
POST /api/auth/logout
Authorization: Bearer <token>
```

```json
{ "loggedOut": true }
```

### 2.8 找回密码

```
POST /api/auth/password/reset-code   { "phoneNumber": "10000000006" }
POST /api/auth/password/reset        { "phoneNumber": "...", "smsCode": "YOUR_SMS_CODE", "newPassword": "YOUR_LOCAL_PASSWORD" }
```

演示账号（`is_demo=1`）拒绝重置，返回 `400 / 40011`。

---

## 三、社区模块

### 3.1 帖子列表

```
GET /api/community/posts?topic=all&page=1&pageSize=20
```

`topic`：`all` / `share` / `help` / `notice`；`pageSize` 最大 100。

```json
{
  "total": 5,
  "page": 1,
  "pageSize": 20,
  "posts": [
    {
      "postId": "CP-001",
      "authorName": "王敏",
      "authorRole": "社区网格员",
      "topicKind": "notice",
      "content": "本周六上午9点，社区活动中心有免费健康讲座...",
      "publishTime": 1792648520000,
      "likeCount": 18,
      "likedByMe": false,
      "comments": [
        { "commentId": "PC-0011", "authorName": "李秀兰", "content": "已帮我妈报名，谢谢王姐提醒！", "createdTime": 1792652120000 }
      ]
    }
  ]
}
```

### 3.2 分类计数

```
GET /api/community/counts
```

```json
{ "all": 5, "share": 2, "help": 1, "notice": 2 }
```

### 3.3 单帖详情

```
GET /api/community/posts/:postId
```

响应同列表中的单个 `post`。

### 3.4 发布帖子

```
POST /api/community/posts
```

```json
{ "content": "分享今天的照护经验……", "topicKind": "share" }
```

- `topicKind`：`share` / `help` / `notice`；
- `notice` 仅 `GRID_WORKER` 可发，其他角色 `403`；
- 正文 1-1000 字。

响应 `201`，返回新 `post` 对象。

### 3.5 点赞 / 取消点赞（切换）

```
POST /api/community/posts/:postId/like
```

```json
{ "postId": "CP-001", "likedByMe": true, "likeCount": 19 }
```

### 3.6 发表评论

```
POST /api/community/posts/:postId/comments
```

```json
{ "content": "请问具体怎么设置夜间免打扰？" }
```

响应 `201`：`{ "commentId": "PC-...", "postId": "...", "authorName": "张丽", "content": "...", "createdTime": 1792656000000 }`

### 3.7 删除帖子（软删除）

```
DELETE /api/community/posts/:postId
```

作者本人或社区网格员可删除；删除后 `status='DELETED'`，列表不再返回。

---

## 四、预警模块

### 4.1 汇总

```
GET /api/alerts/summary
```

```json
{
  "total": 8,
  "pendingCount": 3,
  "confirmedCount": 0,
  "handledCount": 5,
  "unhandledCount": 3,
  "closureRate": 63,
  "latestAlertId": "AL-1792655720758-N2TYSA",
  "openByKind": [{ "kind": "NO_ACTIVITY", "count": 1 }]
}
```

### 4.2 列表

```
GET /api/alerts?status=PENDING&level=HIGH&kind=NO_ACTIVITY&page=1&pageSize=20
```

参数均可选。响应：

```json
{
  "total": 1,
  "page": 1,
  "pageSize": 20,
  "alerts": [
    {
      "alertId": "AL-1792655720758-N2TYSA",
      "kind": "NO_ACTIVITY",
      "level": "HIGH",
      "title": "长时间未检测到人体活动",
      "detail": "红外人体传感器已连续 1540 分钟未检测到老人活动，疑似跌倒或昏迷，请尽快确认老人状况。",
      "occurTime": 1792655720758,
      "status": "PENDING",
      "source": "HUAWEI_IOTDA",
      "ruleId": "R-NO-ACT",
      "pushTargets": [
        { "contactName": "张丽", "role": "子女 · 监护人", "delivered": true },
        { "contactName": "王强", "role": "社区网格员", "delivered": true },
        { "contactName": "李明", "role": "物业值班人员", "delivered": true }
      ],
      "handlerName": "",
      "handleTime": 0,
      "handleResult": "",
      "handleNote": ""
    }
  ]
}
```

### 4.3 详情

```
GET /api/alerts/:alertId
```

在列表字段基础上增加 `events`：

```json
{
  "events": [
    { "type": "CREATED", "actorName": "系统", "detail": "触发预警：长时间未检测到人体活动", "time": 1792655720758 },
    { "type": "PUSHED", "actorName": "系统", "detail": "已推送至 3 位紧急联系人", "time": 1792655722758 }
  ]
}
```

### 4.4 确认预警

```
POST /api/alerts/:alertId/confirm
```

需要 `HANDLE_ALERTS`。`PENDING → CONFIRMED`，写入 `CONFIRMED` 时间线；已处置返回 `409`。

### 4.5 提交处置结果

```
POST /api/alerts/:alertId/handle
```

```json
{ "handleResult": "已电话联系老人，一切正常（误报）", "handleNote": "老人外出买菜，已确认安全" }
```

需要 `HANDLE_ALERTS`；必须已确认（`CONFIRMED`）才能提交；`handleResult` 1-200 字。

响应：

```json
{
  "alertId": "AL-...",
  "status": "HANDLED",
  "handlerName": "张丽",
  "handleTime": 1792656000000,
  "handleResult": "已电话联系老人，一切正常（误报）",
  "handleNote": "老人外出买菜，已确认安全"
}
```

### 4.6 处置预警

处置接口见 4.5，不再提供远程解除声光报警接口。

---

## 五、传感器 / 设备 / 活动

### 5.1 最新快照

```
GET /api/sensors/latest
```

```json
{
  "temperature": 28.52,
  "temperatureAvailable": true,
  "humidity": 39.28,
  "humidityAvailable": true,
  "lastActivityMs": 1792589873391,
  "motionTimestampAvailable": true,
  "motionDetected": false,
  "motionStateAvailable": false,
  "doorFrontOpened": false,
  "doorFrontAvailable": true,
  "sosPressed": false,
  "sosAvailable": true,
  "smokeAlarm": false,
  "smokeAlarmAvailable": false,
  "gasAlarm": false,
  "gasAlarmAvailable": true,
  "sirenOn": false,
  "sirenAvailable": false,
  "batteryPercent": 100,
  "online": true,
  "reportMs": 1792589873000,
  "eventTimeText": "20261021T133753Z",
  "reportAgeMs": 65700000,
  "collectedAt": 1792656000000,
  "rawProperties": { "temperature": 31.52, "humidity": 47.75, "gasDetected": false, "doorOpen": false, "sosHelper": false },
  "cloud": {
    "configured": true,
    "online": true,
    "lastSyncAt": 1792656000000,
    "lastPollAt": 1792656000000,
    "lastError": "",
    "pollIntervalMs": 2000,
    "lastEventTimeMs": 1792589873000,
    "lastEventTimeText": "20261021T133753Z"
  }
}
```

**Availability 语义**：字段为 `null`/`false` 的 `*Available` 表示云端本次未上报该属性，前端应显示"待上报"而非默认值。

**属性映射**：华为云 `doorOpen`（boolean）映射为 `doorFrontOpened` / `doorFrontAvailable`；`sosHelper`（boolean）映射为 `sosPressed` / `sosAvailable`。旧属性名 `door_front` / `sos` 仍兼容。声光报警器 `sirenOn` 与 `gasDetected` 绑定；SOS 每次新按下事件生成一条 `SOS_PRESSED` 预警，处置后再次按下会新增。

### 5.2 历史明细

```
GET /api/sensors/readings?fromMs=...&toMs=...&limit=500
```

`limit` 最大 1000；默认最近 1 小时。响应为数组，每项：

```json
{
  "readingId": 3,
  "eventTimeMs": 1792589873000,
  "eventTimeText": "20261021T133753Z",
  "temperature": 28.52,
  "humidity": 39.28,
  "lastActivityMs": 1792589873391,
  "motionDetected": null,
  "doorFrontOpened": null,
  "sosPressed": null,
  "smokeAlarm": null,
  "gasAlarm": false,
  "sirenOn": null,
  "batteryPercent": 100,
  "online": true,
  "changed": true,
  "collectedAt": 1792656000000
}
```

### 5.3 轮询状态

```
GET /api/sensors/status
```

返回 IoTDA 配置/在线/最近同步/失败次数，以及 24 小时读取条数、变化条数、轮询次数、失败次数。

### 5.4 立即刷新

```
POST /api/sensors/refresh
```

强制拉取一次设备影子并落盘/落库，返回：

```json
{ "ok": true, "readingId": 4, "changed": true, "insertedReading": true, "alertsCreated": [], "status": { } }
```

### 5.5 今日 24 小时活动

```
GET /api/sensors/activity/today
```

```json
{
  "dateKey": "2026-10-22",
  "todayActivityCount": 37,
  "hourlyCounts": [0,0,0,0,0,0,2,2,3,3,3,3,2,2,3,2,3,3,2,2,1,1,0,0],
  "peakHourLabel": "8点-9点",
  "longestSilenceHours": 6,
  "lastActivityTime": 1792589873391,
  "lastActivityHour": 21,
  "motionDetected": null
}
```

### 5.6 每日活动

```
GET /api/sensors/activity/daily?days=30
```

```json
[
  { "dateKey": "2026-09-23", "dateLabel": "09-23", "count": 45 },
  { "dateKey": "2026-10-22", "dateLabel": "10-22", "count": 37 }
]
```

按日期升序，自动补零缺失日期。

### 5.7 门窗事件

```
GET /api/sensors/door-events?limit=30
```

```json
[
  { "recordId": "DE-3", "deviceId": "dev-door-01", "doorName": "入户门（门窗磁传感器）", "openState": false, "occurTime": 1792652640000 }
]
```

### 5.8 传感器真实数据审计

```
GET /api/sensors/sources
```

返回每个逻辑设备**是否真正收到华为云影子属性**，以及当前影子实际上报了哪些属性：

```json
{
  "totalLogicalDevices": 8,
  "totalSensors": 7,
  "realDataSensors": 3,
  "realSensorIds": ["dev-pir-01", "dev-th-01", "dev-gas-01"],
  "gateway": {
    "deviceId": "dev-gw-01",
    "kind": "GATEWAY",
    "dataSource": "HUAWEI_IOTDA",
    "cloudBound": true,
    "reportedProperties": "shadow_reachable",
    "realData": false
  },
  "reportedCloudProperties": ["humidity", "gasDetected", "temperature", "motionDetected", "doorOpen", "sosHelper"],
  "notReportedCloudProperties": ["smokeDetected", "siren", "battery", "online"],
  "cloud": {
    "eventTimeText": "20261021T133753Z",
    "eventTimeMs": 1792589873000,
    "reportAgeMs": 68434137
  },
  "devices": [
    {
      "deviceId": "dev-th-01",
      "deviceName": "温湿度传感器",
      "kind": "TEMP_HUMIDITY",
      "dataSource": "HUAWEI_IOTDA",
      "cloudBound": true,
      "reportedProperties": "temperature,humidity",
      "realData": true,
      "lastReportTime": 1792589873000
    },
    {
      "deviceId": "dev-door-01",
      "deviceName": "门窗磁传感器",
      "kind": "DOOR",
      "dataSource": "SEED",
      "cloudBound": false,
      "reportedProperties": "",
      "realData": false,
      "lastReportTime": 1792652707888
    }
  ]
}
```

判定规则：

- `cloudBound=true`：当前影子确实包含该设备对应属性；
- `realData=true`：`cloudBound=true` 且不是网关；
- `dataSource=HUAWEI_IOTDA` / `SEED` / `HARDCODED` 区分真实云数据、种子数据、市电直连硬编码；
- `reportedProperties` 列出当前收到的属性，空串表示未上报；
- `mainsPowered=true` / `powerType=MAINS` 表示市电直连，`batteryPercent` 固定 100，不采集电量。
- 当前市电直连硬编码设备：网关 `dev-gw-01`、声光报警器 `dev-siren-01`。

### 5.9 设备列表（全员共享）

```
GET /api/devices
```

```json
{
  "homeId": 1,
  "shared": true,
  "cloudEventTimeMs": 1792589873000,
  "serverUptimeMs": 139081,
  "devices": [
    {
      "deviceId": "dev-th-01",
      "name": "温湿度传感器",
      "roomName": "客厅",
      "kind": "TEMP_HUMIDITY",
      "online": true,
      "batteryPercent": 78,
      "signalBars": 4,
      "lastReportTime": 1792589873000,
      "mainsPowered": false,
      "powerType": "BATTERY",
      "openedState": false,
      "openedAt": 0,
      "dataSource": "HUAWEI_IOTDA",
      "cloudBound": true,
      "reportedProperties": "temperature,humidity",
      "realData": true
    }
  ]
}
```

### 5.10 单设备

```
GET /api/devices/:deviceId
```

---

## 六、统计模块

### 6.1 周报

```
GET /api/stats/weekly
```

```json
{
  "period": "week",
  "generatedAt": 1792656000000,
  "dateRange": { "from": "2026-10-17", "to": "2026-10-23" },
  "rangeLabel": "10月17日 - 10月23日",
  "compareLabel": "较上周",
  "average": 41,
  "previousAverage": 51,
  "changePercent": -20,
  "alertTotal": 6,
  "alertHandled": 5,
  "closureRate": 83,
  "peakHourLabel": "8点-9点",
  "longestSilenceHours": 6,
  "mostActiveLabel": "周三 · 46次",
  "mostActiveCount": 46,
  "trend": [
    { "label": "周四", "value": 40 },
    { "label": "今天", "value": 37 }
  ],
  "safetyLog": [
    { "alertId": "AL-SEED-1", "title": "老人按下紧急求助按钮", "level": "EMERGENCY", "handlerName": "张丽", "handleTime": 1792000000000, "handleResult": "已拨打120并陪同就医" }
  ],
  "conclusion": {
    "level": "warning",
    "text": "统计期内老人日均活动 41 次，较上一统计期下降 20%。..."
  }
}
```

### 6.2 月报

```
GET /api/stats/monthly
```

月报按**近 30 天**与上一个 30 天对比，结构同周报，另含 `activeDays`（活跃天数）。`trend` 为近 4 周聚合柱，前端只渲染，不再本地计算。

### 6.3 首页概览

```
GET /api/stats/overview
```

一次返回老人、监护人、传感器、活动、设备、预警、云端状态，适合首页首屏聚合：

```json
{
  "elder": { "elderName": "王秀英", "elderAge": 78, "address": "演示社区（虚构地址）", "homeName": "王秀英家" },
  "guardian": { "userName": "张丽", "roleLabel": "亲属" },
  "sensor": {
    "temperature": 28.52, "humidity": 39.28, "lastActivityMs": 1792589873391,
    "smokeAlarm": null, "gasAlarm": false, "doorFrontOpened": null,
    "sirenOn": null, "batteryPercent": 100, "online": true,
    "reportMs": 1792589873000, "reportAgeMs": 65700000
  },
  "activity": { "todayActivityCount": 37, "currentHour": 16 },
  "devices": { "total": 8, "online": 8, "minBattery": 65 },
  "alerts": { "total": 8, "pending": 3, "confirmed": 0, "handled": 5, "unhandled": 3, "closureRate": 63 },
  "cloud": { "configured": true, "online": true, "lastSyncAt": 1792656000000, "lastError": "" }
}
```

---

## 七、联系人

### 7.1 列表

```
GET /api/contacts
```

- 拥有 `VIEW_CONTACTS`：返回完整手机号，`masked=false`；
- 无该权限（物业/其他）：返回 `138****1234`，`masked=true`。

```json
[
  { "contactId": 1, "contactName": "张丽", "role": "子女 · 监护人", "phoneNumber": "138****1234", "notifyEnabled": true, "masked": true }
]
```

### 7.2 新增（需 `VIEW_DEVICES`）

```
POST /api/contacts
```

```json
{ "contactName": "王强", "role": "社区网格员", "phoneNumber": "10000000007" }
```

### 7.3 修改/开关推送

```
PATCH /api/contacts/:contactId
```

```json
{ "notifyEnabled": false }
```

也支持修改 `contactName` / `role` / `phoneNumber`。

### 7.4 删除

```
DELETE /api/contacts/:contactId
```

---

## 八、健康检查与入口

```
GET /
```

返回服务信息与常用接口入口（浏览器直接打开 `http://127.0.0.1:8080/` 不再是 404）。

```
GET /health
```

返回服务、数据库、IoTDA 轮询状态；数据库不可用时 `503`。

```
GET /api
```

返回模块索引。

---

## 九、前端接入状态（已完成，UI 零改动）

前端数据层已接入本后端，**页面布局、样式、组件未做任何修改**；仅把数据来源从 Preferences/内存种子换成 HTTP，并把相关按钮回调改为异步等待。

### 9.1 新增/修改文件

| 文件 | 变更 |
| --- | --- |
| `entry/src/main/ets/service/BackendApi.ets` | 新增。封装全部 HTTP 接口、token、错误转换、DTO 类型 |
| `entry/src/main/resources/rawfile/backend_config.json` | 新增。后端地址：模拟器 `http://10.0.2.2:8080` |
| `entry/src/main/ets/service/AuthStore.ets` | 登录/注册/会话恢复/登出/找回密码改为后端；密码与 token 持久化 |
| `entry/src/main/ets/service/MonitorStore.ets` | 传感器/预警/社区/设备/联系人/活动/概览改为后端同步；点赞、发帖、确认、处置、联系人操作回写后端 |
| `entry/src/main/ets/entryability/EntryAbility.ets` | 启动时读取后端地址；恢复会话后启动后端同步 |
| `pages/LoginPage.ets`、`RegisterPage.ets` | 登录/注册/找回密码改为 `await` 后端调用（提示文案与布局不变） |
| `pages/CommunityTab.ets`、`AlertDetailPage.ets`、`HomeTab.ets`、`DeviceTab.ets` | 发帖/确认/处置/新增联系人改为等待后端结果并 Toast 错误（布局不变） |

### 9.2 数据同步节奏

- 传感器最新态：每 2 秒 `GET /api/sensors/latest`
- 预警列表：每 10 秒 `GET /api/alerts?pageSize=100`
- 社区/联系人/设备/活动/门窗/概览/轮询状态：每 30 秒刷新
- 写操作（发帖、点赞、确认、处置、联系人增删改）立即调用对应接口，失败时回滚本地乐观更新并提示

### 9.3 登录态

- 登录成功保存 `token` 到 Preferences（键 `backend_token`），并保存会话用户信息；
- 冷启动时 `AuthStore.init` 调用 `GET /api/auth/me` 恢复会话，失败则清理 token 回登录页；
- 登出调用 `POST /api/auth/logout` 并清理本地 token；
- 会话 7 天有效，角色权限仍由本地 `ROLE_DEFINITIONS` 与后端矩阵共同保证（两者一致）。

### 9.4 地址配置

编辑 `entry/src/main/resources/rawfile/backend_config.json`：

```json
{ "baseUrl": "http://10.0.2.2:8080" }
```

- 模拟器访问宿主机：`http://10.0.2.2:8080`（当前配置）
- 真机：`http://<电脑局域网IP>:8080`（Windows 防火墙需放行 8080）
- 本机浏览器/Postman：`http://127.0.0.1:8080`

### 9.5 实测验证（Pura 90 Pro 模拟器）

- 登录 `admin / YOUR_LOCAL_PASSWORD` → 首页显示后端 3 条待处理、37 次活动、28.5℃；
- 社区页显示后端 5 条帖子（2 分享 / 1 求助 / 2 公告）；
- 预警页显示后端 8 条（3 未处置 / 5 已处置）；
- 设备页显示后端 8 台设备、3 位联系人；
- 统计页显示后端近 7 日数据（41 次日均、较上周 -20%）；
- 点击社区点赞：18 ↔ 19 切换，页面与后端一致；展开评论区发送评论后，`CP-001` 评论数从 1 增加到 4，立即显示；
- 杀进程重启：`GET /api/auth/me` 恢复会话，直接回到首页，无需重新登录。

### 9.6 已知小问题

- 统计页副标题已改为“周报/月报由后端计算，前端只展示结果”；周报/月报指标全部由 `/api/stats/weekly`、`/api/stats/monthly` 返回。
- 注册页验证码仍是页面本地 mock（后端开发模式 `REQUIRE_SMS_CODE=false` 忽略验证码）；生产需接真实短信。
- 前端 `resources/rawfile/cloud_config.json`、`common/CloudConfig.ets`、`service/ElderCareIoTApi.ets` 已删除；华为云凭据只保留在后端 `.env`，不再随 HAP 分发。

> 页面结构与视觉体系保留；以上涉及数据层、云直连清理与按钮回调的异步适配。

---

## 十、演示账号

| 登录标识 | 姓名 | 身份组 | 密码 | 权限数 |
| --- | --- | --- | --- | :-: |
| `admin` | admin | 社区网格员 | YOUR_LOCAL_PASSWORD | 8 |
| `10000000007` | 王强 | 社区网格员 | YOUR_LOCAL_PASSWORD | 8 |
| `10000000003` | 王志刚 | 亲属 | YOUR_LOCAL_PASSWORD | 8 |
| `10000000006` | 张丽 | 亲属 | YOUR_LOCAL_PASSWORD | 8 |
| `10000000002` | 刘建国 | 物业 | YOUR_LOCAL_PASSWORD | 5 |
| `10000000001` | 李秀兰 | 其他 | YOUR_LOCAL_PASSWORD | 3 |

注册账号使用注册手机号登录，身份组取注册时选择值，角色标识自动追加关系（如"亲属 · 女儿"）。
