import { execute } from '../db.js';
import { ApiError } from './errors.js';

/**
 * 数据可见性分级（data-scope）：
 * - FULL   完全范围：主监护人/共同居住家属，可见全部家庭数据（含行踪明细/联系方式/住址）
 * - CARE   照护范围：网格员/物业等日常照护协作方，可见实时状态/预警处置/活动节律，
 *          不见原始高频数据/门窗出入明细/明文手机号
 * - MINIMAL 最小范围：一般关联人，仅见平安结论与未处置高危预警提示，不见其余家庭数据
 * 依据 PIPL「最小必要」原则：不同身份按需分级，越权访问拒绝并审计留痕。
 */
export const DATA_SCOPES = ['FULL', 'CARE', 'MINIMAL'];
export const SCOPE_RANK = { MINIMAL: 1, CARE: 2, FULL: 3 };
export const SCOPE_LABELS = { FULL: '完全数据范围', CARE: '照护数据范围', MINIMAL: '最小数据范围' };

export function scopeRank(scope) {
  return SCOPE_RANK[String(scope ?? '').toUpperCase()] ?? 0;
}

export function isValidScope(scope) {
  return DATA_SCOPES.includes(String(scope ?? '').toUpperCase());
}

export function normalizeScope(scope, fallback = 'CARE') {
  const value = String(scope ?? '').toUpperCase();
  return isValidScope(value) ? value : fallback;
}

/**
 * 数据访问审计：拒绝（DENY）与降级（DEGRADE）全量留痕，正常放行不记录（避免高频轮询刷表）。
 * 异步写入失败不影响主流程。
 */
export function logAccess(req, decision) {
  const user = req.user;
  if (!user) return;
  execute(
    'INSERT INTO access_audit(home_id, user_id, api_path, data_scope, decision) VALUES (?,?,?,?,?)',
    [user.homeId ?? null, user.userId, String(req.path ?? '').slice(0, 120), user.dataScope ?? '', decision]
  ).catch(() => { /* 审计写入失败不影响主流程 */ });
}

/**
 * 数据范围门控：低于最低范围的数据接口直接拒绝并审计。
 * @param {string} minScope 允许访问的最低数据范围（'FULL'|'CARE'|'MINIMAL'）
 */
export function requireScope(minScope) {
  const minRank = SCOPE_RANK[normalizeScope(minScope, 'MINIMAL')];
  return (req, res, next) => {
    const current = scopeRank(req.user?.dataScope);
    if (current < minRank) {
      logAccess(req, 'DENY');
      return next(ApiError.forbidden(
        `当前数据范围为「${SCOPE_LABELS[req.user?.dataScope] ?? req.user?.dataScope}」，无权访问该数据（需${SCOPE_LABELS[normalizeScope(minScope, 'MINIMAL')]}及以上）`));
    }
    next();
  };
}
