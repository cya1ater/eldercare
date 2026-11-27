import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'BackendApi';
const CONFIG_FILE: string = 'backend_config.json';
const DEFAULT_BASE_URL: string = 'http://10.0.2.2:8080';

let baseUrl: string = DEFAULT_BASE_URL;
let authToken: string = '';

export class BackendError extends Error {
  code: number;
  status: number;
  details: ApiErrorDetails | null;

  constructor(message: string, code: number, status: number, details?: ApiErrorDetails) {
    super(message);
    this.code = code;
    this.status = status;
    this.details = details === undefined ? null : details;
  }
}

export interface ApiErrorDetails {
  remainingAttempts?: number;
  field?: string;
}

interface ApiEnvelope<T> {
  code: number;
  message: string;
  data: T;
  details?: ApiErrorDetails;
}

interface BackendConfigRaw {
  baseUrl?: string;
}

interface LogoutResult {
  loggedOut: boolean;
}

export interface BackendUser {
  userId: number;
  accountName: string;
  userName: string;
  phoneNumber: string;
  elderName: string;
  relation: string;
  roleCode: string;
  roleLabel: string;
  dataScope: string;
  homeId: number | null;
  elderId: number | null;
  bindingStatus: string;
  permissions: string[];
}

export interface LoginResult {
  token: string;
  expiresAt: number;
  user: BackendUser;
}

export interface RoleInfo {
  roleCode: string;
  roleLabel: string;
  roleDesc: string;
  roleColor: string;
  roleChipBg: string;
  sortOrder: number;
  permissions: string[];
}

export interface RegisterResult {
  user: BackendUser;
  matchedRole: RoleInfo;
}

export interface SmsCodeResult {
  sent: boolean;
  phoneNumber: string;
  expiresInSeconds: number;
  devCode?: string;
}

export interface PushTargetData {
  contactName: string;
  role: string;
  delivered: boolean;
}

export interface AlertEventData {
  type: string;
  actorName: string;
  detail: string;
  time: number;
}

export interface AlertData {
  alertId: string;
  kind: string;
  level: string;
  title: string;
  detail: string;
  occurTime: number;
  status: string;
  source: string;
  ruleId: string | null;
  pushTargets: PushTargetData[];
  handlerName: string;
  handleTime: number;
  handleResult: string;
  handleNote: string;
  events?: AlertEventData[];
}

export interface AlertsData {
  total: number;
  page: number;
  pageSize: number;
  alerts: AlertData[];
}

export interface AlertSummaryData {
  total: number;
  pendingCount: number;
  confirmedCount: number;
  handledCount: number;
  unhandledCount: number;
  closureRate: number;
  latestAlertId: string;
}

// 账号通知（真实推送）：预警触发时后端按联系人手机号匹配账号落库，App 拉取后发布系统通知
export interface UserNotificationData {
  id: number;
  alertId: string;
  kind: string;
  level: string;
  title: string;
  detail: string;
  occurTime: number;
}

export interface UserNotificationsData {
  notifications: UserNotificationData[];
}

export interface NotificationsReadBody {
  notificationIds: number[];
}


export interface AlertActionData {
  alertId: string;
  status: string;
}

export interface CommentData {
  commentId: string;
  authorName: string;
  content: string;
  createdTime: number;
}

export interface PostData {
  postId: string;
  authorName: string;
  authorRole: string;
  topicKind: string;
  content: string;
  publishTime: number;
  likeCount: number;
  likedByMe: boolean;
  comments: CommentData[];
}

export interface PostsData {
  total: number;
  page: number;
  pageSize: number;
  posts: PostData[];
}

export interface LikeResult {
  postId: string;
  likedByMe: boolean;
  likeCount: number;
}

export interface ContactData {
  contactId: number;
  contactName: string;
  role: string;
  phoneNumber: string;
  notifyEnabled: boolean;
  masked: boolean;
  pushLevels: string;
  sortOrder: number;
}

export interface ContactsData {
  contacts: ContactData[];
}

export interface DeleteResult {
  deleted: boolean;
  contactId?: number;
  postId?: string;
}

export interface CloudStatusData {
  configured: boolean;
  online: boolean;
  lastSyncAt: number;
  lastPollAt: number;
  lastError: string;
  pollIntervalMs: number;
  lastEventTimeMs: number;
  lastEventTimeText: string;
}

