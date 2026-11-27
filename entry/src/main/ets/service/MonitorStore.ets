import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { vibrator } from '@kit.SensorServiceKit';
import { AuthStore } from './AuthStore';
import { RolePermission } from '../model/AuthModels';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DayHourlyProfile } from '../common/ActivityRhythm';
import {
  AlertLevelName,
  AlertRecord,
  AlertStatusName,
  CommunityPost,
  CommunityTopicKind,
  ContactPerson,
  DailyActivityCount,
  DeviceKind,
  DoorEventRecord,
  MonitorDevice,
  PostComment,
  PushTargetRecord,
  alertKindFromText,
  alertLevelFromText,
  alertStatusFromText,
  pushLevelFromText
} from '../model/MonitorModels';
import { formatDateKey, formatFullDateTime } from '../common/FormatUtils';
import {
  AlertData,
  AlertsData,
  BackendError,
  CommentData,
  ContactData,
  DailyActivityItem,
  DeviceData,
  DoorEventData,
  OverviewData,
  PostData,
  SensorLatestData,
  UserNotificationData,
  UserNotificationsData,
  addContact as backendAddContact,
  confirmAlert as backendConfirmAlert,
  createComment as backendCreateComment,
  createPost as backendCreatePost,
  deleteContact as backendDeleteContact,
  getActivityToday as backendGetActivityToday,
  getAlerts as backendGetAlerts,
  getContacts as backendGetContacts,
  getDailyActivity as backendGetDailyActivity,
  getDevices as backendGetDevices,
  getDoorEvents as backendGetDoorEvents,
  getNotifications as backendGetNotifications,
  getOverview as backendGetOverview,
  getPosts as backendGetPosts,
  getSensorsLatest as backendGetSensorsLatest,
  getSensorsStatus as backendGetSensorsStatus,
  handleAlert as backendHandleAlert,
  markNotificationsRead as backendMarkNotificationsRead,
  reorderContacts as backendReorderContacts,
  togglePostLike as backendTogglePostLike,
  updateContact as backendUpdateContact,
  updateContactNotify as backendUpdateContactNotify
} from './BackendApi';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'MonitorStore';
const TICK_INTERVAL_MS: number = 1000;
const MONITOR_PREFS_NAME: string = 'elder_monitor_store_v1';
// 紧急预警震动：优先预置告警振效（与系统振感风格一致），机型不支持时回退定长震动
const EMERGENCY_VIBRATE_DURATION_MS: number = 800;
const EMERGENCY_VIBRATE_EFFECT_ID: string = 'haptic.notice.warning';
// 逐小时轮廓历史保留天数（约一个月，基线只用最近 14 天，多留余量供统计页回看）
const HOURLY_HISTORY_LIMIT: number = 30;

// 逐小时轮廓历史的本地持久化格式（JSON）：[{ d: '2026-11-12', c: [24 个数字] }]
interface HourlyProfileRaw {
  d: string;
  c: number[];
}

const DEVICE_KIND_MAP: Record<string, DeviceKind> = {
  'GATEWAY': DeviceKind.GATEWAY,
  'PIR': DeviceKind.PIR,
  'DOOR': DeviceKind.DOOR,
  'TEMP_HUMIDITY': DeviceKind.TEMP_HUMIDITY,
  'SOS_BUTTON': DeviceKind.SOS_BUTTON,
  'SMOKE': DeviceKind.SMOKE,
  'GAS': DeviceKind.GAS,
  'SIREN': DeviceKind.SIREN
};

function deviceKindFromText(text: string): DeviceKind {
  const kind = DEVICE_KIND_MAP[text];
  return kind === undefined ? DeviceKind.GATEWAY : kind;
}

function communityTopicFromText(text: string): CommunityTopicKind {
  if (text === 'help') {
    return CommunityTopicKind.HELP;
  }
  if (text === 'notice') {
    return CommunityTopicKind.NOTICE;
  }
  return CommunityTopicKind.SHARE;
}

function communityTopicToText(kind: CommunityTopicKind): string {
  if (kind === CommunityTopicKind.HELP) {
    return 'help';
  }
  if (kind === CommunityTopicKind.NOTICE) {
    return 'notice';
  }
  return 'share';
}

/**
 * 监测数据统一入口。
 *
 * 数据源只有后端：华为云 IoTDA 的轮询、阈值判定、活动累计、门磁事件和预警
 * 全部在 backend 完成；App 只通过 BackendApi 读取快照/列表并回写操作。
 * 这里不再保留华为云直连、本地种子数据或本地阈值报警分支。
 */
@ObservedV2
export class MonitorStore {
  @Trace elderName: string = '';
  @Trace elderAge: number = 0;
  @Trace elderAgeAvailable: boolean = false;
  @Trace elderAddress: string = '';
  @Trace guardianName: string = '';
  @Trace guardianRoleLabel: string = '';

  @Trace nowMs: number = Date.now();
  @Trace temperature: number = 0;
  @Trace temperatureAvailable: boolean = false;
  @Trace humidity: number = 0;
  @Trace humidityAvailable: boolean = false;
  @Trace envUpdatedTime: number = 0;
  @Trace cloudReportTimeAvailable: boolean = false;
  @Trace lastActivityTime: number = 0;
  @Trace motionTimestampAvailable: boolean = false;
  @Trace motionDetected: boolean = false;
  @Trace motionStateAvailable: boolean = false;
  @Trace todayActivityCount: number = 0;
  @Trace todayHourlyCounts: number[] = [];
  @Trace doorEvents: DoorEventRecord[] = [];
  @Trace devices: MonitorDevice[] = [];
  @Trace contacts: ContactPerson[] = [];
  @Trace alerts: AlertRecord[] = [];
  @Trace communityPosts: CommunityPost[] = [];
  @Trace historyCounts: DailyActivityCount[] = [];
  @Trace sirenActive: boolean = false;
  @Trace highRiskAlertActive: boolean = false;
  @Trace smokeAlarm: boolean = false;
  @Trace smokeAlarmAvailable: boolean = false;
  @Trace gasAlarm: boolean = false;
  @Trace gasAlarmAvailable: boolean = false;
  @Trace sosPressed: boolean = false;
  @Trace sosAvailable: boolean = false;
  @Trace gatewayOnline: boolean = false;
  @Trace gatewayBootTime: number = 0;
  @Trace reportTotalCount: number = 0;
  @Trace latestAlertId: string = '';
  @Trace cloudConfigured: boolean = false;
  @Trace cloudOnline: boolean = false;
  // —— 她的一天：逐小时轮廓历史（N-of-1 个人基线；Aman 2026 / Callow 2026）——
  @Trace hourlyProfileHistory: DayHourlyProfile[] = [];
  // —— SOS 常驻紧急提示：用户点「我已知晓」置 true；传感器报告新的按下沿复位 false ——
  @Trace sosAcknowledged: boolean = false;
  // —— 声光/高危红色报警弹层：确认前常驻首页；用户点「我已知晓」置 true，
  // 新的声光触发沿或新的未处置高危/紧急预警复位 false ——
  @Trace sirenAcknowledged: boolean = false;

