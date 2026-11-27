import express from 'express';
import config from '../config.js';
import { execute, query, queryOne, withTransaction } from '../db.js';
import {
  authenticate,
  hashPassword,
  issueSession,
  permissionsForRole,
  publicUser,
  roleLabelWithRelation,
  verifyPassword
} from '../lib/auth.js';
import { ApiError } from '../lib/errors.js';
import { asyncHandler, sendOk } from '../lib/respond.js';
import {
  asString,
  optionalString,
  validateAccountName,
  validateCode,
  validatePassword,
  validatePhone,
  validateRelation
} from '../lib/validate.js';

import { REQUESTABLE_ROLES } from '../policies.js';
import { issueResetCode,resetWithMockCode } from '../services/password-reset.js';

const router = express.Router();

// 演示/开发环境的短信验证码（内存存储，5 分钟有效）
const smsCodes = new Map();

function generateCode() {
  return String(Math.floor(100000 + Math.random() * 900000));
}

function consumeSmsCode(phone, code) {
  const item = smsCodes.get(phone);
  if (!item) return false;
  if (Date.now() > item.expiresAt) {
    smsCodes.delete(phone);
    return false;
  }
  return item.code === code;
}

async function findDemoOrUser(loginKey) {
  const normalized = loginKey.toLowerCase();
  return queryOne(
    `SELECT u.*, g.role_label,g.enabled AS role_enabled, e.elder_name AS profile_elder_name, e.home_id AS profile_home_id, e.status AS profile_status
       FROM users u
       JOIN identity_groups g ON g.role_code = u.role_code
       LEFT JOIN elders e ON e.elder_id=u.elder_id
      WHERE u.phone_number = ? OR LOWER(u.account_name) = ?
      LIMIT 1`,
    [normalized, normalized]
  );
}

async function lockRemainingSeconds(loginKey) {
  const rows = await query(
    `SELECT success, attempted_at
       FROM login_attempts
      WHERE login_key = ?
      ORDER BY attempt_id DESC
      LIMIT ?`,
    [loginKey, config.auth.maxFails]
  );
  if (rows.length < config.auth.maxFails) return 0;
  if (rows.some((row) => Number(row.success) === 1)) return 0;
  const latest = new Date(rows[0].attempted_at).getTime();
  const remain = config.auth.lockSeconds * 1000 - (Date.now() - latest);
  return remain > 0 ? Math.ceil(remain / 1000) : 0;
}

async function consecutiveFailures(loginKey) {
  const rows = await query(
    `SELECT success FROM login_attempts
      WHERE login_key = ?
      ORDER BY attempt_id DESC
      LIMIT 20`,
    [loginKey]
  );
  let count = 0;
  for (const row of rows) {
    if (Number(row.success) === 1) break;
    count += 1;
  }
  return count;
}

router.get('/roles', asyncHandler(async (req, res) => {
  const roles = await query(
    `SELECT role_code, role_label, role_desc, role_color, role_chip_bg, sort_order
       FROM identity_groups WHERE enabled = 1 AND role_code <> 'ADMIN' ORDER BY sort_order`
  );
  const data = [];
  for (const role of roles) {
    data.push({
      roleCode: role.role_code,
      roleLabel: role.role_label,
      roleDesc: role.role_desc,
      roleColor: role.role_color,
      roleChipBg: role.role_chip_bg,
      sortOrder: Number(role.sort_order),
      permissions: await permissionsForRole(role.role_code)
    });
  }
  sendOk(res, data);
}));

router.get('/check', asyncHandler(async (req, res) => {
  const accountName = asString(req.query.accountName);
  const phone = asString(req.query.phone);
  let accountNameTaken = false;
  let phoneTaken = false;
  if (accountName !== '') {
    accountNameTaken = (await queryOne(
      'SELECT user_id FROM users WHERE account_name = ? LIMIT 1', [accountName]
    )) !== null;
  }
  if (phone !== '') {
    phoneTaken = (await queryOne(
      'SELECT user_id FROM users WHERE phone_number = ? LIMIT 1', [phone]
    )) !== null;
  }
  sendOk(res, { accountNameTaken, phoneTaken });
}));

