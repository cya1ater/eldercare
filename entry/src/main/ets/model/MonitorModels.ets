export enum DeviceKind {
  GATEWAY = 'GATEWAY',
  PIR = 'PIR',
  DOOR = 'DOOR',
  TEMP_HUMIDITY = 'TEMP_HUMIDITY',
  SOS_BUTTON = 'SOS_BUTTON',
  SMOKE = 'SMOKE',
  GAS = 'GAS',
  SIREN = 'SIREN'
}

export enum AlertKind {
  NO_ACTIVITY = 'NO_ACTIVITY',
  TEMP_ABNORMAL = 'TEMP_ABNORMAL',
  HUMIDITY_ABNORMAL = 'HUMIDITY_ABNORMAL',
  SMOKE_DETECTED = 'SMOKE_DETECTED',
  GAS_LEAK = 'GAS_LEAK',
  SOS_PRESSED = 'SOS_PRESSED',
  DOOR_ABNORMAL_OPEN = 'DOOR_ABNORMAL_OPEN'
}

export enum AlertLevelName {
  EMERGENCY = 'EMERGENCY',
  HIGH = 'HIGH',
  MEDIUM = 'MEDIUM',
  LOW = 'LOW'
}

export enum AlertStatusName {
  PENDING = 'PENDING',
  CONFIRMED = 'CONFIRMED',
  HANDLED = 'HANDLED'
}

export interface AlertDetailNavParam {
  alertId: string;
}

export interface ReportDetailNavParam {
  periodKind: string;
}

// 处置结论分类学：对齐告警行业闭环码实践（误报核销 / 现场处置 / 专业救援 / 持续观察），
// 描述家人视角的「实际做了什么、结论是什么」，不再罗列机构渠道；
// 展示顺序按预警类型智能重排（见 AlertDetailPage.handleOptionsForKind）。
export const HANDLE_RESULT_PRESETS: string[] = [
  '已确认老人平安，属于误报',
  '已到场处置，隐患已排除',
  '已呼叫 120/119 专业救援',
  '仍在观察，继续保持关注'
];

const ALERT_KIND_MAP: Record<string, AlertKind> = {
  'NO_ACTIVITY': AlertKind.NO_ACTIVITY,
  'TEMP_ABNORMAL': AlertKind.TEMP_ABNORMAL,
  'HUMIDITY_ABNORMAL': AlertKind.HUMIDITY_ABNORMAL,
  'SMOKE_DETECTED': AlertKind.SMOKE_DETECTED,
  'GAS_LEAK': AlertKind.GAS_LEAK,
  'SOS_PRESSED': AlertKind.SOS_PRESSED,
  'DOOR_ABNORMAL_OPEN': AlertKind.DOOR_ABNORMAL_OPEN
};

const ALERT_LEVEL_MAP: Record<string, AlertLevelName> = {
  'EMERGENCY': AlertLevelName.EMERGENCY,
  'HIGH': AlertLevelName.HIGH,
  'MEDIUM': AlertLevelName.MEDIUM,
  'LOW': AlertLevelName.LOW
};

const ALERT_STATUS_MAP: Record<string, AlertStatusName> = {
  'PENDING': AlertStatusName.PENDING,
  'CONFIRMED': AlertStatusName.CONFIRMED,
  'HANDLED': AlertStatusName.HANDLED
};

export function alertKindFromText(text: string): AlertKind {
  return ALERT_KIND_MAP[text] ?? AlertKind.NO_ACTIVITY;
}

export function alertLevelFromText(text: string): AlertLevelName {
  return ALERT_LEVEL_MAP[text] ?? AlertLevelName.MEDIUM;
}

export function alertStatusFromText(text: string): AlertStatusName {
  return ALERT_STATUS_MAP[text] ?? AlertStatusName.PENDING;
}

@ObservedV2
export class PushTargetRecord {
  @Trace contactName: string;
  @Trace role: string;
  @Trace delivered: boolean;

  constructor(contactName: string, role: string, delivered: boolean) {
    this.contactName = contactName;
    this.role = role;
    this.delivered = delivered;
  }
}

@ObservedV2
export class AlertRecord {
  @Trace alertId: string;
  @Trace kind: AlertKind;
  @Trace level: AlertLevelName;
  @Trace title: string;
  @Trace detail: string;
  @Trace occurTime: number;
  @Trace status: AlertStatusName;
  @Trace pushTargets: PushTargetRecord[];
  @Trace handlerName: string;
  @Trace handleTime: number;
  @Trace handleResult: string;
  @Trace handleNote: string;

  constructor(alertId: string, kind: AlertKind, level: AlertLevelName, title: string, detail: string, occurTime: number) {
    this.alertId = alertId;
    this.kind = kind;
    this.level = level;
    this.title = title;
    this.detail = detail;
    this.occurTime = occurTime;
    this.status = AlertStatusName.PENDING;
    this.pushTargets = [];
    this.handlerName = '';
    this.handleTime = 0;
    this.handleResult = '';
    this.handleNote = '';
  }
}

