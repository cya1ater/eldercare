import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../service/MonitorStore';
import { ReportDetailNavParam } from '../model/MonitorModels';
import {
  ReportData,
  ReportSafetyLogData,
  getMonthlyReport,
  getWeeklyReport
} from '../service/BackendApi';
import {
  COLOR_BRAND_TINT,
  COLOR_DIVIDER,
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  FONT_BODY,
  FONT_LEAD,
  FONT_STAT,
  FONT_TITLE,
  PAGE_PADDING_H,
  RADIUS_PILL,
  TABBAR_OVERLAY_INSET
} from '../common/AppTheme';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import { ChartBarData } from '../common/ChartUtils';
import { ActivityBarChartView, CardShell, SegmentTabsView, TabPageHeaderView } from '../components/MonitorWidgets';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'StatsTab';

/**
 * 统计页（方向 A 原型）：
 * - 顺序：周报/月报分段条 → 报表卡（36/w300 大数字 + 虚线 kv 行）→ 今日时段分布（圆头柱图）
 *   → 最近处置记录（虚线行）；
 * - 「查看完整周报/月报」为安静文字链，保留 ReportDetail 完整报表入口。
 */
@ComponentV2
export struct StatsTabView {
  @Param navStackValue: NavPathStack = new NavPathStack();
  @Local reportMode: number = 0;
  @Local reportData: ReportData | null = null;

  aboutToAppear(): void {
    this.loadReport(this.reportMode);
  }

  build() {
    Column() {
      this.HeaderBuilder()
      List() {
        ListItemGroup() {
          ListItem() {
            Column() {
              this.ReportCardBuilder()
              this.TodayBarsCardBuilder()
              this.SafetyLogCardBuilder()
            }
            .width('100%')
            .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, bottom: TABBAR_OVERLAY_INSET + bottomAvoidInset() + 20 })
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ top: topAvoidInset() + 8 })
  }

