const DATE_FORMATTER = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Shanghai',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit'
});

const TIME_FORMATTER = new Intl.DateTimeFormat('zh-CN', {
  timeZone: 'Asia/Shanghai',
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
  hourCycle: 'h23'
});

export function nowMs() {
  return Date.now();
}

export function toDateKey(ms) {
  const parts = DATE_FORMATTER.formatToParts(new Date(ms));
  const get = (type) => parts.find((p) => p.type === type)?.value ?? '';
  return `${get('year')}-${get('month')}-${get('day')}`;
}

export function toMonthDay(ms) {
  const key = toDateKey(ms);
  return key.slice(5);
}

export function toHour(ms) {
  const parts = TIME_FORMATTER.formatToParts(new Date(ms));
  const value = Number(parts.find((part) => part.type === 'hour')?.value ?? '0');
  return Number.isFinite(value) && value >= 0 && value <= 23 ? value : 0;
}

export function toIsoText(ms) {
  return new Date(ms).toISOString();
}

// 华为云 event_time 形如 20261021T133753Z（UTC）
export function parseIotEventTime(text) {
  if (typeof text !== 'string' || text.length !== 16) return 0;
  if (text[8] !== 'T' || !text.endsWith('Z')) return 0;
  const y = Number(text.slice(0, 4));
  const mo = Number(text.slice(4, 6));
  const d = Number(text.slice(6, 8));
  const h = Number(text.slice(9, 11));
  const mi = Number(text.slice(11, 13));
  const s = Number(text.slice(13, 15));
  const ms = Date.UTC(y, mo - 1, d, h, mi, s);
  return Number.isNaN(ms) || ms <= 0 ? 0 : ms;
}

export function daysAgoStart(ms, days) {
  const date = new Date(ms);
  date.setHours(0, 0, 0, 0);
  return date.getTime() - days * 86400000;
}

export function formatDateTimeLabel(ms) {
  const d = new Date(ms);
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
