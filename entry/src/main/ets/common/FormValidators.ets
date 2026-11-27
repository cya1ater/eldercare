/**
 * 表单校验与文案集中管理（登录/注册/忘记密码三端共用，第六类代码质量要求）：
 * - AuthLimits：交互阈值与格式常量统一收口，页面不再散落魔法数字
 * - AuthMessages：用户提示文案统一维护，避免同义文案多处硬编码
 * - FormValidators：纯函数校验器（返回空串 = 通过）+ 密码强度分档（0-3）
 */

export class AuthLimits {
  static readonly PHONE_LENGTH: number = 11;
  static readonly ACCOUNT_NAME_MIN: number = 4;
  static readonly ACCOUNT_NAME_MAX: number = 20;
  static readonly PASSWORD_MIN: number = 6;
  static readonly RELATION_MAX: number = 12;
  static readonly AFFILIATION_MAX: number = 120;
  static readonly SMS_CODE_LENGTH: number = 6;
  static readonly SMS_COUNTDOWN_SECONDS: number = 60;
  static readonly LOGIN_MAX_FAILS: number = 5;
  static readonly LOGIN_LOCK_MS: number = 30000;
  static readonly SESSION_TTL_MS: number = 7 * 24 * 60 * 60 * 1000;
  static readonly PHONE_DEBOUNCE_MS: number = 200;
  static readonly FORM_MAX_WIDTH: number = 560;
  // 管理员演示账号登录名（唯一豁免手机号格式规则的账号）
  static readonly ADMIN_LOGIN_NAME: string = 'admin';
}

export class AuthMessages {
  static readonly PHONE_FORMAT_ERROR: string = '手机号格式不正确，请检查';
  static readonly PHONE_EMPTY: string = '请输入 11 位手机号';
  static readonly PWD_EMPTY: string = '请输入登录密码';
  static readonly LOGIN_PWD_WRONG_SUFFIX: string = '次机会';
  static readonly LOGIN_NOT_REGISTERED: string = '该手机号尚未注册，请先注册账号';
  static readonly LOGIN_DEMO_PWD_HINT: string = '登录密码错误（演示密码：123456）';
  static readonly LOGIN_LOCKED_PREFIX: string = '尝试次数过多，账号已临时锁定，请';
  static readonly LOGIN_LOCKED_SUFFIX: string = '秒后重试';
  static readonly RESET_DEMO_FORBIDDEN: string = '演示账号使用固定密码 123456，无需重置';
  static readonly RESET_PWD_OK: string = '密码重置成功，请使用新密码登录';
  static readonly RELATION_FORMAT_ERROR: string = '仅支持汉字与中文标点，如：女儿、老伴';
}

// 密码强度分档：0 无密码 / 1 弱 / 2 中 / 3 强（颜色由页面按档位映射）
export enum PasswordStrengthLevel {
  NONE = 0,
  WEAK = 1,
  MEDIUM = 2,
  STRONG = 3
}

export class FormValidators {
  static readonly PHONE_REGEX: RegExp = /^1[3-9]\d{9}$/;
  // 与老人的关系：仅允许汉字与中文标点（含全角形式），拒绝数字/英文/特殊符号
  static readonly RELATION_REGEX: RegExp = /^[\u4e00-\u9fa5\u3000-\u303f\uff00-\uffef]+$/;

  public static isPhoneFormatOk(phone: string): boolean {
    return FormValidators.PHONE_REGEX.test(phone);
  }

  public static isAccountNameFormatOk(accountName: string): boolean {
    const value = accountName.trim();
    if (value.length < AuthLimits.ACCOUNT_NAME_MIN || value.length > AuthLimits.ACCOUNT_NAME_MAX) {
      return false;
    }
    return value.indexOf(' ') < 0;
  }

  public static isPasswordFormatOk(password: string): boolean {
    return password.length >= AuthLimits.PASSWORD_MIN;
  }

  // admin 管理员演示账号直登判定（大小写不敏感）：唯一允许非手机号格式登录的账号
  public static isAdminLogin(value: string): boolean {
    return value.trim().toLowerCase() === AuthLimits.ADMIN_LOGIN_NAME;
  }

  public static isRelationFormatOk(relation: string): boolean {
    return FormValidators.RELATION_REGEX.test(relation);
  }

  // 密码强度：字符类别数（小写/大写/数字/符号）+ 长度共同决定档位
  public static passwordStrength(password: string): number {
    if (password.length === 0) {
      return PasswordStrengthLevel.NONE;
    }
    let classes = 0;
    if (/[a-z]/.test(password)) {
      classes += 1;
    }
    if (/[A-Z]/.test(password)) {
      classes += 1;
    }
    if (/\d/.test(password)) {
      classes += 1;
    }
    if (/[^a-zA-Z0-9]/.test(password)) {
      classes += 1;
    }
    if (classes <= 1) {
      return PasswordStrengthLevel.WEAK;
    }
    if (classes >= 3) {
      return PasswordStrengthLevel.STRONG;
    }
    // 两类字符：长度达 8 位升为强，否则为中
    if (password.length >= 8) {
      return PasswordStrengthLevel.STRONG;
    }
    return PasswordStrengthLevel.MEDIUM;
  }
}