export interface SensorLatestData {
  temperature: number;
  temperatureAvailable: boolean;
  humidity: number;
  humidityAvailable: boolean;
  lastActivityMs: number;
  motionTimestampAvailable: boolean;
  motionDetected: boolean;
  motionStateAvailable: boolean;
  doorFrontOpened: boolean;
  doorFrontAvailable: boolean;
  doorKitchenOpened: boolean;
  doorKitchenAvailable: boolean;
  sosPressed: boolean;
  sosAvailable: boolean;
  smokeAlarm: boolean;
  smokeAlarmAvailable: boolean;
  gasAlarm: boolean;
  gasAlarmAvailable: boolean;
  sirenOn: boolean;
  sirenAvailable: boolean;
  batteryPercent: number;
  online: boolean;
  reportMs: number;
  eventTimeText: string;
  reportAgeMs: number | null;
  collectedAt: number | null;
  cloud: CloudStatusData;
}

export interface SensorStatusData {
  configured: boolean;
  online: boolean;
  running: boolean;
  pollIntervalMs: number;
  lastPollAt: number;
  lastSuccessAt: number;
  lastError: string;
  pollCount: number;
  successCount: number;
  failureCount: number;
  todayReportCount: number;
  totalReadings: number;
  readings24h: number;
  changed24h: number;
  polls24h: number;
  failedPolls24h: number;
}

export interface DeviceData {
  deviceId: string;
  name: string;
  roomName: string;
  kind: string;
  online: boolean;
  batteryPercent: number;
  batteryAvailable: boolean;
  signalBars: number;
  signalAvailable: boolean;
  cloudBound: boolean;
  freshness: string;
  lastReportTime: number;
  mainsPowered: boolean;
  openedState: boolean;
  openedAt: number;
}

export interface DevicesData {
  homeId: number;
  todayReportCount: number;
  shared: boolean;
  cloudEventTimeMs: number;
  serverUptimeMs: number;
  devices: DeviceData[];
}

export interface ActivityTodayData {
  dateKey: string;
  todayActivityCount: number;
  hourlyCounts: number[];
  peakHourLabel: string;
  longestSilenceHours: number;
  lastActivityTime: number;
  lastActivityHour: number;
  motionDetected: boolean;
}

export interface DailyActivityItem {
  dateKey: string;
  dateLabel: string;
  count: number;
}

export interface DoorEventData {
  recordId: string;
  deviceId: string;
  doorName: string;
  openState: boolean;
  occurTime: number;
}

export interface OverviewElderData {
  elderName: string;
  elderAge: number;
  ageAvailable: boolean;
  address: string;
  homeName: string;
}

export interface OverviewGuardianData {
  userName: string;
  roleLabel: string;
}

export interface OverviewSensorData {
  temperature: number | null;
  humidity: number | null;
  lastActivityMs: number | null;
  smokeAlarm: boolean | null;
  gasAlarm: boolean | null;
  doorFrontOpened: boolean | null;
  sirenOn: boolean | null;
  batteryPercent: number | null;
  online: boolean | null;
  reportMs: number;
  reportAgeMs: number | null;
}

export interface OverviewActivityData {
  todayActivityCount: number;
  currentHour: number;
}

export interface OverviewDevicesData {
  total: number;
  online: number;
  minBattery: number | null;
}

export interface OverviewData {
  elder: OverviewElderData;
  guardian: OverviewGuardianData;
  sensor: OverviewSensorData | null;
  activity: OverviewActivityData;
  devices: OverviewDevicesData;
  alerts: AlertSummaryData;
  cloud: CloudStatusData;
}

export interface ReportDateRange {
  from: string;
  to: string;
}

export interface ReportTrendBar {
  label: string;
  value: number;
}

export interface ReportSafetyLogData {
  alertId: string;
  title: string;
  level: string;
  handlerName: string;
  handleTime: number;
  handleResult: string;
}

export interface ReportConclusionData {
  level: string;
  text: string;
}

export interface ReportData {
  period: string;
  generatedAt: number;
  dateRange: ReportDateRange;
  rangeLabel: string;
  compareLabel: string;
  average: number;
  previousAverage: number;
  changePercent: number;
  alertTotal: number;
  alertHandled: number;
  closureRate: number;
  peakHourLabel: string;
  longestSilenceHours: number;
  mostActiveLabel: string;
  mostActiveCount: number;
  activeDays?: number;
  trend: ReportTrendBar[];
  safetyLog: ReportSafetyLogData[];
  conclusion: ReportConclusionData;
}

