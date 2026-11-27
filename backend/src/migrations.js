import { ROLE_PERMISSIONS } from './policies.js';
import { toDateKey, toHour } from './lib/time.js';

// 增量升级，不执行会覆盖真实数据的演示 seed。
export async function upgradeCareModel(connection) {
  await connection.query(`CREATE TABLE IF NOT EXISTS app_migrations (
    migration_id VARCHAR(80) PRIMARY KEY, applied_at DATETIME(3) DEFAULT CURRENT_TIMESTAMP(3))`);
  const [done] = await connection.query("SELECT migration_id FROM app_migrations WHERE migration_id='20261023-care-access-v1'");
  if (done.length) { await upgradeRoleDescriptions(connection); await restrictDemoAccounts(connection); await upgradeAdminData(connection); await upgradeContactPushLevels(connection); await upgradeDataScope(connection); await upgradeCommunityRoles(connection); return; }
  const [columns] = await connection.query('SHOW COLUMNS FROM users');
  const names = columns.map(x => x.Field);
  if (!names.includes('elder_id')) await connection.query('ALTER TABLE users ADD COLUMN elder_id BIGINT UNSIGNED NULL, ADD CONSTRAINT fk_users_elder FOREIGN KEY (elder_id) REFERENCES elders(elder_id)');
  if (!names.includes('binding_status')) await connection.query("ALTER TABLE users ADD COLUMN binding_status VARCHAR(16) NOT NULL DEFAULT 'PENDING'");
  if (!names.includes('requested_role_code')) await connection.query('ALTER TABLE users ADD COLUMN requested_role_code VARCHAR(20) NULL');
  const [elderColumns] = await connection.query('SHOW COLUMNS FROM elders');
  if (!elderColumns.some(x => x.Field === 'status')) await connection.query("ALTER TABLE elders ADD COLUMN status VARCHAR(16) NOT NULL DEFAULT 'ACTIVE', ADD COLUMN updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)");
  await connection.query('ALTER TABLE devices MODIFY battery_percent TINYINT UNSIGNED NULL DEFAULT NULL, MODIFY signal_bars TINYINT UNSIGNED NULL DEFAULT NULL');
  await connection.query(`CREATE TABLE IF NOT EXISTS admin_audit (
    audit_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, actor_user_id BIGINT UNSIGNED NULL,
    action VARCHAR(60) NOT NULL, target_id BIGINT UNSIGNED NULL, detail JSON NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3))`);
  await connection.query(`CREATE TABLE IF NOT EXISTS activity_events (
    home_id BIGINT UNSIGNED NOT NULL, activity_ms BIGINT UNSIGNED NOT NULL,
    activity_date DATE NOT NULL, hour_index TINYINT UNSIGNED NOT NULL,
    PRIMARY KEY(home_id, activity_ms), KEY idx_activity_date(home_id, activity_date),
    FOREIGN KEY(home_id) REFERENCES homes(home_id))`);
  await connection.query(`INSERT IGNORE INTO identity_groups
    (role_code,role_label,role_desc,role_color,role_chip_bg,sort_order)
    VALUES ('ADMIN','系统管理员','老人档案维护与账号授权','#2F7A5C','#E3EFE8',0)`);
  const permissions = {
    VIEW_COMMUNITY: '查看社区', MANAGE_CONTACTS: '管理联系人', MANAGE_ELDERS: '管理老人档案', MANAGE_USERS: '管理账号权限'
  };
  for (const [code, name] of Object.entries(permissions)) {
    await connection.query('INSERT IGNORE INTO permissions(permission_code,permission_name,description) VALUES (?,?,?)',[code,name,name]);
  }
  for (const [role, perms] of Object.entries(ROLE_PERMISSIONS)) {
    await connection.query('DELETE FROM identity_group_permissions WHERE role_code=?',[role]);
    for (const perm of perms) await connection.query('INSERT INTO identity_group_permissions(role_code,permission_code) VALUES (?,?)',[role,perm]);
  }
  // 姓名仅回填候选档案；所有旧账号仍需后台核验。
  await connection.query(`UPDATE users u SET requested_role_code=COALESCE(requested_role_code,role_code),
    elder_id=(SELECT MIN(e.elder_id) FROM elders e WHERE e.home_id=u.home_id AND e.elder_name=u.elder_name
      HAVING COUNT(*)=1)`);
  await connection.query("UPDATE users SET binding_status='PENDING',role_code='OTHER'");
  const [events] = await connection.query('SELECT DISTINCT home_id,last_activity_ms FROM sensor_readings WHERE last_activity_ms>0');
  for (const event of events) {
    const ms=Number(event.last_activity_ms);
    await connection.query('INSERT IGNORE INTO activity_events VALUES (?,?,?,?)',[event.home_id,ms,toDateKey(ms),toHour(ms)]);
  }
  await connection.query("UPDATE devices SET online=0,battery_percent=NULL,signal_bars=NULL,last_report_ms=0,cloud_bound=0,data_source='UNREPORTED',reported_properties=''");
  await connection.query("INSERT INTO admin_audit(action,detail) VALUES ('MIGRATE_CARE_ACCESS',JSON_OBJECT('version','20261023-care-access-v1'))");
  await connection.query("INSERT INTO app_migrations(migration_id) VALUES ('20261023-care-access-v1')");
  await upgradeRoleDescriptions(connection);
  await restrictDemoAccounts(connection);
  await upgradeAdminData(connection);
  await upgradeContactPushLevels(connection);
  await upgradeDataScope(connection);
  await upgradeCommunityRoles(connection);
}

