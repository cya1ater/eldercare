export function pad2(n: number): string {
  return n < 10 ? `0${n}` : n.toString();
}

export function formatTimeOfDay(ts: number): string {
  const d = new Date(ts);
  return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

export function formatMonthDay(ts: number): string {
  const d = new Date(ts);
  return `${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

export function formatFullDateTime(ts: number): string {
  const d = new Date(ts);
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())} ${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

export function formatDateKey(ts: number): string {
  const d = new Date(ts);
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

export function formatAgoText(ts: number, nowTs: number): string {
  const diffMs = nowTs - ts;
  if (diffMs < 60000) {
    return '刚刚';
  }
  const minutes = Math.floor(diffMs / 60000);
  if (minutes < 60) {
    return `${minutes}分钟前`;
  }
  const hours = Math.floor(minutes / 60);
  if (hours < 24) {
    return `${hours}小时前`;
  }
  const days = Math.floor(hours / 24);
  return `${days}天前`;
}

// 预警卡时间文案（对齐原型）：今天 06:31 / 昨天 23:02 / 11 月 4 日 15:20
export function formatDayTimeText(ts: number, nowTs: number): string {
  const d = new Date(ts);
  const hm = `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
  if (isSameDay(ts, nowTs)) {
    return `今天 ${hm}`;
  }
  const yesterday = new Date(nowTs);
  yesterday.setDate(yesterday.getDate() - 1);
  if (isSameDay(ts, yesterday.getTime())) {
    return `昨天 ${hm}`;
  }
  return `${d.getMonth() + 1} 月 ${d.getDate()} 日 ${hm}`;
}

export function formatDurationText(ms: number): string {
  const safeMs = ms > 0 ? ms : 0;
  const totalMinutes = Math.floor(safeMs / 60000);
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  if (hours > 0) {
    return `${hours}小时${minutes}分钟`;
  }
  return `${minutes}分钟`;
}

export function isSameDay(aTs: number, bTs: number): boolean {
  const da = new Date(aTs);
  const db = new Date(bTs);
  return da.getFullYear() === db.getFullYear() && da.getMonth() === db.getMonth() && da.getDate() === db.getDate();
}

// 联系电话脱敏（无 VIEW_CONTACTS 权限角色使用）：139****5678
export function maskPhone(phone: string): string {
  if (phone.length < 8) {
    return phone;
  }
  return `${phone.substring(0, 3)}****${phone.substring(phone.length - 4)}`;
}