export interface LoginBody {
  login: string;
  password: string;
}

export interface RegisterPayload {
  accountName: string;
  realName: string;
  elderName: string;
  relation: string;
  affiliation?: string;
  roleCode: string;
  phoneNumber: string;
  password: string;
  smsCode?: string;
}

export interface ResetPasswordBody {
  phoneNumber: string;
  smsCode: string;
  newPassword: string;
}

// 「我的」页编辑资料：我的资料（本人可改）
export interface ProfileSelfData {
  accountName: string;
  userName: string;
  phoneNumber: string;
  relation: string;
  roleCode: string;
  roleLabel: string;
  bindingStatus: string;
}

// 老人档案（含家庭住址，全家共享；仅亲属/监护人可改）
export interface ProfileElderData {
  elderName: string;
  elderAge: number;
  ageAvailable: boolean;
  gender: string;
  address: string;
  homeName: string;
}

export interface ProfileData {
  profile: ProfileSelfData;
  elder: ProfileElderData | null;
}

export interface ProfileUpdateBody {
  realName?: string;
  relation?: string;
}

export interface ElderProfileUpdateBody {
  elderName?: string;
  elderAge?: number | null;
  gender?: string;
  address?: string;
}

export interface PostBody {
  content: string;
  topicKind: string;
}

export interface CommentBody {
  content: string;
}

export interface HandleBody {
  handleResult: string;
  handleNote: string;
}

export interface ContactBody {
  contactName: string;
  role: string;
  phoneNumber: string;
  pushLevels: string;
}

export interface ContactReorderBody {
  contactIds: number[];
}

export interface ContactPatchBody {
  notifyEnabled: boolean;
}

export interface SmsCodeBody {
  phoneNumber: string;
  purpose: string;
}

export function initBackendConfig(context: common.UIAbilityContext): void {
  try {
    const content = context.resourceManager.getRawFileContentSync(CONFIG_FILE);
    const decoder = util.TextDecoder.create('utf-8');
    const rawText = decoder.decodeToString(content);
    const parsed = JSON.parse(rawText) as BackendConfigRaw;
    if (parsed !== null && parsed !== undefined && typeof parsed.baseUrl === 'string' &&
      parsed.baseUrl.trim().length > 0) {
      baseUrl = parsed.baseUrl.trim();
    }
    hilog.info(LOG_DOMAIN, LOG_TAG, 'backend baseUrl loaded: %{public}s', baseUrl);
  } catch (err) {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'backend config missing, use default %{public}s', DEFAULT_BASE_URL);
  }
}

export function getBaseUrl(): string {
  return baseUrl;
}

export function setBackendToken(token: string): void {
  authToken = token;
}

export function clearBackendToken(): void {
  authToken = '';
}

export function hasBackendToken(): boolean {
  return authToken.length > 0;
}

async function requestData<T>(method: http.RequestMethod, path: string, body?: string): Promise<T> {
  const request = http.createHttp();
  const tokenAtStart = authToken;
  try {
    const header: Record<string, string> = { 'Content-Type': 'application/json' };
    if (authToken.length > 0) {
      header['Authorization'] = `Bearer ${authToken}`;
    }
    let response: http.HttpResponse;
    if (body === undefined) {
      response = await request.request(`${baseUrl}${path}`, {
        method: method,
        header: header,
        connectTimeout: 6000,
        readTimeout: 6000,
        expectDataType: http.HttpDataType.STRING
      });
    } else {
      response = await request.request(`${baseUrl}${path}`, {
        method: method,
        header: header,
        extraData: body,
        connectTimeout: 6000,
        readTimeout: 6000,
        expectDataType: http.HttpDataType.STRING
      });
    }
    const raw = response.result;
    if (typeof raw !== 'string') {
      throw new BackendError('后端响应格式异常', -1, response.responseCode);
    }
    const envelope = JSON.parse(raw) as ApiEnvelope<T>;
    if (response.responseCode < 200 || response.responseCode >= 300 || envelope.code !== 0) {
      throw new BackendError(envelope.message, envelope.code, response.responseCode, envelope.details);
    }
    if (tokenAtStart.length > 0 && tokenAtStart !== authToken) {
      throw new BackendError('登录账号已改变，丢弃旧响应', -3, 409);
    }
    return envelope.data;
  } catch (err) {
    if (err instanceof BackendError) {
      throw err;
    }
    throw new BackendError('无法连接后端服务，请确认后端已启动', -2, 0);
  } finally {
    request.destroy();
  }
}

