/**
 * 她的一天 · 节律分析模块（纯函数，无副作用）
 *
 * 数据形态：24 小时箱的人体传感器逐小时事件计数（与后端 todayHourlyCounts 同构）。
 *
 * 算法文献依据（Europe PMC 检索验证，2026-11-12）：
 * [1] Aman et al., Sensors 2026, 26(14):4463 (PMID 42515347)——智能家居 routine-deviation：
 *     逐小时事件计数 → 日常轮廓 → 与「本人既往日常模型」比较识别偏离（数据形态与本模块完全一致）。
 * [2] Callow et al., Front Aging Neurosci 2026, 18:1939060 (PMID 42807379)——静止-活动节律
 *     三特征（IS/IV/RA），核心方法：把节律度量分解为「本人长期均值 + 当次相对本人均值的偏差」，
 *     即 N-of-1 个体基线，不做人群常模比较。
 * [3] Chung et al., Neurology 2026, 106(10):e214938 (PMID 42096659)——NPCRA（非参数节律分析）
 *     主变量：M10（最活跃连续 10 小时窗）/ L5（最安静连续 5 小时窗）/ IS / IV。
 * [4] Fulk et al., J Am Heart Assoc 2026, 15(12):e048392 (PMID 42261959)——SRI 定义：
 *     相邻日在相同时刻处于相同活动状态的概率；本模块用归一化轮廓余弦相似度作为其计数版近似。
 * [5] Leys et al., J Exp Soc Psychol 2013, 49(4):764-766；Pech & Leys et al. 2026 (PPR1171827)——
 *     离群检测应围绕中位数用 MAD 而非均值±SD：robust z = 0.6745·(x−median)/MAD；
 *     高污染场景 MAD 最稳健，3 MAD 以内不判「异常」。
 * [6] Panesar et al., J Med Internet Res 2026 (PMID 41380032)——活动记录仪睡眠-清醒判定算法
 *     大样本验证：以主休息段（L5）+ 休息段结束后的首个持续活动界定起床；夜间觉醒次数为碎片化指标。
 */

/** 单日 24 小时活动轮廓（dateKey 形如 2026-11-12） */
export class DayHourlyProfile {
  dateKey: string = '';
  counts: number[] = [];
}

/** 今日节律评估结果（供首页今日状态卡使用） */
export class RhythmAssessment {
  sentence: string = '';
  /** 参与比较的基线天数（0 = 无可用基线，此时禁止输出比较句） */
  baselineDayCount: number = 0;
  /** 当日同时刻累计值相对基线的稳健 z（Leys 2013 归一） */
  volumeZ: number = 0;
  /** 与基线中位轮廓的余弦相似度；-1 表示基线不足、未计算 */
  shapeSimilarity: number = -1;
  /** 日内碎片化（van Someren IV 适配小时箱） */
  fragmentation: number = 0;
}

/** 基线最少样本量：不足时禁止输出「和往常」类比较句（Callow 2026 基线分解前提） */
export const MIN_HOURLY_BASELINE_DAYS: number = 4;
/** 仅日总量基线（无逐小时史）时，允许比较的最晚时点：22 时后全天基本完成，避免部分日对全日的系统性低估 */
export const MIN_HOUR_FOR_DAILY_TOTAL_BASELINE: number = 22;
/** 参与基线的最近天数上限（约两周，兼顾新近性与样本量） */
export const BASELINE_WINDOW_DAYS: number = 14;
/** 主休息段最短时长（小时）：不足则视为无法形成有效夜间休息段（L5 核心为 5 小时） */
export const MIN_REST_HOURS: number = 4;
/** 逐小时基线下轻度量级偏离的最小次数差：不足此差不得输出「比平时活跃/安静一些」 */
export const MILD_VOLUME_MIN_DELTA: number = 3;
/** 仅日总量基线下轻度量级偏离的最小次数差（全天尺度更大，阈值相应放宽） */
export const MILD_DAILY_TOTAL_MIN_DELTA: number = 5;
/** 夜间动静提示的最低份额：今日 0-5 时活动占全日比不足 35% 不提示「夜里没睡踏实」 */
export const NIGHT_ACTIVITY_MIN_SHARE: number = 0.35;
/** 夜间动静需高出本人基线夜间份额中位数的百分点 */
export const NIGHT_ACTIVITY_SHARE_DELTA: number = 0.25;
/** 夜间动静提示的最少活动次数（actigraphy 惯例：夜间觉醒 ≥4 次视为碎片化） */
export const NIGHT_ACTIVITY_MIN_COUNT: number = 4;

