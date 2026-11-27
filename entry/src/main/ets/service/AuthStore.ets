import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  AccountSessionCache,
  AccountSessionCacheRaw,
  AuthAccount,
  DEMO_ACCOUNTS,
  LoginUser,
  RegisteredAccount,
  RegisteredAccountRaw,
  RoleDefinition,
  RoleKind,
  RolePermission,
  SessionRaw,
  findRoleDefinition,
  roleKindFromText
} from '../model/AuthModels';
import { AuthLimits, AuthMessages, FormValidators } from '../common/FormValidators';
import {
  BackendError,
  BackendUser,
  LoginResult,
  RegisterPayload,
  clearBackendToken,
  hasBackendToken,
  login as backendLogin,
  logout as backendLogout,
  me as backendMe,
  register as backendRegister,
  requestResetCode as backendRequestResetCode,
  resetPassword as backendResetPassword,
  setBackendToken
} from './BackendApi';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'AuthStore';
const AUTH_STORE_NAME: string = 'elder_auth_store_v1';
const SESSION_KEY: string = 'session_json';
const REGISTERED_ACCOUNTS_KEY: string = 'registered_accounts_json';
const BACKEND_TOKEN_KEY: string = 'backend_token';
const ACCOUNT_SESSIONS_KEY: string = 'account_sessions_json';

/**
 * 登录态服务层（沿用 MonitorStore → AppStore 的单例模式）：
 * - @ObservedV2 + @Trace：currentUser 整体替换触发 V2 响应式刷新，Index 据此切换登录页/主框架
 * - Preferences 持久化会话（get/put/flush + Raw 接口严格转换，与告警持久化同规范）
 * - 权限判断统一收口 hasPermission()，页面层禁止自行按角色编码写 if/else
 */
@ObservedV2
export class AccountStore {
  @Trace currentUser: LoginUser | null = null;
  @Trace serverPermissions: string[] = [];
  @Trace bindingStatus: string = '';
  @Trace scopeKey: string = '';

  private prefs: preferences.Preferences | null = null;
  // 本地注册账号（非渲染数据，无需 @Trace；登录校验与账户名唯一性由此读取）
  private registeredAccounts: RegisteredAccount[] = [];
  // 本机登录过的账号会话缓存（免密切换：手机号 -> token；非渲染数据，无需 @Trace）
  private accountSessions: AccountSessionCache[] = [];
  // 登录失败计数与锁定截止时间（内存 mock，进程重启即清零）
  private failCounts: Record<string, number> = {};
  private lockUntil: Record<string, number> = {};
  // 忘记密码 mock 验证码：手机号 -> 验证码
  private resetCodes: Record<string, string> = {};
  // 注册成功后回填登录页的手机号（跨页传值，登录页 onShown 消费）
  public pendingLoginPhone: string = '';

