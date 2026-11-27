import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import mysql from 'mysql2/promise';
import config from '../src/config.js';
import { upgradeCareModel } from '../src/migrations.js';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

async function runSqlFile(connection, relativePath) {
  const file = path.join(ROOT, relativePath);
  const sql = await fs.readFile(file, 'utf8');
  console.log(`[migrate] 执行 ${relativePath}（${sql.length} 字符）`);
  await connection.query(sql);
}

// 传感器真实数据来源字段（兼容已存在的 devices 表）
async function ensureSensorSourceColumns(connection) {
  const [columns] = await connection.query(
    `SELECT COLUMN_NAME FROM information_schema.COLUMNS
      WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'devices'`,
    [config.db.database]
  );
  const names = columns.map((row) => row.COLUMN_NAME);
  if (!names.includes('data_source')) {
    await connection.query(
      `ALTER TABLE devices ADD COLUMN data_source VARCHAR(24) NOT NULL DEFAULT 'SEED'
        COMMENT '数据来源：HUAWEI_IOTDA/SEED' AFTER cloud_property`
    );
  }
  if (!names.includes('cloud_bound')) {
    await connection.query(
      `ALTER TABLE devices ADD COLUMN cloud_bound TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '是否由华为云影子实际上报' AFTER data_source`
    );
  }
  if (!names.includes('reported_properties')) {
    await connection.query(
      `ALTER TABLE devices ADD COLUMN reported_properties VARCHAR(200) NOT NULL DEFAULT ''
        COMMENT '当前实际收到的云属性' AFTER cloud_bound`
    );
  }
  console.log('[migrate] 传感器来源字段已就绪');
}

// 华为云影子新增属性：doorOpen / sosHelper；兼容旧库里的 door_front / sos
async function ensureDeviceCloudProperties(connection) {
  await connection.query(
    `UPDATE devices SET cloud_property = 'doorOpen'
      WHERE device_id = 'dev-door-01' AND cloud_property = 'door_front'`
  );
  await connection.query(
    `UPDATE devices SET cloud_property = 'sosHelper'
      WHERE device_id = 'dev-sos-01' AND cloud_property = 'sos'`
  );
  await connection.query(
    `UPDATE devices SET cloud_property = 'gasAlarm'
      WHERE device_id = 'dev-siren-01' AND cloud_property = 'siren'`
  );
  console.log('[migrate] 设备云属性映射已更新：doorOpen / sosHelper / gasAlarm');
}

const connection = await mysql.createConnection({
  host: config.db.host,
  port: config.db.port,
  user: config.db.user,
  password: config.db.password,
  database: config.db.database,
  multipleStatements: true,
  charset: 'utf8mb4',
  timezone: '+08:00'
});

try {
  await runSqlFile(connection, 'db/01_schema.sql');
  await ensureSensorSourceColumns(connection);
  await ensureDeviceCloudProperties(connection);
  if (process.argv.includes('--seed')) {
    const [existing]=await connection.query('SELECT COUNT(*) AS count FROM users');
    if(Number(existing[0].count)>0)throw new Error('已有账号，禁止覆盖演示种子；使用增量迁移');
    await runSqlFile(connection, 'db/02_seed.sql');
  }
  await upgradeCareModel(connection);
  const [tables] = await connection.query(
    `SELECT TABLE_NAME, TABLE_TYPE FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = ? ORDER BY TABLE_TYPE, TABLE_NAME`,
    [config.db.database]
  );
  const baseTables = tables.filter((row) => row.TABLE_TYPE === 'BASE TABLE').length;
  const views = tables.filter((row) => row.TABLE_TYPE === 'VIEW').length;
  console.log(`[migrate] 完成：${baseTables} 张表 / ${views} 个视图`);
} finally {
  await connection.end();
}
