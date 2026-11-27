import express from 'express';
import { withTransaction } from '../db.js';
import { authenticate, roleLabelWithRelation } from '../lib/auth.js';
import { queryOne } from '../db.js';
import { ApiError } from '../lib/errors.js';
import { asyncHandler, sendOk } from '../lib/respond.js';
import {
  asString,
  optionalString,
  requireString,
  validateRelation
} from '../lib/validate.js';
import { requireScope,scopeRank,SCOPE_RANK,logAccess } from '../lib/scope.js';

const router = express.Router();

/**
 * 账号资料与老人档案（「我的」页编辑资料）：
 * - GET  /api/profile       汇总我的资料 + 老人档案（未绑定 elder 时 elder=null）
 * - PUT  /api/profile       本人资料：真实姓名 + 与老人的关系
 * - PUT  /api/profile/elder 老人档案与家庭住址：仅亲属（KINSMAN）可改；
 *                           住址写入 elders.address（首页/预警地点展示源）并同步 homes.address
 */
router.use(authenticate);

// 汇总当前账号的资料与老人档案；relation 非空时角色标签与 publicUser 同规则合成。
// E 数据可见性：老人住址仅 FULL 数据范围可见，其余范围降级为空串并审计留痕。
async function loadProfile(req) {
  const user = req.user;
  const row = await queryOne(
    `SELECT u.account_name, u.real_name, u.relation, u.phone_number, u.role_code,
            u.binding_status, u.elder_id,
            g.role_label,
            e.elder_name, e.elder_age, e.gender, e.address AS elder_address,
            h.home_name
       FROM users u
       JOIN identity_groups g ON g.role_code = u.role_code
       LEFT JOIN elders e ON e.elder_id = u.elder_id
       LEFT JOIN homes h ON h.home_id = e.home_id
      WHERE u.user_id = ?
      LIMIT 1`,
    [user.userId]
  );
  if (row === null) {
    throw ApiError.notFound('账号不存在');
  }
  const relation = row.relation ?? '';
  const profile = {
    accountName: row.account_name,
    userName: row.real_name,
    phoneNumber: row.phone_number,
    relation,
    roleCode: row.role_code,
    roleLabel: roleLabelWithRelation(row.role_label, relation),
    bindingStatus: row.binding_status
  };
  const elder = row.elder_id === null ? null : {
    elderName: row.elder_name ?? '',
    elderAge: row.elder_age === null ? 0 : Number(row.elder_age),
    ageAvailable: row.elder_age !== null,
    gender: row.gender ?? '',
    address: row.elder_address ?? '',
    homeName: row.home_name ?? ''
  };
  if (elder !== null && scopeRank(user.dataScope) < SCOPE_RANK.FULL) {
    if (elder.address) {
      logAccess(req, 'DEGRADE');
    }
    elder.address = '';
  }
  return { profile, elder };
}

router.get('/', asyncHandler(async (req, res) => {
  sendOk(res, await loadProfile(req));
}));

// 我的资料：真实姓名 + 与老人的关系（本人可改；relation 传空串表示清空）
router.put('/', asyncHandler(async (req, res) => {
  const body = req.body ?? {};
  const hasRealName = Object.prototype.hasOwnProperty.call(body, 'realName');
  const hasRelation = Object.prototype.hasOwnProperty.call(body, 'relation');
  if (!hasRealName && !hasRelation) {
    throw ApiError.badRequest('没有需要保存的资料变更', 40001, { field: 'realName' });
  }
  const sets = [];
  const params = [];
  if (hasRealName) {
    sets.push('real_name = ?');
    params.push(requireString(body.realName, '真实姓名', 1, 50));
  }
  if (hasRelation) {
    const relation = asString(body.relation);
    if (relation.length > 0) {
      validateRelation(relation);
    }
    sets.push('relation = ?');
    params.push(relation);
  }
  params.push(req.user.userId);
  await withTransaction(async (connection) => {
    await connection.execute(`UPDATE users SET ${sets.join(', ')} WHERE user_id = ?`, params);
  });
  sendOk(res, await loadProfile(req));
}));

// 老人档案与家庭住址：家庭信息全家共享，仅亲属（KINSMAN）+ 完全数据范围（FULL）可修改
router.put('/elder', requireScope('FULL'), asyncHandler(async (req, res) => {
  if (req.user.roleCode !== 'KINSMAN') {
    throw ApiError.forbidden('老人档案与家庭住址仅亲属/监护人可以修改');
  }
  const elderId = req.user.elderId;
  if (!Number.isSafeInteger(elderId) || elderId < 1) {
    throw ApiError.forbidden('老人关联申请尚未批准，请联系管理员核验');
  }
  const body = req.body ?? {};
  const hasElderName = Object.prototype.hasOwnProperty.call(body, 'elderName');
  const hasElderAge = Object.prototype.hasOwnProperty.call(body, 'elderAge');
  const hasGender = Object.prototype.hasOwnProperty.call(body, 'gender');
  const hasAddress = Object.prototype.hasOwnProperty.call(body, 'address');
  if (!hasElderName && !hasElderAge && !hasGender && !hasAddress) {
    throw ApiError.badRequest('没有需要保存的档案变更', 40001, { field: 'elderName' });
  }
  const sets = [];
  const params = [];
  if (hasElderName) {
    sets.push('elder_name = ?');
    params.push(requireString(body.elderName, '老人姓名', 1, 50));
  }
  if (hasElderAge) {
    if (body.elderAge === null) {
      sets.push('elder_age = NULL');
    } else {
      const age = Number(body.elderAge);
      if (!Number.isInteger(age) || age < 1 || age > 120) {
        throw ApiError.badRequest('年龄需为 1-120 的整数', 40001, { field: 'elderAge' });
      }
      sets.push('elder_age = ?');
      params.push(age);
    }
  }
  if (hasGender) {
    sets.push('gender = ?');
    params.push(optionalString(body.gender, '性别', 10));
  }
  let newAddress = '';
  if (hasAddress) {
    newAddress = optionalString(body.address, '家庭住址', 200);
    sets.push('address = ?');
    params.push(newAddress);
  }
  const homeId = req.user.homeId;
  await withTransaction(async (connection) => {
    params.push(elderId);
    const [result] = await connection.execute(
      `UPDATE elders SET ${sets.join(', ')} WHERE elder_id = ?`, params
    );
    if (result.affectedRows !== 1) {
      throw ApiError.notFound('老人档案不存在或已被删除');
    }
    // 家庭住址同步居所档案，保持 elders/homes 两处一致（全家共享）
    if (hasAddress && Number.isSafeInteger(homeId) && homeId >= 1) {
      await connection.execute('UPDATE homes SET address = ? WHERE home_id = ?', [newAddress, homeId]);
    }
  });
  sendOk(res, await loadProfile(req));
}));

export default router;