  // 恢复后端会话；EntryAbility 中先 init 再 loadContent，保证首页首帧即知登录态
  public async init(context: common.UIAbilityContext): Promise<void> {
    try {
      const prefsHandle = await preferences.getPreferences(context, { name: AUTH_STORE_NAME });
      this.prefs = prefsHandle;
      const savedToken = await prefsHandle.get(BACKEND_TOKEN_KEY, '');
      if (typeof savedToken === 'string' && savedToken.length > 0) {
        setBackendToken(savedToken);
        try {
          const user = await backendMe();
          if (this.applyBackendUser(user)) {
            this.persistSession();
            hilog.info(LOG_DOMAIN, LOG_TAG, 'backend session restored: %{public}s', user.userName);
          }
        } catch (err) {
          // 仅登录态真失效（401）才清 token；后端未启动/网络瞬断时保留 token，
          // 后端恢复后自动登录仍然可用（登录页 onShown 会再尝试一次恢复）
          if (err instanceof BackendError && err.status === 401) {
            hilog.warn(LOG_DOMAIN, LOG_TAG, 'backend session invalid (401), clear it');
            clearBackendToken();
            await prefsHandle.delete(BACKEND_TOKEN_KEY);
            await prefsHandle.flush();
          } else {
            hilog.warn(LOG_DOMAIN, LOG_TAG, 'backend unreachable, keep token for auto-login retry');
          }
        }
      }
      const savedAccounts = await prefsHandle.get(REGISTERED_ACCOUNTS_KEY, '');
      if (typeof savedAccounts === 'string' && savedAccounts.length > 0) {
        this.restoreRegisteredAccounts(savedAccounts);
        this.persistRegisteredAccounts(); // 清除旧版本缓存中的密码字段
      }
      const savedSessions = await prefsHandle.get(ACCOUNT_SESSIONS_KEY, '');
      if (typeof savedSessions === 'string' && savedSessions.length > 0) {
        this.restoreAccountSessions(savedSessions);
      }
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'init auth store failed: %{public}s', JSON.stringify(err));
    }
  }

  // 后端用户 -> 本地登录态；身份组编码非法时返回 false
  private applyBackendUser(user: BackendUser): boolean {
    const roleCode = roleKindFromText(user.roleCode);
    if (roleCode === null) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'unknown role code from backend: %{public}s', user.roleCode);
      return false;
    }
    if (this.currentUser === null || this.currentUser.userName !== user.userName ||
      this.currentUser.roleCode !== roleCode || this.currentUser.roleLabel !== user.roleLabel ||
      this.currentUser.dataScope !== user.dataScope) {
      this.currentUser = new LoginUser(user.userName, user.phoneNumber, roleCode, user.roleLabel, user.dataScope);
    }
    if (this.serverPermissions.join(',') !== user.permissions.join(',')) {
      this.serverPermissions = user.permissions.slice();
    }
    this.bindingStatus = user.bindingStatus;
    this.scopeKey = `${user.userId}:${user.elderId}:${user.homeId}:${user.bindingStatus}:${user.permissions.join(',')}`;
    return true;
  }

  private backendErrorMessage(err: Object): string {
    if (err instanceof BackendError) {
      return err.message;
    }
    return '无法连接后端服务，请确认后端已启动';
  }

  public async refreshUser(): Promise<void> {
    try {
      const user = await backendMe();
      this.applyBackendUser(user);
    } catch (err) {
      if (err instanceof BackendError && err.status === 401) {
        this.logout();
      }
    }
  }

  public isLoggedIn(): boolean {
    return this.currentUser !== null;
  }

  public currentUserName(): string {
    const user = this.currentUser;
    return user === null ? '' : user.userName;
  }

  public currentRoleLabel(): string {
    const user = this.currentUser;
    return user === null ? '' : user.roleLabel;
  }

  public currentRoleCode(): RoleKind | null {
    const user = this.currentUser;
    return user === null ? null : user.roleCode;
  }

  // E 数据可见性：当前账号的数据范围（FULL/CARE/MINIMAL），未登录或未知返回空串（调用方按最保守处理）
  public currentDataScope(): string {
    const user = this.currentUser;
    return user === null ? '' : user.dataScope;
  }

  public savedAccounts(): RegisteredAccount[] {
    return this.registeredAccounts.slice();
  }

  public currentRole(): RoleDefinition {
    const user = this.currentUser;
    if (user === null) {
      return findRoleDefinition(RoleKind.KINSMAN);
    }
    return findRoleDefinition(user.roleCode);
  }

  // 统一权限入口：页签可见性、处置/解除按钮、联系方式脱敏均由此判断
  public hasPermission(perm: RolePermission): boolean {
    return this.currentUser !== null && this.serverPermissions.indexOf(perm) >= 0;
  }

  /**
   * 手机号直登校验：返回空串表示成功，否则为错误提示文案。
   * admin 管理员演示账号唯一豁免手机号规则：登录栏直接填账号名 admin 即可登录。
   * 身份组由手机号绑定关系自动判定（注册时写入），登录页无需选择角色：
   * 1) 优先匹配本地注册账号（RegisteredAccount，身份组与关系取注册时填写值）；
   * 2) 兜底匹配演示账号（DEMO_ACCOUNTS）；
   * 3) 均未命中时提示先注册。注册账号的角色标识追加自定义关系（如“亲属 · 女儿”）。
   * 失败细分（第一类体验要求）：密码错误提示剩余机会，连续错 5 次锁定 30s（内存 mock）。
   */
  public async login(phone: string, password: string): Promise<string> {
    try {
      const result: LoginResult = await backendLogin(phone.trim(), password);
      if (!this.applyBackendUser(result.user)) {
        return '身份组数据异常，请稍后重试';
      }
      setBackendToken(result.token);
      this.persistSession();
      this.persistBackendToken(result.token);
      // 免密切换：按手机号缓存会话 token，切换账号时免密直登
      this.upsertAccountSession(result.user.phoneNumber, result.user.userName, result.user.roleLabel,
        result.token, result.expiresAt);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'backend login success: %{public}s (%{public}s)',
        result.user.userName, result.user.roleLabel);
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  /**
   * 忘记密码（mock 流程，第一类体验要求）：
   * - requestResetCode：发码前校验格式与注册状态；演示账号使用固定密码不支持重置
   * - takeResetCode：取回 mock 验证码（页面 Toast 直显，演示环境无真实短信通道）
   * - resetPassword：校验验证码与新密码格式后重置（密文存储），并清空失败计数
   */
  public async requestResetCode(phone: string): Promise<string> {
    const normalized = phone.trim();
    if (!FormValidators.isPhoneFormatOk(normalized)) {
      return AuthMessages.PHONE_FORMAT_ERROR;
    }
    try {
      const result = await backendRequestResetCode(normalized);
      this.resetCodes[normalized] = result.devCode === undefined ? '' : result.devCode;
      hilog.info(LOG_DOMAIN, LOG_TAG, 'backend reset code sent');
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  public takeResetCode(phone: string): string {
    const code: string | undefined = this.resetCodes[phone.trim()];
    return code === undefined ? '' : code;
  }

  public async resetPassword(phone: string, code: string, newPassword: string): Promise<string> {
    const normalized = phone.trim();
    if (!FormValidators.isPasswordFormatOk(newPassword)) {
      return `密码最少 ${AuthLimits.PASSWORD_MIN} 位`;
    }
    try {
      await backendResetPassword(normalized, code, newPassword);
      this.resetCodes[normalized] = '';
      hilog.info(LOG_DOMAIN, LOG_TAG, 'password reset via backend: %{public}s', normalized);
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  public logout(): void {
    const phone = this.currentUser === null ? '' : this.currentUser.phoneNumber;
    backendLogout().catch((err: Error) => {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'backend logout failed: %{public}s', JSON.stringify(err));
    });
    clearBackendToken();
    if (phone.length > 0) {
      // 服务端会话已在 backendLogout 中撤销，本机免密缓存同步清除
      this.removeAccountSession(phone);
    }
    this.currentUser = null;
    this.serverPermissions = [];
    this.bindingStatus = '';
    this.scopeKey = '';
    hilog.info(LOG_DOMAIN, LOG_TAG, 'user logout');
    const prefsRef = this.prefs;
    if (prefsRef === null) {
      return;
    }
    prefsRef.delete(SESSION_KEY).then(() => {
      return prefsRef.delete(BACKEND_TOKEN_KEY);
    }).then(() => {
      return prefsRef.flush();
    }).catch((err: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'clear session failed: %{public}s', JSON.stringify(err));
    });
  }

  // —— 账号快速登录缓存（免密切换）——

  // 切换账号抽屉列表：本机登录过且会话未过期的其他账号
  public savedLoginSessions(): AccountSessionCache[] {
    const current = this.currentUser === null ? '' : this.currentUser.phoneNumber;
    return this.accountSessions.filter((s: AccountSessionCache): boolean => s.phoneNumber !== current);
  }

  public hasLoginSession(phone: string): boolean {
    const normalized = phone.trim();
    return this.accountSessions.some((s: AccountSessionCache): boolean => s.phoneNumber === normalized);
  }

  /**
   * 免密切换账号：用缓存的会话 token 校验并直登（无需密码）。
   * 返回空串 = 切换成功；否则为失败文案（未登录过/已过期/已失效/网络异常），当前登录态保持不变。
   */
  public async switchAccount(phone: string): Promise<string> {
    const normalized = phone.trim();
    const cached = this.accountSessions.find((s: AccountSessionCache): boolean => s.phoneNumber === normalized);
    if (cached === undefined) {
      return '该账号在本机没有可用的免密登录，请输入密码登录';
    }
    if (cached.expiresAt <= Date.now()) {
      this.removeAccountSession(normalized);
      return '该账号的免密登录已过期，请输入密码登录';
    }
    // 备份当前 token：切换失败时回滚，保证当前登录态不被破坏
    let currentToken = '';
    const prefsRef = this.prefs;
    if (prefsRef !== null) {
      try {
        const saved = await prefsRef.get(BACKEND_TOKEN_KEY, '');
        if (typeof saved === 'string') {
          currentToken = saved;
        }
      } catch (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'read current token for rollback failed: %{public}s', JSON.stringify(err));
      }
    }
    setBackendToken(cached.token);
    try {
      const user = await backendMe();
      if (this.applyBackendUser(user)) {
        this.persistSession();
        this.persistBackendToken(cached.token);
        cached.userName = user.userName;
        cached.roleLabel = user.roleLabel;
        this.persistAccountSessions();
        hilog.info(LOG_DOMAIN, LOG_TAG, 'quick switch account: %{public}s', user.userName);
        return '';
      }
      setBackendToken(currentToken);
      return '账号身份数据异常，请输入密码登录';
    } catch (err) {
      setBackendToken(currentToken);
      if (err instanceof BackendError && err.status === 401) {
        this.removeAccountSession(normalized);
        return '该账号的登录已失效，请输入密码登录';
      }
      return '无法连接后端服务，请确认后端已启动';
    }
  }

  /**
   * 登录页静默恢复：启动时后端未就绪而保留了 token 的场景下，
   * 登录页展示时再尝试一次免密找回会话。返回空串 = 恢复成功。
   */
  public async tryRestoreSession(): Promise<string> {
    if (!hasBackendToken()) {
      return '本机没有可恢复的登录状态';
    }
    try {
      const user = await backendMe();
      if (this.applyBackendUser(user)) {
        this.persistSession();
        hilog.info(LOG_DOMAIN, LOG_TAG, 'session restored on login page: %{public}s', user.userName);
        return '';
      }
      return '账号身份数据异常，请重新登录';
    } catch (err) {
      if (err instanceof BackendError && err.status === 401) {
        clearBackendToken();
        const prefsRef = this.prefs;
        if (prefsRef !== null) {
          prefsRef.delete(BACKEND_TOKEN_KEY).then(() => {
            return prefsRef.flush();
          }).catch((err2: BusinessError) => {
            hilog.error(LOG_DOMAIN, LOG_TAG, 'clear invalid token failed: %{public}s', JSON.stringify(err2));
          });
        }
        return '登录状态已失效，请重新登录';
      }
      return '无法连接后端服务，请确认后端已启动';
    }
  }

  private upsertAccountSession(phoneNumber: string, userName: string, roleLabel: string,
    token: string, expiresAt: number): void {
    const normalized = phoneNumber.trim();
    this.accountSessions = this.accountSessions
      .filter((s: AccountSessionCache): boolean => s.phoneNumber !== normalized);
    this.accountSessions.push(new AccountSessionCache(normalized, userName, roleLabel, token,
      expiresAt, Date.now()));
    this.persistAccountSessions();
  }

  private removeAccountSession(phone: string): void {
    const normalized = phone.trim();
    this.accountSessions = this.accountSessions
      .filter((s: AccountSessionCache): boolean => s.phoneNumber !== normalized);
    this.persistAccountSessions();
  }

  private restoreAccountSessions(raw: string): void {
    try {
      const parsed = JSON.parse(raw) as AccountSessionCacheRaw[];
      if (parsed === null || !Array.isArray(parsed)) {
        return;
      }
      const now = Date.now();
      for (let idx = 0; idx < parsed.length; idx++) {
        const item = parsed[idx];
        if (typeof item.phoneNumber !== 'string' || typeof item.token !== 'string' ||
          typeof item.expiresAt !== 'number' || item.token.length === 0) {
          continue;
        }
        if (item.expiresAt <= now) {
          continue; // 惰性清理过期缓存
        }
        const userName = typeof item.userName === 'string' ? item.userName : '';
        const roleLabel = typeof item.roleLabel === 'string' ? item.roleLabel : '';
        const loginAt = typeof item.loginAt === 'number' ? item.loginAt : 0;
        this.accountSessions.push(new AccountSessionCache(item.phoneNumber, userName, roleLabel,
          item.token, item.expiresAt, loginAt));
      }
      hilog.info(LOG_DOMAIN, LOG_TAG, 'account sessions restored: %{public}d', this.accountSessions.length);
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'restore account sessions failed: %{public}s', JSON.stringify(err));
    }
  }

  private persistAccountSessions(): void {
    const prefsRef = this.prefs;
    if (prefsRef === null) {
      return;
    }
    const rawList: AccountSessionCacheRaw[] = [];
    this.accountSessions.forEach((s: AccountSessionCache) => {
      rawList.push({
        phoneNumber: s.phoneNumber,
        userName: s.userName,
        roleLabel: s.roleLabel,
        token: s.token,
        expiresAt: s.expiresAt,
        loginAt: s.loginAt
      });
    });
    prefsRef.put(ACCOUNT_SESSIONS_KEY, JSON.stringify(rawList)).then(() => {
      return prefsRef.flush();
    }).catch((err: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'persist account sessions failed: %{public}s', JSON.stringify(err));
    });
  }

  // 演示账号按手机号查询（手机号为唯一登录标识）
  public findDemoAccountByPhone(phone: string): AuthAccount | null {
    const found = DEMO_ACCOUNTS.find((a: AuthAccount): boolean => a.phoneNumber === phone);
    return found === undefined ? null : found;
  }

  /**
   * 注册相关能力（供 RegisterPage 调用）：
   * - isAccountNameTaken：仅拦截内置演示账号，真实唯一性由后端提交校验
   * - isPhoneRegistered：仅拦截内置演示账号，真实唯一性由后端提交校验
   * - addRegisteredAccount：注册成功后落内存并持久化到 Preferences
   */
  // 后端是账号唯一性的最终来源；本地 registeredAccounts 可能来自旧安装缓存，不能单独阻止重新注册。
  public isAccountNameTaken(accountName: string): boolean {
    const normalized = accountName.trim();
    if (normalized.length === 0) {
      return false;
    }
    return DEMO_ACCOUNTS.some((a: AuthAccount): boolean => a.userName === normalized);
  }

  public isPhoneRegistered(phone: string): boolean {
    const normalized = phone.trim();
    if (normalized.length === 0) {
      return false;
    }
    return DEMO_ACCOUNTS.some((a: AuthAccount): boolean => a.phoneNumber === normalized);
  }

  public async addRegisteredAccount(account: RegisteredAccount): Promise<string> {
    const payload: RegisterPayload = {
      accountName: account.accountName,
      realName: account.realName,
      elderName: account.elderName,
      relation: account.relation,
      affiliation: account.affiliation,
      roleCode: account.roleCode,
      phoneNumber: account.phoneNumber,
      password: account.password
    };
    try {
      await backendRegister(payload);
      // 后端已保存账号；本地仅保留展示和回填所需的账号缓存（不保存密码）
      account.password = ''; // 后端保存密码哈希；客户端不缓存密码或可逆密文
      this.registeredAccounts.push(account);
      this.persistRegisteredAccounts();
      hilog.info(LOG_DOMAIN, LOG_TAG, 'account registered via backend: %{public}s (%{public}s)',
        account.accountName, findRoleDefinition(account.roleCode).roleLabel);
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  // —— 登录失败计数与锁定（内存 mock，未注册不计数）——

  private recordLoginFail(phone: string, isDemo: boolean): string {
    const prev: number | undefined = this.failCounts[phone];
    const fails = (prev === undefined ? 0 : prev) + 1;
    const remain = AuthLimits.LOGIN_MAX_FAILS - fails;
    if (remain <= 0) {
      this.failCounts[phone] = 0;
      this.lockUntil[phone] = Date.now() + AuthLimits.LOGIN_LOCK_MS;
      return `${AuthMessages.LOGIN_LOCKED_PREFIX}${Math.ceil(AuthLimits.LOGIN_LOCK_MS / 1000)}` +
        `${AuthMessages.LOGIN_LOCKED_SUFFIX}`;
    }
    this.failCounts[phone] = fails;
    if (isDemo) {
      return `登录密码错误，还可尝试 ${remain} 次机会（演示密码：123456）`;
    }
    return `登录密码错误，还可尝试 ${remain} 次机会`;
  }

  private lockRemainSeconds(phone: string): number {
    const until: number | undefined = this.lockUntil[phone];
    if (until === undefined || until <= Date.now()) {
      return 0;
    }
    return Math.ceil((until - Date.now()) / 1000);
  }

  private clearLoginFails(phone: string): void {
    this.failCounts[phone] = 0;
    this.lockUntil[phone] = 0;
  }

  private findRegisteredAccountByPhone(phone: string): RegisteredAccount | null {
    const found = this.registeredAccounts.find((a: RegisteredAccount): boolean => a.phoneNumber === phone);
    return found === undefined ? null : found;
  }

  private restoreRegisteredAccounts(raw: string): void {
    try {
      const parsed = JSON.parse(raw) as RegisteredAccountRaw[];
      if (parsed === null || !Array.isArray(parsed)) {
        return;
      }
      for (let idx = 0; idx < parsed.length; idx++) {
        const item = parsed[idx];
        const roleCode = roleKindFromText(item.roleCode);
        if (roleCode === null || typeof item.accountName !== 'string' || typeof item.realName !== 'string' ||
          typeof item.relation !== 'string' || typeof item.phoneNumber !== 'string' ||
          typeof item.password !== 'string') {
          continue;
        }
        // 旧版本地注册数据无 elderName/affiliation 字段，容缺为空串
        const elderName = typeof item.elderName === 'string' ? item.elderName : '';
        const affiliation = typeof item.affiliation === 'string' ? item.affiliation : '';
        this.registeredAccounts.push(new RegisteredAccount(item.accountName, item.realName, elderName,
          item.relation, affiliation, roleCode, item.phoneNumber, ''));
      }
      hilog.info(LOG_DOMAIN, LOG_TAG, 'registered accounts restored: %{public}d', this.registeredAccounts.length);
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'restore registered accounts failed: %{public}s', JSON.stringify(err));
    }
  }

  private persistRegisteredAccounts(): void {
    const prefsRef = this.prefs;
    if (prefsRef === null) {
      return;
    }
    const rawList: RegisteredAccountRaw[] = [];
    this.registeredAccounts.forEach((a: RegisteredAccount) => {
      rawList.push({
        accountName: a.accountName,
        realName: a.realName,
        elderName: a.elderName,
        relation: a.relation,
        affiliation: a.affiliation,
        roleCode: a.roleCode,
        phoneNumber: a.phoneNumber,
        password: ''
      });
    });
    prefsRef.put(REGISTERED_ACCOUNTS_KEY, JSON.stringify(rawList)).then(() => {
      return prefsRef.flush();
    }).catch((err: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'persist registered accounts failed: %{public}s', JSON.stringify(err));
    });
  }

  private restoreSession(raw: string): void {
    try {
      const parsed = JSON.parse(raw) as SessionRaw;
      if (parsed === null || parsed === undefined) {
        return;
      }
      const roleCode = roleKindFromText(parsed.roleCode);
      if (roleCode === null) {
        return;
      }
      // 会话有效期 7 天（第四类安全要求）：过期或旧版本无时间戳的会话作废并清理持久化键
      const loginAt = typeof parsed.loginAt === 'number' ? parsed.loginAt : 0;
      if (loginAt <= 0 || Date.now() - loginAt > AuthLimits.SESSION_TTL_MS) {
        hilog.info(LOG_DOMAIN, LOG_TAG, 'session expired for: %{public}s', parsed.userName);
        this.deleteSessionKey();
        return;
      }
      this.currentUser = new LoginUser(parsed.userName, parsed.phoneNumber, roleCode, parsed.roleLabel,
        typeof parsed.dataScope === 'string' ? parsed.dataScope : '');
      hilog.info(LOG_DOMAIN, LOG_TAG, 'session restored: %{public}s', parsed.userName);
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'restore session failed: %{public}s', JSON.stringify(err));
    }
  }

  private deleteSessionKey(): void {
    const prefsRef = this.prefs;
    if (prefsRef === null) {
      return;
    }
    prefsRef.delete(SESSION_KEY).then(() => {
      return prefsRef.flush();
    }).catch((err: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'delete expired session failed: %{public}s', JSON.stringify(err));
    });
  }

  private persistSession(): void {
    const prefsRef = this.prefs;
    const user = this.currentUser;
    if (prefsRef === null || user === null) {
      return;
    }
    const raw: SessionRaw = {
      userName: user.userName,
      phoneNumber: user.phoneNumber,
      roleCode: user.roleCode,
      roleLabel: user.roleLabel,
      dataScope: user.dataScope,
      loginAt: Date.now()
    };
    prefsRef.put(SESSION_KEY, JSON.stringify(raw)).then(() => {
      return prefsRef.flush();
    }).catch((err: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'persist session failed: %{public}s', JSON.stringify(err));
    });
  }

  private persistBackendToken(token: string): void {
    const prefsRef = this.prefs;
    if (prefsRef === null) {
      return;
    }
    prefsRef.put(BACKEND_TOKEN_KEY, token).then(() => {
      return prefsRef.flush();
    }).catch((err: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'persist backend token failed: %{public}s', JSON.stringify(err));
    });
  }
}

export const AuthStore: AccountStore = new AccountStore();