export async function login(loginKey: string, password: string): Promise<LoginResult> {
  const body: LoginBody = { login: loginKey, password: password };
  return requestData<LoginResult>(http.RequestMethod.POST, '/api/auth/login', JSON.stringify(body));
}

export async function me(): Promise<BackendUser> {
  return requestData<BackendUser>(http.RequestMethod.GET, '/api/auth/me');
}

export async function logout(): Promise<void> {
  await requestData<LogoutResult>(http.RequestMethod.POST, '/api/auth/logout');
}

export async function register(payload: RegisterPayload): Promise<RegisterResult> {
  return requestData<RegisterResult>(http.RequestMethod.POST, '/api/auth/register', JSON.stringify(payload));
}

export async function requestResetCode(phoneNumber: string): Promise<SmsCodeResult> {
  const body: SmsCodeBody = { phoneNumber: phoneNumber, purpose: 'reset' };
  return requestData<SmsCodeResult>(http.RequestMethod.POST, '/api/auth/password/reset-code',
    JSON.stringify(body));
}

export async function resetPassword(phoneNumber: string, smsCode: string,
  newPassword: string): Promise<void> {
  const body: ResetPasswordBody = {
    phoneNumber: phoneNumber,
    smsCode: smsCode,
    newPassword: newPassword
  };
  await requestData<LogoutResult>(http.RequestMethod.POST, '/api/auth/password/reset', JSON.stringify(body));
}

// 「我的」页编辑资料：汇总我的资料 + 老人档案（含家庭住址）
export async function getProfile(): Promise<ProfileData> {
  return requestData<ProfileData>(http.RequestMethod.GET, '/api/profile');
}

// 修改我的资料（真实姓名/与老人的关系）
export async function updateProfile(body: ProfileUpdateBody): Promise<ProfileData> {
  return requestData<ProfileData>(http.RequestMethod.PUT, '/api/profile', JSON.stringify(body));
}

// 修改老人档案与家庭住址（后端仅亲属/监护人放行，非亲属返回 403）
export async function updateElderProfile(body: ElderProfileUpdateBody): Promise<ProfileData> {
  return requestData<ProfileData>(http.RequestMethod.PUT, '/api/profile/elder', JSON.stringify(body));
}

export async function getRoles(): Promise<RoleInfo[]> {
  return requestData<RoleInfo[]>(http.RequestMethod.GET, '/api/roles');
}

export async function getAlerts(pageSize: number = 100): Promise<AlertsData> {
  return requestData<AlertsData>(http.RequestMethod.GET, `/api/alerts?pageSize=${pageSize}`);
}

export async function getAlertSummary(): Promise<AlertSummaryData> {
  return requestData<AlertSummaryData>(http.RequestMethod.GET, '/api/alerts/summary');
}

export async function confirmAlert(alertId: string): Promise<AlertActionData> {
  return requestData<AlertActionData>(http.RequestMethod.POST, `/api/alerts/${alertId}/confirm`);
}

export async function handleAlert(alertId: string, handleResult: string,
  handleNote: string): Promise<AlertActionData> {
  const body: HandleBody = { handleResult: handleResult, handleNote: handleNote };
  return requestData<AlertActionData>(http.RequestMethod.POST, `/api/alerts/${alertId}/handle`,
    JSON.stringify(body));
}

// 拉取当前账号未读预警通知（推送联系人手机号与账号手机号一致即同一人）
export async function getNotifications(): Promise<UserNotificationsData> {
  return requestData<UserNotificationsData>(http.RequestMethod.GET, '/api/notifications');
}

// 回执已读：后端同时把该联系人名下预警推送目标 delivered 置 1（通知触达状态）
export async function markNotificationsRead(notificationIds: number[]): Promise<void> {
  const body: NotificationsReadBody = { notificationIds: notificationIds };
  await requestData<NotificationsReadBody>(http.RequestMethod.POST, '/api/notifications/read',
    JSON.stringify(body));
}

