import { BusinessError } from '@kit.BasicServicesKit';
import { AppStore } from '../service/MonitorStore';
import { AlertDetailNavParam, AlertLevelName, AlertRecord, AlertStatusName } from '../model/MonitorModels';
import {
  CARD_PADDING,
  CHIP_RED,
  COLOR_BRAND,
  COLOR_BRAND_TINT,
  COLOR_CARD_BG,
  COLOR_DANGER,
  COLOR_DIVIDER,
  COLOR_PRIMARY,
  COLOR_STATUS_OK,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARNING,
  COLOR_WARM_SOFT,
  COLOR_WARM_TINT,
  COLOR_WARM_TEXT,
  DANGER_GRADIENT_END,
  DANGER_GRADIENT_START,
  FONT_AUX,
  FONT_BODY,
  FONT_HEADER,
  FONT_TITLE,
  HERO_CELL_BG_STRONG,
  HERO_TEXT_SUB,
  PAGE_PADDING_H,
  RADIUS_CARD,
  RADIUS_HERO,
  RADIUS_PILL,
  RADIUS_XL,
  SHADOW_CARD,
  SHADOW_HERO_DANGER,
  TAB_GLOW_HALO,
  TABBAR_OVERLAY_INSET
} from '../common/AppTheme';
import { formatAgoText, formatDateKey, formatMonthDay, formatTimeOfDay, isSameDay, pad2 } from '../common/FormatUtils';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import { ActivityPathChartView, CardShell } from '../components/MonitorWidgets';
import {
  BASELINE_WINDOW_DAYS,
  WakeStatusName,
  assessTodayRhythm,
  assessWake,
  baselineWakeHourMedian,
  isLikelyRestingNow,
  todayPeakIsNotable
} from '../common/ActivityRhythm';

// 她的一天：三节点时间线数据（首次活动 / 最活跃时段 / 最近一次活动）
class TimelineNodeSpec {
  timeText: string = '';
  line1Text: string = '';
  line2Text: string = '';
  filled: boolean = false;
}

/**
 * 首页（设计方向 A · 温柔非评判）：
 * 问候 → SOS 常驻紧急横幅（事件触发）→ 今日状态卡（状态软标签 + 活动路径图 + 温柔引语 + 数据软胶囊）
 * → 想让你知道（暖杏待确认横幅）→ 家中环境三卡（烟雾/燃气/门窗）→ 她的一天时间线；
 * 声光/高危红色弹层与 SOS 横幅确认前常驻首页，直到用户点「我已知晓」。
 */
@ComponentV2
export struct HomeTabView {
  @Param navStackValue: NavPathStack = new NavPathStack();
  // 声光/高危红色报警弹层：确认前常驻首页（不再 3 秒自动缩回、不可上滑收起），
  // 用户点「我已知晓」或报警解除后消失；新的报警沿会重新弹出（见 MonitorStore.sirenAcknowledged）
  @Local sirenBannerVisible: boolean = false;
  @Local sirenBannerOpacity: number = 1;
  @Local sirenBannerTranslateY: number = 0;
  private sirenWatchTimerId: number = -1;
  private sirenAnimTimerId: number = -1;
  private lastSirenActive: boolean = false;

  aboutToAppear(): void {
    this.startSirenWatcher();
  }

  aboutToDisappear(): void {
    this.stopSirenWatcher();
    if (this.sirenAnimTimerId !== -1) {
      clearTimeout(this.sirenAnimTimerId);
      this.sirenAnimTimerId = -1;
    }
  }

