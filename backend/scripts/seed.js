import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import mysql from 'mysql2/promise';
import config from '../src/config.js';
import { upgradeCareModel } from '../src/migrations.js';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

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
  const [existing]=await connection.query('SELECT COUNT(*) AS count FROM users');
  if(Number(existing[0].count)>0)throw new Error('已有账号，禁止重复种子覆盖；使用 migrate');
  const sql = await fs.readFile(path.join(ROOT, 'db/02_seed.sql'), 'utf8');
  console.log('[seed] 写入基础数据...');
  const [result] = await connection.query(sql);
  if (Array.isArray(result)) {
    const last = result[result.length - 1];
    if (Array.isArray(last)) {
      console.table(last);
    }
  }
  await upgradeCareModel(connection);
  console.log('[seed] 完成');
} finally {
  await connection.end();
}
