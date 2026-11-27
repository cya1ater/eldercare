-- =============================================================================
-- 独居老人居家安全监测系统 · 基础数据（Seed）
-- 与前端 AuthModels / MonitorModels 的种子数据逐项对齐。
-- 仅首次空库演示初始化；现有数据禁止重跑，由 scripts/seed.js 检查。
-- =============================================================================

SET NAMES utf8mb4;
SET time_zone = '+08:00';

-- -----------------------------------------------------------------------------
-- 第 1 步：身份组（4 个，对齐 ROLE_DEFINITIONS）
-- -----------------------------------------------------------------------------
INSERT INTO identity_groups (role_code, role_label, role_desc, role_color, role_chip_bg, sort_order) VALUES
  ('GRID_WORKER', '社区网格员', '社区网格 · 全量监测与预警处置', '#3E9E6E', '#E3EFE8', 1),
  ('KINSMAN',     '亲属',       '家属监护 · 全权限实时守护',       '#2F7A5C', '#E3EFE8', 2),
  ('PROPERTY',    '物业',       '物业服务 · 社区通知与设备查看',   '#C98A1B', '#F7EFDD', 3),
  ('OTHER',       '邻居/志愿者', '邻里互助 · 社区参与（数据最小可见）', '#5F6B66', '#F0F2EF', 4)
AS new
ON DUPLICATE KEY UPDATE
  role_label = new.role_label, role_desc = new.role_desc, role_color = new.role_color,
  role_chip_bg = new.role_chip_bg, sort_order = new.sort_order, enabled = 1;

-- -----------------------------------------------------------------------------
-- 第 2 步：权限点（8 个，对齐 RolePermission）
-- -----------------------------------------------------------------------------
INSERT INTO permissions (permission_code, permission_name, description) VALUES
  ('VIEW_REALTIME',  '实时监测',   '查看首页实时监测数据'),
  ('VIEW_ALERTS',    '查看预警',   '查看预警列表与详情'),
  ('HANDLE_ALERTS',  '处置预警',   '确认预警并提交处置结果'),
  ('DISARM_SIREN',   '远程解除',   '远程解除现场声光报警'),
  ('VIEW_CONTACTS',  '查看联系人', '查看完整紧急联系人电话'),
  ('POST_COMMUNITY', '社区互动',   '发布帖子/评论/点赞'),
  ('VIEW_STATS',     '查看统计',   '查看统计页与周月报'),
  ('VIEW_DEVICES',   '查看设备',   '查看设备管理页')
AS new
ON DUPLICATE KEY UPDATE permission_name = new.permission_name, description = new.description;

-- -----------------------------------------------------------------------------
-- 第 3 步：身份组-权限矩阵（与前端双层权限完全一致）
--   社区网格员 8 项 / 亲属 8 项 / 物业 5 项 / 其他 3 项
-- -----------------------------------------------------------------------------
INSERT INTO permissions(permission_code,permission_name) VALUES
 ('VIEW_COMMUNITY','查看社区'),('MANAGE_CONTACTS','管理联系人')
 AS new ON DUPLICATE KEY UPDATE permission_name=new.permission_name;
DELETE FROM identity_group_permissions;
INSERT INTO identity_group_permissions(role_code,permission_code) VALUES
 ('GRID_WORKER','VIEW_REALTIME'),('GRID_WORKER','VIEW_ALERTS'),('GRID_WORKER','HANDLE_ALERTS'),
 ('GRID_WORKER','VIEW_CONTACTS'),('GRID_WORKER','MANAGE_CONTACTS'),('GRID_WORKER','VIEW_COMMUNITY'),
 ('GRID_WORKER','POST_COMMUNITY'),('GRID_WORKER','VIEW_STATS'),('GRID_WORKER','VIEW_DEVICES'),
  ('KINSMAN','VIEW_REALTIME'),('KINSMAN','VIEW_ALERTS'),('KINSMAN','HANDLE_ALERTS'),
  ('KINSMAN','VIEW_CONTACTS'),('KINSMAN','MANAGE_CONTACTS'),('KINSMAN','VIEW_COMMUNITY'),
  ('KINSMAN','POST_COMMUNITY'),('KINSMAN','VIEW_STATS'),('KINSMAN','VIEW_DEVICES'),
  ('PROPERTY','VIEW_COMMUNITY'),('PROPERTY','VIEW_DEVICES'),('PROPERTY','POST_COMMUNITY'),
  ('OTHER','VIEW_COMMUNITY'),('OTHER','POST_COMMUNITY');