  private currentDayKey: string = formatDateKey(Date.now());
  private tickTimerId: number = -1;
  private initialized: boolean = false;
  private backendTimerId: number = -1;
  private backendBusy: boolean = false;
  private backendTickCount: number = 0;
  // 账号通知轮询与发布互斥：拉取→授权→发布→回执全程串行，避免 tick 重入
  private notificationBusy: boolean = false;
  private activeScope: string = '';
  private contactIdByPhone: Record<string, number> = {};
  // 社区写操作与 30 秒轮询互斥：写请求进行中/写完成后，丢弃早于写操作的列表响应，避免旧状态覆盖点赞
  private communityWriteBusy: boolean = false;
  private communityRevision: number = 0;
  // 逐小时轮廓历史的 Preferences 句柄与当前身份域存储键
  private hourlyPrefs: preferences.Preferences | null = null;
  private hourlyScopeStorageKey: string = '';
  // 留存 UIAbilityContext：通知授权请求（requestEnableNotification(context)）需绑定 Ability 上下文
  private abilityContext: common.UIAbilityContext | null = null;
  // 后台守护长时任务（DATA_TRANSFER）：申请成功后进程退后台不被挂起，轮询与通知链持续运行
  private backgroundTaskRunning: boolean = false;

  public init(context?: common.UIAbilityContext): void {
    if (this.initialized) {
      this.startTick();
      return;
    }
    this.initialized = true;
    if (context !== undefined) {
      this.abilityContext = context;
      this.loadHourlyHistoryStore(context);
    }
    this.startTick();
    hilog.info(LOG_DOMAIN, LOG_TAG, 'backend-only data mode, waiting for login');
  }

  // —— 逐小时轮廓历史：本地持久化（Preferences，按登录身份域分键）——
  // 数据来源为后端 todayHourlyCounts 的每次成功快照；逐日归档形成本人基线样本池。

