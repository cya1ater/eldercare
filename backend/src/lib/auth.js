import crypto from 'node:crypto';
import config from '../config.js';
import { execute, query, queryOne } from '../db.js';
import { ApiError } from './errors.js';
import { normalizeScope } from './scope.js';

const SCRYPT_N = 16384;
const SCRYPT_R = 8;
const SCRYPT_P = 1;
const SCRYPT_KEYLEN = 64;

export function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, SCRYPT_KEYLEN, {
    N: SCRYPT_N,
    r: SCRYPT_R,
    p: SCRYPT_P
  });
  return `scrypt$N=${SCRYPT_N},r=${SCRYPT_R},p=${SCRYPT_P}$${salt}$${derived.toString('hex')}`;
}

export function verifyPassword(password, stored) {
  if (typeof stored !== 'string') return false;
  const parts = stored.split('$');
  if (parts.length !== 4 || parts[0] !== 'scrypt') return false;
  const params = {};
  for (const pair of parts[1].split(',')) {
    const [key, value] = pair.split('=');
    params[key] = Number(value);
  }
  const salt = parts[2];
  const expected = Buffer.from(parts[3], 'hex');
  try {
    const derived = crypto.scryptSync(password, salt, expected.length, {
      N: params.N ?? SCRYPT_N,
      r: params.r ?? SCRYPT_R,
      p: params.p ?? SCRYPT_P
    });
    return crypto.timingSafeEqual(derived, expected);
  } catch {
    return false;
  }
}

export function createSessionToken() {
  return crypto.randomBytes(32).toString('hex');
}

export function sha256Hex(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

export function clientIp(req) {
  return String(req.socket?.remoteAddress ?? '').replace('::ffff:', '').slice(0, 45);
}

export function roleLabelWithRelation(roleLabel, relation) {
  if (typeof relation === 'string' && relation.trim().length > 0) {
    return `${roleLabel} · ${relation.trim()}`;
  }
  return roleLabel;
}

export async function permissionsForRole(roleCode) {
  const rows = await query(
    `SELECT p.permission_code
       FROM identity_group_permissions gp
       JOIN permissions p ON p.permission_code = gp.permission_code
      WHERE gp.role_code = ?
      ORDER BY p.permission_code`,
    [roleCode]
  );
  return rows.map((row) => row.permission_code);
}

export async function issueSession(userId, req) {
  const token = createSessionToken();
  const sessionId = crypto.randomUUID();
  const now = new Date();
  const expiresAt = new Date(now.getTime() + config.auth.sessionTtlDays * 86400000);
  await execute(
    `INSERT INTO user_sessions
       (session_id, user_id, token_hash, issued_at, expires_at, ip, user_agent)
     VALUES (?, ?, ?, ?, ?, ?, ?)`,
    [
      sessionId,
      userId,
      sha256Hex(token),
      now,
      expiresAt,
      clientIp(req),
      String(req.headers['user-agent'] ?? '').slice(0, 255)
    ]
  );
  return { token, sessionId, expiresAt: expiresAt.getTime() };
}

export function publicUser(row, permissions) {
  const label = roleLabelWithRelation(row.role_label, row.relation);
  const approved = row.binding_status === 'APPROVED' && row.elder_id && row.profile_status === 'ACTIVE';
  return {
    userId: Number(row.user_id),
    accountName: row.account_name,
    userName: row.real_name,
    phoneNumber: row.phone_number,
    elderName: row.profile_elder_name ?? '',
    requestedElderName: row.elder_name ?? '',
    elderId: row.elder_id ? Number(row.elder_id) : null,
    bindingStatus: approved ? 'APPROVED' : 'PENDING',
    relation: row.relation ?? '',
    roleCode: row.role_code,
    roleLabel: label,
    homeId: approved ? Number(row.profile_home_id) : null,
    dataScope: approved ? normalizeScope(row.data_scope) : null,
    permissions: approved ? permissions : permissions.filter(p => p === 'VIEW_COMMUNITY' || (row.role_code === 'ADMIN' && ['MANAGE_ELDERS','MANAGE_USERS'].includes(p)))
  };
}

async function resolveSession(token) {
  const row = await queryOne(
    `SELECT s.session_id, s.user_id, s.expires_at, s.revoked_at,
            u.account_name, u.real_name, u.elder_name, u.relation, u.phone_number,
            u.role_code, u.home_id, u.status, u.elder_id, u.binding_status, u.data_scope,
            e.elder_name AS profile_elder_name, e.home_id AS profile_home_id, e.status AS profile_status,
            g.role_label,g.enabled AS role_enabled
       FROM user_sessions s
       JOIN users u ON u.user_id = s.user_id
       JOIN identity_groups g ON g.role_code = u.role_code
       LEFT JOIN elders e ON e.elder_id=u.elder_id
      WHERE s.token_hash = ?
      LIMIT 1`,
    [sha256Hex(token)]
  );
  if (row === null) return null;
  if (row.revoked_at !== null) return null;
  if (new Date(row.expires_at).getTime() <= Date.now()) return null;
  if (row.status !== 'ACTIVE') return null;
  if (Number(row.role_enabled)!==1) return null;
  return row;
}

export async function authenticate(req, res, next) {
  try {
    const header = req.headers.authorization ?? '';
    const match = /^Bearer\s+(.+)$/i.exec(header);
    if (!match) {
      throw ApiError.unauthorized('缺少登录令牌，请先登录');
    }
    const row = await resolveSession(match[1].trim());
    if (row === null) {
      throw ApiError.unauthorized('登录状态已失效，请重新登录');
    }
    const permissions = await permissionsForRole(row.role_code);
    req.user = publicUser(row, permissions);
    req.sessionId = row.session_id;
    next();
  } catch (error) {
    next(error);
  }
}

export function requirePermission(permissionCode) {
  return (req, res, next) => {
    if (!req.user) {
      return next(ApiError.unauthorized());
    }
    if (!req.user.permissions.includes(permissionCode)) {
      return next(ApiError.forbidden(`当前身份组（${req.user.roleLabel}）无权执行该操作`));
    }
    return next();
  };
}

export function requireAnyPermission(...codes) {
  return (req,res,next) => req.user && codes.some(p=>req.user.permissions.includes(p))
    ? next() : next(ApiError.forbidden('当前账号无权访问该数据'));
}
export function requireCareScope(req,res,next) {
  if (!req.user || req.user.bindingStatus !== 'APPROVED' || !Number.isSafeInteger(req.user.homeId) || req.user.homeId<1) {
    return next(ApiError.forbidden('老人关联申请尚未批准，请联系管理员核验'));
  }
  next();
}
