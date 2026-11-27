-- =============================================================================
-- 独居老人居家安全监测系统 · 后端数据库 Schema
-- 数据库：eldercare_db（MySQL 8.4.13 / InnoDB / utf8mb4）
-- 设计原则：
--   1. 与 HarmonyOS 前端模型逐字段对齐（时间统一保留 epoch 毫秒 BIGINT）。
--   2. 身份组采用"字典表 + 权限表 + 关联表"，注册时按用户选择自动匹配权限。
--   3. 账号关联老人档案，传感器归属居所；共享同一居所的老人共用环境设备。
--   4. 传感器数据双落点：本地 JSONL（文件）+ MySQL 明细表 + 最新态表。
-- 执行顺序即依赖顺序，全部使用 CREATE TABLE IF NOT EXISTS，可重复执行。
-- =============================================================================

SET NAMES utf8mb4;
SET time_zone = '+08:00';

-- -----------------------------------------------------------------------------
-- 第 1 步：身份组字典（前端 RoleKind / ROLE_DEFINITIONS）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS identity_groups (
  role_code     VARCHAR(20)  NOT NULL COMMENT '身份组编码：GRID_WORKER/KINSMAN/PROPERTY/OTHER',
  role_label    VARCHAR(32)  NOT NULL COMMENT '身份组中文名：社区网格员/亲属/物业/其他',
  role_desc     VARCHAR(100) NOT NULL COMMENT '身份组说明（注册页下拉副标题）',
  role_color    CHAR(7)      NOT NULL DEFAULT '#0A59F7' COMMENT '主题色',
  role_chip_bg  CHAR(7)      NOT NULL DEFAULT '#E8F0FE' COMMENT '标签底色',
  sort_order    TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '注册页展示顺序',
  enabled       TINYINT(1)   NOT NULL DEFAULT 1 COMMENT '是否可选',
  created_at    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (role_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='身份组字典（注册时选择，决定权限集）';

-- -----------------------------------------------------------------------------
-- 第 2 步：权限点字典（前端 RolePermission）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS permissions (
  permission_code VARCHAR(32) NOT NULL COMMENT '权限编码',
  permission_name VARCHAR(64) NOT NULL COMMENT '权限中文名',
  description     VARCHAR(200) NULL,
  PRIMARY KEY (permission_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='权限点字典';

-- -----------------------------------------------------------------------------
-- 第 3 步：身份组-权限关联（注册后自动匹配到该身份组的权限集）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS identity_group_permissions (
  role_code       VARCHAR(20) NOT NULL,
  permission_code VARCHAR(32) NOT NULL,
  PRIMARY KEY (role_code, permission_code),
  CONSTRAINT fk_igp_role FOREIGN KEY (role_code)
    REFERENCES identity_groups (role_code) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_igp_permission FOREIGN KEY (permission_code)
    REFERENCES permissions (permission_code) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='身份组权限矩阵';

-- -----------------------------------------------------------------------------
-- 第 4 步：居所（多居所模型，数据按账号档案对应的居所隔离）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS homes (
  home_id       BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  home_code     VARCHAR(32)  NOT NULL COMMENT '居所编码',
  home_name     VARCHAR(100) NOT NULL COMMENT '居所名称',
  address       VARCHAR(200) NOT NULL DEFAULT '' COMMENT '详细地址',
  iot_device_id VARCHAR(128) NOT NULL DEFAULT '' COMMENT '华为云 IoTDA 设备ID',
  iot_service_id VARCHAR(64) NOT NULL DEFAULT 'elder_care' COMMENT 'IoTDA 服务ID',
  timezone      VARCHAR(64)  NOT NULL DEFAULT 'Asia/Shanghai',
  created_at    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (home_id),
  UNIQUE KEY uk_homes_code (home_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='居所（共享传感器集合的归属单元）';

-- -----------------------------------------------------------------------------
-- 第 5 步：老人档案（与前端 elderName / elderAge / elderAddress 对齐）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS elders (
  elder_id    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  home_id     BIGINT UNSIGNED NOT NULL,
  elder_name  VARCHAR(50)  NOT NULL,
  elder_age   TINYINT UNSIGNED NULL,
  gender      VARCHAR(10)  NOT NULL DEFAULT '',
  address     VARCHAR(200) NOT NULL DEFAULT '',
  created_at  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (elder_id),
  KEY idx_elders_home (home_id),
  CONSTRAINT fk_elders_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='老人档案';

-- -----------------------------------------------------------------------------
-- 第 6 步：账号（注册页 9 字段 + 身份组外键 + 共享 home 绑定）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
  user_id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  account_name   VARCHAR(20)  NOT NULL COMMENT '登录账户名（4-20位，唯一）',
  real_name      VARCHAR(50)  NOT NULL COMMENT '真实姓名',
  elder_name     VARCHAR(50)  NOT NULL DEFAULT '' COMMENT '注册时填写的被监护人姓名',
  relation       VARCHAR(32)  NOT NULL DEFAULT '' COMMENT '与老人的关系（汉字/中文标点）',
  role_code      VARCHAR(20)  NOT NULL COMMENT '注册时选择的身份组',
  phone_number   VARCHAR(20)  NOT NULL COMMENT '手机号（唯一登录标识）',
  password_hash  VARCHAR(255) NOT NULL COMMENT 'scrypt 哈希，不存明文',
  password_algo  VARCHAR(20)  NOT NULL DEFAULT 'scrypt' COMMENT '哈希算法标识',
  home_id        BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '兼容字段；实际监护归属由elder_id关联档案决定',
  is_demo        TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '是否演示账号',
  status         VARCHAR(16)  NOT NULL DEFAULT 'ACTIVE' COMMENT 'ACTIVE/DISABLED',
  last_login_at  DATETIME(3)  NULL,
  created_at     DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at     DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id),
  UNIQUE KEY uk_users_account_name (account_name),
  UNIQUE KEY uk_users_phone (phone_number),
  KEY idx_users_role (role_code),
  KEY idx_users_home (home_id),
  CONSTRAINT fk_users_role FOREIGN KEY (role_code)
    REFERENCES identity_groups (role_code) ON UPDATE CASCADE,
  CONSTRAINT fk_users_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE,
  CONSTRAINT ck_users_status CHECK (status IN ('ACTIVE','DISABLED'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='注册/演示账号';

-- -----------------------------------------------------------------------------
-- 第 7 步：登录会话（对齐前端 7 天会话有效期；库中只存 token 的 SHA-256）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_sessions (
  session_id  CHAR(36)     NOT NULL,
  user_id     BIGINT UNSIGNED NOT NULL,
  token_hash  CHAR(64)     NOT NULL COMMENT 'SHA-256(token)，不存明文 token',
  issued_at   DATETIME(3)  NOT NULL,
  expires_at  DATETIME(3)  NOT NULL,
  revoked_at  DATETIME(3)  NULL,
  ip          VARCHAR(45)  NOT NULL DEFAULT '',
  user_agent  VARCHAR(255) NOT NULL DEFAULT '',
  PRIMARY KEY (session_id),
  UNIQUE KEY uk_sessions_token (token_hash),
  KEY idx_sessions_user (user_id),
  KEY idx_sessions_expires (expires_at),
  CONSTRAINT fk_sessions_user FOREIGN KEY (user_id)
    REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='登录会话';

-- -----------------------------------------------------------------------------
-- 第 8 步：登录失败审计（对齐前端 5 次失败锁 30 秒）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS login_attempts (
  attempt_id   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  login_key    VARCHAR(64)  NOT NULL COMMENT '登录标识（手机号/admin，小写）',
  success      TINYINT(1)   NOT NULL,
  attempted_at DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (attempt_id),
  KEY idx_attempts_key_time (login_key, attempted_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='登录失败审计（用于锁定策略）';

-- -----------------------------------------------------------------------------
-- 第 9 步：紧急联系人（前端 ContactPerson）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS contacts (
  contact_id     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  home_id        BIGINT UNSIGNED NOT NULL,
  contact_name   VARCHAR(50) NOT NULL,
  role_label     VARCHAR(50) NOT NULL,
  phone_number   VARCHAR(20) NOT NULL,
  notify_enabled TINYINT(1)  NOT NULL DEFAULT 1,
  push_levels    VARCHAR(16) NOT NULL DEFAULT 'ALL' COMMENT '推送范围：ALL/HIGH_UP/EMERGENCY_ONLY',
  sort_order     TINYINT UNSIGNED NOT NULL DEFAULT 0,
  created_at     DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (contact_id),
  UNIQUE KEY uk_contacts_home_phone (home_id, phone_number),
  CONSTRAINT fk_contacts_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='紧急联系人';

-- -----------------------------------------------------------------------------
-- 第 10 步：设备/传感器台账（全员共享 8 台，device_id 与前端常量一致）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS devices (
  device_id       VARCHAR(40) NOT NULL COMMENT '前端设备ID：dev-gw-01 等',
  home_id         BIGINT UNSIGNED NOT NULL,
  device_name     VARCHAR(60) NOT NULL,
  room_name       VARCHAR(30) NOT NULL,
  device_kind     VARCHAR(20) NOT NULL COMMENT 'GATEWAY/PIR/DOOR/TEMP_HUMIDITY/SOS_BUTTON/SMOKE/GAS/SIREN',
  online          TINYINT(1)  NOT NULL DEFAULT 0,
  battery_percent TINYINT UNSIGNED NULL DEFAULT NULL,
  signal_bars     TINYINT UNSIGNED NULL DEFAULT NULL,
  last_report_ms  BIGINT UNSIGNED NOT NULL DEFAULT 0,
  mains_powered   TINYINT(1)  NOT NULL DEFAULT 0,
  opened_state    TINYINT(1)  NOT NULL DEFAULT 0,
  opened_at_ms    BIGINT UNSIGNED NOT NULL DEFAULT 0,
  cloud_property  VARCHAR(64) NOT NULL DEFAULT '' COMMENT '对应 IoTDA 属性名',
  data_source     VARCHAR(24) NOT NULL DEFAULT 'SEED' COMMENT '数据来源：HUAWEI_IOTDA/SEED',
  cloud_bound     TINYINT(1)  NOT NULL DEFAULT 0 COMMENT '是否由华为云影子实际上报',
  reported_properties VARCHAR(200) NOT NULL DEFAULT '' COMMENT '当前实际收到的云属性',
  sort_order      TINYINT UNSIGNED NOT NULL DEFAULT 0,
  created_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (device_id),
  KEY idx_devices_home (home_id),
  CONSTRAINT fk_devices_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT ck_devices_kind CHECK (device_kind IN
    ('GATEWAY','PIR','DOOR','TEMP_HUMIDITY','SOS_BUTTON','SMOKE','GAS','SIREN'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='设备/传感器台账（一套传感器，全员共享）';

-- -----------------------------------------------------------------------------
-- 第 11 步：传感器最新态（每个居所 1 行，2 秒轮询 upsert）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS sensor_latest (
  home_id           BIGINT UNSIGNED NOT NULL,
  event_time_ms     BIGINT UNSIGNED NOT NULL DEFAULT 0,
  event_time_text   VARCHAR(24) NOT NULL DEFAULT '',
  temperature       DECIMAL(5,2) NULL,
  humidity          DECIMAL(5,2) NULL,
  last_activity_ms  BIGINT UNSIGNED NULL,
  motion_detected   TINYINT(1) NULL,
  door_front_opened TINYINT(1) NULL,
  door_kitchen_opened TINYINT(1) NULL,
  sos_pressed       TINYINT(1) NULL,
  smoke_alarm       TINYINT(1) NULL,
  gas_alarm         TINYINT(1) NULL,
  siren_on          TINYINT(1) NULL,
  battery_percent   TINYINT UNSIGNED NULL,
  online            TINYINT(1) NULL,
  raw_payload       JSON NULL,
  collected_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (home_id),
  CONSTRAINT fk_latest_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='传感器最新快照（每居所一行）';

-- -----------------------------------------------------------------------------
-- 第 12 步：传感器历史明细（华为云影子 -> 本地 JSONL + 本表）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS sensor_readings (
  reading_id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  home_id           BIGINT UNSIGNED NOT NULL,
  source            VARCHAR(24) NOT NULL DEFAULT 'HUAWEI_IOTDA',
  event_time_ms     BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '云端 event_time',
  event_time_text   VARCHAR(24) NOT NULL DEFAULT '',
  temperature       DECIMAL(5,2) NULL,
  humidity          DECIMAL(5,2) NULL,
  last_activity_ms  BIGINT UNSIGNED NULL,
  motion_detected   TINYINT(1) NULL,
  door_front_opened TINYINT(1) NULL,
  door_kitchen_opened TINYINT(1) NULL,
  sos_pressed       TINYINT(1) NULL,
  smoke_alarm       TINYINT(1) NULL,
  gas_alarm         TINYINT(1) NULL,
  siren_on          TINYINT(1) NULL,
  battery_percent   TINYINT UNSIGNED NULL,
  online            TINYINT(1) NULL,
  changed           TINYINT(1) NOT NULL DEFAULT 1 COMMENT '与上一条相比是否变化',
  raw_payload       JSON NULL,
  collected_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (reading_id),
  KEY idx_readings_home_time (home_id, event_time_ms),
  KEY idx_readings_collected (collected_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='传感器历史数据（云端拉取后落库）';

-- -----------------------------------------------------------------------------
-- 第 13 步：预警规则（阈值可配置，替代前端硬编码）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS alert_rules (
  rule_id          VARCHAR(40) NOT NULL,
  rule_name        VARCHAR(100) NOT NULL,
  alert_kind       VARCHAR(32) NOT NULL,
  alert_level      VARCHAR(16) NOT NULL,
  metric           VARCHAR(32) NOT NULL COMMENT 'temperature/humidity/no_activity_minutes/smoke/gas/night_door_minutes',
  operator         VARCHAR(8)  NOT NULL COMMENT 'GT/GTE/LT/LTE/EQ/BOOL',
  threshold        DECIMAL(8,2) NULL,
  duration_minutes INT UNSIGNED NULL,
  cooldown_seconds INT UNSIGNED NOT NULL DEFAULT 480,
  enabled          TINYINT(1)  NOT NULL DEFAULT 1,
  created_at       DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (rule_id),
  KEY idx_rules_enabled (enabled)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='预警阈值规则';

-- -----------------------------------------------------------------------------
-- 第 14 步：预警记录（前端 AlertRecord）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS alerts (
  alert_id        VARCHAR(64) NOT NULL COMMENT 'AL-xxxx',
  home_id         BIGINT UNSIGNED NOT NULL,
  kind            VARCHAR(32) NOT NULL,
  level           VARCHAR(16) NOT NULL,
  title           VARCHAR(100) NOT NULL,
  detail          VARCHAR(500) NOT NULL DEFAULT '',
  occur_ms        BIGINT UNSIGNED NOT NULL,
  status          VARCHAR(16) NOT NULL DEFAULT 'PENDING',
  source          VARCHAR(24) NOT NULL DEFAULT 'HUAWEI_IOTDA',
  rule_id         VARCHAR(40) NULL,
  reading_id      BIGINT UNSIGNED NULL COMMENT '触发该告警的传感器明细',
  handler_user_id BIGINT UNSIGNED NULL,
  handler_name    VARCHAR(50) NOT NULL DEFAULT '',
  handle_ms       BIGINT UNSIGNED NOT NULL DEFAULT 0,
  handle_result   VARCHAR(200) NOT NULL DEFAULT '',
  handle_note     VARCHAR(500) NOT NULL DEFAULT '',
  created_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (alert_id),
  KEY idx_alerts_status_time (status, occur_ms),
  KEY idx_alerts_home_status (home_id, status),
  KEY idx_alerts_kind_time (kind, occur_ms),
  CONSTRAINT fk_alerts_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE,
  CONSTRAINT fk_alerts_handler FOREIGN KEY (handler_user_id)
    REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT ck_alerts_status CHECK (status IN ('PENDING','CONFIRMED','HANDLED')),
  CONSTRAINT ck_alerts_level CHECK (level IN ('EMERGENCY','HIGH','MEDIUM','LOW')),
  CONSTRAINT ck_alerts_kind CHECK (kind IN
    ('NO_ACTIVITY','TEMP_ABNORMAL','HUMIDITY_ABNORMAL','SMOKE_DETECTED','GAS_LEAK','SOS_PRESSED','DOOR_ABNORMAL_OPEN'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='预警记录';

-- -----------------------------------------------------------------------------
-- 第 15 步：预警推送对象快照（前端 PushTargetRecord）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS alert_push_targets (
  target_id    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  alert_id     VARCHAR(64) NOT NULL,
  contact_id   BIGINT UNSIGNED NULL,
  contact_name VARCHAR(50) NOT NULL,
  role_label   VARCHAR(50) NOT NULL DEFAULT '',
  delivered    TINYINT(1)  NOT NULL DEFAULT 1,
  created_at   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (target_id),
  KEY idx_push_alert (alert_id),
  CONSTRAINT fk_push_alert FOREIGN KEY (alert_id)
    REFERENCES alerts (alert_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_push_contact FOREIGN KEY (contact_id)
    REFERENCES contacts (contact_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='预警推送对象';

-- -----------------------------------------------------------------------------
-- 第 16 步：预警处置时间线（前端详情页 timeline）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS alert_events (
  event_id   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  alert_id   VARCHAR(64) NOT NULL,
  event_type VARCHAR(16) NOT NULL COMMENT 'CREATED/PUSHED/CONFIRMED/HANDLED/DISARMED/NOTE',
  actor_name VARCHAR(50) NOT NULL DEFAULT '',
  detail     VARCHAR(500) NOT NULL DEFAULT '',
  event_ms   BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (event_id),
  KEY idx_events_alert (alert_id, event_ms),
  CONSTRAINT fk_events_alert FOREIGN KEY (alert_id)
    REFERENCES alerts (alert_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='预警处置时间线';

-- -----------------------------------------------------------------------------
-- 第 16.5 步：账号通知（按联系人手机号匹配注册账号，驱动 App 系统通知）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_notifications (
  notification_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id         BIGINT UNSIGNED NOT NULL,
  alert_id        VARCHAR(64) NOT NULL,
  kind            VARCHAR(24) NOT NULL DEFAULT '',
  level           VARCHAR(24) NOT NULL DEFAULT '',
  title           VARCHAR(120) NOT NULL,
  detail          VARCHAR(500) NOT NULL DEFAULT '',
  occur_ms        BIGINT UNSIGNED NOT NULL DEFAULT 0,
  read_ms         BIGINT UNSIGNED NULL,
  created_ms      BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (notification_id),
  KEY idx_notif_user_unread (user_id, read_ms, notification_id),
  KEY idx_notif_alert (alert_id),
  CONSTRAINT fk_notif_user FOREIGN KEY (user_id)
    REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_notif_alert FOREIGN KEY (alert_id)
    REFERENCES alerts (alert_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='账号通知（真实推送：预警触发时按联系人手机号匹配账号落库）';

-- -----------------------------------------------------------------------------
-- 第 17 步：社区帖子（前端 CommunityPost）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS community_posts (
  post_id          VARCHAR(64) NOT NULL,
  author_user_id   BIGINT UNSIGNED NULL,
  author_name      VARCHAR(50) NOT NULL,
  author_role_label VARCHAR(50) NOT NULL DEFAULT '',
  topic_kind       VARCHAR(12) NOT NULL COMMENT 'share/help/notice',
  content          TEXT NOT NULL,
  publish_ms       BIGINT UNSIGNED NOT NULL,
  like_count       INT UNSIGNED NOT NULL DEFAULT 0,
  status           VARCHAR(12) NOT NULL DEFAULT 'PUBLISHED',
  created_at       DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at       DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (post_id),
  KEY idx_posts_topic_time (topic_kind, publish_ms),
  KEY idx_posts_author (author_user_id),
  CONSTRAINT fk_posts_author FOREIGN KEY (author_user_id)
    REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT ck_posts_topic CHECK (topic_kind IN ('share','help','notice')),
  CONSTRAINT ck_posts_status CHECK (status IN ('PUBLISHED','HIDDEN','DELETED'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='社区帖子';

-- -----------------------------------------------------------------------------
-- 第 18 步：帖子评论（前端 PostComment）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS community_comments (
  comment_id     VARCHAR(64) NOT NULL,
  post_id        VARCHAR(64) NOT NULL,
  author_user_id BIGINT UNSIGNED NULL,
  author_name    VARCHAR(50) NOT NULL,
  content        VARCHAR(500) NOT NULL,
  created_ms     BIGINT UNSIGNED NOT NULL,
  status         VARCHAR(12) NOT NULL DEFAULT 'PUBLISHED',
  PRIMARY KEY (comment_id),
  KEY idx_comments_post (post_id, created_ms),
  CONSTRAINT fk_comments_post FOREIGN KEY (post_id)
    REFERENCES community_posts (post_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_comments_author FOREIGN KEY (author_user_id)
    REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='社区评论';

-- -----------------------------------------------------------------------------
-- 第 19 步：帖子点赞（每账号每帖唯一，用于 likedByMe）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS community_likes (
  post_id    VARCHAR(64) NOT NULL,
  user_id    BIGINT UNSIGNED NOT NULL,
  created_ms BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (post_id, user_id),
  KEY idx_likes_user (user_id),
  CONSTRAINT fk_likes_post FOREIGN KEY (post_id)
    REFERENCES community_posts (post_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_likes_user FOREIGN KEY (user_id)
    REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='社区点赞';

-- -----------------------------------------------------------------------------
-- 第 20 步：每日活动统计（统计页周报/月报/趋势）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS activity_daily (
  home_id        BIGINT UNSIGNED NOT NULL,
  activity_date  DATE NOT NULL,
  activity_count INT UNSIGNED NOT NULL DEFAULT 0,
  updated_at     DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (home_id, activity_date),
  CONSTRAINT fk_act_daily_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='每日人体活动次数';

-- -----------------------------------------------------------------------------
-- 第 21 步：24 小时活动分布
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS activity_hourly (
  home_id        BIGINT UNSIGNED NOT NULL,
  activity_date  DATE NOT NULL,
  hour_index     TINYINT UNSIGNED NOT NULL COMMENT '0-23',
  activity_count INT UNSIGNED NOT NULL DEFAULT 0,
  updated_at     DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (home_id, activity_date, hour_index),
  CONSTRAINT fk_act_hourly_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT ck_hour_range CHECK (hour_index BETWEEN 0 AND 23)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='每小时人体活动次数';

-- -----------------------------------------------------------------------------
-- 第 22 步：门窗事件（前端 DoorEventRecord）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS door_events (
  event_id   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  home_id    BIGINT UNSIGNED NOT NULL,
  device_id  VARCHAR(40) NOT NULL,
  door_name  VARCHAR(80) NOT NULL,
  open_state TINYINT(1)  NOT NULL,
  occur_ms   BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (event_id),
  KEY idx_door_home_time (home_id, occur_ms),
  CONSTRAINT fk_door_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_door_device FOREIGN KEY (device_id)
    REFERENCES devices (device_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='门窗开合事件';

-- -----------------------------------------------------------------------------
-- 第 23 步：IoTDA 轮询日志（每次 2 秒轮询都留痕，便于排障）
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS iot_poll_log (
  poll_id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  home_id        BIGINT UNSIGNED NOT NULL,
  polled_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  success        TINYINT(1)  NOT NULL,
  http_status    INT NOT NULL DEFAULT 0,
  event_time_text VARCHAR(24) NOT NULL DEFAULT '',
  event_time_ms  BIGINT UNSIGNED NOT NULL DEFAULT 0,
  latency_ms     INT UNSIGNED NOT NULL DEFAULT 0,
  message        VARCHAR(255) NOT NULL DEFAULT '',
  PRIMARY KEY (poll_id),
  KEY idx_poll_time (polled_at),
  KEY idx_poll_home_time (home_id, polled_at),
  CONSTRAINT fk_poll_home FOREIGN KEY (home_id)
    REFERENCES homes (home_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='华为云 IoTDA 轮询日志';

-- -----------------------------------------------------------------------------
-- 第 24 步：便捷视图（统计页与运维查询）
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_alert_overview AS
SELECT
  a.alert_id, a.home_id, a.kind, a.level, a.title, a.status,
  a.occur_ms, a.handler_name, a.handle_ms, a.handle_result,
  (SELECT COUNT(*) FROM alert_push_targets t WHERE t.alert_id = a.alert_id) AS push_target_count
FROM alerts a;

CREATE OR REPLACE VIEW v_sensor_last_24h AS
SELECT home_id,
       COUNT(*) AS reading_count,
       MIN(event_time_ms) AS first_event_ms,
       MAX(event_time_ms) AS last_event_ms,
       MAX(collected_at) AS last_collected_at
FROM sensor_readings
WHERE collected_at >= DATE_SUB(NOW(3), INTERVAL 24 HOUR)
GROUP BY home_id;
