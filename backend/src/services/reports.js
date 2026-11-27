import { query } from '../db.js';
import { toDateKey } from '../lib/time.js';

const DAY_MS = 86400000;
const WEEKDAY_NAMES = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

function dateKeyOf(value) {
  if (value instanceof Date) return toDateKey(value.getTime());
  return String(value).slice(0, 10);
}

function parseDateKey(dateKey) {
  const [year, month, day] = dateKey.split('-').map(Number);
  return new Date(Date.UTC(year, month - 1, day));
}

function weekdayLabel(dateKey) {
  return WEEKDAY_NAMES[parseDateKey(dateKey).getUTCDay()];
}

function rangeLabel(fromKey, toKey, withYear) {
  const from = parseDateKey(fromKey);
  const to = parseDateKey(toKey);
  const fromText = withYear
    ? `${from.getUTCFullYear()}年${from.getUTCMonth() + 1}月${from.getUTCDate()}日`
    : `${from.getUTCMonth() + 1}月${from.getUTCDate()}日`;
  return `${fromText} - ${to.getUTCMonth() + 1}月${to.getUTCDate()}日`;
}

function averageOf(values) {
  if (values.length === 0) return 0;
  return Math.round(values.reduce((sum, value) => sum + value, 0) / values.length);
}

function changePercent(current, previous) {
  if (previous === 0) return 0;
  return Math.round(((current - previous) / previous) * 100);
}

function peakHourLabel(counts) {
  let idx = 0;
  for (let i = 0; i < counts.length; i += 1) {
    if (counts[i] > counts[idx]) idx = i;
  }
  return counts[idx] > 0 ? `${idx}点-${idx + 1}点` : '暂无记录';
}

function longestSilenceHours(counts) {
  let longest = 0;
  let current = 0;
  for (const count of counts) {
    if (count === 0) {
      current += 1;
      longest = Math.max(longest, current);
    } else {
      current = 0;
    }
  }
  return longest;
}

async function dailyRange(homeId, fromKey, toKey) {
  const rows = await query(
    `SELECT activity_date, COUNT(*) AS activity_count FROM activity_events
      WHERE home_id = ? AND activity_date BETWEEN ? AND ?
      GROUP BY activity_date ORDER BY activity_date ASC`,
    [homeId, fromKey, toKey]
  );
  const map = new Map();
  for (const row of rows) {
    map.set(dateKeyOf(row.activity_date), Number(row.activity_count));
  }
  return map;
}

async function hourlyRange(homeId, fromKey, toKey) {
  const rows = await query(
    `SELECT hour_index, COUNT(*) AS activity_count FROM activity_events
      WHERE home_id = ? AND activity_date BETWEEN ? AND ? GROUP BY hour_index`,
    [homeId, fromKey, toKey]
  );
  const counts = new Array(24).fill(0);
  for (const row of rows) {
    const hour = Number(row.hour_index);
    if (hour >= 0 && hour < 24) counts[hour] += Number(row.activity_count);
  }
  return counts;
}

export async function alertStats(sinceMs, homeId) {
  const statusRows = await query(
    'SELECT status, COUNT(*) AS cnt FROM alerts WHERE home_id = ? AND source<>\'DEMO\' AND occur_ms >= ? GROUP BY status',
    [homeId, sinceMs]
  );
  const byStatus = { PENDING: 0, CONFIRMED: 0, HANDLED: 0 };
  for (const row of statusRows) byStatus[row.status] = Number(row.cnt);
  const total = byStatus.PENDING + byStatus.CONFIRMED + byStatus.HANDLED;
  const levelRows = await query(
    'SELECT level, COUNT(*) AS cnt FROM alerts WHERE home_id = ? AND source<>\'DEMO\' AND occur_ms >= ? GROUP BY level',
    [homeId, sinceMs]
  );
  const byLevel = { EMERGENCY: 0, HIGH: 0, MEDIUM: 0, LOW: 0 };
  for (const row of levelRows) byLevel[row.level] = Number(row.cnt);
  return {
    total,
    pending: byStatus.PENDING,
    confirmed: byStatus.CONFIRMED,
    handled: byStatus.HANDLED,
    unhandled: byStatus.PENDING + byStatus.CONFIRMED,
    closureRate: total === 0 ? 100 : Math.round((byStatus.HANDLED / total) * 100),
    byLevel
  };
}

async function safetyLog(sinceMs, homeId, limit = 10) {
  const rows = await query(
    `SELECT alert_id, title, level, handler_name, handle_ms, handle_result
       FROM alerts WHERE home_id=? AND source<>'DEMO' AND status = 'HANDLED' AND handle_ms >= ?
      ORDER BY handle_ms DESC LIMIT ?`,
    [homeId, sinceMs, limit]
  );
  return rows.map((row) => ({
    alertId: row.alert_id,
    title: row.title,
    level: row.level,
    handlerName: row.handler_name,
    handleTime: Number(row.handle_ms),
    handleResult: row.handle_result
  }));
}