router.post('/sms-code', asyncHandler(async (req, res) => {
  const phone = validatePhone(req.body?.phoneNumber ?? req.body?.phone);
  const purpose = asString(req.body?.purpose) || 'register';
  if(purpose==='reset')return sendOk(res,await issueResetCode(req));
  if(purpose!=='register')throw ApiError.badRequest('验证码用途不正确');
  const code = generateCode();
  smsCodes.set(phone, { code, expiresAt: Date.now() + 5 * 60000, purpose });
  const data = { sent: true, phoneNumber: phone, expiresInSeconds: 300 };
  if (config.auth.smsDevMode) {
    data.devCode = code;
  }
  sendOk(res, data);
}));

router.post('/register', asyncHandler(async (req, res) => {
  const body = req.body ?? {};
  const accountName = validateAccountName(body.accountName);
  const realName = optionalString(body.realName, '真实姓名', 50);
  if (realName.length === 0) throw ApiError.badRequest('请填写真实姓名', 40001, { field: 'realName' });
  const elderName = optionalString(body.elderName, '被监护人姓名', 50);
  if (elderName.length === 0) throw ApiError.badRequest('请填写被监护人姓名', 40001, { field: 'elderName' });
  const relation = validateRelation(body.relation);
  // 身份界定申报：网格员报所属网格、物业报公司/服务小区、邻居报小区楼栋；亲属以关系自证，选填
  const affiliation = optionalString(body.affiliation, '身份界定申报', 120);
  const phoneNumber = validatePhone(body.phoneNumber ?? body.phone);
  const password = validatePassword(body.password);
  const roleCode = asString(body.roleCode);
  if (!REQUESTABLE_ROLES.includes(roleCode)) throw ApiError.badRequest('该角色不能公开申请');
  if (roleCode === '') throw ApiError.badRequest('请选择身份组', 40006, { field: 'roleCode' });
  if (['GRID_WORKER', 'PROPERTY', 'OTHER'].includes(roleCode) && affiliation.length === 0) {
    throw ApiError.badRequest('请填写身份界定申报（网格/物业公司/小区楼栋）', 40001, { field: 'affiliation' });
  }

  const role = await queryOne(
    'SELECT role_code, role_label, role_desc FROM identity_groups WHERE role_code = ? AND enabled = 1',
    [roleCode]
  );
  if (role === null) throw ApiError.badRequest('身份组不存在或已停用', 40006, { field: 'roleCode' });

  if (config.auth.requireSmsCode) {
    const code = validateCode(body.smsCode);
    if (!consumeSmsCode(phoneNumber, code)) {
      throw ApiError.badRequest('验证码不正确或已过期', 40004, { field: 'smsCode' });
    }
  }

  const duplicate = await queryOne(
    'SELECT user_id, account_name, phone_number FROM users WHERE account_name = ? OR phone_number = ? LIMIT 1',
    [accountName, phoneNumber]
  );
  if (duplicate !== null) {
    if (duplicate.account_name === accountName) {
      throw ApiError.conflict('该账户名已被占用，请更换', 40901, { field: 'accountName' });
    }
    throw ApiError.conflict('该手机号已注册，请直接登录', 40902, { field: 'phoneNumber' });
  }

  const candidates = await query("SELECT elder_id,home_id FROM elders WHERE elder_name=? AND status='ACTIVE'",[elderName]);
  if (candidates.length !== 1) throw ApiError.badRequest('老人档案未找到或存在同名，请联系后台管理员确认',40012,{field:'elderName'});
  const elder=candidates[0];
  const permissions = await permissionsForRole('OTHER');
  const user = await withTransaction(async (connection) => {
    const [result] = await connection.execute(
      `INSERT INTO users(account_name,real_name,elder_name,relation,affiliation,role_code,requested_role_code,
        phone_number,password_hash,password_algo,home_id,elder_id,binding_status,is_demo,status)
       VALUES (?,?,?,?,?,'OTHER',?,?,?,'scrypt',?,?,'PENDING',0,'ACTIVE')`,
      [accountName, realName, elderName, relation, affiliation, role.role_code, phoneNumber, hashPassword(password), elder.home_id, elder.elder_id]);
    return {userId:Number(result.insertId),accountName,userName:realName,phoneNumber,elderName,
      elderId:Number(elder.elder_id),relation,roleCode:'OTHER',roleLabel:'待审核',homeId:null,
      bindingStatus:'PENDING',permissions:['VIEW_COMMUNITY']};
  });

  smsCodes.delete(phoneNumber);
  sendOk(res, {
    user,
    matchedRole: {
      roleCode: role.role_code,
      roleLabel: role.role_label,
      roleDesc: role.role_desc,
      permissions
    }
  }, 201);
}));