export function totalOf(values: number[]): number {
  let sum = 0;
  for (let i = 0; i < values.length; i++) {
    sum += values[i];
  }
  return sum;
}

export function medianOf(values: number[]): number {
  if (values.length === 0) {
    return 0;
  }
  const sorted: number[] = values.slice().sort((a: number, b: number): number => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 1) {
    return sorted[mid];
  }
  return (sorted[mid - 1] + sorted[mid]) / 2;
}

export function madOf(values: number[], med: number): number {
  if (values.length === 0) {
    return 0;
  }
  const deviations: number[] = [];
  for (let i = 0; i < values.length; i++) {
    deviations.push(Math.abs(values[i] - med));
  }
  return medianOf(deviations);
}

/**
 * 稳健 z 分数（Leys 2013 / Pech & Leys 2026）：
 * z = 0.6745·(x−median)/MAD；MAD 退化（基线几乎无波动）时改用相对偏差，
 * 尺度取基线中位数的 15% 与 1 的较大者，避免除零放大。
 */
export function robustZ(value: number, med: number, mad: number): number {
  if (mad > 0.0001) {
    return 0.6745 * (value - med) / mad;
  }
  const scale = Math.max(1, Math.abs(med) * 0.15);
  return (value - med) / scale;
}

/** 当日 0 时起累计到 hour（含）的活动次数：与基线「同一时刻累计值」对齐，消除日内进度偏倚 */
export function cumulativeThrough(counts: number[], hour: number): number {
  const end = Math.min(hour, counts.length - 1);
  let sum = 0;
  for (let i = 0; i <= end; i++) {
    sum += counts[i];
  }
  return sum;
}

