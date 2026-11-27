import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../service/MonitorStore';
import { ReportDetailNavParam } from '../model/MonitorModels';
import {
  ReportData,
  getMonthlyReport,
  getWeeklyReport
} from '../service/BackendApi';
import {
  CHIP_BLUE,
  CHIP_GREEN,
  CHIP_ORANGE,
  COLOR_DANGER,
  COLOR_DIVIDER,
  COLOR_PRIMARY,
  COLOR_SUCCESS,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARNING,
  FONT_AUX,
  FONT_BODY,
  FONT_DISPLAY,
  FONT_HEADER,
  FONT_TITLE,
  PAGE_BG_FALLBACK,
  PAGE_GRADIENT,
  PAGE_PADDING_H,
  RADIUS_LG
} from '../common/AppTheme';
import { formatFullDateTime } from '../common/FormatUtils';
import { ChartBarData } from '../common/ChartUtils';
import { bottomAvoidInset } from '../common/SafeAreaKit';
import { ActivityBarChartView, CardShell, PageHeaderView, SectionHeaderView } from '../components/MonitorWidgets';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'ReportDetail';

@ComponentV2
export struct ReportDetailPage {
  navStack: NavPathStack = new NavPathStack();
  @Local periodKindValue: string = 'week';
  @Local reportData: ReportData | null = null;

  build() {
    NavDestination() {
      Column() {
        // 自定义页头：顶部对齐状态栏底部，返回按钮 + 标题，内容区在下方独立滚动
        PageHeaderView({ headerTitle: this.pageTitle(), navStackValue: this.navStack })

        Scroll() {
          Column() {
            this.HeaderBuilder()
            this.MetricsCardBuilder()
            this.TrendCardBuilder()
            this.ConclusionCardBuilder()
          }
          .width('100%')
          .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 12, bottom: bottomAvoidInset() + 28 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor(PAGE_BG_FALLBACK)
    .linearGradient(PAGE_GRADIENT)
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
      const navParam = ctx.pathInfo.param as ReportDetailNavParam;
      if (navParam !== null && navParam !== undefined) {
        this.periodKindValue = navParam.periodKind;
      }
      this.loadReport();
    })
  }

  @Builder
  HeaderBuilder() {
    Column({ space: 6 }) {
      Row({ space: 12 }) {
        Text(this.reportTitle())
          .fontSize(FONT_HEADER)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_MAIN)
          .layoutWeight(1)
        this.PeriodSwitchButtonBuilder()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(`统计周期：${this.reportRangeText()}`)
        .fontSize(FONT_AUX)
        .fontColor(COLOR_TEXT_SUB)
        .width('100%')
      Text(`报告生成时间：${this.generatedTimeText()}`)
        .fontSize(FONT_AUX)
        .fontColor(COLOR_TEXT_HINT)
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 12 })
  }

