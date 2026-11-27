import { DailyActivityCount } from '../model/MonitorModels';

export class ChartBarData {
  value: number;
  label: string;

  constructor(value: number, label: string) {
    this.value = value;
    this.label = label;
  }
}

export function buildTodayPeriodBuckets(hourlyCounts: number[]): ChartBarData[] {
  const periodNames: string[] = ['凌晨', '上午', '下午', '晚上'];
  const values: number[] = [0, 0, 0, 0];
  for (let hour = 0; hour < hourlyCounts.length && hour < 24; hour++) {
    const bucketIdx = Math.floor(hour / 6);
    values[bucketIdx] += hourlyCounts[hour];
  }
  const bars: ChartBarData[] = [];
  for (let i = 0; i < values.length; i++) {
    bars.push(new ChartBarData(values[i], periodNames[i]));
  }
  return bars;
}

export function buildWeekTrendData(dailyCounts: DailyActivityCount[]): ChartBarData[] {
  const weekdayNames: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
  const bars: ChartBarData[] = [];
  for (let i = 0; i < dailyCounts.length; i++) {
    if (i === dailyCounts.length - 1) {
      bars.push(new ChartBarData(dailyCounts[i].count, '今天'));
      continue;
    }
    bars.push(new ChartBarData(dailyCounts[i].count, weekdayLabelOf(dailyCounts[i].dateKey, weekdayNames)));
  }
  return bars;
}

export function buildMonthTrendData(dailyCounts: DailyActivityCount[]): ChartBarData[] {
  const bucketNames: string[] = ['3周前', '2周前', '上周', '本周'];
  const bars: ChartBarData[] = [];
  const total = dailyCounts.length;
  for (let b = 3; b >= 0; b--) {
    const endIdx = total - b * 7;
    const startIdx = Math.max(0, endIdx - 7);
    let sum = 0;
    for (let i = startIdx; i < endIdx && i < total; i++) {
      sum += dailyCounts[i].count;
    }
    bars.push(new ChartBarData(sum, bucketNames[3 - b]));
  }
  return bars;
}

function weekdayLabelOf(dateKey: string, weekdayNames: string[]): string {
  const parts = dateKey.split('-');
  if (parts.length !== 3) {
    return '';
  }
  const dateValue = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
  if (isNaN(dateValue.getTime())) {
    return '';
  }
  return weekdayNames[dateValue.getDay()];
}