// 数据可见性分级（data-scope）：users.data_scope（FULL/CARE/MINIMAL）+
// elders.primary_guardian_user_id（主监护人，范围变更确认人）+
// scope_requests（范围变更申请，主监护人确认 + 管理员终审双钥匙）+
// access_audit（数据访问审计：拒绝/降级全量留痕）。
// 依据 PIPL 6/13(4)/14/28/29/51：不同身份按「最小必要」原则分级可见家庭数据，
// 敏感个人信息（行踪轨迹/联系方式/居住地址）仅完全范围可见；
// 存量账号按既有身份初始化，后续由管理员在后台调整。
async function upgradeDataScope(c) {
  const id = '20261113-data-scope-v1';
  const [done] = await c.execute('SELECT migration_id FROM app_migrations WHERE migration_id=?', [id]);
  if (done.length) return;
  const [ucols] = await c.query('SHOW COLUMNS FROM users');
  if (!ucols.some(x => x.Field === 'data_scope')) {
    await c.query("ALTER TABLE users ADD COLUMN data_scope VARCHAR(16) NOT NULL DEFAULT 'CARE' COMMENT '家庭数据可见范围：FULL/CARE/MINIMAL' AFTER binding_status");
  }
  const [ecols] = await c.query('SHOW COLUMNS FROM elders');
  if (!ecols.some(x => x.Field === 'primary_guardian_user_id')) {
    await c.query("ALTER TABLE elders ADD COLUMN primary_guardian_user_id BIGINT UNSIGNED NULL COMMENT '主监护人（数据范围变更确认人）' AFTER status");
  }
  await c.query(`CREATE TABLE IF NOT EXISTS scope_requests (
    request_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    home_id BIGINT UNSIGNED NOT NULL,
    current_scope VARCHAR(16) NOT NULL,
    requested_scope VARCHAR(16) NOT NULL,
    reason VARCHAR(500) NOT NULL,
    status VARCHAR(24) NOT NULL DEFAULT 'PENDING',
    guardian_user_id BIGINT UNSIGNED NULL,
    guardian_decided_at DATETIME(3) NULL,
    decided_by BIGINT UNSIGNED NULL,
    decided_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    KEY idx_scope_requests_user(user_id),
    KEY idx_scope_requests_status(status),
    FOREIGN KEY(user_id) REFERENCES users(user_id))`);
  await c.query(`CREATE TABLE IF NOT EXISTS access_audit (
    audit_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    home_id BIGINT UNSIGNED NULL,
    user_id BIGINT UNSIGNED NOT NULL,
    api_path VARCHAR(120) NOT NULL,
    data_scope VARCHAR(16) NOT NULL,
    decision VARCHAR(16) NOT NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    KEY idx_access_audit_user(user_id, created_at),
    KEY idx_access_audit_decision(decision, created_at))`);
  // 存量初始化：主监护人（王秀英→张丽，xuzihao→dasas）
  await c.query('UPDATE elders SET primary_guardian_user_id=4 WHERE elder_id=1 AND primary_guardian_user_id IS NULL');
  await c.query('UPDATE elders SET primary_guardian_user_id=7 WHERE elder_id=2 AND primary_guardian_user_id IS NULL');
  // 存量数据范围：管理员/主监护人家属→FULL；网格员/物业（日常照护协作）→CARE；一般身份→MINIMAL
  const scopeMap = [[1, 'FULL'], [2, 'CARE'], [3, 'FULL'], [4, 'FULL'], [5, 'CARE'], [6, 'MINIMAL'], [7, 'FULL']];
  for (const [uid, scope] of scopeMap) {
    await c.execute('UPDATE users SET data_scope=? WHERE user_id=?', [scope, uid]);
  }
  await c.execute('INSERT INTO app_migrations(migration_id) VALUES (?)', [id]);
}