@ObservedV2
export class MonitorDevice {
  @Trace deviceId: string;
  @Trace name: string;
  @Trace roomName: string;
  @Trace kind: DeviceKind;
  @Trace online: boolean;
  @Trace batteryPercent: number;
  @Trace signalBars: number;
  @Trace batteryAvailable: boolean = false;
  @Trace cloudBound: boolean = false;
  @Trace freshness: string = 'UNREPORTED';
  @Trace lastReportTime: number;
  @Trace mainsPowered: boolean;
  @Trace openedState: boolean;
  @Trace openedAt: number;

  constructor(deviceId: string, name: string, roomName: string, kind: DeviceKind, online: boolean,
    batteryPercent: number, signalBars: number, lastReportTime: number, mainsPowered: boolean) {
    this.deviceId = deviceId;
    this.name = name;
    this.roomName = roomName;
    this.kind = kind;
    this.online = online;
    this.batteryPercent = batteryPercent;
    this.signalBars = signalBars;
    this.lastReportTime = lastReportTime;
    this.mainsPowered = mainsPowered;
    this.openedState = false;
    this.openedAt = 0;
  }
}

export class DoorEventRecord {
  recordId: string;
  doorName: string;
  openState: boolean;
  occurTime: number;

  constructor(recordId: string, doorName: string, openState: boolean, occurTime: number) {
    this.recordId = recordId;
    this.doorName = doorName;
    this.openState = openState;
    this.occurTime = occurTime;
  }
}

// 预警推送范围（与后端 contacts.push_levels 对齐）：全部预警/高危及以上/仅紧急事件
export const PUSH_LEVEL_ALL: string = 'ALL';
export const PUSH_LEVEL_HIGH_UP: string = 'HIGH_UP';
export const PUSH_LEVEL_EMERGENCY_ONLY: string = 'EMERGENCY_ONLY';

// 后端返回值归一化：未知/缺省值一律按 ALL 处理
export function pushLevelFromText(text: string): string {
  if (text === PUSH_LEVEL_EMERGENCY_ONLY) {
    return PUSH_LEVEL_EMERGENCY_ONLY;
  }
  if (text === PUSH_LEVEL_HIGH_UP) {
    return PUSH_LEVEL_HIGH_UP;
  }
  return PUSH_LEVEL_ALL;
}

@ObservedV2
export class ContactPerson {
  @Trace contactName: string;
  @Trace role: string;
  @Trace phoneNumber: string;
  @Trace notifyEnabled: boolean;
  // 推送范围：ALL/HIGH_UP/EMERGENCY_ONLY（决定该联系人接收哪些等级的预警推送）
  @Trace pushLevels: string;
  // 顺位：预警推送的先后次序，从 1 开始
  @Trace sortOrder: number;

  constructor(contactName: string, role: string, phoneNumber: string, notifyEnabled: boolean,
    pushLevels: string, sortOrder: number) {
    this.contactName = contactName;
    this.role = role;
    this.phoneNumber = phoneNumber;
    this.notifyEnabled = notifyEnabled;
    this.pushLevels = pushLevels;
    this.sortOrder = sortOrder;
  }
}

export class DailyActivityCount {
  dateLabel: string;
  dateKey: string;
  count: number;

  constructor(dateLabel: string, dateKey: string, count: number) {
    this.dateLabel = dateLabel;
    this.dateKey = dateKey;
    this.count = count;
  }
}

export enum CommunityTopicKind {
  SHARE = 'share',
  HELP = 'help',
  NOTICE = 'notice'
}

@ObservedV2
export class PostComment {
  @Trace commentId: string;
  @Trace authorName: string;
  @Trace content: string;

  constructor(commentId: string, authorName: string, content: string) {
    this.commentId = commentId;
    this.authorName = authorName;
    this.content = content;
  }
}

@ObservedV2
export class CommunityPost {
  @Trace postId: string;
  @Trace authorName: string;
  @Trace authorRole: string;
  @Trace topicKind: CommunityTopicKind;
  @Trace content: string;
  @Trace publishTime: number;
  @Trace likeCount: number;
  @Trace likedByMe: boolean;
  @Trace comments: PostComment[];

  constructor(postId: string, authorName: string, authorRole: string, topicKind: CommunityTopicKind,
    content: string, publishTime: number, likeCount: number, likedByMe: boolean, comments: PostComment[]) {
    this.postId = postId;
    this.authorName = authorName;
    this.authorRole = authorRole;
    this.topicKind = topicKind;
    this.content = content;
    this.publishTime = publishTime;
    this.likeCount = likeCount;
    this.likedByMe = likedByMe;
    this.comments = comments;
  }
}