router.post('/login', asyncHandler(async (req, res) => {
  const body = req.body ?? {};
  const rawLogin = asString(body.login ?? body.phone ?? body.phoneNumber ?? body.accountName);
  const password = typeof body.password === 'string' ? body.password : '';
  if (rawLogin === '' || password === '') {
    throw ApiError.badRequest('请输入账号与密码', 40000);
  }
  const loginKey = rawLogin.toLowerCase();

  const lockSeconds = await lockRemainingSeconds(loginKey);
  if (lockSeconds > 0) {
    throw ApiError.tooManyRequests(`尝试次数过多，账号已临时锁定，请 ${lockSeconds} 秒后重试`, 42901);
  }

  const user = await findDemoOrUser(loginKey);
  if (user === null) {
    throw ApiError.notFound('该手机号尚未注册，请先注册账号', 40410);
  }
  if (user.status !== 'ACTIVE'||Number(user.role_enabled)!==1) {
    throw ApiError.forbidden('账号已停用，请联系管理员');
  }
  if (!verifyPassword(password, user.password_hash)) {
    await execute('INSERT INTO login_attempts (login_key, success) VALUES (?, 0)', [loginKey]);
    const fails = await consecutiveFailures(loginKey);
    const remain = Math.max(0, config.auth.maxFails - fails);
    if (remain === 0) {
      throw ApiError.tooManyRequests(
        `尝试次数过多，账号已临时锁定，请 ${config.auth.lockSeconds} 秒后重试`, 42901
      );
    }
    throw new ApiError(401, 40102,
      Number(user.is_demo) === 1
        ? `登录密码错误，还可尝试 ${remain} 次机会（演示密码：123456）`
        : `登录密码错误，还可尝试 ${remain} 次机会`,
      { remainingAttempts: remain });
  }

  await execute('INSERT INTO login_attempts (login_key, success) VALUES (?, 1)', [loginKey]);
  await execute('UPDATE users SET last_login_at = NOW(3) WHERE user_id = ?', [user.user_id]);
  const session = await issueSession(Number(user.user_id), req);
  const permissions = await permissionsForRole(user.role_code);
  sendOk(res, {
    token: session.token,
    expiresAt: session.expiresAt,
    user: publicUser(user, permissions)
  });
}));

router.get('/me', authenticate, asyncHandler(async (req, res) => {
  sendOk(res, req.user);
}));

router.post('/logout', authenticate, asyncHandler(async (req, res) => {
  await execute('UPDATE user_sessions SET revoked_at = NOW(3) WHERE session_id = ?', [req.sessionId]);
  sendOk(res, { loggedOut: true });
}));

// 明确启用且本机访问时提供模拟验证码；管理员必须在已登录管理后台操作。
router.post('/password/reset-code',asyncHandler(async(req,res)=>sendOk(res,await issueResetCode(req))));
router.post('/password/reset',asyncHandler(async(req,res)=>sendOk(res,await resetWithMockCode(req))));

export default router;