  build() {
    Column() {
      this.GreetingBuilder()
      Scroll() {
        Column() {
          if (this.sirenBannerVisible) {
            Column() {
              this.SirenBannerBuilder()
            }
            .width('100%')
            .opacity(this.sirenBannerOpacity)
            .translate({ y: this.sirenBannerTranslateY })
          }
          // SOS 常驻紧急提示：仅在老人真实按下紧急按钮（后端 sosPressed）且用户未确认时显示
          if (AppStore.sosPressed && !AppStore.sosAcknowledged) {
            this.SosPersistentBannerBuilder()
          }
          this.TodayStatusCardBuilder()
          if (AppStore.getUnhandledCount() > 0) {
            this.WarmNoticeBannerBuilder()
          }
          this.HomeEnvSectionBuilder()
          this.DayTimelineBuilder()
        }
        .width('100%')
        .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 12, bottom: TABBAR_OVERLAY_INSET + bottomAvoidInset() + 20 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .padding({ top: topAvoidInset() + 12 })
  }

  // —— 声光/高危红色报警弹层：确认前常驻首页，直到用户点「我已知晓」或报警解除 ——

  private startSirenWatcher(): void {
    // SOS 不走此弹层：由常驻横幅承接（见 SosPersistentBannerBuilder）
    this.lastSirenActive = this.sirenAttentionActive();
    if (this.lastSirenActive) {
      this.showSirenBanner();
    }
    this.sirenWatchTimerId = setInterval(() => {
      const active = this.sirenAttentionActive();
      if (active && !this.lastSirenActive) {
        this.showSirenBanner();
      } else if (!active && this.lastSirenActive) {
        this.hideSirenBanner();
      }
      this.lastSirenActive = active;
    }, 250);
  }

  private stopSirenWatcher(): void {
    if (this.sirenWatchTimerId !== -1) {
      clearInterval(this.sirenWatchTimerId);
      this.sirenWatchTimerId = -1;
    }
  }

  // 弹层常驻条件：声光或高危报警进行中，且用户尚未点「我已知晓」；
  // 用户确认后消失，新的报警沿/新的未处置高危预警会复位确认位（MonitorStore），弹层重新常驻
  private sirenAttentionActive(): boolean {
    return (AppStore.sirenActive || AppStore.highRiskAlertActive) && !AppStore.sirenAcknowledged;
  }

  private showSirenBanner(): void {
    if (this.sirenAnimTimerId !== -1) {
      clearTimeout(this.sirenAnimTimerId);
      this.sirenAnimTimerId = -1;
    }
    this.sirenBannerVisible = true;
    this.sirenBannerOpacity = 0;
    this.sirenBannerTranslateY = -18;
    this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => {
      this.sirenBannerOpacity = 1;
      this.sirenBannerTranslateY = 0;
    });
  }

  private hideSirenBanner(): void {
    if (!this.sirenBannerVisible) {
      return;
    }
    this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseIn }, () => {
      this.sirenBannerOpacity = 0;
      this.sirenBannerTranslateY = -18;
    });
    if (this.sirenAnimTimerId !== -1) {
      clearTimeout(this.sirenAnimTimerId);
    }
    this.sirenAnimTimerId = setTimeout(() => {
      this.sirenBannerVisible = false;
      this.sirenBannerOpacity = 1;
      this.sirenBannerTranslateY = 0;
      this.sirenAnimTimerId = -1;
    }, 280);
  }

  // —— 问候区（方向 A）：问候 + 日期，纯文字排版（退出统一收敛到「我的」页）——

  @Builder
  GreetingBuilder() {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text(`${this.greetingText()}，${AppStore.guardianName}`)
          .fontSize(FONT_HEADER)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.dateLineText())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H })
    .margin({ bottom: 14 })
  }

  // —— 今日状态卡：状态软标签 + 活动路径图 + 温柔引语 + 三枚数据软胶囊 ——

  @Builder
  TodayStatusCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text(`今日状态 · ${AppStore.elderName}`)
              .fontSize(FONT_TITLE)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (AppStore.elderAddress !== '') {
              Text(AppStore.elderAddress)
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_SUB)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Text(this.todayStatusPillText())
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.todayStatusPillColor())
            .backgroundColor(this.todayStatusPillBg())
            .borderRadius(RADIUS_PILL)
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        ActivityPathChartView({
          hourValues: this.todayPathValues(),
          startHour: 0,
          chartHeight: 80
        })

        Text(`「${this.todayGentleSentence()}」`)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
          .lineHeight(24)
          .width('100%')

        Row({ space: 8 }) {
          Text(`活动 ${AppStore.todayActivityCount.toString()} 次`)
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_BRAND_TINT)
            .borderRadius(RADIUS_PILL)
            .padding({ left: 13, right: 13, top: 6, bottom: 6 })
          Text(`温度 ${this.tempPillText()}`)
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_BRAND_TINT)
            .borderRadius(RADIUS_PILL)
            .padding({ left: 13, right: 13, top: 6, bottom: 6 })
          Text(`湿度 ${this.humidityPillText()}`)
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_BRAND_TINT)
            .borderRadius(RADIUS_PILL)
            .padding({ left: 13, right: 13, top: 6, bottom: 6 })
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // —— 想让你知道（暖杏色待确认预警横幅，点击进入最新预警详情）——

  @Builder
  WarmNoticeBannerBuilder() {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text('想让你知道')
          .fontSize(FONT_BODY)
          .fontColor(COLOR_WARM_TEXT)
        Text(`${AppStore.getUnhandledCount().toString()} 条预警待确认`)
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
        Text(this.noticeDetailLineText())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_WARM_SOFT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(17)
        .fontColor([COLOR_WARM_TEXT])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 17, right: 14, top: 15, bottom: 15 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(COLOR_WARM_TINT)
    .margin({ bottom: 16 })
    .onClick(() => {
      this.openLatestPendingDetail();
    })
  }

  // —— 家中环境：三枚白卡（烟雾 / 燃气 / 门窗），圆点与数值随状态变色；
  // 紧急按钮不再以卡片模块展示，改由事件触发的常驻横幅（SosPersistentBannerBuilder）提示 ——

  @Builder
  HomeEnvSectionBuilder() {
    Column({ space: 10 }) {
      Text('家中环境')
        .fontSize(FONT_TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_MAIN)

      Row({ space: 9 }) {
        Column({ space: 6 }) {
          Column()
            .width(7)
            .height(7)
            .borderRadius(RADIUS_PILL)
            .backgroundColor(this.smokeValueColor())
          Text('烟雾')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
          Text(this.smokeValueText())
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.smokeValueColor())
            .maxLines(1)
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 13, bottom: 13 })
        .borderRadius(RADIUS_XL)
        .backgroundColor(COLOR_CARD_BG)
        .shadow(SHADOW_CARD)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Column()
            .width(7)
            .height(7)
            .borderRadius(RADIUS_PILL)
            .backgroundColor(this.gasValueColor())
          Text('燃气')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
          Text(this.gasValueText())
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.gasValueColor())
            .maxLines(1)
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 13, bottom: 13 })
        .borderRadius(RADIUS_XL)
        .backgroundColor(COLOR_CARD_BG)
        .shadow(SHADOW_CARD)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Column()
            .width(7)
            .height(7)
            .borderRadius(RADIUS_PILL)
            .backgroundColor(this.doorChipColor())
          Text('门窗')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
          Text(this.doorSummaryText())
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.doorChipColor())
            .maxLines(1)
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 13, bottom: 13 })
        .borderRadius(RADIUS_XL)
        .backgroundColor(COLOR_CARD_BG)
        .shadow(SHADOW_CARD)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 16 })
  }

  // —— 她的一天：三节点时间线（首次活动 / 最活跃时段 / 最近一次活动）——

  @Builder
  DayTimelineBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 12 }) {
        Row({ space: 10 }) {
          Text('她的一天')
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_MAIN)
            .layoutWeight(1)
          Text(this.dayPeriodText())
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.dayTimelineNodes().length > 0) {
          Row() {
            ForEach(this.dayTimelineNodes(), (nodeSpec: TimelineNodeSpec, nodeIdx: number) => {
              this.TimelineNodeBuilder(nodeSpec, nodeIdx, this.dayTimelineNodes().length)
            }, (nodeSpec: TimelineNodeSpec, nodeIdx: number) => `${nodeIdx.toString()}-${nodeSpec.timeText}-${nodeSpec.line2Text}`)
          }
          .width('100%')
        } else {
          Text('今天还没有活动记录，等家里有了动静，这里会慢慢记下她的一天。')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .lineHeight(22)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  TimelineNodeBuilder(nodeSpec: TimelineNodeSpec, nodeIdx: number, nodeTotal: number) {
    Column({ space: 4 }) {
      Text(nodeSpec.timeText)
        .fontSize(FONT_AUX)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_SUB)
        .maxLines(1)

      // 节点圆点带：相邻节点间 2vp 连线 + 峰值实心点柔光晕，其余白底描边
      Stack() {
        if (nodeIdx > 0) {
          Column()
            .width('50%')
            .height(2)
            .backgroundColor(COLOR_DIVIDER)
            .position({ x: 0, y: 8.5 })
        }
        if (nodeIdx < nodeTotal - 1) {
          Column()
            .width('50%')
            .height(2)
            .backgroundColor(COLOR_DIVIDER)
            .position({ x: '50%', y: 8.5 })
        }
        if (nodeSpec.filled) {
          Column()
            .width(19)
            .height(19)
            .borderRadius(RADIUS_PILL)
            .backgroundColor(TAB_GLOW_HALO)
        }
        Column()
          .width(11)
          .height(11)
          .borderRadius(RADIUS_PILL)
          .backgroundColor(nodeSpec.filled ? COLOR_BRAND : Color.White)
          .border({ width: 2.5, color: COLOR_BRAND })
      }
      .width('100%')
      .height(19)
      .alignContent(Alignment.Center)

      Text(nodeSpec.line1Text)
        .fontSize(FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_MAIN)
        .maxLines(1)

      Text(nodeSpec.line2Text)
        .fontSize(FONT_AUX)
        .fontColor(COLOR_TEXT_SUB)
        .maxLines(1)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  // —— 声光/高危红色报警弹层：确认前常驻，点「我已知晓」后消失 ——
  // （新的报警沿/新的未处置高危预警会复位确认位，弹层重新常驻）

  @Builder
  SirenBannerBuilder() {
    Column({ space: 14 }) {
      Row({ space: 14 }) {
        Column() {
          SymbolGlyph($r('sys.symbol.speaker'))
            .fontSize(22)
            .fontColor([Color.White])
        }
        .width(44)
        .height(44)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(HERO_CELL_BG_STRONG)
        .justifyContent(FlexAlign.Center)

        Column({ space: 3 }) {
          Text(this.sirenBannerTitle())
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text(this.sirenVoiceText())
            .fontSize(FONT_AUX)
            .fontColor(HERO_TEXT_SUB)
            .lineHeight(18)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Button('我已知晓')
        .fontSize(FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_DANGER)
        .backgroundColor(Color.White)
        .borderRadius(RADIUS_PILL)
        .height(38)
        .width('100%')
        .onClick(() => {
          AppStore.acknowledgeSiren();
        })
    }
    .width('100%')
    .padding(CARD_PADDING)
    .borderRadius(RADIUS_HERO)
    .linearGradient({ angle: 135, colors: [[DANGER_GRADIENT_START, 0], [DANGER_GRADIENT_END, 1]] })
    .shadow(SHADOW_HERO_DANGER)
    .margin({ bottom: 16 })
  }

  // —— SOS 常驻紧急提示：仅事件触发（老人按下紧急按钮），常驻醒目位置直到用户点「我已知晓」——

  @Builder
  SosPersistentBannerBuilder() {
    Column({ space: 14 }) {
      Row({ space: 12 }) {
        Column() {
          SymbolGlyph($r('sys.symbol.speaker'))
            .fontSize(20)
            .fontColor([Color.White])
        }
        .width(40)
        .height(40)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(HERO_CELL_BG_STRONG)
        .justifyContent(FlexAlign.Center)

        Column({ space: 3 }) {
          Text('紧急求助已触发')
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('老人按下了紧急求助按钮，请立即联系确认')
            .fontSize(FONT_AUX)
            .fontColor(HERO_TEXT_SUB)
            .lineHeight(18)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Button('我已知晓')
        .fontSize(FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_DANGER)
        .backgroundColor(Color.White)
        .borderRadius(RADIUS_PILL)
        .height(38)
        .width('100%')
        .onClick(() => {
          AppStore.acknowledgeSos();
        })
    }
    .width('100%')
    .padding(CARD_PADDING)
    .borderRadius(RADIUS_HERO)
    .linearGradient({ angle: 135, colors: [[DANGER_GRADIENT_START, 0], [DANGER_GRADIENT_END, 1]] })
    .shadow(SHADOW_HERO_DANGER)
    .margin({ bottom: 14 })
  }

  // —— 数据整理 ——

  // 今日活动路径：0 时起逐小时计数，至少画到 11 时（保证 0/3/6/9 时轴标节奏），最多到当前小时
  private todayPathValues(): number[] {
    const counts = AppStore.todayHourlyCounts;
    const nowHour = new Date(AppStore.nowMs).getHours();
    const endHour = Math.min(23, Math.max(11, nowHour));
    const values: number[] = [];
    for (let h = 0; h <= endHour; h++) {
      values.push(h < counts.length ? counts[h] : 0);
    }
    return values;
  }

  private needsUrgentAttention(): boolean {
    return AppStore.sosPressed || AppStore.sirenActive || AppStore.highRiskAlertActive;
  }

  private needsWatchAttention(): boolean {
    if (this.hasPendingImportantAlert()) {
      return true;
    }
    // 「长时间无活动」休息豁免：睡觉/午休时的安静是正常节律，不提示「请留意」
    // （基于本人基线的习惯性安静时段判定，见 ActivityRhythm.isLikelyRestingNow）
    return AppStore.minutesSinceLastActivity() > 15 && !this.elderLikelyResting();
  }

  // 老人当前是否大概率在休息（夜间睡眠/午休；无基线时默认 22:00–06:00 为夜间睡眠窗）
  private elderLikelyResting(): boolean {
    return isLikelyRestingNow(formatDateKey(AppStore.nowMs), AppStore.todayHourlyCounts,
      new Date(AppStore.nowMs).getHours(), AppStore.getBaselineHourlyProfiles());
  }

  private todayStatusPillText(): string {
    if (this.needsUrgentAttention()) {
      return '需立即关注';
    }
    if (this.needsWatchAttention()) {
      return '请留意';
    }
    return '平稳';
  }

  private todayStatusPillColor(): string {
    if (this.needsUrgentAttention()) {
      return COLOR_DANGER;
    }
    if (this.needsWatchAttention()) {
      return COLOR_WARM_TEXT;
    }
    return COLOR_PRIMARY;
  }

  private todayStatusPillBg(): string {
    if (this.needsUrgentAttention()) {
      return CHIP_RED;
    }
    if (this.needsWatchAttention()) {
      return COLOR_WARM_TINT;
    }
    return COLOR_BRAND_TINT;
  }

  // 温柔引语：基于本人 N-of-1 基线的节律评估——MAD 稳健 z + 归一化余弦 + 日内 IV +
  // 夜间动静份额偏差（文献依据与阈值详见 common/ActivityRhythm.ets；基线不足时只陈述今日事实）
  private todayGentleSentence(): string {
    return assessTodayRhythm(formatDateKey(AppStore.nowMs), AppStore.todayHourlyCounts,
      new Date(AppStore.nowMs).getHours(), AppStore.getBaselineHourlyProfiles(),
      AppStore.getDailyTotalsRecent(BASELINE_WINDOW_DAYS)).sentence;
  }

  private tempPillText(): string {
    return AppStore.temperatureAvailable ? `${AppStore.temperature.toString()}℃` : '待上报';
  }

  private humidityPillText(): string {
    return AppStore.humidityAvailable ? `${AppStore.humidity.toString()}%` : '待上报';
  }

  private noticeDetailLineText(): string {
    const latest = this.latestPendingAlert();
    if (latest === undefined) {
      return '点击查看详情';
    }
    return `${latest.title} · ${this.alertTimeText(latest.occurTime)} · ${this.levelLabelText(latest.level)}`;
  }

  private alertTimeText(timestamp: number): string {
    const nowTs = AppStore.nowMs;
    if (isSameDay(timestamp, nowTs)) {
      return `今天 ${formatTimeOfDay(timestamp)}`;
    }
    if (isSameDay(timestamp, nowTs - 24 * 60 * 60 * 1000)) {
      return `昨天 ${formatTimeOfDay(timestamp)}`;
    }
    return `${formatMonthDay(timestamp)} ${formatTimeOfDay(timestamp)}`;
  }

  private levelLabelText(level: AlertLevelName): string {
    if (level === AlertLevelName.EMERGENCY) {
      return '紧急';
    }
    if (level === AlertLevelName.HIGH) {
      return '高危';
    }
    if (level === AlertLevelName.MEDIUM) {
      return '中危';
    }
    return '低危';
  }

  private dayTimelineNodes(): TimelineNodeSpec[] {
    const nodes: TimelineNodeSpec[] = [];
    const counts = AppStore.todayHourlyCounts;
    let firstHour = -1;
    let lastActiveHour = -1;
    let peakHour = -1;
    let peakCount = 0;
    for (let h = 0; h < counts.length; h++) {
      if (counts[h] > 0) {
        if (firstHour < 0) {
          firstHour = h;
        }
        lastActiveHour = h;
      }
      if (counts[h] > peakCount) {
        peakCount = counts[h];
        peakHour = h;
      }
    }

    // 首节点 = 起床判定（主休息段法，ActivityRhythm.assessWake）：
    // 还在休息 / 夜里没睡踏实 / 起床了 / 无法判定 四态；只有休息段证据充分才说「起床」
    const wake = assessWake(formatDateKey(AppStore.nowMs), counts,
      new Date(AppStore.nowMs).getHours(), AppStore.getBaselineHourlyProfiles());

    if (wake.status === WakeStatusName.RESTING) {
      // 还在休息：单节点时间线（零星起夜如实说明，不算起床）
      const restNode = new TimelineNodeSpec();
      restNode.timeText = '昨夜到现在';
      restNode.line1Text = '还在休息';
      restNode.line2Text = wake.nightActivityCount >= 2 ? '夜里醒过几次' : '夜里安安静静';
      nodes.push(restNode);
      return nodes;
    }

    if (firstHour < 0 || peakHour < 0) {
      return nodes;
    }

    const firstNode = new TimelineNodeSpec();
    if (wake.status === WakeStatusName.FRAGMENTED_NIGHT) {
      firstNode.timeText = '昨夜到今晨';
      firstNode.line1Text = '夜里没睡踏实';
      firstNode.line2Text = '断断续续有动静';
    } else if (wake.status === WakeStatusName.WOKE && wake.wakeHour >= 0) {
      firstNode.timeText = `${pad2(wake.wakeHour)}:00 前后`;
      firstNode.line1Text = wake.wakeHour < 11 ? '起床了' : '开始活动';
      firstNode.line2Text = this.onsetComparisonText(wake.wakeHour);
    } else {
      // 无法判定：无有效休息段证据，只说中性的「开始活动」，不说「起床」
      const neutralHour = wake.firstActivityHour >= 0 ? wake.firstActivityHour : firstHour;
      firstNode.timeText = `${pad2(neutralHour)}:00 前后`;
      firstNode.line1Text = '开始活动';
      firstNode.line2Text = '家里有了动静';
    }
    nodes.push(firstNode);

    const peakNode = new TimelineNodeSpec();
    peakNode.timeText = `${pad2(peakHour)}:00–${pad2(peakHour + 1)}:00`;
    peakNode.line1Text = this.peakNodeLabel(peakHour, peakCount);
    peakNode.line2Text = '家里最热闹的时候';
    peakNode.filled = true;
    nodes.push(peakNode);

    const lastNode = new TimelineNodeSpec();
    if (AppStore.motionTimestampAvailable) {
      lastNode.timeText = formatTimeOfDay(AppStore.lastActivityTime);
      lastNode.line2Text = formatAgoText(AppStore.lastActivityTime, AppStore.nowMs);
    } else {
      lastNode.timeText = `${pad2(lastActiveHour)}:00 前后`;
      lastNode.line2Text = '今天最近的动静';
    }
    lastNode.line1Text = '最近一次活动';
    nodes.push(lastNode);

    return nodes;
  }

  // 峰值节点标签：显著高于本人基线峰值（稳健 z≥1.5）或时段内密集活动（≥12 次）→「今天最活跃」；
  // 否则按峰值小时分时段陈述
  private peakNodeLabel(peakHour: number, peakCount: number): string {
    if (peakCount >= 12 ||
      todayPeakIsNotable(peakCount, formatDateKey(AppStore.nowMs), AppStore.getBaselineHourlyProfiles())) {
      return '今天最活跃';
    }
    if (peakHour < 11) {
      return '晨间最活跃';
    }
    if (peakHour < 14) {
      return '中午最活跃';
    }
    if (peakHour < 18) {
      return '午后最活跃';
    }
    return '傍晚最活跃';
  }

  // 与本人基线起床时间比较（跨午夜环形差值；基线不足时回退中性文案）
  private onsetComparisonText(wakeHour: number): string {
    const baselineMedian = baselineWakeHourMedian(formatDateKey(AppStore.nowMs), AppStore.getBaselineHourlyProfiles());
    if (baselineMedian < 0) {
      return '家里有了动静';
    }
    // 环形差值压缩到 (-12, 12]：晚睡跨午夜不会被误算成「早了十几小时」
    const diff = ((wakeHour - baselineMedian + 36) % 24) - 12;
    if (diff <= -2) {
      return `比平常早了约 ${Math.round(-diff).toString()} 小时`;
    }
    if (diff >= 2) {
      return `比平常晚了约 ${Math.round(diff).toString()} 小时`;
    }
    return '和平常差不多';
  }

  private dayPeriodText(): string {
    const hour = new Date(AppStore.nowMs).getHours();
    let period = '白天';
    if (hour < 6) {
      period = '凌晨';
    } else if (hour < 12) {
      period = '上午';
    } else if (hour < 14) {
      period = '中午';
    } else if (hour < 18) {
      period = '下午';
    } else {
      period = '晚上';
    }
    if (hour >= 23) {
      return `${period} · 午夜前`;
    }
    return `${period} · ${pad2(hour + 1)} 时前`;
  }

  // —— 通用辅助（保留原有逻辑）——

  private latestPendingAlert(): AlertRecord | undefined {
    const pending = AppStore.getUnhandledAlerts();
    if (pending.length === 0) {
      return undefined;
    }
    return pending[0];
  }

  private openLatestPendingDetail(): void {
    const latest = this.latestPendingAlert();
    if (latest === undefined) {
      return;
    }
    const navParam: AlertDetailNavParam = { alertId: latest.alertId };
    this.navStackValue.pushDestination({ name: 'AlertDetail', param: navParam })
      .catch((err: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({ message: `页面打开失败：${err.message}` });
      });
  }

  private greetingText(): string {
    const hour = new Date(AppStore.nowMs).getHours();
    if (hour < 6) {
      return '凌晨好';
    }
    if (hour < 11) {
      return '早安';
    }
    if (hour < 14) {
      return '午安';
    }
    if (hour < 18) {
      return '下午好';
    }
    return '晚上好';
  }

  private dateLineText(): string {
    const now = new Date(AppStore.nowMs);
    const weekdayNames: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    return `${now.getMonth() + 1} 月 ${now.getDate()} 日 · ${weekdayNames[now.getDay()]}`;
  }

  private hasPendingImportantAlert(): boolean {
    const pending = AppStore.getUnhandledAlerts();
    for (let i = 0; i < pending.length; i++) {
      if (pending[i].status === AlertStatusName.PENDING) {
        return true;
      }
    }
    return false;
  }

  private sirenBannerTitle(): string {
    if (AppStore.sosPressed) {
      return '紧急求助已触发';
    }
    return AppStore.sirenActive ? '现场声光报警已触发' : '高危报警已触发';
  }

  private sirenVoiceText(): string {
    if (AppStore.sosPressed) {
      return '老人按下紧急求助按钮，请立即联系确认';
    }
    if (AppStore.sirenActive) {
      return '声光报警进行中，请尽快确认老人安全';
    }
    return '检测到高危预警，请尽快确认老人安全';
  }

  private smokeValueText(): string {
    if (AppStore.smokeAlarmAvailable && AppStore.smokeAlarm) {
      return '报警';
    }
    return AppStore.smokeAlarmAvailable ? '正常' : '待上报';
  }

  private smokeValueColor(): string {
    if (AppStore.smokeAlarmAvailable && AppStore.smokeAlarm) {
      return COLOR_DANGER;
    }
    return AppStore.smokeAlarmAvailable ? COLOR_STATUS_OK : COLOR_TEXT_HINT;
  }

  private gasValueText(): string {
    if (AppStore.gasAlarmAvailable && AppStore.gasAlarm) {
      return '报警';
    }
    return AppStore.gasAlarmAvailable ? '正常' : '待上报';
  }

  private gasValueColor(): string {
    if (AppStore.gasAlarmAvailable && AppStore.gasAlarm) {
      return COLOR_DANGER;
    }
    return AppStore.gasAlarmAvailable ? COLOR_STATUS_OK : COLOR_TEXT_HINT;
  }

  private doorSummaryText(): string {
    const doors = AppStore.getDoorDevices();
    let openedCount = 0;
    let offlineCount = 0;
    for (let i = 0; i < doors.length; i++) {
      if (!doors[i].online) {
        offlineCount += 1;
      } else if (doors[i].openedState) {
        openedCount += 1;
      }
    }
    if (doors.length > 0 && offlineCount === doors.length) {
      return '设备离线';
    }
    if (openedCount > 0) {
      return '未关闭';
    }
    return '已关闭';
  }

  private doorChipColor(): string {
    const doors = AppStore.getDoorDevices();
    let openedCount = 0;
    let offlineCount = 0;
    for (let i = 0; i < doors.length; i++) {
      if (!doors[i].online) {
        offlineCount += 1;
      } else if (doors[i].openedState) {
        openedCount += 1;
      }
    }
    if (doors.length > 0 && offlineCount === doors.length) {
      return COLOR_TEXT_HINT;
    }
    if (openedCount > 0) {
      return COLOR_WARNING;
    }
    return COLOR_STATUS_OK;
  }
}