function buildConclusion(avg, diff) {
  if(avg===0) return {level:'unknown',text:'统计期暂无真实活动记录，等待设备上报后生成分析。'};
  if (diff < -10) {
    return {
      level: 'warning',
      text: `统计期内老人日均活动 ${avg} 次，较上一统计期下降 ${Math.abs(diff)}%。` +
        '活动量持续下降可能预示健康问题或情绪低落，建议增加电话问候频次，必要时联系社区网格员上门探访，持续观察老人生活规律变化。'
    };
  }
  if (diff > 10) {
    return {
      level: 'positive',
      text: `统计期内老人日均活动 ${avg} 次，较上一统计期上升 ${diff}%，活动状态良好。` +
        '请继续保持关爱与陪伴，定期查看居家安全报告，守护老人健康生活。'
    };
  }
  return {
    level: 'stable',
    text: `统计期内老人日均活动 ${avg} 次，与上一统计期基本持平，生活规律稳定。` +
      '请继续保持关爱与陪伴，定期查看居家安全报告，守护老人健康生活。'
  };
}

function mostActiveOf(trend) {
  let peak = trend[0];
  for (const bar of trend) {
    if (bar.value > peak.value) peak = bar;
  }
  return peak.value <= 0
    ? { label: '暂无记录', count: 0 }
    : { label: `${peak.label} · ${peak.value}次`, count: peak.value };
}

function weeklyTrend(now, map) {
  const trend = [];
  for (let i = 6; i >= 0; i -= 1) {
    const key = toDateKey(now - i * DAY_MS);
    trend.push({
      label: i === 0 ? '今天' : weekdayLabel(key),
      value: map.get(key) ?? 0
    });
  }
  return trend;
}

function monthlyTrend(now, map) {
  const bucketNames = ['3周前', '2周前', '上周', '本周'];
  const days = [];
  for (let i = 27; i >= 0; i -= 1) {
    days.push(map.get(toDateKey(now - i * DAY_MS)) ?? 0);
  }
  const trend = [];
  for (let b = 3; b >= 0; b -= 1) {
    const end = days.length - b * 7;
    const start = Math.max(0, end - 7);
    let sum = 0;
    for (let i = start; i < end; i += 1) sum += days[i];
    trend.push({ label: bucketNames[3 - b], value: sum });
  }
  return trend;
}

export async function buildWeeklyReport(homeId, now = Date.now()) {
  const todayKey = toDateKey(now);
  const startKey = toDateKey(now - 6 * DAY_MS);
  const prevStartKey = toDateKey(now - 13 * DAY_MS);
  const map = await dailyRange(homeId, prevStartKey, todayKey);

  const currentValues = [];
  const previousValues = [];
  for (let i = 6; i >= 0; i -= 1) currentValues.push(map.get(toDateKey(now - i * DAY_MS)) ?? 0);
  for (let i = 13; i >= 7; i -= 1) previousValues.push(map.get(toDateKey(now - i * DAY_MS)) ?? 0);

  const average = averageOf(currentValues);
  const previousAverage = averageOf(previousValues);
  const diff = changePercent(average, previousAverage);
  const hourly = await hourlyRange(homeId, startKey, todayKey);
  const alerts = await alertStats(now - 7 * DAY_MS, homeId);
  const trend = weeklyTrend(now, map);
  const mostActive = mostActiveOf(trend);

  return {
    period: 'week',
    generatedAt: now,
    dateRange: { from: startKey, to: todayKey },
    rangeLabel: rangeLabel(startKey, todayKey, false),
    compareLabel: '较上周',
    average,
    previousAverage,
    changePercent: diff,
    alertTotal: alerts.total,
    alertHandled: alerts.handled,
    closureRate: alerts.closureRate,
    peakHourLabel: peakHourLabel(hourly),
    longestSilenceHours: hourly.some(x=>x>0)?longestSilenceHours(hourly):0,
    mostActiveLabel: mostActive.label,
    mostActiveCount: mostActive.count,
    trend,
    safetyLog: await safetyLog(now - 7 * DAY_MS, homeId),
    conclusion: buildConclusion(average, diff)
  };
}

export async function buildMonthlyReport(homeId, now = Date.now()) {
  const todayKey = toDateKey(now);
  const startKey = toDateKey(now - 29 * DAY_MS);
  const previousStartKey = toDateKey(now - 59 * DAY_MS);
  const map = await dailyRange(homeId, previousStartKey, todayKey);

  const currentValues = [];
  const previousValues = [];
  for (let i = 29; i >= 0; i -= 1) currentValues.push(map.get(toDateKey(now - i * DAY_MS)) ?? 0);
  for (let i = 59; i >= 30; i -= 1) previousValues.push(map.get(toDateKey(now - i * DAY_MS)) ?? 0);

  const average = averageOf(currentValues);
  const previousAverage = averageOf(previousValues);
  const diff = changePercent(average, previousAverage);
  const hourly = await hourlyRange(homeId, startKey, todayKey);
  const alerts = await alertStats(now - 30 * DAY_MS, homeId);
  const trend = monthlyTrend(now, map);
  const mostActive = mostActiveOf(trend);
  const activeDays = currentValues.filter((value) => value > 0).length;

  return {
    period: 'month',
    generatedAt: now,
    dateRange: { from: startKey, to: todayKey },
    rangeLabel: rangeLabel(startKey, todayKey, true),
    compareLabel: '较上一周期',
    average,
    previousAverage,
    changePercent: diff,
    alertTotal: alerts.total,
    alertHandled: alerts.handled,
    closureRate: alerts.closureRate,
    peakHourLabel: peakHourLabel(hourly),
    longestSilenceHours: hourly.some(x=>x>0)?longestSilenceHours(hourly):0,
    mostActiveLabel: mostActive.label,
    mostActiveCount: mostActive.count,
    activeDays,
    trend,
    safetyLog: await safetyLog(now - 30 * DAY_MS, homeId),
    conclusion: buildConclusion(average, diff)
  };
}