  private loadHourlyHistoryStore(context: common.UIAbilityContext): void {
    preferences.getPreferences(context, { name: MONITOR_PREFS_NAME })
      .then((prefsHandle: preferences.Preferences) => {
        this.hourlyPrefs = prefsHandle;
        hilog.info(LOG_DOMAIN, LOG_TAG, 'hourly history prefs ready');
      })
      .catch((err: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'load monitor prefs failed: %{public}s', JSON.stringify(err));
      });
  }

  private hourlyStorageKeyForScope(scope: string): string {
    let sanitized = '';
    for (let i = 0; i < scope.length; i++) {
      const ch = scope.charAt(i);
      const kept = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
        (ch >= '0' && ch <= '9') || ch === '_';
      sanitized += kept ? ch : '_';
    }
    return `hourly_${sanitized}`;
  }

  // 登录身份域变化时（登录/切换账号）重载该域的轮廓历史；await 确保先载入再开始归档
  private async reloadHourlyHistory(): Promise<void> {
    this.hourlyScopeStorageKey = this.hourlyStorageKeyForScope(AuthStore.scopeKey);
    const prefs = this.hourlyPrefs;
    if (prefs === null) {
      this.hourlyProfileHistory = [];
      return;
    }
    try {
      const value = await prefs.get(this.hourlyScopeStorageKey, '');
      if (typeof value === 'string' && value.length > 0) {
        this.hourlyProfileHistory = this.parseHourlyHistory(value);
      } else {
        this.hourlyProfileHistory = [];
      }
    } catch (err) {
      this.hourlyProfileHistory = [];
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'reload hourly history failed: %{public}s', JSON.stringify(err));
    }
  }

  // JSON.parse 结果视为不透明：一次性 cast 到命名 Raw 模型，再逐字段 typeof 校验后拷入严格模型
  private parseHourlyHistory(text: string): DayHourlyProfile[] {
    const rawList = JSON.parse(text) as HourlyProfileRaw[];
    const list: DayHourlyProfile[] = [];
    if (!Array.isArray(rawList)) {
      return list;
    }
    for (let i = 0; i < rawList.length; i++) {
      const raw = rawList[i];
      if (typeof raw.d !== 'string' || !Array.isArray(raw.c)) {
        continue;
      }
      const counts: number[] = [];
      let valid = raw.c.length === 24;
      for (let h = 0; valid && h < raw.c.length; h++) {
        const value = raw.c[h];
        if (typeof value === 'number' && value >= 0) {
          counts.push(value);
        } else {
          valid = false;
        }
      }
      if (valid && counts.length === 24) {
        const profile = new DayHourlyProfile();
        profile.dateKey = raw.d;
        profile.counts = counts;
        list.push(profile);
      }
    }
    return list;
  }

  private persistHourlyHistory(): void {
    const prefs = this.hourlyPrefs;
    if (prefs === null || this.hourlyScopeStorageKey.length === 0) {
      return;
    }
    const rawList: HourlyProfileRaw[] = [];
    for (let i = 0; i < this.hourlyProfileHistory.length; i++) {
      const profile = this.hourlyProfileHistory[i];
      const raw: HourlyProfileRaw = { d: profile.dateKey, c: profile.counts.slice() };
      rawList.push(raw);
    }
    const key = this.hourlyScopeStorageKey;
    prefs.put(key, JSON.stringify(rawList))
      .then(() => {
        return prefs.flush();
      })
      .catch((err: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'persist hourly history failed: %{public}s', JSON.stringify(err));
      });
  }

  // 归档/更新某日轮廓：同日覆盖、异日插入并按日期排序、超出上限裁剪；变化后异步落盘
  public upsertHourlyProfile(dateKey: string, counts: number[]): void {
    if (dateKey.length === 0 || counts.length === 0) {
      return;
    }
    let changed = false;
    let found = false;
    const list = this.hourlyProfileHistory.slice();
    for (let i = 0; i < list.length; i++) {
      if (list[i].dateKey === dateKey) {
        found = true;
        if (this.hourlyCountsDiffer(list[i].counts, counts)) {
          list[i].counts = counts.slice();
          changed = true;
        }
        break;
      }
    }
    if (!found) {
      const profile = new DayHourlyProfile();
      profile.dateKey = dateKey;
      profile.counts = counts.slice();
      list.push(profile);
      list.sort((a: DayHourlyProfile, b: DayHourlyProfile): number => a.dateKey < b.dateKey ? -1 : 1);
      changed = true;
    }
    if (list.length > HOURLY_HISTORY_LIMIT) {
      list.splice(0, list.length - HOURLY_HISTORY_LIMIT);
      changed = true;
    }
    if (changed) {
      // 整体替换触发 @Trace 刷新；历史数组仅在变化时重建，避免每 10 秒无谓刷新
      this.hourlyProfileHistory = list;
      this.persistHourlyHistory();
    }
  }

  private hourlyCountsDiffer(a: number[], b: number[]): boolean {
    if (a.length !== b.length) {
      return true;
    }
    for (let i = 0; i < a.length; i++) {
      if (a[i] !== b[i]) {
        return true;
      }
    }
    return false;
  }

  // 基线读取入口：最近若干天的逐小时轮廓（调用方负责剔除今日后送入 ActivityRhythm）
  public getBaselineHourlyProfiles(): DayHourlyProfile[] {
    return this.hourlyProfileHistory.slice();
  }

  // 近 days 天日总量（来自后端 30 天史，供「仅日总量基线」分支）
  public getDailyTotalsRecent(days: number): number[] {
    const totals: number[] = [];
    const list = this.historyCounts.slice(-days);
    for (let i = 0; i < list.length; i++) {
      totals.push(list[i].count);
    }
    return totals;
  }

  // —— 后端数据同步（登录后启动；1 秒传感器/设备/老人档案/权限，10 秒预警与社区）——

  public startBackendSync(): void {
    if (this.backendTimerId !== -1) {
      return;
    }
    this.backendTickCount = 0;
    this.refreshAllFromBackend();
    this.backendTimerId = setInterval(() => {
      this.backendTickCount += 1;
      if (this.backendBusy) {
        return;
      }
      this.runBackendTick();
    }, TICK_INTERVAL_MS);
    // 后台守护长时任务：登录同步启动即申请，退后台轮询/通知链不停
    this.startGuardianBackgroundTask();
    hilog.info(LOG_DOMAIN, LOG_TAG, 'backend sync started');
  }

  public stopBackendSync(): void {
    if (this.backendTimerId !== -1) {
      clearInterval(this.backendTimerId);
      this.backendTimerId = -1;
    }
    this.activeScope = '';
    this.resetCareData();
    this.communityPosts = [];
    this.stopGuardianBackgroundTask();
    hilog.info(LOG_DOMAIN, LOG_TAG, 'backend sync stopped');
  }

  private resetCareData(): void {
    this.elderName = '';
    this.elderAge = 0;
    this.elderAgeAvailable = false;
    this.elderAddress = '';
    this.devices = [];
    this.alerts = [];
    this.contacts = [];
    this.contactIdByPhone = {};
    this.historyCounts = [];
    this.doorEvents = [];
    this.todayHourlyCounts = this.emptyHourlyCounts();
    this.todayActivityCount = 0;
    this.reportTotalCount = 0;
    this.temperatureAvailable = false;
    this.humidityAvailable = false;
    this.motionTimestampAvailable = false;
    this.motionStateAvailable = false;
    this.smokeAlarmAvailable = false;
    this.gasAlarmAvailable = false;
    this.sirenActive = false;
    this.highRiskAlertActive = false;
    this.latestAlertId = '';
    this.gatewayOnline = false;
    this.gatewayBootTime = 0;
    this.cloudOnline = false;
    this.cloudConfigured = false;
    this.cloudReportTimeAvailable = false;
    this.envUpdatedTime = 0;
    this.sosAcknowledged = false;
    this.sirenAcknowledged = false;
  }

  private async runBackendTick(): Promise<void> {
    this.backendBusy = true;
    try {
      await AuthStore.refreshUser();
      if (!AuthStore.isLoggedIn()) {
        this.stopBackendSync();
        return;
      }
      const changed = this.activeScope !== AuthStore.scopeKey;
      if (changed) {
        this.resetCareData();
        this.communityPosts = [];
        this.activeScope = AuthStore.scopeKey;
        // 身份域切换：先重载该域的逐小时轮廓历史，再开始本轮数据归档
        await this.reloadHourlyHistory();
      }
      await this.fetchSensors();
      await this.fetchDevices();
      await this.fetchOverview();
      // 账号通知（真实推送）：每秒拉取未读，拉到即发布系统通知并回执已读
      await this.fetchNotifications();
      if (changed || this.backendTickCount % 10 === 0) {
        await this.fetchAlerts();
        await this.fetchSecondary();
      }
    } finally {
      this.backendBusy = false;
    }
  }

  private async refreshAllFromBackend(): Promise<void> {
    if (!this.backendBusy) {
      this.activeScope = '';
      await this.runBackendTick();
    }
  }

  private emptyHourlyCounts(): number[] {
    const counts: number[] = [];
    for (let i = 0; i < 24; i++) {
      counts.push(0);
    }
    return counts;
  }

  private backendErrorMessage(err: Object): string {
    if (err instanceof BackendError) {
      return err.message;
    }
    return '无法连接后端服务，请确认后端已启动';
  }

  private async fetchSensors(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_REALTIME) || AuthStore.hasPermission(RolePermission.VIEW_DEVICES))) { return; }
    try {
      const data: SensorLatestData = await backendGetSensorsLatest();
      this.temperatureAvailable = data.temperatureAvailable;
      if (data.temperatureAvailable) {
        this.temperature = Math.round(data.temperature * 10) / 10;
      }
      this.humidityAvailable = data.humidityAvailable;
      if (data.humidityAvailable) {
        this.humidity = Math.round(data.humidity);
      }
      this.motionTimestampAvailable = data.motionTimestampAvailable;
      if (data.motionTimestampAvailable) {
        this.lastActivityTime = data.lastActivityMs;
      }
      this.motionStateAvailable = data.motionStateAvailable;
      if (data.motionStateAvailable) {
        this.motionDetected = data.motionDetected;
      }
      this.smokeAlarmAvailable = data.smokeAlarmAvailable;
      if (data.smokeAlarmAvailable) {
        this.smokeAlarm = data.smokeAlarm;
      }
      this.gasAlarmAvailable = data.gasAlarmAvailable;
      if (data.gasAlarmAvailable) {
        this.gasAlarm = data.gasAlarm;
      }
      const wasSosPressed = this.sosPressed;
      this.sosAvailable = data.sosAvailable;
      if (data.sosAvailable) {
        this.sosPressed = data.sosPressed;
      }
      if (data.sosPressed && !wasSosPressed) {
        // SOS 是最高优先级事件：传感器快照一变 true 就立即补拉预警，
        // 不等 10 秒预警轮询，保证预警列表和主页弹层尽快同步。
        // 新一次按下沿：复位用户确认位，首页常驻紧急提示重新出现，直到用户再次确认。
        this.sosAcknowledged = false;
        this.fetchAlerts();
      }
      if (data.doorFrontAvailable) {
        const door = this.findDevice('dev-door-01');
        if (door !== undefined) {
          // 只同步门磁开合状态；online/freshness 统一由 /devices 维护，
          // 避免传感器 2 秒轮询把已过期的设备反复置为在线而闪烁。
          door.openedState = data.doorFrontOpened;
        }
      }
      const wasSirenActive = this.sirenActive;
      this.sirenActive = data.sirenOn;
      if (this.sirenActive && !wasSirenActive) {
        // 声光报警新的触发沿：复位确认位，首页红色弹层重新常驻，直到用户再次点「我已知晓」
        this.sirenAcknowledged = false;
      }
      // 网关状态只由设备列表维护，避免两个接口的状态轮流覆盖导致闪烁。
      this.cloudConfigured = data.cloud.configured;
      this.cloudOnline = data.cloud.online && data.online;
      this.envUpdatedTime = data.reportMs;
      this.cloudReportTimeAvailable = data.reportMs > 0;
    } catch (err) {
      this.cloudOnline = false;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch sensors failed: %{public}s', JSON.stringify(err));
    }
  }

  private async fetchAlerts(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_ALERTS))) { return; }
    try {
      const prevLatestAlertId = this.latestAlertId;
      const data: AlertsData = await backendGetAlerts(100);
      const list: AlertRecord[] = [];
      for (let i = 0; i < data.alerts.length; i++) {
        list.push(this.mapAlert(data.alerts[i]));
      }
      this.alerts = list;
      this.latestAlertId = list.length > 0 ? list[0].alertId : '';
      let highRiskOpen = false;
      for (let i = 0; i < list.length; i++) {
        const alert = list[i];
        if (alert.status !== AlertStatusName.HANDLED &&
          (alert.level === AlertLevelName.EMERGENCY || alert.level === AlertLevelName.HIGH)) {
          highRiskOpen = true;
          break;
        }
      }
      this.highRiskAlertActive = highRiskOpen;
      // 新的未处置高危/紧急预警到达：复位红色弹层确认位，弹层重新常驻首页直到确认
      if (list.length > 0 && list[0].alertId !== prevLatestAlertId &&
        (list[0].level === AlertLevelName.EMERGENCY || list[0].level === AlertLevelName.HIGH) &&
        list[0].status !== AlertStatusName.HANDLED) {
        this.sirenAcknowledged = false;
      }
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch alerts failed: %{public}s', JSON.stringify(err));
    }
  }

  private mapAlert(item: AlertData): AlertRecord {
    const record = new AlertRecord(item.alertId, alertKindFromText(item.kind),
      alertLevelFromText(item.level), item.title, item.detail, item.occurTime);
    record.status = alertStatusFromText(item.status);
    record.handlerName = item.handlerName;
    record.handleTime = item.handleTime;
    record.handleResult = item.handleResult;
    record.handleNote = item.handleNote;
    const targets: PushTargetRecord[] = [];
    for (let i = 0; i < item.pushTargets.length; i++) {
      const target = item.pushTargets[i];
      targets.push(new PushTargetRecord(target.contactName, target.role, target.delivered));
    }
    record.pushTargets = targets;
    return record;
  }

  // —— 账号通知（真实推送）——
  // 预警触发时后端按推送联系人手机号匹配当前账号并落 user_notifications；
  // 此处每秒拉取未读，发布系统通知（Notification Kit）后回执已读，
  // 已读回执联动后端把该联系人名下 alert_push_targets.delivered 置 1（详情页「已送达」）。

  private async fetchNotifications(): Promise<void> {
    if (this.notificationBusy) {
      return;
    }
    this.notificationBusy = true;
    try {
      const data: UserNotificationsData = await backendGetNotifications();
      if (data.notifications.length === 0) {
        return;
      }
      await this.ensureNotificationEnabled();
      const readIds: number[] = [];
      for (let i = 0; i < data.notifications.length; i++) {
        const published = await this.publishAlertNotification(data.notifications[i]);
        if (published) {
          readIds.push(data.notifications[i].id);
        }
      }
      if (readIds.length > 0) {
        await backendMarkNotificationsRead(readIds);
      }
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch notifications failed: %{public}s', JSON.stringify(err));
    } finally {
      this.notificationBusy = false;
    }
  }

  // 通知授权：先查授权状态，未授权则请求（首次弹系统授权弹窗，仅一次；用户拒绝后不再弹）
  private async ensureNotificationEnabled(): Promise<void> {
    try {
      const enabled: boolean = await notificationManager.isNotificationEnabled();
      if (enabled) {
        return;
      }
      // API 12 起无参重载已弃用：使用绑定 Ability 上下文的重载拉起授权弹窗
      const ctx = this.abilityContext;
      if (ctx !== null) {
        await notificationManager.requestEnableNotification(ctx);
      }
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'ensure notification enabled failed: %{public}d %{public}s',
        e.code, e.message);
    }
  }

  private async publishAlertNotification(item: UserNotificationData): Promise<boolean> {
    try {
      const request: notificationManager.NotificationRequest = {
        id: item.id,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: item.title,
            text: item.detail,
            additionalText: `${this.notificationLevelLabel(item.level)} · ${formatFullDateTime(item.occurTime)}`
          }
        },
        notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION
      };
      await notificationManager.publish(request);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'notification published: %{public}d', item.id);
      // 紧急预警发布成功即震动提醒（后台/息屏靠系统通知触达，震动强化紧急感知）
      if (item.level === 'EMERGENCY') {
        this.vibrateForEmergency();
      }
      return true;
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'publish notification failed: %{public}d %{public}s',
        e.code, e.message);
      return false;
    }
  }

  private notificationLevelLabel(level: string): string {
    if (level === 'EMERGENCY') {
      return '紧急预警';
    }
    if (level === 'HIGH') {
      return '高危预警';
    }
    if (level === 'MEDIUM') {
      return '中危预警';
    }
    return '安全提醒';
  }

  // —— 紧急预警震动（需求 F：紧急消息须带震动提醒）——
  // 发布系统通知成功后触发：优先预置告警振效（与系统振感风格一致），
  // 机型/系统不支持该效果时回退定长震动；系统振动开关关闭时静默失败不阻塞通知链。
  private vibrateForEmergency(): void {
    const attribute: vibrator.VibrateAttribute = { usage: 'notification' };
    const preset: vibrator.VibratePreset = {
      type: 'preset',
      effectId: EMERGENCY_VIBRATE_EFFECT_ID,
      count: 1
    };
    vibrator.startVibration(preset, attribute)
      .then((): void => {
        hilog.info(LOG_DOMAIN, LOG_TAG, 'emergency vibration started');
      })
      .catch((): void => {
        const fallback: vibrator.VibrateTime = {
          type: 'time',
          duration: EMERGENCY_VIBRATE_DURATION_MS
        };
        vibrator.startVibration(fallback, attribute)
          .then((): void => {
            hilog.info(LOG_DOMAIN, LOG_TAG, 'emergency vibration fallback started');
          })
          .catch((err: BusinessError): void => {
            hilog.warn(LOG_DOMAIN, LOG_TAG, 'emergency vibration failed: %{public}d %{public}s',
              err.code, err.message);
          });
      });
  }

  // —— 后台守护长时任务（需求 F：给予设备后台运行权限）——
  // DATA_TRANSFER 型长时任务：申请成功后进程退后台不被挂起，预警轮询与系统通知链
  // 持续运行；通知栏常驻系统生成的后台任务条目，点击经 wantAgent 拉起本 Ability 回到 App。
  // 使用 API 12+ 多类型签名（bgModes 字符串数组传配置项 "dataTransfer"）：
  // 旧枚举签名（BackgroundMode.DATA_TRANSFER）在 API 21+ 系统校验中被拒（9800005 bgMode invalid）。
  private async startGuardianBackgroundTask(): Promise<void> {
    if (this.backgroundTaskRunning) {
      return;
    }
    const ctx = this.abilityContext;
    if (ctx === null) {
      return;
    }
    try {
      const agentInfo: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: ctx.abilityInfo.bundleName,
          abilityName: ctx.abilityInfo.name
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0
      };
      const agent: WantAgent = await wantAgent.getWantAgent(agentInfo);
      const bgModes: string[] = ['dataTransfer'];
      await backgroundTaskManager.startBackgroundRunning(ctx, bgModes, agent);
      this.backgroundTaskRunning = true;
      hilog.info(LOG_DOMAIN, LOG_TAG, 'guardian background task started');
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'start background task failed: %{public}d %{public}s',
        e.code, e.message);
    }
  }

  private async stopGuardianBackgroundTask(): Promise<void> {
    if (!this.backgroundTaskRunning) {
      return;
    }
    const ctx = this.abilityContext;
    this.backgroundTaskRunning = false;
    if (ctx === null) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(ctx);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'guardian background task stopped');
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'stop background task failed: %{public}d %{public}s',
        e.code, e.message);
    }
  }

  private async fetchCommunity(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_COMMUNITY))) { return; }
    if (this.communityWriteBusy) {
      return;
    }
    const revisionAtStart = this.communityRevision;
    try {
      const data = await backendGetPosts(100);
      if (this.communityWriteBusy || revisionAtStart !== this.communityRevision) {
        // 列表请求期间发生了发帖/点赞/评论，本次响应可能是旧状态，丢弃
        return;
      }
      const previousById: Record<string, CommunityPost> = {};
      for (let i = 0; i < this.communityPosts.length; i++) {
        previousById[this.communityPosts[i].postId] = this.communityPosts[i];
      }
      const list: CommunityPost[] = [];
      for (let i = 0; i < data.posts.length; i++) {
        const row = data.posts[i];
        const previous = previousById[row.postId];
        if (previous !== undefined) {
          // 复用帖子对象：页面上的 postItem 与点赞修改的是同一个 @Trace 对象，
          // 避免每次轮询换新对象后 UI 仍持有旧对象，导致“只有特效、数字不变”。
          previous.authorName = row.authorName;
          previous.authorRole = row.authorRole;
          previous.topicKind = communityTopicFromText(row.topicKind);
          previous.content = row.content;
          previous.publishTime = row.publishTime;
          previous.likeCount = row.likeCount;
          previous.likedByMe = row.likedByMe;
          const comments: PostComment[] = [];
          for (let j = 0; j < row.comments.length; j++) {
            const comment = row.comments[j];
            comments.push(new PostComment(comment.commentId, comment.authorName, comment.content));
          }
          previous.comments = comments;
          list.push(previous);
        } else {
          list.push(this.mapPost(row));
        }
      }
      this.communityPosts = list;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch community failed: %{public}s', JSON.stringify(err));
    }
  }

  private mapPost(item: PostData): CommunityPost {
    const comments: PostComment[] = [];
    for (let i = 0; i < item.comments.length; i++) {
      const comment = item.comments[i];
      comments.push(new PostComment(comment.commentId, comment.authorName, comment.content));
    }
    return new CommunityPost(item.postId, item.authorName, item.authorRole,
      communityTopicFromText(item.topicKind), item.content, item.publishTime,
      item.likeCount, item.likedByMe, comments);
  }

  private async fetchContacts(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_CONTACTS))) { return; }
    try {
      const data: ContactData[] = await backendGetContacts();
      const list: ContactPerson[] = [];
      const ids: Record<string, number> = {};
      for (let i = 0; i < data.length; i++) {
        const item = data[i];
        ids[item.phoneNumber] = item.contactId;
        // 复用原对象原地更新：保持 ForEach 行身份稳定，
        // 避免整表重建新实例后旧行闭包引用旧对象、服务端新值刷不进 UI
        const previous = this.contacts.find((c: ContactPerson): boolean => c.phoneNumber === item.phoneNumber);
        if (previous !== undefined) {
          previous.contactName = item.contactName;
          previous.role = item.role;
          previous.notifyEnabled = item.notifyEnabled;
          previous.pushLevels = pushLevelFromText(item.pushLevels);
          previous.sortOrder = item.sortOrder;
          list.push(previous);
        } else {
          list.push(new ContactPerson(item.contactName, item.role, item.phoneNumber, item.notifyEnabled,
            pushLevelFromText(item.pushLevels), item.sortOrder));
        }
      }
      this.contacts = list;
      this.contactIdByPhone = ids;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch contacts failed: %{public}s', JSON.stringify(err));
    }
  }

  private async fetchDevices(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_DEVICES))) { return; }
    try {
      const data = await backendGetDevices();
      const previousById: Record<string, MonitorDevice> = {};
      for (let i = 0; i < this.devices.length; i++) {
        previousById[this.devices[i].deviceId] = this.devices[i];
      }
      const list: MonitorDevice[] = [];
      for (let i = 0; i < data.devices.length; i++) {
        const item: DeviceData = data.devices[i];
        const previous = previousById[item.deviceId];
        let device: MonitorDevice;
        if (previous !== undefined) {
          // 复用原对象，保持列表项身份稳定，避免每秒整行重建造成设备页闪烁。
          device = previous;
          device.name = item.name;
          device.roomName = item.roomName;
          device.kind = deviceKindFromText(item.kind);
          device.online = item.online;
          device.batteryPercent = item.batteryPercent;
          device.signalBars = item.signalBars;
          device.lastReportTime = item.lastReportTime;
          device.mainsPowered = item.mainsPowered;
        } else {
          device = new MonitorDevice(item.deviceId, item.name, item.roomName,
            deviceKindFromText(item.kind), item.online, item.batteryPercent, item.signalBars,
            item.lastReportTime, item.mainsPowered);
        }
        device.batteryAvailable = item.batteryAvailable;
        device.cloudBound = item.cloudBound;
        device.freshness = item.freshness;
        device.openedState = item.openedState;
        device.openedAt = item.openedAt;
        list.push(device);
      }
      this.devices = list;
      this.reportTotalCount = data.todayReportCount;
      this.gatewayBootTime = data.serverUptimeMs > 0 ? Date.now() - data.serverUptimeMs : 0;
      // 开发板在线状态以传感器为准：没有任何传感器在线时，开发板判定为离线。
      // 不再直接使用网关设备自身的 online 字段，避免云端/种子数据把网关单独置为在线导致状态闪烁。
      let gatewayOnline = false;
      let gatewayDevice: MonitorDevice | undefined = undefined;
      for (let i = 0; i < list.length; i++) {
        if (list[i].kind === DeviceKind.GATEWAY) {
          gatewayDevice = list[i];
        } else if (list[i].online) {
          gatewayOnline = true;
        }
      }
      if (gatewayDevice !== undefined) {
        gatewayDevice.online = gatewayOnline;
      }
      this.gatewayOnline = gatewayOnline;
      // 设备页底部“开发板实时同步”文案与网关状态保持同一数据源。
      this.cloudOnline = gatewayOnline;
    } catch (err) {
      this.devices.forEach((device: MonitorDevice) => { device.online = false; });
      this.gatewayOnline = false;
      this.cloudOnline = false;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch devices failed: %{public}s', JSON.stringify(err));
    }
  }

  private async fetchActivity(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_REALTIME) || AuthStore.hasPermission(RolePermission.VIEW_STATS))) { return; }
    try {
      const today = await backendGetActivityToday();
      this.todayActivityCount = today.todayActivityCount;
      this.todayHourlyCounts = today.hourlyCounts;
      this.currentDayKey = today.dateKey;
      // 归档今日逐小时轮廓（同日覆盖、日切自然翻页），为「她的一天」积累本人基线
      this.upsertHourlyProfile(today.dateKey, today.hourlyCounts);
      if (today.lastActivityTime > 0) {
        this.lastActivityTime = today.lastActivityTime;
        this.motionTimestampAvailable = true;
      }
      const daily: DailyActivityItem[] = await backendGetDailyActivity(30);
      const history: DailyActivityCount[] = [];
      for (let i = 0; i < daily.length; i++) {
        const item = daily[i];
        if (item.dateKey !== today.dateKey) {
          history.push(new DailyActivityCount(item.dateLabel, item.dateKey, item.count));
        }
      }
      this.historyCounts = history;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch activity failed: %{public}s', JSON.stringify(err));
    }
  }

  private async fetchDoorEvents(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_REALTIME) || AuthStore.hasPermission(RolePermission.VIEW_STATS))) { return; }
    // E 数据可见性：门窗出入明细属完全数据范围（FULL）专属，照护范围（CARE）账号跳过拉取，
    // 后端同样拒绝（403），这里前置跳过可避免每次轮询产生无谓的拒绝审计记录
    if (AuthStore.currentDataScope() !== 'FULL') {
      if (this.doorEvents.length > 0) {
        this.doorEvents = [];
      }
      return;
    }
    try {
      const data: DoorEventData[] = await backendGetDoorEvents(30);
      const list: DoorEventRecord[] = [];
      for (let i = 0; i < data.length; i++) {
        const item = data[i];
        list.push(new DoorEventRecord(item.recordId, item.doorName, item.openState, item.occurTime));
      }
      this.doorEvents = list;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch door events failed: %{public}s', JSON.stringify(err));
    }
  }

  private async fetchOverview(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_REALTIME))) { return; }
    try {
      const data: OverviewData = await backendGetOverview();
      // 老人身份取监测居所（source home）档案：任何授权账号看到的都是被监测老人本人的数据；
      // 问候署名（guardianName）保持登录账号（applyLoginUser 设置），不随监测家庭主监护人覆盖
      this.elderName = data.elder.elderName;
      this.elderAge = data.elder.elderAge;
      this.elderAgeAvailable = data.elder.ageAvailable;
      this.elderAddress = data.elder.address;
      this.todayActivityCount = data.activity.todayActivityCount;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch overview failed: %{public}s', JSON.stringify(err));
    }
  }

  // 编辑资料保存后刷新首页老人档案/住址展示（AppStore 侧公开入口）
  public async refreshOverview(): Promise<void> {
    await this.fetchOverview();
  }

  private async fetchSensorStatus(): Promise<void> {
    if (!(AuthStore.hasPermission(RolePermission.VIEW_REALTIME) || AuthStore.hasPermission(RolePermission.VIEW_DEVICES))) { return; }
    try {
      const data = await backendGetSensorsStatus();
      this.reportTotalCount = data.todayReportCount;
      this.cloudConfigured = data.configured;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'fetch sensor status failed: %{public}s', JSON.stringify(err));
    }
  }

  private async fetchSecondary(): Promise<void> {
    await this.fetchCommunity();
    await this.fetchContacts();
    await this.fetchActivity();
    await this.fetchDoorEvents();
    await this.fetchSensorStatus();
  }

  public startTick(): void {
    if (this.tickTimerId !== -1) {
      return;
    }
    this.tickTimerId = setInterval(() => {
      this.nowMs = Date.now();
      this.currentDayKey = formatDateKey(this.nowMs);
    }, TICK_INTERVAL_MS);
  }

  public stopTick(): void {
    if (this.tickTimerId !== -1) {
      clearInterval(this.tickTimerId);
      this.tickTimerId = -1;
    }
    this.stopBackendSync();
  }

  public async addCommunityPost(content: string, topicKind: CommunityTopicKind): Promise<string> {
    this.communityWriteBusy = true;
    this.communityRevision += 1;
    try {
      const created: PostData = await backendCreatePost(content, communityTopicToText(topicKind));
      this.communityPosts.unshift(this.mapPost(created));
      this.communityWriteBusy = false;
      await this.fetchCommunity();
      return '';
    } catch (err) {
      this.communityWriteBusy = false;
      return this.backendErrorMessage(err);
    }
  }

  public async addComment(postId: string, content: string): Promise<string> {
    const post = this.communityPosts.find((item: CommunityPost): boolean => item.postId === postId);
    if (post === undefined) {
      return '帖子不存在或已被删除';
    }
    this.communityWriteBusy = true;
    this.communityRevision += 1;
    try {
      const created: CommentData = await backendCreateComment(postId, content);
      const current = this.communityPosts.find((item: CommunityPost): boolean => item.postId === postId);
      if (current !== undefined) {
        const nextComments: PostComment[] = current.comments.slice();
        nextComments.push(new PostComment(created.commentId, created.authorName, created.content));
        current.comments = nextComments;
      }
      this.communityWriteBusy = false;
      // 立即重新拉取列表，保证评论数和评论内容马上显示，不依赖 30 秒轮询
      await this.fetchCommunity();
      return '';
    } catch (err) {
      this.communityWriteBusy = false;
      return this.backendErrorMessage(err);
    }
  }

  public async togglePostLike(postId: string): Promise<void> {
    const post = this.communityPosts.find((item: CommunityPost): boolean => item.postId === postId);
    if (post === undefined) {
      return;
    }
    const previousLiked = post.likedByMe;
    const previousCount = post.likeCount;
    if (previousLiked) {
      post.likeCount = Math.max(0, previousCount - 1);
      post.likedByMe = false;
    } else {
      post.likeCount = previousCount + 1;
      post.likedByMe = true;
    }
    this.communityWriteBusy = true;
    this.communityRevision += 1;
    try {
      const result = await backendTogglePostLike(postId);
      // 注意：30 秒轮询可能替换了数组，必须按 postId 重新取当前对象，不能更新闭包里的旧对象
      const current = this.communityPosts.find((item: CommunityPost): boolean => item.postId === postId);
      if (current !== undefined) {
        current.likedByMe = result.likedByMe;
        current.likeCount = result.likeCount;
      }
      this.communityWriteBusy = false;
    } catch (err) {
      const current = this.communityPosts.find((item: CommunityPost): boolean => item.postId === postId);
      if (current !== undefined) {
        current.likedByMe = previousLiked;
        current.likeCount = previousCount;
      }
      this.communityWriteBusy = false;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'toggle like failed: %{public}s', JSON.stringify(err));
    }
  }

  public async confirmAlert(alertId: string): Promise<string> {
    const record = this.findAlert(alertId);
    try {
      await backendConfirmAlert(alertId);
      if (record !== undefined) {
        record.status = AlertStatusName.CONFIRMED;
      }
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  public async submitHandling(alertId: string, result: string, note: string): Promise<string> {
    const record = this.findAlert(alertId);
    try {
      await backendHandleAlert(alertId, result, note);
      if (record !== undefined) {
        record.status = AlertStatusName.HANDLED;
        record.handlerName = this.guardianName;
        record.handleTime = Date.now();
        record.handleResult = result;
        record.handleNote = note;
      }
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  // SOS 常驻紧急提示：用户点「我已知晓」后置位，首页常驻横幅消失；
  // 传感器报告新的按下沿时复位（见 fetchSensors），保证每次触发都重新提醒
  public acknowledgeSos(): void {
    this.sosAcknowledged = true;
  }

  // 声光/高危红色报警弹层：确认前常驻首页，用户点「我已知晓」后置位消失；
  // 新的声光触发沿或新的未处置高危/紧急预警时复位（见 fetchSensors / fetchAlerts）
  public acknowledgeSiren(): void {
    this.sirenAcknowledged = true;
  }

  // 登录成功后由 LoginPage 调用：处置记录与社区发帖按当前登录角色署名
  public applyLoginUser(userName: string, roleLabel: string): void {
    this.guardianName = userName;
    this.guardianRoleLabel = roleLabel;
  }

  public toggleContactNotify(phoneNumber: string): void {
    const contact = this.contacts.find((item: ContactPerson): boolean => item.phoneNumber === phoneNumber);
    if (contact === undefined) {
      return;
    }
    const nextEnabled = !contact.notifyEnabled;
    contact.notifyEnabled = nextEnabled;
    const contactId = this.contactIdByPhone[phoneNumber];
    if (contactId === undefined) {
      this.fetchContacts();
      return;
    }
    backendUpdateContactNotify(contactId, nextEnabled).catch((err: Error) => {
      contact.notifyEnabled = !nextEnabled;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'toggle contact notify failed: %{public}s', JSON.stringify(err));
    });
  }

  // 设备页“添加推送对象”：新增联系人默认开启预警推送，推送范围由调用方指定
  public async addContact(contactName: string, role: string, phoneNumber: string,
    pushLevels: string): Promise<string> {
    try {
      const created: ContactData = await backendAddContact(contactName, role, phoneNumber, pushLevels);
      this.contacts.push(new ContactPerson(created.contactName, created.role,
        created.phoneNumber, created.notifyEnabled, pushLevelFromText(created.pushLevels),
        created.sortOrder));
      this.contactIdByPhone[created.phoneNumber] = created.contactId;
      return '';
    } catch (err) {
      return this.backendErrorMessage(err);
    }
  }

  // 设备页“编辑推送对象”（需求 G）：全字段编辑（姓名/身份/手机号/推送范围），
  // 乐观更新本地行，失败整体回滚；手机号变更时同步迁移 contactIdByPhone 键。
  public async editContact(originalPhone: string, contactName: string, role: string,
    phoneNumber: string, pushLevels: string): Promise<string> {
    const contactId = this.contactIdByPhone[originalPhone];
    if (contactId === undefined) {
      return '联系人信息已变化，请返回刷新后重试';
    }
    const index = this.contacts.findIndex((item: ContactPerson): boolean => item.phoneNumber === originalPhone);
    if (index < 0) {
      return '联系人信息已变化，请返回刷新后重试';
    }
    const contact = this.contacts[index];
    const prevName = contact.contactName;
    const prevRole = contact.role;
    const prevPhone = contact.phoneNumber;
    const prevLevels = contact.pushLevels;
    contact.contactName = contactName;
    contact.role = role;
    contact.phoneNumber = phoneNumber;
    contact.pushLevels = pushLevels;
    const phoneChanged = originalPhone !== phoneNumber;
    if (phoneChanged) {
      this.remapContactIdKey(originalPhone, phoneNumber);
    }
    try {
      await backendUpdateContact(contactId, contactName, role, phoneNumber, pushLevels);
      return '';
    } catch (err) {
      contact.contactName = prevName;
      contact.role = prevRole;
      contact.phoneNumber = prevPhone;
      contact.pushLevels = prevLevels;
      if (phoneChanged) {
        this.remapContactIdKey(phoneNumber, originalPhone);
      }
      return this.backendErrorMessage(err);
    }
  }

  // contactIdByPhone 键迁移（ArkTS 禁用 delete）：重建映射完成手机号键替换
  private remapContactIdKey(oldPhone: string, newPhone: string): void {
    const nextMap: Record<string, number> = {};
    const keys = Object.keys(this.contactIdByPhone);
    for (let i = 0; i < keys.length; i++) {
      const key = keys[i];
      nextMap[key === oldPhone ? newPhone : key] = this.contactIdByPhone[key];
    }
    this.contactIdByPhone = nextMap;
  }

  // 设备页“编辑推送对象”：上移/下移调整顺位（乐观交换 + 重排序号，失败回滚为服务端顺序）
  public moveContact(phoneNumber: string, offset: number): void {
    const index = this.contacts.findIndex((item: ContactPerson): boolean => item.phoneNumber === phoneNumber);
    if (index < 0) {
      return;
    }
    const target = index + offset;
    if (target < 0 || target >= this.contacts.length) {
      return;
    }
    const moved = this.contacts[index];
    this.contacts[index] = this.contacts[target];
    this.contacts[target] = moved;
    const contactIds: number[] = [];
    for (let i = 0; i < this.contacts.length; i++) {
      this.contacts[i].sortOrder = i + 1;
      const contactId = this.contactIdByPhone[this.contacts[i].phoneNumber];
      if (contactId !== undefined) {
        contactIds.push(contactId);
      }
    }
    if (contactIds.length !== this.contacts.length) {
      this.fetchContacts();
      return;
    }
    backendReorderContacts(contactIds).catch((err: Error) => {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'reorder contacts failed: %{public}s', JSON.stringify(err));
      this.fetchContacts();
    });
  }

  // 设备页“编辑推送对象”：按手机号移除联系人（历史预警中的快照推送记录不受影响）
  public removeContact(phoneNumber: string): void {
    const index = this.contacts.findIndex((item: ContactPerson): boolean => item.phoneNumber === phoneNumber);
    if (index < 0) {
      return;
    }
    const removed = this.contacts[index];
    this.contacts.splice(index, 1);
    const contactId = this.contactIdByPhone[phoneNumber];
    if (contactId === undefined) {
      return;
    }
    backendDeleteContact(contactId).catch((err: Error) => {
      this.contacts.push(removed);
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'remove contact failed: %{public}s', JSON.stringify(err));
    });
  }

  public findDevice(deviceId: string): MonitorDevice | undefined {
    return this.devices.find((d: MonitorDevice): boolean => d.deviceId === deviceId);
  }

  public findAlert(alertId: string): AlertRecord | undefined {
    return this.alerts.find((a: AlertRecord): boolean => a.alertId === alertId);
  }

  public getUnhandledAlerts(): AlertRecord[] {
    return this.alerts.filter((a: AlertRecord): boolean => a.status !== AlertStatusName.HANDLED);
  }

  public getUnhandledCount(): number {
    return this.getUnhandledAlerts().length;
  }

  public getHandledAlerts(): AlertRecord[] {
    return this.alerts.filter((a: AlertRecord): boolean => a.status === AlertStatusName.HANDLED);
  }

  public getHandledCount(): number {
    return this.getHandledAlerts().length;
  }

  public getAlertClosureRate(): number {
    if (this.alerts.length === 0) {
      return 100;
    }
    return Math.round(this.getHandledCount() / this.alerts.length * 100);
  }

  public getOnlineDeviceCount(): number {
    let count = 0;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].online) {
        count += 1;
      }
    }
    return count;
  }

  public getDoorDevices(): MonitorDevice[] {
    return this.devices.filter((d: MonitorDevice): boolean => d.kind === DeviceKind.DOOR);
  }

  public minutesSinceLastActivity(): number {
    if (!this.motionTimestampAvailable) {
      return 0;
    }
    return Math.floor((this.nowMs - this.lastActivityTime) / 60000);
  }

  public getDayCount(daysAgo: number): number {
    if (daysAgo <= 0) {
      return this.todayActivityCount;
    }
    const idx = this.historyCounts.length - daysAgo;
    if (idx < 0 || idx >= this.historyCounts.length) {
      return 0;
    }
    return this.historyCounts[idx].count;
  }

  public getTodayVsYesterdayPercent(): number {
    const yesterday = this.getDayCount(1);
    if (yesterday === 0) {
      return 0;
    }
    return Math.round((this.todayActivityCount - yesterday) / yesterday * 100);
  }

  public getPeakHourLabel(): string {
    let peakIdx = 0;
    let peakVal = -1;
    for (let i = 0; i < this.todayHourlyCounts.length; i++) {
      if (this.todayHourlyCounts[i] > peakVal) {
        peakVal = this.todayHourlyCounts[i];
        peakIdx = i;
      }
    }
    return peakVal > 0 ? `${peakIdx.toString()}点-${(peakIdx + 1).toString()}点` : '暂无活动记录';
  }

  public getGatewayUptimeText(): string {
    if (this.gatewayBootTime <= 0) {
      return '—';
    }
    const upMs = this.nowMs - this.gatewayBootTime;
    const hours = Math.floor(upMs / 3600000);
    const minutes = Math.floor((upMs % 3600000) / 60000);
    if (hours === 0) {
      return `${minutes.toString()}分钟`;
    }
    return `${hours.toString()}小时${minutes.toString()}分`;
  }
}

export const AppStore: MonitorStore = new MonitorStore();