// 社区身份界定（community-roles）：物业/邻居授予社区互动权（POST_COMMUNITY），
// 落实《“十四五”国家老龄事业发展规划》“物业+养老服务”与基层邻里互助机制；
// users.affiliation 保存注册时的关系界定申报（网格员→网格、物业→公司/服务小区、
// 邻居→小区楼栋），供后台核验身份边界（地缘/合同/行政授权）使用。
async function upgradeCommunityRoles(c) {
  const id = '20261113-community-roles-v1';
  const [done] = await c.execute('SELECT migration_id FROM app_migrations WHERE migration_id=?', [id]);
  if (done.length) return;
  const [ucols] = await c.query('SHOW COLUMNS FROM users');
  if (!ucols.some(x => x.Field === 'affiliation')) {
    await c.query("ALTER TABLE users ADD COLUMN affiliation VARCHAR(120) NOT NULL DEFAULT '' COMMENT '身份界定申报：网格/物业公司/小区楼栋' AFTER relation");
  }
  for (const role of ['PROPERTY', 'OTHER']) {
    await c.execute(
      `INSERT INTO identity_group_permissions(role_code,permission_code)
       SELECT ?, 'POST_COMMUNITY' FROM DUAL
       WHERE NOT EXISTS (SELECT 1 FROM identity_group_permissions WHERE role_code=? AND permission_code='POST_COMMUNITY')`,
      [role, role]);
  }
  await c.query("UPDATE identity_groups SET role_desc='物业服务 · 社区通知与设备查看' WHERE role_code='PROPERTY'");
  await c.query("UPDATE identity_groups SET role_label='邻居/志愿者', role_desc='邻里互助 · 社区参与（数据最小可见）' WHERE role_code='OTHER'");
  await c.execute('INSERT INTO app_migrations(migration_id) VALUES (?)', [id]);
}
async function upgradeContactPushLevels(c) {
  const id = '20261113-contacts-push-levels-v1';
  const [done] = await c.execute('SELECT migration_id FROM app_migrations WHERE migration_id=?', [id]);
  if (done.length) return;
  const [columns] = await c.query('SHOW COLUMNS FROM contacts');
  if (!columns.some(x => x.Field === 'push_levels')) {
    await c.query("ALTER TABLE contacts ADD COLUMN push_levels VARCHAR(16) NOT NULL DEFAULT 'ALL' COMMENT '推送范围：ALL/HIGH_UP/EMERGENCY_ONLY' AFTER notify_enabled");
  }
  await c.execute('INSERT INTO app_migrations(migration_id) VALUES (?)', [id]);
}

async function upgradeAdminData(c){
  const id='20261023-admin-data-v4';
  const [done]=await c.execute('SELECT migration_id FROM app_migrations WHERE migration_id=?',[id]);
  if(done.length)return;
  await c.query(`CREATE TABLE IF NOT EXISTS admin_record_notes (
    note_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,table_name VARCHAR(64) NOT NULL,
    record_key VARCHAR(512) NOT NULL,note_text TEXT NOT NULL,created_by BIGINT UNSIGNED NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    KEY idx_record_notes(table_name,record_key(128)),
    FOREIGN KEY(created_by) REFERENCES users(user_id) ON DELETE SET NULL)`);
  await c.execute('INSERT INTO app_migrations(migration_id) VALUES (?)',[id]);
}

async function restrictDemoAccounts(c) {
  const id='20261023-restrict-demo-v3';
  const [done]=await c.execute('SELECT migration_id FROM app_migrations WHERE migration_id=?',[id]);
  if(done.length)return;
  await c.beginTransaction();
  try {
    const [users]=await c.query('SELECT user_id FROM users WHERE is_demo=1 FOR UPDATE');
    await c.query("UPDATE users SET requested_role_code=COALESCE(requested_role_code,role_code),role_code='OTHER',binding_status='PENDING' WHERE is_demo=1");
    await c.query('UPDATE user_sessions s JOIN users u ON u.user_id=s.user_id SET s.revoked_at=NOW(3) WHERE u.is_demo=1');
    for(const user of users)await c.execute("INSERT INTO admin_audit(action,target_id) VALUES ('RESTRICT_LEGACY_DEMO',?)",[user.user_id]);
    await c.execute('INSERT INTO app_migrations(migration_id) VALUES (?)',[id]);
    await c.commit();
  }catch(error){await c.rollback();throw error;}
}

async function upgradeRoleDescriptions(c) {
  const [done]=await c.query("SELECT migration_id FROM app_migrations WHERE migration_id='20261023-care-descriptions-v2'");
  if(done.length)return;
  await c.query("UPDATE identity_groups SET role_desc='仅查看社区与设备' WHERE role_code='PROPERTY'");
  await c.query("UPDATE identity_groups SET role_desc='社区内容只读访问' WHERE role_code='OTHER'");
  await c.query("INSERT INTO app_migrations(migration_id) VALUES ('20261023-care-descriptions-v2')");
}
