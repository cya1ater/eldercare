import mysql from 'mysql2/promise';
import config from './config.js';

export const pool = mysql.createPool({
  host: config.db.host,
  port: config.db.port,
  user: config.db.user,
  password: config.db.password,
  database: config.db.database,
  waitForConnections: true,
  connectionLimit: config.db.connectionLimit,
  queueLimit: 0,
  charset: 'utf8mb4',
  timezone: '+08:00',
  decimalNumbers: true,
  supportBigNumbers: true,
  bigNumberStrings: false,
  enableKeepAlive: true
});

export async function query(sql, params = []) {
  const [rows] = await pool.query(sql, params);
  return rows;
}

export async function queryOne(sql, params = []) {
  const rows = await query(sql, params);
  return rows.length > 0 ? rows[0] : null;
}

export async function execute(sql, params = []) {
  const [result] = await pool.execute(sql, params);
  return result;
}

export async function withTransaction(handler) {
  const connection = await pool.getConnection();
  try {
    await connection.beginTransaction();
    const result = await handler(connection);
    await connection.commit();
    return result;
  } catch (error) {
    try {
      await connection.rollback();
    } catch {
      // rollback 失败不覆盖原始错误
    }
    throw error;
  } finally {
    connection.release();
  }
}

export async function ping() {
  const row = await queryOne('SELECT 1 AS ok, VERSION() AS version, NOW(3) AS now');
  return row;
}

export async function closePool() {
  await pool.end();
}