  @Builder
  MetricsCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 14 }) {
        Row({ space: 16 }) {
          Column({ space: 4 }) {
            Text('日均活动次数')
              .fontSize(FONT_AUX)
              .fontColor(COLOR_TEXT_HINT)
            Row({ space: 2 }) {
              Text(this.periodAverage().toString())
                .fontSize(FONT_DISPLAY)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_PRIMARY)
              Text('次')
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_SUB)
            }
            .alignItems(VerticalAlign.Bottom)
            Text(this.trendCompareText())
              .fontSize(FONT_AUX)
              .fontColor(this.trendCompareColor())
          }
          .alignItems(HorizontalAlign.Start)

          Column()
            .width(0.5)
            .height(72)
            .backgroundColor(COLOR_DIVIDER)

          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text('活动高峰')
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_SUB)
              Text(this.peakHourLabel())
                .fontSize(FONT_TITLE)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT_MAIN)
            }
            Row({ space: 8 }) {
              Text('夜间静默')
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_SUB)
              Text(`约 ${this.longestSilenceHours().toString()} 小时`)
                .fontSize(FONT_TITLE)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT_MAIN)
            }
            Row({ space: 8 }) {
              Text('期间预警')
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_SUB)
              Text(`${this.alertTotal().toString()} 起 · 闭环率 ${this.closureRate().toString()}%`)
                .fontSize(FONT_TITLE)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT_MAIN)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  TrendCardBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.calendar'), sectionTitle: this.trendTitle() })
        ActivityBarChartView({
          barsData: this.trendBarsData(),
          chartMaxHeight: 86,
          showBarValues: true,
          highlightPeak: true,
          dimLastBar: false
        })
        Text(this.trendLegend())
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  ConclusionCardBuilder() {
    CardShell() {
      Column({ space: 10 }) {
        SectionHeaderView({
          sectionIcon: $r('sys.symbol.doc_text'),
          sectionTitle: '综合研判与建议',
          iconColorValue: this.conclusionColor(),
          iconBgValue: this.conclusionChipBg()
        })

        Text(this.conclusionText())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
          .lineHeight(22)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 周报/月报快速互切按钮：标题右侧胶囊入口，切换后重新向后端取数
  @Builder
  PeriodSwitchButtonBuilder() {
    Row({ space: 4 }) {
      SymbolGlyph($r('sys.symbol.calendar'))
        .fontSize(FONT_BODY)
        .fontColor([COLOR_PRIMARY])
      Text(this.switchBtnText())
        .fontSize(FONT_AUX)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_PRIMARY)
        .maxFontScale(1.3)
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .borderRadius(RADIUS_LG)
    .backgroundColor(CHIP_BLUE)
    .accessibilityText(this.switchBtnText())
    .onClick(() => {
      this.togglePeriodKind();
    })
  }

  private async loadReport(): Promise<void> {
    try {
      this.reportData = this.isWeekMode() ? await getWeeklyReport() : await getMonthlyReport();
    } catch (err) {
      this.reportData = null;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'load report failed: %{public}s', JSON.stringify(err));
    }
  }

  private isWeekMode(): boolean {
    return this.periodKindValue !== 'month';
  }

  private switchBtnText(): string {
    return this.isWeekMode() ? '切换月报' : '切换周报';
  }

  private togglePeriodKind(): void {
    this.periodKindValue = this.isWeekMode() ? 'month' : 'week';
    this.loadReport();
  }

  private pageTitle(): string {
    return this.isWeekMode() ? '本周安全周报' : '本月安全月报';
  }

  private reportTitle(): string {
    if (this.isWeekMode()) {
      return `本周居家安全周报 · ${AppStore.elderName}`;
    }
    return `本月居家安全月报 · ${AppStore.elderName}`;
  }

  private trendTitle(): string {
    return this.isWeekMode() ? '近7日活动频次趋势' : '近30日活动频次趋势';
  }

  private reportRangeText(): string {
    return this.reportData === null ? '统计周期加载中…' : this.reportData.rangeLabel;
  }

  private generatedTimeText(): string {
    return this.reportData === null ? '—' : formatFullDateTime(this.reportData.generatedAt);
  }

  private periodAverage(): number {
    return this.reportData === null ? 0 : this.reportData.average;
  }

  private trendPercent(): number {
    return this.reportData === null ? 0 : this.reportData.changePercent;
  }

  private trendCompareText(): string {
    if (this.reportData === null) {
      return '数据加载中';
    }
    return `${this.reportData.compareLabel} ${this.reportData.changePercent.toString()}%`;
  }

  private trendCompareColor(): string {
    return this.trendPercent() < 0 ? COLOR_DANGER : COLOR_SUCCESS;
  }

  private peakHourLabel(): string {
    return this.reportData === null ? '—' : this.reportData.peakHourLabel;
  }

  private longestSilenceHours(): number {
    return this.reportData === null ? 0 : this.reportData.longestSilenceHours;
  }

  private alertTotal(): number {
    return this.reportData === null ? 0 : this.reportData.alertTotal;
  }

  private closureRate(): number {
    return this.reportData === null ? 0 : this.reportData.closureRate;
  }

  private trendBarsData(): ChartBarData[] {
    const data = this.reportData;
    if (data === null) {
      return [];
    }
    const bars: ChartBarData[] = [];
    for (let i = 0; i < data.trend.length; i++) {
      bars.push(new ChartBarData(data.trend[i].value, data.trend[i].label));
    }
    return bars;
  }

  private trendLegend(): string {
    if (this.isWeekMode()) {
      return '每个柱子为当天的活动次数，橙色柱为活动最多的一天';
    }
    return '每个柱子为该周的活动总次数，橙色柱为活动最多的一周';
  }

  private conclusionLevel(): string {
    return this.reportData === null ? 'stable' : this.reportData.conclusion.level;
  }

  private conclusionColor(): string {
    return this.conclusionLevel() === 'warning' ? COLOR_WARNING : COLOR_SUCCESS;
  }

  private conclusionChipBg(): string {
    return this.conclusionLevel() === 'warning' ? CHIP_ORANGE : CHIP_GREEN;
  }

  private conclusionText(): string {
    return this.reportData === null ? '报告加载中…' : this.reportData.conclusion.text;
  }
}

@Builder
export function ReportDetailBuilder(): void {
  ReportDetailPage()
}