/** 归一化轮廓的余弦相似度（Fulk 2026 SRI 的计数版近似）：只看形状、不看总量；零向量返回 0 */
export function cosineSimilarity(a: number[], b: number[]): number {
  const n = Math.min(a.length, b.length);
  let dot = 0;
  let normA = 0;
  let normB = 0;
  for (let i = 0; i < n; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  if (normA <= 0 || normB <= 0) {
    return 0;
  }
  return dot / Math.sqrt(normA * normB);
}

/**
 * 持续活动段起点（起床/首次活动）：
 * 单小时 ≥2 次事件，或相邻两小时各 ≥1 次，视为真实活动段，滤除深夜单次起夜噪声；
 * 无满足者退回首个 >0 的小时箱；全天无活动返回 -1。
 */
export function activityOnsetHour(counts: number[]): number {
  for (let h = 0; h < counts.length; h++) {
    const sustained = counts[h] >= 2 ||
      (counts[h] >= 1 && h + 1 < counts.length && counts[h + 1] >= 1);
    if (sustained) {
      return h;
    }
  }
  for (let h = 0; h < counts.length; h++) {
    if (counts[h] >= 1) {
      return h;
    }
  }
  return -1;
}

/** M10（NPCRA 标准指标，Chung 2026）：最活跃连续 10 小时窗的起始小时，跨午夜环形搜索 */
export function m10StartHour(counts: number[]): number {
  const n = counts.length;
  if (n === 0) {
    return -1;
  }
  let bestStart = 0;
  let bestSum = -1;
  for (let start = 0; start < n; start++) {
    let windowSum = 0;
    for (let i = 0; i < 10; i++) {
      windowSum += counts[(start + i) % n];
    }
    if (windowSum > bestSum) {
      bestSum = windowSum;
      bestStart = start;
    }
  }
  return bestStart;
}

/** M10 窗内总活动次数 */
export function m10WindowSum(counts: number[]): number {
  const start = m10StartHour(counts);
  if (start < 0 || counts.length === 0) {
    return 0;
  }
  let sum = 0;
  for (let i = 0; i < 10; i++) {
    sum += counts[(start + i) % counts.length];
  }
  return sum;
}

/** 峰值小时箱（argmax）；全天无活动返回 -1 */
export function peakHourOf(counts: number[]): number {
  let peakHour = -1;
  let peakValue = -1;
  for (let h = 0; h < counts.length; h++) {
    if (counts[h] > peakValue) {
      peakValue = counts[h];
      peakHour = h;
    }
  }
  return peakValue > 0 ? peakHour : -1;
}

/**
 * 日内碎片化（van Someren IV 适配小时箱，Huang 2026 / Yetkin 2026）：
 * IV = 相邻小时差方均值 / 围绕均值方差；轮廓平滑 <1，高低交替的碎片化轮廓 >1。
 */
export function intradayFragmentation(counts: number[]): number {
  const n = counts.length;
  if (n < 2) {
    return 0;
  }
  const mean = totalOf(counts) / n;
  let varianceSum = 0;
  for (let i = 0; i < n; i++) {
    const diff = counts[i] - mean;
    varianceSum += diff * diff;
  }
  const denominator = varianceSum / n;
  if (denominator <= 0.0001) {
    return 0;
  }
  let transitionSum = 0;
  for (let i = 0; i + 1 < n; i++) {
    const step = counts[i + 1] - counts[i];
    transitionSum += step * step;
  }
  return (transitionSum / (n - 1)) / denominator;
}

export function maxOf(values: number[]): number {
  let maxValue = 0;
  for (let i = 0; i < values.length; i++) {
    if (values[i] > maxValue) {
      maxValue = values[i];
    }
  }
  return maxValue;
}

/** L5（NPCRA 标准指标，Chung 2026[3]）：最安静连续 5 小时窗的起始小时，环形搜索；同分取先遍历者 */
export function l5StartHour(counts: number[]): number {
  const n = counts.length;
  if (n === 0) {
    return -1;
  }
  let bestStart = 0;
  let bestSum = Number.MAX_VALUE;
  for (let start = 0; start < n; start++) {
    let windowSum = 0;
    for (let i = 0; i < 5; i++) {
      windowSum += counts[(start + i) % n];
    }
    if (windowSum < bestSum) {
      bestSum = windowSum;
      bestStart = start;
    }
  }
  return bestStart;
}

/** 主休息段（L5 扩展）：L5 核心窗 + 相邻低活动小时（≤1 次/时），环形连续 */
export class RestWindow {
  /** 休息段起始小时（0-23，环形） */
  startHour: number = 0;
  /** 休息段连续小时数 */
  lengthHours: number = 0;
}

/** 环形窗口是否覆盖某小时 */
export function hourInWindow(hour: number, startHour: number, lengthHours: number): boolean {
  if (lengthHours >= 24) {
    return true;
  }
  const rel = (hour - startHour + 24) % 24;
  return rel < lengthHours;
}

/**
 * 主休息段：L5 核心窗向两侧扩展相邻低活动箱（≤1 次/时）——
 * 单次起夜不破坏休息段连续性（活动记录仪单次觉醒不入休息段切分，Panesar 2026[6]）。
 */
export function restWindowOf(counts: number[]): RestWindow {
  const rest = new RestWindow();
  const n = counts.length;
  if (n === 0) {
    return rest;
  }
  rest.startHour = l5StartHour(counts);
  rest.lengthHours = Math.min(5, n);
  let leftEdge = rest.startHour;
  let rightEdge = rest.startHour + rest.lengthHours;
  while (rest.lengthHours < n) {
    const leftCandidate = (leftEdge - 1 + n) % n;
    const rightCandidate = rightEdge % n;
    const leftQuiet = counts[leftCandidate] <= 1;
    const rightQuiet = counts[rightCandidate] <= 1;
    if (!leftQuiet && !rightQuiet) {
      break;
    }
    if (leftQuiet && rightQuiet) {
      // 两侧都安静：优先扩展更安静的一侧，同分先扩左（入睡方向）
      if (counts[leftCandidate] <= counts[rightCandidate]) {
        leftEdge = leftCandidate;
      } else {
        rightEdge += 1;
      }
    } else if (leftQuiet) {
      leftEdge = leftCandidate;
    } else {
      rightEdge += 1;
    }
    rest.startHour = leftEdge;
    rest.lengthHours += 1;
  }
  return rest;
}

/** 休息段是否覆盖夜间核心睡眠段（凌晨 1-4 时至少 3 小时在窗内；0/5 时为入睡/早起弹性边界） */
function restCoversNightCore(rest: RestWindow): boolean {
  let covered = 0;
  for (let h = 1; h <= 4; h++) {
    if (hourInWindow(h, rest.startHour, rest.lengthHours)) {
      covered += 1;
    }
  }
  return covered >= 3;
}

/**
 * 休息段结束后的首个持续活动小时（起床判定，Panesar 2026[6]）：
 * 单小时 ≥2 次或相邻窗外两小时各 ≥1 次视为持续活动，滤单次噪声；无则返回 -1。
 */
function wakeHourAfterRest(counts: number[], rest: RestWindow): number {
  const n = counts.length;
  if (n === 0 || rest.lengthHours >= n) {
    return -1;
  }
  const outsideHours = n - rest.lengthHours;
  const endHour = (rest.startHour + rest.lengthHours) % n;
  for (let step = 0; step < outsideHours; step++) {
    const h = (endHour + step) % n;
    // 相邻配对的下一小时也须在休息段之外，避免窗外末小时与休息段起点单次动静跨窗误配
    const nextOutside = step + 1 < outsideHours;
    const sustained = counts[h] >= 2 ||
      (counts[h] >= 1 && nextOutside && counts[(h + 1) % n] >= 1);
    if (sustained) {
      return h;
    }
  }
  return -1;
}

/**
 * 夜间（0-5 时）动静是否值得提示「夜里没睡踏实」——份额偏差制：
 * 次数 ≥ NIGHT_ACTIVITY_MIN_COUNT 且份额 ≥ NIGHT_ACTIVITY_MIN_SHARE，
 * 且（无基线 → 单晚绝对判定 | 有基线 → 高出本人基线夜间份额中位数 NIGHT_ACTIVITY_SHARE_DELTA）。
 * 份额偏差制天然豁免惯常晚睡型老人（其基线夜间份额本就高，Aman 2026[1] 当次偏差思想）。
 * 调用方负责剔除今日轮廓后再传入 baselineProfiles。
 */
export function nightActivityDeviation(todayCounts: number[], baselineProfiles: DayHourlyProfile[]): boolean {
  let nightSum = 0;
  for (let h = 0; h <= 5 && h < todayCounts.length; h++) {
    nightSum += todayCounts[h];
  }
  if (nightSum < NIGHT_ACTIVITY_MIN_COUNT) {
    return false;
  }
  const dayTotal = totalOf(todayCounts);
  if (dayTotal <= 0) {
    return false;
  }
  const nightShare = nightSum / dayTotal;
  if (nightShare < NIGHT_ACTIVITY_MIN_SHARE) {
    return false;
  }
  const baselineShares: number[] = [];
  for (let i = 0; i < baselineProfiles.length; i++) {
    const profile = baselineProfiles[i];
    const baseTotal = totalOf(profile.counts);
    if (baseTotal <= 0) {
      continue;
    }
    let baseNight = 0;
    for (let h = 0; h <= 5 && h < profile.counts.length; h++) {
      baseNight += profile.counts[h];
    }
    baselineShares.push(baseNight / baseTotal);
  }
  if (baselineShares.length < MIN_HOURLY_BASELINE_DAYS) {
    // 无基线：单晚绝对判定（夜间动静占比过半且 ≥4 次，活动记录仪碎片化单晚判定惯例）
    return true;
  }
  return nightShare >= medianOf(baselineShares) + NIGHT_ACTIVITY_SHARE_DELTA;
}

/** 起床判定四态（主休息段法，Panesar 2026[6] / Chung 2026[3] L5） */
export enum WakeStatusName {
  /** 已起床：有效夜间休息段结束后的首个持续活动 */
  WOKE = 'WOKE',
  /** 还在休息：尚无持续活动，当前仍处今日休息段内或夜间已形成有效休息段 */
  RESTING = 'RESTING',
  /** 夜里没睡踏实：夜间动静偏离本人基线且无法形成覆盖夜间的连续休息段 */
  FRAGMENTED_NIGHT = 'FRAGMENTED_NIGHT',
  /** 无法判定：无有效休息段证据，不输出「起床」类结论（调用方回退中性「开始活动」） */
  NO_DATA = 'NO_DATA'
}

/** 起床判定结果 */
export class WakeAssessment {
  status: WakeStatusName = WakeStatusName.NO_DATA;
  /** WOKE 态有效：起床小时（休息段结束后首个持续活动小时） */
  wakeHour: number = -1;
  /** 持续活动段起点（滤单次噪声）；全天无持续活动为 -1 */
  firstActivityHour: number = -1;
  /** 今日 0-5 时动静次数（碎片化参考） */
  nightActivityCount: number = 0;
}

/**
 * 持续活动段起点（起床/休息判定专用）：不回退到单次动静——
 * 夜里只有零星起夜（单小时 1 次且无后继）时仍视为「无持续活动」，保持休息态。
 */
function sustainedActivityOnsetHour(counts: number[]): number {
  for (let h = 0; h < counts.length; h++) {
    const sustained = counts[h] >= 2 ||
      (counts[h] >= 1 && h + 1 < counts.length && counts[h + 1] >= 1);
    if (sustained) {
      return h;
    }
  }
  return -1;
}

/**
 * 起床/未睡判定（行业方法：主休息段 + 休息段结束后的持续活动 = 起床）：
 * 1) 夜间动静偏离本人基线且无法形成覆盖夜间的连续休息段 → FRAGMENTED_NIGHT；
 * 2) 尚无持续活动，且当前仍处今日休息段内或夜间已形成有效休息段 → RESTING；
 * 3) 有效夜间休息段结束后的首个持续活动 → WOKE（wakeHour）；
 * 4) 无休息段证据 → NO_DATA：绝不输出「起床了」（无证据不下结论）。
 */
export function assessWake(
  todayKey: string,
  todayCounts: number[],
  currentHour: number,
  pastProfiles: DayHourlyProfile[]
): WakeAssessment {
  const result = new WakeAssessment();
  result.firstActivityHour = activityOnsetHour(todayCounts);
  // 休息态判定用「持续活动段」（不回退单次噪声）：夜里只有零星起夜仍算在休息
  const sustainedOnset = sustainedActivityOnsetHour(todayCounts);
  let nightSum = 0;
  for (let h = 0; h <= 5 && h < todayCounts.length; h++) {
    nightSum += todayCounts[h];
  }
  result.nightActivityCount = nightSum;
  if (totalOf(todayCounts) <= 0) {
    return result;
  }
  // 基线样本：剔除今日与空数据日
  const baselineProfiles: DayHourlyProfile[] = [];
  for (let i = 0; i < pastProfiles.length; i++) {
    const profile = pastProfiles[i];
    if (profile.dateKey !== todayKey && totalOf(profile.counts) > 0) {
      baselineProfiles.push(profile);
    }
  }
  const recentProfiles = baselineProfiles.slice(-BASELINE_WINDOW_DAYS);

  const rest = restWindowOf(todayCounts);
  const restValid = rest.lengthHours >= MIN_REST_HOURS && restCoversNightCore(rest);

  if (nightActivityDeviation(todayCounts, recentProfiles) && !restValid) {
    result.status = WakeStatusName.FRAGMENTED_NIGHT;
    return result;
  }
  if (sustainedOnset < 0 &&
    (hourInWindow(currentHour, rest.startHour, rest.lengthHours) || restValid)) {
    result.status = WakeStatusName.RESTING;
    return result;
  }
  if (restValid) {
    const wake = wakeHourAfterRest(todayCounts, rest);
    if (wake >= 0) {
      result.status = WakeStatusName.WOKE;
      result.wakeHour = wake;
      return result;
    }
  }
  return result;
}

/** 基线各日起床小时的中位数（供「比平常早/晚」比较）；有效样本不足 MIN_HOURLY_BASELINE_DAYS 返回 -1 */
export function baselineWakeHourMedian(todayKey: string, pastProfiles: DayHourlyProfile[]): number {
  const wakeHours: number[] = [];
  for (let i = 0; i < pastProfiles.length; i++) {
    const profile = pastProfiles[i];
    if (profile.dateKey === todayKey || totalOf(profile.counts) <= 0) {
      continue;
    }
    const rest = restWindowOf(profile.counts);
    if (rest.lengthHours < MIN_REST_HOURS || !restCoversNightCore(rest)) {
      continue;
    }
    const wake = wakeHourAfterRest(profile.counts, rest);
    if (wake >= 0) {
      wakeHours.push(wake);
    }
  }
  if (wakeHours.length < MIN_HOURLY_BASELINE_DAYS) {
    return -1;
  }
  return medianOf(wakeHours);
}

/** 今日峰值小时计数是否显著高于本人基线峰值（稳健 z ≥ 1.5，Leys 2013[5]）；基线不足返回 false */
export function todayPeakIsNotable(todayPeak: number, todayKey: string, pastProfiles: DayHourlyProfile[]): boolean {
  const baselinePeaks: number[] = [];
  for (let i = 0; i < pastProfiles.length; i++) {
    const profile = pastProfiles[i];
    if (profile.dateKey === todayKey || totalOf(profile.counts) <= 0) {
      continue;
    }
    baselinePeaks.push(maxOf(profile.counts));
  }
  if (baselinePeaks.length < MIN_HOURLY_BASELINE_DAYS) {
    return false;
  }
  const med = medianOf(baselinePeaks);
  return robustZ(todayPeak, med, madOf(baselinePeaks, med)) >= 1.5;
}

/**
 * 老人当前是否大概率处于习惯性休息（夜间静默豁免，解决「睡觉≠长时间无活动需注意」）：
 * 1) 有基线：≥50% 的天数当前小时无动静 → 习惯性安静时段（夜间睡眠/午休均适用）；
 *    或今日休息段覆盖当前小时且基线该小时中位计数 ≤1；
 * 2) 无基线：默认夜间典型睡眠窗 22:00–06:00（活动记录仪主休息段惯例）。
 */
export function isLikelyRestingNow(
  todayKey: string,
  todayCounts: number[],
  currentHour: number,
  pastProfiles: DayHourlyProfile[]
): boolean {
  const baselineProfiles: DayHourlyProfile[] = [];
  for (let i = 0; i < pastProfiles.length; i++) {
    const profile = pastProfiles[i];
    if (profile.dateKey !== todayKey && totalOf(profile.counts) > 0) {
      baselineProfiles.push(profile);
    }
  }
  const recentProfiles = baselineProfiles.slice(-BASELINE_WINDOW_DAYS);
  if (recentProfiles.length >= MIN_HOURLY_BASELINE_DAYS) {
    // 习惯性安静概率：≥50% 的天数该小时无动静 → 视为休息时段
    let quietDays = 0;
    for (let i = 0; i < recentProfiles.length; i++) {
      const counts = recentProfiles[i].counts;
      if (currentHour < counts.length && counts[currentHour] === 0) {
        quietDays += 1;
      }
    }
    if (quietDays / recentProfiles.length >= 0.5) {
      return true;
    }
    // 今日休息段覆盖当前小时，且基线该小时也基本安静（中位 ≤1）→ 正在休息
    const medianProfile = medianHourlyProfile(recentProfiles);
    if (currentHour < medianProfile.length && medianProfile[currentHour] <= 1) {
      const rest = restWindowOf(todayCounts);
      if (hourInWindow(currentHour, rest.startHour, rest.lengthHours)) {
        return true;
      }
    }
    return false;
  }
  // 无基线：默认夜间典型睡眠窗 22:00–06:00
  return currentHour >= 22 || currentHour < 6;
}

/** 基线各小时箱的中位数轮廓（逐小时箱取中位，天然抗单日异常，Leys 2013） */
export function medianHourlyProfile(profiles: DayHourlyProfile[]): number[] {
  const result: number[] = [];
  for (let h = 0; h < 24; h++) {
    const column: number[] = [];
    for (let i = 0; i < profiles.length; i++) {
      const counts = profiles[i].counts;
      if (h < counts.length) {
        column.push(counts[h]);
      }
    }
    result.push(medianOf(column));
  }
  return result;
}

/**
 * 今日节律评估 → 温柔引语（决策规则全部确定性，阈值与出处见注释）：
 *
 * 1) 今日无活动 → 空态句（与首页空态文案同源）。
 * 2) 逐小时基线 ≥ MIN_HOURLY_BASELINE_DAYS 天：
 *    - 量：当日累计到当前小时 vs 基线各日累计到当前小时，稳健 z（同时刻累计对齐，
 *      消除「上午和全天比」的系统性偏倚，Callow 2022[2] 当次偏差思想）；
 *    - 形：与基线中位轮廓的余弦相似度（[4] SRI 近似）；
 *    - 碎片：当日 IV（[2][3]）。
 * 3) 无逐小时基线但日总量史 ≥7 天且已过 MIN_HOUR_FOR_DAILY_TOTAL_BASELINE 时：
 *    仅比较日总量稳健 z（22 时后全天基本完成，避免部分日低估）。
 * 4) 两者皆无 → 只陈述今日事实，禁止「和往常」比较句（基线不存在即无从比较）。
 *
 * 分级阈值（Pech & Leys 2026：MAD 法 3 MAD 内不判异常，本表更保守）：
 * |z| < 1 正常；1 ≤ |z| < 2.5 轻度偏离（需量级差 ≥ MILD_VOLUME_MIN_DELTA 次，滤小噪声）；
 * |z| ≥ 2.5 显著偏离（仍不称「异常」）。
 * 形状：cos ≥ 0.65 视为节奏一致；< 0.65 视为作息时间与平时不同。
 * 碎片：IV > 1.2 视为节奏零散。
 * 夜间：夜间动静份额偏差制（nightActivityDeviation）优先于以上所有判断。
 */
export function assessTodayRhythm(
  todayKey: string,
  todayCounts: number[],
  currentHour: number,
  pastProfiles: DayHourlyProfile[],
  pastDailyTotals: number[]
): RhythmAssessment {
  const assessment = new RhythmAssessment();
  const todayTotal = totalOf(todayCounts);
  if (todayTotal <= 0) {
    assessment.sentence = '今天还没有活动记录，等家里有了动静，这里会慢慢记下她的一天。';
    return assessment;
  }

  // 基线样本：剔除今日、剔除空数据日，取最近 BASELINE_WINDOW_DAYS 天
  const baselineProfiles: DayHourlyProfile[] = [];
  for (let i = 0; i < pastProfiles.length; i++) {
    const profile = pastProfiles[i];
    if (profile.dateKey !== todayKey && totalOf(profile.counts) > 0) {
      baselineProfiles.push(profile);
    }
  }
  const recentProfiles = baselineProfiles.slice(-BASELINE_WINDOW_DAYS);
  const recentTotals: number[] = [];
  const totalsSource = pastDailyTotals.slice(-BASELINE_WINDOW_DAYS);
  for (let i = 0; i < totalsSource.length; i++) {
    if (totalsSource[i] > 0) {
      recentTotals.push(totalsSource[i]);
    }
  }

  let volumeZ = 0;
  let shapeSimilarity = -1;
  let fragmentation = 0;
  let hasBaseline = false;
  // 轻度偏离量级守卫：|今日值 − 基线中位| 达到最小差值才允许输出轻度句，滤小噪声
  let mildDeltaOk = false;

  if (recentProfiles.length >= MIN_HOURLY_BASELINE_DAYS) {
    hasBaseline = true;
    // 量：同时刻累计基线
    const baselineCumulatives: number[] = [];
    for (let i = 0; i < recentProfiles.length; i++) {
      baselineCumulatives.push(cumulativeThrough(recentProfiles[i].counts, currentHour));
    }
    const cumMedian = medianOf(baselineCumulatives);
    const cumMad = madOf(baselineCumulatives, cumMedian);
    const todayCumulative = cumulativeThrough(todayCounts, currentHour);
    volumeZ = robustZ(todayCumulative, cumMedian, cumMad);
    mildDeltaOk = Math.abs(todayCumulative - cumMedian) >= MILD_VOLUME_MIN_DELTA;
    // 形：与基线中位轮廓的余弦相似度
    shapeSimilarity = cosineSimilarity(todayCounts, medianHourlyProfile(recentProfiles));
    // 碎片：日内变异
    fragmentation = intradayFragmentation(todayCounts);
    assessment.baselineDayCount = recentProfiles.length;
  } else if (recentTotals.length >= 7 && currentHour >= MIN_HOUR_FOR_DAILY_TOTAL_BASELINE) {
    hasBaseline = true;
    const totalMedian = medianOf(recentTotals);
    const totalMad = madOf(recentTotals, totalMedian);
    volumeZ = robustZ(todayTotal, totalMedian, totalMad);
    mildDeltaOk = Math.abs(todayTotal - totalMedian) >= MILD_DAILY_TOTAL_MIN_DELTA;
    assessment.baselineDayCount = recentTotals.length;
  }

  assessment.volumeZ = Math.round(volumeZ * 100) / 100;
  assessment.shapeSimilarity = Math.round(shapeSimilarity * 100) / 100;
  assessment.fragmentation = Math.round(fragmentation * 100) / 100;

  // 夜间动静偏离（份额偏差制，nightActivityDeviation）：优先于总量与形状判断——
  // 夜里没睡踏实比「今天活跃/安静」更需要先说；无基线时单晚绝对判定
  if (nightActivityDeviation(todayCounts, recentProfiles)) {
    assessment.sentence = '她昨夜到今晨在家里的动静有点多，夜里可能没睡踏实。';
    return assessment;
  }

  if (!hasBaseline) {
    assessment.sentence = `今天她已经在家活动了 ${todayTotal.toString()} 次，我们替你记着家里的动静。`;
    return assessment;
  }

  if (volumeZ >= 2.5) {
    assessment.sentence = '她今天比平时活跃了不少，家里热热闹闹的。';
  } else if (volumeZ <= -2.5) {
    assessment.sentence = '她今天比平时安静了不少，方便的话给她打个电话吧。';
  } else if (volumeZ >= 1 && mildDeltaOk) {
    assessment.sentence = '她今天比平时活跃一些，状态不错。';
  } else if (volumeZ <= -1 && mildDeltaOk) {
    assessment.sentence = '她今天比平时安静一些，可以多留意她的状态。';
  } else if (shapeSimilarity >= 0 && shapeSimilarity < 0.65) {
    assessment.sentence = '她今天的作息时间和平时不太一样，可以顺口问一句。';
  } else if (fragmentation > 1.2) {
    assessment.sentence = '她今天在家的节奏有点零散，动一阵歇一阵。';
  } else {
    assessment.sentence = '她今天在家的节奏，和往常差不多。';
  }
  return assessment;
}
