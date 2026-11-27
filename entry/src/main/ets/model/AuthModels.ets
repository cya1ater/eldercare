import {
  CHIP_BLUE,
  CHIP_GRAY,
  CHIP_GREEN,
  CHIP_ORANGE,
  COLOR_PRIMARY,
  COLOR_SUCCESS,
  COLOR_TEXT_SUB,
  COLOR_WARNING
} from '../common/AppTheme';

/**
 * 多角色登录模型层：
 * - RoleKind：角色编码（字符串枚举，便于持久化与扩展）
 * - RolePermission：权限点（页签可见性 + 操作权限 + 数据可见性）
 * - RoleDefinition：角色定义（数据驱动，新增角色只需在 ROLE_DEFINITIONS 追加一条）
 * - AuthAccount：演示账号（北向 Demo 无真实账号体系，与联系人演示号码同源）
 * - LoginUser / SessionRaw：登录会话与持久化 Raw 模型（沿用 MonitorModels 的 Raw 转换规范）
 */

// 角色编码：社区网格员 / 亲属 / 物业 / 其他（可扩展）
export enum RoleKind {
  ADMIN = 'ADMIN',
  GRID_WORKER = 'GRID_WORKER',
  KINSMAN = 'KINSMAN',
  PROPERTY = 'PROPERTY',
  OTHER = 'OTHER'
}

// 权限点：页签可见性（VIEW_*）、操作权限（HANDLE_ALERTS/DISARM_SIREN）、数据可见性（VIEW_CONTACTS）
export enum RolePermission {
  VIEW_COMMUNITY = 'VIEW_COMMUNITY',
  MANAGE_CONTACTS = 'MANAGE_CONTACTS',
  VIEW_REALTIME = 'VIEW_REALTIME',
  VIEW_ALERTS = 'VIEW_ALERTS',
  HANDLE_ALERTS = 'HANDLE_ALERTS',
  DISARM_SIREN = 'DISARM_SIREN',
  VIEW_CONTACTS = 'VIEW_CONTACTS',
  POST_COMMUNITY = 'POST_COMMUNITY',
  VIEW_STATS = 'VIEW_STATS',
  VIEW_DEVICES = 'VIEW_DEVICES'
}

// 角色定义仅提供标签与申请说明；生效权限由后端登录态返回
export class RoleDefinition {
  roleCode: RoleKind;
  roleLabel: string;
  roleDesc: string;
  roleColor: string;
  roleChipBg: string;
  permissions: RolePermission[];

  constructor(roleCode: RoleKind, roleLabel: string, roleDesc: string,
    roleColor: string, roleChipBg: string, permissions: RolePermission[]) {
    this.roleCode = roleCode;
    this.roleLabel = roleLabel;
    this.roleDesc = roleDesc;
    this.roleColor = roleColor;
    this.roleChipBg = roleChipBg;
    this.permissions = permissions;
  }

  public hasPermission(perm: RolePermission): boolean {
    return this.permissions.indexOf(perm) >= 0;
  }
}

/**
 * 角色权限矩阵（UI 与数据双层区分）：
 * - 社区网格员/亲属：全量实时监测 + 预警确认处置 + 完整联系方式 + 统计/设备（远程解除已下线）
 * - 物业：仅社区与设备只读
 * - 其他：社区只读；新注册账号等待后台核验
 * 扩展方式：新增角色 = 在此追加 RoleDefinition + 下方追加演示账号，登录页与页签过滤自动适配。
 */
export const ROLE_DEFINITIONS: RoleDefinition[] = [
  new RoleDefinition(RoleKind.GRID_WORKER, '社区网格员', '社区网格 · 全量监测与预警处置',
    COLOR_SUCCESS, CHIP_GREEN,
    [RolePermission.VIEW_REALTIME, RolePermission.VIEW_ALERTS, RolePermission.HANDLE_ALERTS,
      RolePermission.MANAGE_CONTACTS, RolePermission.VIEW_CONTACTS, RolePermission.VIEW_COMMUNITY, RolePermission.POST_COMMUNITY,
      RolePermission.VIEW_STATS, RolePermission.VIEW_DEVICES]),
  new RoleDefinition(RoleKind.KINSMAN, '亲属', '家属监护 · 全权限实时守护',
    COLOR_PRIMARY, CHIP_BLUE,
    [RolePermission.VIEW_REALTIME, RolePermission.VIEW_ALERTS, RolePermission.HANDLE_ALERTS,
      RolePermission.MANAGE_CONTACTS, RolePermission.VIEW_CONTACTS, RolePermission.VIEW_COMMUNITY, RolePermission.POST_COMMUNITY,
      RolePermission.VIEW_STATS, RolePermission.VIEW_DEVICES]),
  new RoleDefinition(RoleKind.PROPERTY, '物业', '物业服务 · 社区通知与设备查看',
    COLOR_WARNING, CHIP_ORANGE,
    [RolePermission.VIEW_COMMUNITY, RolePermission.VIEW_DEVICES, RolePermission.POST_COMMUNITY]),
  new RoleDefinition(RoleKind.OTHER, '邻居/志愿者', '邻里互助 · 社区参与（数据最小可见）',
    COLOR_TEXT_SUB, CHIP_GRAY,
    [RolePermission.VIEW_COMMUNITY, RolePermission.POST_COMMUNITY])
];

// 演示账号：与现有种子联系人（张丽/王强）保持同源，密码统一 123456
export class AuthAccount {
  userName: string;
  phoneNumber: string;
  password: string;
  roleCode: RoleKind;