export async function getPosts(pageSize: number = 100): Promise<PostsData> {
  return requestData<PostsData>(http.RequestMethod.GET, `/api/community/posts?pageSize=${pageSize}`);
}

export async function createPost(content: string, topicKind: string): Promise<PostData> {
  const body: PostBody = { content: content, topicKind: topicKind };
  return requestData<PostData>(http.RequestMethod.POST, '/api/community/posts', JSON.stringify(body));
}

export async function togglePostLike(postId: string): Promise<LikeResult> {
  return requestData<LikeResult>(http.RequestMethod.POST, `/api/community/posts/${postId}/like`);
}

export async function createComment(postId: string, content: string): Promise<CommentData> {
  const body: CommentBody = { content: content };
  return requestData<CommentData>(http.RequestMethod.POST, `/api/community/posts/${postId}/comments`,
    JSON.stringify(body));
}

export async function getContacts(): Promise<ContactData[]> {
  return requestData<ContactData[]>(http.RequestMethod.GET, '/api/contacts');
}

export async function addContact(contactName: string, role: string,
  phoneNumber: string, pushLevels: string): Promise<ContactData> {
  const body: ContactBody = {
    contactName: contactName,
    role: role,
    phoneNumber: phoneNumber,
    pushLevels: pushLevels
  };
  return requestData<ContactData>(http.RequestMethod.POST, '/api/contacts', JSON.stringify(body));
}

// 顺位调整：contactIds 必须是全部联系人的完整新顺序
export async function reorderContacts(contactIds: number[]): Promise<ContactData[]> {
  const body: ContactReorderBody = { contactIds: contactIds };
  return requestData<ContactData[]>(http.RequestMethod.PUT, '/api/contacts/reorder',
    JSON.stringify(body));
}

export async function updateContactNotify(contactId: number, enabled: boolean): Promise<ContactData> {
  const body: ContactPatchBody = { notifyEnabled: enabled };
  return requestData<ContactData>(http.RequestMethod.PUT, `/api/contacts/${contactId}`, JSON.stringify(body));
}

// 编辑推送对象：全字段更新（姓名/身份/手机号/推送范围），服务端未传字段保持原值
export async function updateContact(contactId: number, contactName: string, role: string,
  phoneNumber: string, pushLevels: string): Promise<ContactData> {
  const body: ContactBody = {
    contactName: contactName,
    role: role,
    phoneNumber: phoneNumber,
    pushLevels: pushLevels
  };
  return requestData<ContactData>(http.RequestMethod.PUT, `/api/contacts/${contactId}`, JSON.stringify(body));
}

export async function deleteContact(contactId: number): Promise<DeleteResult> {
  return requestData<DeleteResult>(http.RequestMethod.DELETE, `/api/contacts/${contactId}`);
}

export async function getSensorsLatest(): Promise<SensorLatestData> {
  return requestData<SensorLatestData>(http.RequestMethod.GET, '/api/sensors/latest');
}

export async function getSensorsStatus(): Promise<SensorStatusData> {
  return requestData<SensorStatusData>(http.RequestMethod.GET, '/api/sensors/status');
}

export async function getDevices(): Promise<DevicesData> {
  return requestData<DevicesData>(http.RequestMethod.GET, '/api/devices');
}

export async function getActivityToday(): Promise<ActivityTodayData> {
  return requestData<ActivityTodayData>(http.RequestMethod.GET, '/api/sensors/activity/today');
}

export async function getDailyActivity(days: number): Promise<DailyActivityItem[]> {
  return requestData<DailyActivityItem[]>(http.RequestMethod.GET,
    `/api/sensors/activity/daily?days=${days}`);
}

export async function getDoorEvents(limit: number = 30): Promise<DoorEventData[]> {
  return requestData<DoorEventData[]>(http.RequestMethod.GET,
    `/api/sensors/door-events?limit=${limit}`);
}

export async function getOverview(): Promise<OverviewData> {
  return requestData<OverviewData>(http.RequestMethod.GET, '/api/stats/overview');
}

export async function getWeeklyReport(): Promise<ReportData> {
  return requestData<ReportData>(http.RequestMethod.GET, '/api/stats/weekly');
}

export async function getMonthlyReport(): Promise<ReportData> {
  return requestData<ReportData>(http.RequestMethod.GET, '/api/stats/monthly');
}