-- -----------------------------------------------------------------------------
-- 第 4 步：共享居所（唯一 1 行；IoTDA 设备信息来自后端 .env）
-- -----------------------------------------------------------------------------
INSERT INTO homes (home_id, home_code, home_name, address, iot_device_id, iot_service_id, timezone) VALUES
  (1, 'HOME-001', '王秀英家', '演示社区（虚构地址）',
   'replace_with_device_id', 'elder_care', 'Asia/Shanghai')
AS new
ON DUPLICATE KEY UPDATE
  home_name = new.home_name, address = new.address,
  iot_device_id = new.iot_device_id, iot_service_id = new.iot_service_id;

-- -----------------------------------------------------------------------------
-- 第 5 步：老人档案
-- -----------------------------------------------------------------------------
INSERT INTO elders (elder_id, home_id, elder_name, elder_age, gender, address) VALUES
  (1, 1, '王秀英', 78, '女', '演示社区（虚构地址）')
AS new
ON DUPLICATE KEY UPDATE
  elder_name = new.elder_name, elder_age = new.elder_age, gender = new.gender, address = new.address;

-- -----------------------------------------------------------------------------
-- 第 6 步：演示账号（6 个，随机不可知初始凭据；用本机 admin.js bootstrap/reset-password 初始化）
-- -----------------------------------------------------------------------------
INSERT INTO users
  (user_id, account_name, real_name, elder_name, relation, role_code, phone_number,
   password_hash, password_algo, home_id, is_demo, status)
VALUES
  (1, 'admin', 'admin', '王秀英', '', 'GRID_WORKER', 'admin',
   'scrypt$N=16384,r=8,p=1$940dac78e1e0925412f00d74a3973fc0$ceb380e8efee43e7c4830406bac4b0875ba74fe955b615fbfc2a4d1e000a2ac1caefdbc325f07857a7f3bc784c0b69c58b6c525116709cadfd4f16d0d6e41497',
   'scrypt', 1, 1, 'ACTIVE'),
  (2, '王强', '王强', '王秀英', '', 'GRID_WORKER', '10000000007',
   'scrypt$N=16384,r=8,p=1$661fa27d20567eccaf30f097608cffad$ca47797e7dd03847d56dc7d614a256aa01c041eb623184047166038a423194a6fdec07d202207f6ca762d72ec5ea9cd9e7545ee52f0a70abe6a57612f596c29a',
   'scrypt', 1, 1, 'ACTIVE'),
  (3, '王志刚', '王志刚', '王秀英', '', 'KINSMAN', '10000000003',
   'scrypt$N=16384,r=8,p=1$4fc4044dba6b07225e38267d6824a168$bbab0d71853e75e0e01e37e5de7f12e361ed9d6b456ebf34e366141ac40bff8f92b941a04a0f2bc4a9f8294f18e677d577c48d30284cbc38fdb80f5532e71f9e',
   'scrypt', 1, 1, 'ACTIVE'),
  (4, '张丽', '张丽', '王秀英', '', 'KINSMAN', '10000000006',
   'scrypt$N=16384,r=8,p=1$0c899fcccebfdeb76bf706b27b0cfb1a$76b0f56c81fbe4635faed6eebc43fbba42284c148b60930c6332b9b3a64d18e960f9013a333109c96e66c7724d21f6b5468878f6aba3b8b2f6731b979bd4ecdb',
   'scrypt', 1, 1, 'ACTIVE'),
  (5, '刘建国', '刘建国', '王秀英', '', 'PROPERTY', '10000000002',
   'scrypt$N=16384,r=8,p=1$c548c534c8bc4287494e891cbff1a692$ca19e60675031c693ae4629fb6f39076a5eaad69fa99ebf31071b07a801ff78fca66dcc37dffe098f9ea770efad61120a220fe80d3d6cee4b0eceb263f579e97',
   'scrypt', 1, 1, 'ACTIVE'),
  (6, '李秀兰', '李秀兰', '王秀英', '', 'OTHER', '10000000001',
   'scrypt$N=16384,r=8,p=1$073fcce3a738d4d6ec3fbdd1dbe0f3db$b1cee24f8ef1c87744292682e4a44865aaeff0d73aa769d024e4cf96170d264a95f304aeb60ac8ca6658d89d555d3ee13e7574d1ab859871a0bfd7fe505b9575',
   'scrypt', 1, 1, 'ACTIVE')