  @Builder
  HeaderBuilder() {
    Column({ space: 12 }) {
      TabPageHeaderView({ headerTitle: '统计' })
      this.PeriodBarBuilder()
    }
    .width('100%')
    .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 4, bottom: 8 })
  }

  @Builder
  PeriodBarBuilder() {
    Column() {
      SegmentTabsView({
        items: ['周报', '月报'],
        activeIdx: this.reportMode,
        onSelectEvent: (idx: number): void => {
          this.reportMode = idx;
          this.loadReport(idx);
        }
      })
    }
    .width('100%')
    .padding({ bottom: 7 })
  }

  // 报表卡：统计周期 + 日均活动大数字（36/w300）+ 环比胶囊 + 虚线 kv 行
  @Builder
  ReportCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column() {
        Text(`统计周期 ${this.reportRangeText()}`)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)

        Row({ space: 10 }) {
          Text(`${this.periodAverage().toString()} 次`)
            .fontSize(FONT_STAT)
            .fontWeight(FontWeight.Lighter)
            .fontColor(COLOR_TEXT_MAIN)
          Text('日均活动')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .margin({ bottom: 5 })
          Text(this.trendPillText())
            .fontSize(FONT_BODY)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_BRAND_TINT)
            .borderRadius(RADIUS_PILL)
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .margin({ bottom: 4 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .margin({ top: 6 })

        Column() {
          ForEach(this.statKvRows(), (kvRow: StatKvRow) => {
            Row() {
              Text(kvRow.rowLabel)
                .fontSize(FONT_LEAD)
                .fontColor(COLOR_TEXT_SUB)
              Blank()
              Text(kvRow.rowValue)
                .fontSize(FONT_LEAD)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT_MAIN)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .border({
              width: { bottom: 1 },
              color: { bottom: COLOR_DIVIDER },
              style: { bottom: BorderStyle.Dashed }
            })
          }, (kvRow: StatKvRow) => `${kvRow.rowLabel}-${kvRow.rowValue}`)
        }
        .width('100%')
        .margin({ top: 10 })

        // 安静文字链：完整报表入口（周报/月报详情页）
        Row({ space: 2 }) {
          Blank()
          Text(this.reportButtonText())
            .fontSize(FONT_BODY)
            .fontColor(COLOR_PRIMARY)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(FONT_BODY)
            .fontColor([COLOR_PRIMARY])
        }
        .width('100%')
        .margin({ top: 12 })
        .onClick(() => {
          this.openReportDetail(this.reportPeriodKind());
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 今日时段分布：逐小时圆头柱（0 时 → 当前小时，末柱浅色占位）
  @Builder
  TodayBarsCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 10 }) {
        Text('今日时段分布')
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
        ActivityBarChartView({
          barsData: this.todayHourlyBars(),
          chartMaxHeight: 68,
          highlightPeak: true,
          dimLastBar: true
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 最近处置记录：标题 + 虚线行（标题 15/500 + 结果 14 次级）
  @Builder
  SafetyLogCardBuilder() {
    CardShell() {
      Column() {
        Text('最近处置记录')
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
        if (this.reportSafetyLog().length === 0) {
          Text('暂无已处置的预警记录')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_HINT)
            .margin({ top: 8 })
        } else {
          ForEach(this.reportSafetyLog(), (logItem: ReportSafetyLogData) => {
            Column() {
              Text(logItem.title)
                .fontSize(FONT_LEAD)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT_MAIN)
                .width('100%')
              Text(logItem.handleResult)
                .fontSize(FONT_BODY)
                .fontColor(COLOR_TEXT_SUB)
                .margin({ top: 3 })
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 10, bottom: 10 })
            .border({
              width: { bottom: 1 },
              color: { bottom: COLOR_DIVIDER },
              style: { bottom: BorderStyle.Dashed }
            })
          }, (logItem: ReportSafetyLogData) => logItem.alertId)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  private async loadReport(mode: number): Promise<void> {
    try {
      this.reportData = mode === 0 ? await getWeeklyReport() : await getMonthlyReport();
    } catch (err) {
      this.reportData = null;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'load report failed: %{public}s', JSON.stringify(err));
    }
  }

  // 今日逐小时柱：0 时 → 当前小时，标签 "0时…N时"（无数据时返回空数组）
  private todayHourlyBars(): ChartBarData[] {
    const counts = AppStore.todayHourlyCounts;
    if (counts.length === 0) {
      return [];
    }
    const now = new Date(AppStore.nowMs);
    const currentHour = Math.min(Math.max(now.getHours(), 0), Math.min(counts.length, 24) - 1);
    const bars: ChartBarData[] = [];
    for (let hour = 0; hour <= currentHour; hour++) {
      bars.push(new ChartBarData(counts[hour], `${hour.toString()}时`));
    }
    return bars;
  }

  private isWeekMode(): boolean {
    return this.reportMode === 0;
  }

  private reportPeriodKind(): string {
    return this.isWeekMode() ? 'week' : 'month';
  }

  private reportButtonText(): string {
    return this.isWeekMode() ? '查看完整周报' : '查看完整月报';
  }

  private reportRangeText(): string {
    return this.reportData === null ? '加载中…' : this.reportData.rangeLabel;
  }

  private periodAverage(): number {
    return this.reportData === null ? 0 : this.reportData.average;
  }

  // 环比胶囊（原型「环比 +8%」）：正数补加号
  private trendPillText(): string {
    if (this.reportData === null) {
      return '环比 —';
    }
    const sign = this.reportData.changePercent > 0 ? '+' : '';
    return `${this.reportData.compareLabel} ${sign}${this.reportData.changePercent.toString()}%`;
  }

  private statKvRows(): StatKvRow[] {
    const rows: StatKvRow[] = [];
    if (this.reportData === null) {
      rows.push(new StatKvRow('期间预警', '—'));
      rows.push(new StatKvRow('闭环率', '—'));
      rows.push(new StatKvRow('最活跃', '—'));
      rows.push(new StatKvRow('夜间静默', '—'));
      return rows;
    }
    const data = this.reportData;
    rows.push(new StatKvRow('期间预警', `${data.alertTotal.toString()} 起`));
    rows.push(new StatKvRow('闭环率', `${data.closureRate.toString()}%`));
    rows.push(new StatKvRow('最活跃', data.mostActiveLabel));
    rows.push(new StatKvRow('夜间静默', `约 ${data.longestSilenceHours.toString()} 小时`));
    return rows;
  }

  private reportSafetyLog(): ReportSafetyLogData[] {
    return this.reportData === null ? [] : this.reportData.safetyLog.slice(0, 3);
  }

  private openReportDetail(periodKind: string): void {
    const navParam: ReportDetailNavParam = { periodKind: periodKind };
    this.navStackValue.pushDestination({ name: 'ReportDetail', param: navParam })
      .catch((err: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({ message: `页面打开失败：${err.message}` });
      });
  }
}

// 报表卡虚线 kv 行（期间预警/闭环率/最活跃/夜间静默）
class StatKvRow {
  rowLabel: string;
  rowValue: string;

  constructor(rowLabel: string, rowValue: string) {
    this.rowLabel = rowLabel;
    this.rowValue = rowValue;
  }
}