  constructor(userName: string, phoneNumber: string, password: string, roleCode: RoleKind) {
    this.userName = userName;
    this.phoneNumber = phoneNumber;
    this.password = password;
    this.roleCode = roleCode;
  }
}

// 登录账号由后端管理；不在安装包中展示公开演示凭据。
export const DEMO_ACCOUNTS: AuthAccount[] = [];

/**
 * 本地注册账号（演示环境无真实账号服务，注册数据持久化于本机 Preferences）：
 * - accountName：登录账户名（全系统唯一，注册时校验）
 * - realName：真实姓名（登录后作为监护人署名展示）
 * - elderName：被监护人姓名（建立用户与老人的守护绑定）
 * - relation：与老人的关系（自由文本，限汉字与中文标点）
 * - affiliation：身份界定申报（网格员报网格/物业报公司/邻居报小区楼栋，供后台核验）
 * - roleCode：身份组（取自 ROLE_DEFINITIONS，登录后按此过滤监测视图）
 */
export class RegisteredAccount {
  accountName: string;
  realName: string;
  elderName: string;
  relation: string;
  affiliation: string;
  roleCode: RoleKind;
  phoneNumber: string;
  password: string;

  constructor(accountName: string, realName: string, elderName: string, relation: string,
    affiliation: string, roleCode: RoleKind, phoneNumber: string, password: string) {
    this.accountName = accountName;
    this.realName = realName;
    this.elderName = elderName;
    this.relation = relation;
    this.affiliation = affiliation;
    this.roleCode = roleCode;
    this.phoneNumber = phoneNumber;
    this.password = password;
  }
}

// 注册账号持久化 Raw 模型（沿用 SessionRaw 的 JSON 单次 as 转换 + 逐字段校验规范）
export interface RegisteredAccountRaw {
  accountName: string;
  realName: string;
  elderName: string;
  relation: string;
  affiliation: string;
  roleCode: string;
  phoneNumber: string;
  password: string;
}

// 登录会话用户（roleLabel 支持追加自定义关系，如“亲属 · 女儿”）；
// dataScope 为后端数据可见性分级（FULL/CARE/MINIMAL，见 lib/scope.js），空串表示未知（按最保守处理）
export class LoginUser {
  userName: string;
  phoneNumber: string;
  roleCode: RoleKind;
  roleLabel: string;
  dataScope: string;

  constructor(userName: string, phoneNumber: string, roleCode: RoleKind, roleLabel: string, dataScope: string) {
    this.userName = userName;
    this.phoneNumber = phoneNumber;
    this.roleCode = roleCode;
    this.roleLabel = roleLabel;
    this.dataScope = dataScope;
  }
}

// 会话持久化 Raw 模型（JSON 单次 as 转换 + 逐字段校验）
// loginAt：登录时间戳（毫秒），用于会话 7 天有效期校验；旧版本会话无此字段视为过期
export interface SessionRaw {
  userName: string;
  phoneNumber: string;
  roleCode: string;
  roleLabel: string;
  dataScope?: string;
  loginAt?: number;
}

// 账号快速登录缓存（免密切换）：登录成功后按手机号缓存 token，
// 切换账号时校验缓存会话即可免密直登；token 过期或退出登录后清除
export class AccountSessionCache {
  phoneNumber: string;
  userName: string;
  roleLabel: string;
  token: string;
  expiresAt: number;
  loginAt: number;

  constructor(phoneNumber: string, userName: string, roleLabel: string, token: string,
    expiresAt: number, loginAt: number) {
    this.phoneNumber = phoneNumber;
    this.userName = userName;
    this.roleLabel = roleLabel;
    this.token = token;
    this.expiresAt = expiresAt;
    this.loginAt = loginAt;
  }
}

// 快速登录缓存持久化 Raw 模型（与 AccountSessionCache 同形）
export interface AccountSessionCacheRaw {
  phoneNumber: string;
  userName: string;
  roleLabel: string;
  token: string;
  expiresAt: number;
  loginAt: number;
}

// 新旧角色编码映射：旧版编码（儿子/闺女/侄子/其他亲属）统一归并为亲属，存量会话与本机注册账号可正常恢复
const ROLE_CODE_MAP: Record<string, RoleKind> = {
  'ADMIN': RoleKind.ADMIN,
  'GRID_WORKER': RoleKind.GRID_WORKER,
  'KINSMAN': RoleKind.KINSMAN,
  'PROPERTY': RoleKind.PROPERTY,
  'OTHER': RoleKind.OTHER,
  'SON': RoleKind.KINSMAN,
  'DAUGHTER': RoleKind.KINSMAN,
  'NEPHEW': RoleKind.KINSMAN,
  'OTHER_KIN': RoleKind.KINSMAN
};

// 持久化恢复用：未知角色编码返回 null（会话作废，需重新登录）
export function roleKindFromText(code: string): RoleKind | null {
  const roleCode = ROLE_CODE_MAP[code];
  if (roleCode === undefined) {
    return null;
  }
  return roleCode;
}

// 角色定义查询：恒有返回（兜底第一个角色），供登录页与权限判断使用
export function findRoleDefinition(roleCode: RoleKind): RoleDefinition {
  if (roleCode === RoleKind.ADMIN) {
    return new RoleDefinition(RoleKind.ADMIN, '系统管理员', '后台档案与账号管理', COLOR_PRIMARY, CHIP_BLUE, []);
  }
  const found = ROLE_DEFINITIONS.find((r: RoleDefinition): boolean => r.roleCode === roleCode);
  if (found === undefined) {
    return ROLE_DEFINITIONS[0];
  }
  return found;
}