AS new
ON DUPLICATE KEY UPDATE
  real_name = new.real_name, elder_name = new.elder_name, relation = new.relation,
  role_code = new.role_code, password_hash = new.password_hash, password_algo = new.password_algo,
  home_id = new.home_id, is_demo = new.is_demo, status = new.status;

-- -----------------------------------------------------------------------------
-- 第 7 步：紧急联系人（3 位，对齐 seedContacts）
-- -----------------------------------------------------------------------------
INSERT INTO contacts (contact_id, home_id, contact_name, role_label, phone_number, notify_enabled, push_levels, sort_order) VALUES
  (1, 1, '张丽',   '子女 · 监护人', '10000000006', 1, 'ALL', 1),
  (2, 1, '王强',   '社区网格员',    '10000000007', 1, 'HIGH_UP', 2),
  (3, 1, '李明',   '物业值班人员',  '10000000004', 1, 'EMERGENCY_ONLY', 3)
AS new
ON DUPLICATE KEY UPDATE
  contact_name = new.contact_name, role_label = new.role_label,
  phone_number = new.phone_number, notify_enabled = new.notify_enabled,
  push_levels = new.push_levels, sort_order = new.sort_order;

-- -----------------------------------------------------------------------------
-- 第 8 步：8 台传感器（一套，全员共享；device_id 与前端常量一致）
-- -----------------------------------------------------------------------------
INSERT INTO devices
  (device_id, home_id, device_name, room_name, device_kind, online, battery_percent,
   signal_bars, last_report_ms, mains_powered, opened_state, opened_at_ms, cloud_property,
   data_source, cloud_bound, reported_properties, sort_order)
VALUES
  ('dev-gw-01',    1, '星闪网关 · 主控开发板', '客厅',     'GATEWAY',       1, 100, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 60000,  1, 0, 0, 'online',        'HUAWEI_IOTDA', 1, 'shadow_reachable', 1),
  ('dev-pir-01',   1, '红外人体传感器',        '客厅',     'PIR',           1,  86, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 180000, 0, 0, 0, 'motionDetected', 'HUAWEI_IOTDA', 1, 'motionDetected(timestamp)', 2),
  ('dev-door-01',  1, '门窗磁传感器',          '入户门',   'DOOR',          1,  91, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 2760000,0, 0, 0, 'doorOpen',     'HUAWEI_IOTDA', 1, 'doorOpen', 3),
  ('dev-th-01',    1, '温湿度传感器',          '客厅',     'TEMP_HUMIDITY', 1,  78, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 60000,  0, 0, 0, 'temperature',   'HUAWEI_IOTDA', 1, 'temperature,humidity', 4),
  ('dev-sos-01',   1, '紧急求助按钮',          '随身佩戴', 'SOS_BUTTON',    1,  65, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 1560000,0, 0, 0, 'sosHelper',     'HUAWEI_IOTDA', 1, 'sosHelper', 5),
  ('dev-smoke-01', 1, '烟雾传感器',            '厨房',     'SMOKE',         1,  88, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 300000, 0, 0, 0, 'SmokeDetected', 'HUAWEI_IOTDA', 1, 'SmokeDetected,SmokeBattary', 6),
  ('dev-gas-01',   1, '燃气传感器',            '厨房',     'GAS',           1,  83, 3, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 300000, 0, 0, 0, 'gasDetected',   'HUAWEI_IOTDA', 1, 'gasDetected', 7),
  ('dev-siren-01', 1, '声光报警器',            '客厅',     'SIREN',         1, 100, 4, ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 120000, 1, 0, 0, 'gasAlarm',     'HUAWEI_IOTDA', 1, 'gasAlarm', 8)
AS new
ON DUPLICATE KEY UPDATE
  device_name = new.device_name, room_name = new.room_name, device_kind = new.device_kind,
  last_report_ms = new.last_report_ms, mains_powered = new.mains_powered,
  cloud_property = new.cloud_property, data_source = new.data_source,
  cloud_bound = new.cloud_bound, reported_properties = new.reported_properties,
  sort_order = new.sort_order;

-- -----------------------------------------------------------------------------
-- 第 9 步：预警规则（阈值集中配置）
-- -----------------------------------------------------------------------------
INSERT INTO alert_rules
  (rule_id, rule_name, alert_kind, alert_level, metric, operator, threshold, duration_minutes, cooldown_seconds, enabled)
VALUES
  ('R-TEMP-HIGH',  '室内温度过高', 'TEMP_ABNORMAL',     'HIGH',      'temperature',       'GT',   32.00, NULL, 480, 1),
  ('R-TEMP-LOW',   '室内温度过低', 'TEMP_ABNORMAL',     'HIGH',      'temperature',       'LT',   10.00, NULL, 480, 1),
  ('R-HUM-HIGH',   '室内湿度过高', 'HUMIDITY_ABNORMAL', 'MEDIUM',    'humidity',          'GT',   80.00, NULL, 480, 1),
  ('R-HUM-LOW',    '室内湿度过低', 'HUMIDITY_ABNORMAL', 'MEDIUM',    'humidity',          'LT',   30.00, NULL, 480, 1),
  ('R-NO-ACT',     '长时间无活动', 'NO_ACTIVITY',       'HIGH',      'no_activity_minutes','GT',  30.00,   30, 480, 1),
  ('R-SMOKE',      '烟雾报警',     'SMOKE_DETECTED',    'EMERGENCY', 'smoke',             'BOOL',  1.00, NULL, 480, 1),
  ('R-GAS',        '燃气泄漏',     'GAS_LEAK',          'EMERGENCY', 'gas',               'BOOL',  1.00, NULL, 480, 1),
  ('R-NIGHT-DOOR', '夜间门窗未关', 'DOOR_ABNORMAL_OPEN','MEDIUM',    'night_door_minutes','GT',    5.00,    5, 480, 1)
AS new
ON DUPLICATE KEY UPDATE
  rule_name = new.rule_name, alert_kind = new.alert_kind, alert_level = new.alert_level,
  metric = new.metric, operator = new.operator, threshold = new.threshold,
  duration_minutes = new.duration_minutes, cooldown_seconds = new.cooldown_seconds, enabled = new.enabled;

-- -----------------------------------------------------------------------------
-- 第 10 步：社区种子帖（5 条，对齐 seedCommunityPosts）
-- -----------------------------------------------------------------------------
DELETE FROM community_posts WHERE post_id IN ('CP-001','CP-002','CP-003','CP-004','CP-005');

INSERT INTO community_posts
  (post_id, author_user_id, author_name, author_role_label, topic_kind, content, publish_ms, like_count, status)
VALUES
  ('CP-001', NULL, '王敏', '社区网格员', 'notice',
   '本周六上午9点，社区活动中心有免费健康讲座和血压测量，欢迎家中老人参加，子女可在评论区留言代为报名。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 2*3600*1000, 18, 'PUBLISHED'),
  ('CP-002', NULL, '刘建国', '邻居 · 3号楼', 'share',
   '我爸一开始也排斥装这些设备，后来跟他说这能帮他记录每天在家散步的次数，现在天天主动看数据。关键是耐心沟通，别硬来。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 5*3600*1000, 26, 'PUBLISHED'),
  ('CP-003', NULL, '陈阿姨', '邻居 · 5号楼', 'help',
   '请问门窗传感器灵敏吗？老人半夜总起夜，担心一开门就触发预警，反而吓到她。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 26*3600*1000, 6, 'PUBLISHED'),
  ('CP-004', NULL, '李师傅', '物业 · 维修班', 'notice',
   '温馨提示：3号楼燃气管道例行检修，明天上午8点至12点暂停供气，请提醒家中老人暂停使用燃气灶具。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 50*3600*1000, 12, 'PUBLISHED'),
  ('CP-005', 4, '张丽', '子女 · 监护人', 'share',
   '用了两周，最大的感受是心里踏实了。上周妈妈活动量突然下降，我马上打电话回去，原来是感冒在家躺着。早发现真的太重要。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 73*3600*1000, 35, 'PUBLISHED');

-- -----------------------------------------------------------------------------
-- 第 11 步：帖子评论（4 条）
-- -----------------------------------------------------------------------------
INSERT INTO community_comments (comment_id, post_id, author_user_id, author_name, content, created_ms) VALUES
  ('PC-0011', 'CP-001', 6, '李秀兰', '已帮我妈报名，谢谢王姐提醒！',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 1*3600*1000),
  ('PC-0021', 'CP-002', 4, '张丽', '说得对，我也准备这么跟我妈说。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 4*3600*1000),
  ('PC-0031', 'CP-003', 4, '张丽', '可以设置夜间免打扰时段的，日常开关门不会预警，只有长时间敞开才会提醒，放心~',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 25*3600*1000)
ON DUPLICATE KEY UPDATE content = VALUES(content), author_name = VALUES(author_name);

-- -----------------------------------------------------------------------------
-- 第 12 步：历史活动统计（30 天，与前端 seedHistoryCounts 同公式）
-- -----------------------------------------------------------------------------
DELETE FROM activity_daily WHERE home_id = 1;
INSERT INTO activity_daily (home_id, activity_date, activity_count)
SELECT 1,
       DATE_SUB(CURDATE(), INTERVAL d DAY),
       CASE
         WHEN d >= 15 THEN 46 + (d * 29) % 11
         WHEN d >= 8  THEN ELT(15 - d, 55, 53, 56, 50, 52, 54, 51)
         ELSE ELT(8 - d, 42, 44, 40, 43, 39, 41, 46)
       END
FROM (
  SELECT a.n + b.n * 10 AS d
  FROM (SELECT 0 n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
        UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) a
  CROSS JOIN (SELECT 0 n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
        UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
) seq
WHERE d BETWEEN 1 AND 30;

-- 今天：37 次（前端 24 小时 pattern 之和）
INSERT INTO activity_daily (home_id, activity_date, activity_count)
VALUES (1, CURDATE(), 37)
AS new ON DUPLICATE KEY UPDATE activity_count = new.activity_count;

-- -----------------------------------------------------------------------------
-- 第 13 步：今日 24 小时活动分布（pattern 合计 37）
-- -----------------------------------------------------------------------------
DELETE FROM activity_hourly WHERE home_id = 1 AND activity_date = CURDATE();
INSERT INTO activity_hourly (home_id, activity_date, hour_index, activity_count)
SELECT 1, CURDATE(), h,
       CASE h
         WHEN 0 THEN 0 WHEN 1 THEN 0 WHEN 2 THEN 0 WHEN 3 THEN 0 WHEN 4 THEN 0 WHEN 5 THEN 0
         WHEN 6 THEN 2 WHEN 7 THEN 2 WHEN 8 THEN 3 WHEN 9 THEN 3 WHEN 10 THEN 3 WHEN 11 THEN 3
         WHEN 12 THEN 2 WHEN 13 THEN 2 WHEN 14 THEN 3 WHEN 15 THEN 2 WHEN 16 THEN 3 WHEN 17 THEN 3
         WHEN 18 THEN 2 WHEN 19 THEN 2 WHEN 20 THEN 1 WHEN 21 THEN 1 WHEN 22 THEN 0 WHEN 23 THEN 0
       END
FROM (
  SELECT 0 h UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
  UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
  UNION ALL SELECT 10 UNION ALL SELECT 11 UNION ALL SELECT 12 UNION ALL SELECT 13 UNION ALL SELECT 14
  UNION ALL SELECT 15 UNION ALL SELECT 16 UNION ALL SELECT 17 UNION ALL SELECT 18 UNION ALL SELECT 19
  UNION ALL SELECT 20 UNION ALL SELECT 21 UNION ALL SELECT 22 UNION ALL SELECT 23
) hours;

-- -----------------------------------------------------------------------------
-- 第 14 步：今日门窗事件（3 条）
-- -----------------------------------------------------------------------------
DELETE FROM door_events WHERE home_id = 1;
INSERT INTO door_events (home_id, device_id, door_name, open_state, occur_ms) VALUES
  (1, 'dev-door-01', '入户门', 0, ROUND(UNIX_TIMESTAMP(TIMESTAMP(CURDATE(), '09:44:00'))*1000)),
  (1, 'dev-door-01', '入户门', 1, ROUND(UNIX_TIMESTAMP(TIMESTAMP(CURDATE(), '09:40:00'))*1000)),
  (1, 'dev-door-01', '入户门', 0, ROUND(UNIX_TIMESTAMP(TIMESTAMP(CURDATE(), '08:35:00'))*1000));

-- -----------------------------------------------------------------------------
-- 第 15 步：预警记录（5 条历史已处置 + 2 条待处置）
-- -----------------------------------------------------------------------------
DELETE FROM alerts WHERE alert_id LIKE 'AL-SEED-%' OR alert_id LIKE 'AL-DEMO-SEED-%';

INSERT INTO alerts
  (alert_id, home_id, kind, level, title, detail, occur_ms, status, source,
   handler_user_id, handler_name, handle_ms, handle_result, handle_note)
VALUES
  ('AL-SEED-1', 1, 'SOS_PRESSED', 'EMERGENCY', '老人按下紧急求助按钮，可能遇到突发状况',
   '老人按下随身佩戴的紧急求助按钮主动求助，可能遇到跌倒、突发疾病或其他需要帮助的状况！现场声光报警已触发。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 12*86400*1000, 'HANDLED', 'DEMO',
   4, '张丽', ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 12*86400*1000 + 21*60000,
   '已拨打120并陪同就医', '老人胸闷误以为严重，急诊检查无大碍，已护送回家。'),
  ('AL-SEED-2', 1, 'DOOR_ABNORMAL_OPEN', 'MEDIUM', '老人家门深夜长时间敞开，老人可能有走失等风险',
   '深夜时段老人家门开启超过 5 分钟未关闭，老人可能走失或遭遇其他危险。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 8*86400*1000, 'HANDLED', 'DEMO',
   4, '张丽', ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 8*86400*1000 + 22*60000,
   '已电话联系老人，一切正常（误报）', '老人睡前倒垃圾未关门，已提醒注意。'),
  ('AL-SEED-3', 1, 'NO_ACTIVITY', 'HIGH', '老人长时间没有活动迹象，可能跌倒或突发不适',
   '老人已连续 42 分钟没有活动迹象，疑似跌倒、昏迷或突发不适。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 5*86400*1000, 'HANDLED', 'DEMO',
   4, '张丽', ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 5*86400*1000 + 42*60000,
   '已联系社区网格员上门查看', '网格员上门确认老人午休起床稍晚，身体无异常。'),
  ('AL-SEED-4', 1, 'TEMP_ABNORMAL', 'HIGH', '老人家中温度过高，老人可能中暑',
   '老人家中室温 33.8℃ 超出安全范围，老人可能中暑或身体不适，疑似空调故障。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 3*86400*1000, 'HANDLED', 'DEMO',
   4, '张丽', ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 3*86400*1000 + 52*60000,
   '已联系物业上门处理', '物业师傅上门加氟清洗，空调已恢复正常制冷。'),
  ('AL-SEED-5', 1, 'HUMIDITY_ABNORMAL', 'LOW', '老人家中湿度异常，可能引起老人不适',
   '老人家中湿度 28% 低于舒适下限 30%，空气较为干燥，可能引起老人呼吸道或皮肤不适。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 1*86400*1000, 'HANDLED', 'DEMO',
   4, '张丽', ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 1*86400*1000 + 43*60000,
   '已电话联系老人，一切正常（误报）', '提醒老人开窗通风并用加湿器，湿度已恢复。'),
  ('AL-DEMO-SEED-1', 1, 'DOOR_ABNORMAL_OPEN', 'MEDIUM', '老人家门长时间敞开，老人可能有走失等风险',
   '老人家门已持续开启较长时间未关闭，老人可能走失或遭遇其他危险，请确认老人是否安全在家。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 42*60000, 'PENDING', 'DEMO',
   NULL, '', 0, '', ''),
  ('AL-DEMO-SEED-2', 1, 'SOS_PRESSED', 'EMERGENCY', '老人按下紧急求助按钮，可能遇到突发状况',
   '老人按下随身佩戴的紧急求助按钮主动求助，可能遇到突发状况需要帮助，请立即电话联系确认。',
   ROUND(UNIX_TIMESTAMP(NOW(3))*1000) - 7*60000, 'PENDING', 'DEMO',
   NULL, '', 0, '', '');

-- -----------------------------------------------------------------------------
-- 第 16 步：预警推送对象快照（每条预警推送给 3 位联系人）
-- -----------------------------------------------------------------------------
INSERT INTO alert_push_targets (alert_id, contact_id, contact_name, role_label, delivered)
SELECT a.alert_id, c.contact_id, c.contact_name, c.role_label, 1
FROM alerts a
CROSS JOIN contacts c
WHERE (a.alert_id LIKE 'AL-SEED-%' OR a.alert_id LIKE 'AL-DEMO-SEED-%')
  AND c.home_id = 1
ORDER BY a.alert_id, c.sort_order;

-- -----------------------------------------------------------------------------
-- 第 17 步：预警处置时间线
-- -----------------------------------------------------------------------------
INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
SELECT alert_id, 'CREATED', '系统', CONCAT('触发预警：', title), occur_ms
FROM alerts WHERE alert_id LIKE 'AL-SEED-%' OR alert_id LIKE 'AL-DEMO-SEED-%';

INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
SELECT alert_id, 'PUSHED', '系统', '已推送至 3 位紧急联系人', occur_ms + 2000
FROM alerts WHERE alert_id LIKE 'AL-SEED-%' OR alert_id LIKE 'AL-DEMO-SEED-%';

INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
SELECT alert_id, 'CONFIRMED', handler_name, '已确认预警，开始处置', handle_ms - 120000
FROM alerts WHERE alert_id LIKE 'AL-SEED-%' AND status = 'HANDLED';

INSERT INTO alert_events (alert_id, event_type, actor_name, detail, event_ms)
SELECT alert_id, 'HANDLED', handler_name, CONCAT('处置完成：', handle_result), handle_ms
FROM alerts WHERE alert_id LIKE 'AL-SEED-%' AND status = 'HANDLED';

-- -----------------------------------------------------------------------------
-- 第 18 步：首条真实云端传感器快照（2026-10-21T13:37:53.391Z 实测）
--   后续由后端每 2 秒轮询 IoTDA 持续 upsert sensor_latest / 追加 sensor_readings
-- -----------------------------------------------------------------------------
INSERT INTO sensor_latest
  (home_id, event_time_ms, event_time_text, temperature, humidity, last_activity_ms,
   motion_detected, door_front_opened, door_kitchen_opened, sos_pressed, smoke_alarm,
   gas_alarm, siren_on, battery_percent, online, raw_payload)
VALUES
  (1, 1792589873391, '20261021T133753Z', 28.52, 39.28, 1792589873391,
   1, 0, 0, 0, 0, 0, 0, 100, 1,
   JSON_OBJECT('temperature', 28.52, 'humidity', 39.28, 'gasDetected', FALSE,
               'motionDetected', '2026-10-21T13:37:53.391Z'))
AS new
ON DUPLICATE KEY UPDATE
  event_time_ms = new.event_time_ms, event_time_text = new.event_time_text,
  temperature = new.temperature, humidity = new.humidity, last_activity_ms = new.last_activity_ms,
  raw_payload = new.raw_payload, collected_at = CURRENT_TIMESTAMP(3);

INSERT INTO sensor_readings
  (home_id, source, event_time_ms, event_time_text, temperature, humidity, last_activity_ms,
   motion_detected, door_front_opened, door_kitchen_opened, sos_pressed, smoke_alarm,
   gas_alarm, siren_on, battery_percent, online, changed, raw_payload)
VALUES
  (1, 'HUAWEI_IOTDA', 1792589873391, '20261021T133753Z', 28.52, 39.28, 1792589873391,
   1, 0, 0, 0, 0, 0, 0, 100, 1, 1,
   JSON_OBJECT('temperature', 28.52, 'humidity', 39.28, 'gasDetected', FALSE,
               'motionDetected', '2026-10-21T13:37:53.391Z'));

-- -----------------------------------------------------------------------------
-- 第 19 步：种子结果自检
-- -----------------------------------------------------------------------------
SELECT 'identity_groups' AS item, COUNT(*) AS cnt FROM identity_groups
UNION ALL SELECT 'permissions', COUNT(*) FROM permissions
UNION ALL SELECT 'group_permissions', COUNT(*) FROM identity_group_permissions
UNION ALL SELECT 'users', COUNT(*) FROM users
UNION ALL SELECT 'devices', COUNT(*) FROM devices
UNION ALL SELECT 'contacts', COUNT(*) FROM contacts
UNION ALL SELECT 'community_posts', COUNT(*) FROM community_posts
UNION ALL SELECT 'community_comments', COUNT(*) FROM community_comments
UNION ALL SELECT 'alert_rules', COUNT(*) FROM alert_rules
UNION ALL SELECT 'alerts', COUNT(*) FROM alerts
UNION ALL SELECT 'alert_push_targets', COUNT(*) FROM alert_push_targets
UNION ALL SELECT 'activity_daily', COUNT(*) FROM activity_daily
UNION ALL SELECT 'activity_hourly', COUNT(*) FROM activity_hourly
UNION ALL SELECT 'sensor_readings', COUNT(*) FROM sensor_readings;
