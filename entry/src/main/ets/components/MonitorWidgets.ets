import { curves } from '@kit.ArkUI';
import {
  AlertLevelName,
  AlertStatusName
} from '../model/MonitorModels';
import {
  CARD_PADDING,
  CHIP_BLUE,
  CHIP_GRAY,
  CHIP_ORANGE,
  CHIP_RED,
  CHART_BAR_NOW,
  CHART_BAR_SOFT,
  COLOR_BRAND,
  COLOR_BRAND_TINT,
  COLOR_CARD_BG,
  COLOR_DANGER,
  COLOR_DIVIDER,
  COLOR_LEVEL_HIGH,
  COLOR_PRIMARY,
  COLOR_SUCCESS,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARNING,
  FONT_AUX,
  FONT_BODY,
  FONT_CAPTION,
  FONT_DISPLAY,
  FONT_HEADER,
  FONT_LEAD,
  FONT_SUB,
  FONT_TITLE,
  PAGE_PADDING_H,
  RADIUS_CARD,
  RADIUS_LG,
  RADIUS_MD,
  RADIUS_PILL,
  RADIUS_SM,
  RADIUS_XS,
  SEGMENT_TRACK_BG,
  SEGMENT_TRACK_H,
  SHADOW_CARD,
  SHADOW_SEGMENT,
  SHADOW_TAB_GLOW,
  SPACE_SM,
  SPACE_XS,
  TAB_GLOW_END,
  TAB_GLOW_HALO,
  TAB_GLOW_START,
  TABBAR_BADGE_BG
} from '../common/AppTheme';
import { ChartBarData } from '../common/ChartUtils';
import { pad2 } from '../common/FormatUtils';
import { topAvoidInset } from '../common/SafeAreaKit';

@ComponentV2
export struct IconChipView {
  @Param chipIcon: Resource = $r('sys.symbol.doc_text');
  @Param chipColorValue: string = COLOR_PRIMARY;
  @Param chipBgValue: string = CHIP_BLUE;
  @Param chipSizeValue: number = 40;

  build() {
    Column() {
      SymbolGlyph(this.chipIcon)
        .fontSize(this.glyphSize())
        .fontColor([this.chipColorValue])
    }
    .width(this.chipSizeValue)
    .height(this.chipSizeValue)
    .borderRadius(this.chipSizeValue / 2)
    .backgroundColor(this.chipBgValue)
    .justifyContent(FlexAlign.Center)
  }

  private glyphSize(): number {
    return Math.round(this.chipSizeValue * 0.5);
  }
}

@ComponentV2
export struct SectionHeaderView {
  @Param sectionIcon: Resource = $r('sys.symbol.doc_text');
  @Param sectionTitle: string = '';
  @Param sectionTrailing: string = '';
  // 可选右侧操作入口（如“编辑/完成”）：非空时渲染为主色可点文字，与静态 sectionTrailing 互不冲突
  @Param trailingActionText: string = '';
  @Param iconColorValue: string = COLOR_PRIMARY;
  @Param iconBgValue: string = CHIP_BLUE;
  @Event onTrailingActionTap: () => void = (): void => {
  };

  build() {
    Row({ space: 10 }) {
      IconChipView({
        chipIcon: this.sectionIcon,
        chipColorValue: this.iconColorValue,
        chipBgValue: this.iconBgValue,
        chipSizeValue: 30
      })
      Text(this.sectionTitle)
        .fontSize(FONT_TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_MAIN)
        .layoutWeight(1)
      if (this.sectionTrailing !== '') {
        Text(this.sectionTrailing)
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
      }
      if (this.trailingActionText !== '') {
        Text(this.trailingActionText)
          .fontSize(FONT_AUX)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 12, top: 6, bottom: 6 })
          .onClick(() => {
            this.onTrailingActionTap();
          })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * 普通内容卡片容器（方向 A）：实色白底 + 24 大圆角 + 暖墨柔和落影
 * （0 8px 24px rgba(43,58,56,0.07)）。
 * cardBarColorValue 非空时在卡片左边缘生成 4px 等级色条（预警类卡片红/橙/灰分级）。
 */
@ComponentV2
export struct CardShell {
  @BuilderParam cardContent: () => void = this.defaultEmpty;
  @Param cardMarginBottom: number = 0;
  @Param cardBgValue: string = COLOR_CARD_BG;
  @Param cardBarColorValue: string = '';
  // 可选整卡点击回调（默认空实现，未传入时不响应）
  @Event cardOnTap: () => void = () => {};

  @Builder
  defaultEmpty() {
  }

  build() {
    Column() {
      this.cardContent()
    }
    .width('100%')
    .padding(CARD_PADDING)
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.cardBgValue)
    .border(this.cardBorder())
    .shadow(SHADOW_CARD)
    .margin({ bottom: this.cardMarginBottom })
    .onClick(() => {
      this.cardOnTap();
    })
  }

  private cardBorder(): BorderOptions {
    if (this.cardBarColorValue === '') {
      return { width: 0 };
    }
    return { width: { left: 4 }, color: { left: this.cardBarColorValue } };
  }
}

/**
 * 路由页自定义页头（替代系统 titlebar）：
 * - 顶部 margin = 状态栏避让高度，页头顶部对齐状态栏底部，全屏沉浸布局下不再与状态栏重叠；
 * - 素雅原生风：透明背景 + 裸 chevron_left 返回（40px 命中区），无玻璃胶囊/模糊/描边/投影；
 * - 返回按钮点击 pop 返回上一页，标题与各页签页大标题样式一致（20 加粗）；
 * - 页头固定于页面顶部，内容区在其下方独立滚动。
 */
@ComponentV2
export struct PageHeaderView {
  @Param headerTitle: string = '';
  @Param navStackValue: NavPathStack = new NavPathStack();

  build() {
    Row({ space: 2 }) {
      // 返回键：裸图标 + 40px 命中区，去玻璃圆钮
      Column() {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(24)
          .fontColor([COLOR_TEXT_MAIN])
      }
      .width(40)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .accessibilityText('返回上一页')
      .onClick(() => {
        this.navStackValue.pop();
      })

      Text(this.headerTitle)
        .fontSize(FONT_HEADER)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(48)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 6, right: PAGE_PADDING_H })
    .margin({ top: topAvoidInset() + 2, bottom: 2 })
  }
}

@ComponentV2
export struct AlertTagView {
  @Param levelValue: AlertLevelName = AlertLevelName.MEDIUM;
  @Param statusValue: AlertStatusName = AlertStatusName.PENDING;

  build() {
    Row({ space: 5 }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(RADIUS_XS)
        .backgroundColor(this.levelColor())
      Text(`${this.levelLabel()} · ${this.statusLabel()}`)
        .fontSize(FONT_CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.tagTextColor())
    }
    .backgroundColor(this.tagBg())
    .borderRadius(RADIUS_MD)
    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
  }

  private levelLabel(): string {
    if (this.levelValue === AlertLevelName.EMERGENCY) {
      return '紧急';
    }
    if (this.levelValue === AlertLevelName.HIGH) {
      return '高危';
    }
    if (this.levelValue === AlertLevelName.MEDIUM) {
      return '中危';
    }
    return '低危';
  }

  private statusLabel(): string {
    if (this.statusValue === AlertStatusName.CONFIRMED) {
      return '已确认';
    }
    if (this.statusValue === AlertStatusName.HANDLED) {
      return '已处置';
    }
    return '未确认';
  }

  private levelColor(): string {
    if (this.levelValue === AlertLevelName.EMERGENCY) {
      return COLOR_DANGER;
    }
    if (this.levelValue === AlertLevelName.HIGH) {
      return COLOR_LEVEL_HIGH;
    }
    if (this.levelValue === AlertLevelName.MEDIUM) {
      return COLOR_WARNING;
    }
    return COLOR_TEXT_HINT;
  }

  private tagTextColor(): string {
    if (this.statusValue === AlertStatusName.HANDLED) {
      return COLOR_TEXT_SUB;
    }
    return this.levelColor();
  }

  private tagBg(): string {
    if (this.statusValue === AlertStatusName.HANDLED) {
      return CHIP_GRAY;
    }
    if (this.levelValue === AlertLevelName.EMERGENCY || this.levelValue === AlertLevelName.HIGH) {
      return CHIP_RED;
    }
    if (this.levelValue === AlertLevelName.MEDIUM) {
      return CHIP_ORANGE;
    }
    return CHIP_GRAY;
  }
}

@ComponentV2
export struct StatusDotTextView {
  @Param dotColorValue: string = COLOR_SUCCESS;
  @Param dotTextValue: string = '';

  build() {
    Row({ space: 6 }) {
      Column()
        .width(8)
        .height(8)
        .borderRadius(RADIUS_XS)
        .backgroundColor(this.dotColorValue)
      Text(this.dotTextValue)
        .fontSize(FONT_AUX)
        .fontColor(this.dotColorValue)
    }
  }
}

@ComponentV2
export struct OnlineDotView {
  @Param onlineFlag: boolean = true;

  build() {
    StatusDotTextView({
      dotColorValue: this.dotColor(),
      dotTextValue: this.dotLabel()
    })
  }

  private dotColor(): string {
    return this.onlineFlag ? COLOR_SUCCESS : COLOR_TEXT_HINT;
  }

  private dotLabel(): string {
    return this.onlineFlag ? '在线' : '离线';
  }
}

@ComponentV2
export struct BatteryView {
  @Param batteryPercent: number = 0;

  build() {
    Row({ space: 6 }) {
      Progress({ value: this.batteryPercent, total: 100, type: ProgressType.Linear })
        .width(20)
        .height(5)
        .color(this.batteryColor())
        .backgroundColor(COLOR_DIVIDER)
        .borderRadius(RADIUS_XS)
      Text(`${this.batteryPercent.toString()}%`)
        .fontSize(FONT_AUX)
        .fontColor(this.batteryColor())
    }
  }

  private batteryColor(): string {
    if (this.batteryPercent <= 20) {
      return COLOR_DANGER;
    }
    if (this.batteryPercent <= 40) {
      return COLOR_WARNING;
    }
    return COLOR_SUCCESS;
  }
}

@ComponentV2
export struct SignalBarsView {
  @Param signalLevel: number = 0;

  build() {
    Row({ space: 2 }) {
      ForEach([1, 2, 3, 4], (barIdx: number) => {
        Column()
          .width(3)
          .height(this.barHeight(barIdx))
          .borderRadius(1.5)
          .backgroundColor(this.barColor(barIdx))
      }, (barIdx: number) => barIdx.toString())
    }
    .alignItems(VerticalAlign.Bottom)
    .height(12)
  }

  private barHeight(barIdx: number): number {
    return 4 + barIdx * 2;
  }

  private barColor(barIdx: number): string {
    return barIdx <= this.signalLevel ? COLOR_PRIMARY : COLOR_TEXT_HINT;
  }
}

/**
 * 圆头柱图（方向 A 原型 BarsA）：
 * - 柱顶圆角 7 / 柱底圆角 3，宽随列均分（最大 20）；零值柱高 4、有值柱最低 8；
 * - 峰值柱 brand 实色 + 浮动"最活跃"标注（实测宽度后对准峰值柱、夹取在绘图区内，
 *   不再挤占窄柱槽位被截断）；其余柱 72% 品牌 alpha，末柱（当前时段）30% alpha 占位；不画柱底分隔线；
 * - 轴标 14 次级灰绿：≤8 列逐列对齐，>8 列按 3/6 步长抽稀两端对齐（0时/3时/6时/9时）。
 */
@ComponentV2
export struct ActivityBarChartView {
  @Param barsData: ChartBarData[] = [];
  // 柱区净高（不含顶部文字槽与轴标），原型紧凑 68 / 常规 86
  @Param chartMaxHeight: number = 68;
  // 峰值柱高亮 + 浮动"最活跃"标注
  @Param highlightPeak: boolean = false;
  // 非峰值柱顶数值标注（周报/月报趋势卡使用）
  @Param showBarValues: boolean = false;
  // 末柱（当前时段）是否降为浅色占位
  @Param dimLastBar: boolean = true;
  // 绘图区与「最活跃」标注的实测宽度（vp），用于浮动标注对准峰值柱并夹取在绘图区内
  @Local plotWidthVp: number = 0;
  @Local peakChipWidthVp: number = 0;

  build() {
    Column() {
      Stack() {
        Row({ space: 6 }) {
          ForEach(this.barsData, (barItem: ChartBarData, barIdx: number) => {
            Column() {
              Text(this.topSlotText(barIdx, barItem.value))
                .fontSize(FONT_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.topSlotColor(barIdx))
                .maxLines(1)
                .height(18)
                .margin({ bottom: 2 })
              Column()
                .width('100%')
                .constraintSize({ maxWidth: 20 })
                .height(this.barHeightOf(barItem.value))
                .borderRadius({ topLeft: 7, topRight: 7, bottomLeft: 3, bottomRight: 3 })
                .backgroundColor(this.barColorOf(barIdx))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Center)
          }, (barItem: ChartBarData, barIdx: number) => `${barIdx.toString()}-${barItem.value.toString()}-${barItem.label}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.updatePlotWidth(newArea.width);
        })

        if (this.showPeakChip()) {
          Text('最活跃')
            .fontSize(FONT_BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
            .maxLines(1)
            .position({ x: this.peakChipXVp(), y: 0 })
            .onAreaChange((oldArea: Area, newArea: Area) => {
              this.updatePeakChipWidth(newArea.width);
            })
        }
      }
      .width('100%')

      if (this.useTickAxis()) {
        Row() {
          ForEach(this.tickIndices(), (tickIdx: number) => {
            Text(this.barsData[tickIdx].label)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_HINT)
              .maxLines(1)
          }, (tickIdx: number) => tickIdx.toString())
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .margin({ top: 5 })
      } else {
        Row({ space: 6 }) {
          ForEach(this.barsData, (barItem: ChartBarData, barIdx: number) => {
            Text(barItem.label)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_HINT)
              .maxLines(1)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
          }, (barItem: ChartBarData, barIdx: number) => `${barIdx.toString()}-${barItem.label}`)
        }
        .width('100%')
        .margin({ top: 5 })
      }
    }
    .width('100%')
  }

  // >8 列时轴标抽稀（原型 10 列按 3 步长：0时/3时/6时/9时；24 列按 6 步长）
  private useTickAxis(): boolean {
    return this.barsData.length > 8;
  }

  private tickStep(): number {
    return this.barsData.length > 12 ? 6 : 3;
  }

  private tickIndices(): number[] {
    const ticks: number[] = [];
    const lastIdx = this.barsData.length - 1;
    for (let i = 0; i <= lastIdx; i += this.tickStep()) {
      ticks.push(i);
    }
    if (ticks.length === 0 || ticks[ticks.length - 1] !== lastIdx) {
      ticks.push(lastIdx);
    }
    return ticks;
  }

  private chartMax(): number {
    let maxVal = 1;
    for (let i = 0; i < this.barsData.length; i++) {
      if (this.barsData[i].value > maxVal) {
        maxVal = this.barsData[i].value;
      }
    }
    return maxVal;
  }

  private peakIdx(): number {
    let peakIdx = -1;
    let peakVal = 0;
    for (let i = 0; i < this.barsData.length; i++) {
      if (this.barsData[i].value > peakVal) {
        peakVal = this.barsData[i].value;
        peakIdx = i;
      }
    }
    return peakIdx;
  }

  private isPeakBar(barIdx: number): boolean {
    return this.highlightPeak && this.peakIdx() >= 0 && barIdx === this.peakIdx() &&
      this.barsData[barIdx].value > 0;
  }

  private barHeightOf(barValue: number): number {
    if (barValue <= 0) {
      return 4;
    }
    const h = Math.round(barValue / this.chartMax() * this.chartMaxHeight);
    return Math.max(8, h);
  }

  private barColorOf(barIdx: number): string {
    if (this.isPeakBar(barIdx)) {
      return COLOR_BRAND;
    }
    if (this.dimLastBar && barIdx === this.barsData.length - 1) {
      return CHART_BAR_NOW;
    }
    return CHART_BAR_SOFT;
  }

  // 柱顶文字槽：仅 showBarValues 时逐柱显示数值（短文本窄柱可容纳）；
  // 峰值「最活跃」已改为 build 中 Stack 层的浮动标注，不再挤在窄柱内被截断
  private topSlotText(barIdx: number, barValue: number): string {
    if (this.isPeakBar(barIdx)) {
      return '';
    }
    if (this.showBarValues) {
      return barValue.toString();
    }
    return '';
  }

  private topSlotColor(barIdx: number): string {
    if (this.isPeakBar(barIdx)) {
      return COLOR_PRIMARY;
    }
    return COLOR_TEXT_HINT;
  }

  // —— 浮动「最活跃」标注：对准峰值柱中心，实测宽度后夹取在绘图区内 ——

  private updatePlotWidth(width: Length): void {
    let widthVp: number = 0;
    if (typeof width === 'number') {
      widthVp = width;
    } else if (typeof width === 'string') {
      widthVp = parseFloat(width);
    } else {
      return;
    }
    if (Number.isNaN(widthVp) || widthVp <= 0) {
      return;
    }
    if (Math.abs(this.plotWidthVp - widthVp) > 0.5) {
      this.plotWidthVp = widthVp;
    }
  }

  private updatePeakChipWidth(width: Length): void {
    let widthVp: number = 0;
    if (typeof width === 'number') {
      widthVp = width;
    } else if (typeof width === 'string') {
      widthVp = parseFloat(width);
    } else {
      return;
    }
    if (Number.isNaN(widthVp) || widthVp <= 0) {
      return;
    }
    if (Math.abs(this.peakChipWidthVp - widthVp) > 0.5) {
      this.peakChipWidthVp = widthVp;
    }
  }

  private showPeakChip(): boolean {
    const peakIdx = this.peakIdx();
    return this.highlightPeak && peakIdx >= 0 && this.barsData[peakIdx].value > 0;
  }

  private peakChipXVp(): number {
    const n = this.barsData.length;
    if (n <= 0 || this.plotWidthVp <= 0) {
      return 0;
    }
    const barGap = 6;
    const columnWidth = (this.plotWidthVp - barGap * (n - 1)) / n;
    const peakCenterX = this.peakIdx() * (columnWidth + barGap) + columnWidth / 2;
    const rawX = peakCenterX - this.peakChipWidthVp / 2;
    const maxX = Math.max(0, this.plotWidthVp - this.peakChipWidthVp);
    return Math.min(Math.max(rawX, 0), maxX);
  }
}

@ComponentV2
export struct TabBarItemView {
  @Param itemIcon: Resource = $r('sys.symbol.house');
  @Param itemLabel: string = '';
  @Param itemIndex: number = 0;
  @Param selectedFlag: boolean = false;
  @Param badgeCount: number = 0;
  @Event onSelectEvent: (idx: number) => void = (idx: number) => {
  };

  build() {
    Column({ space: 3 }) {
      Stack() {
        if (this.selectedFlag) {
          Column()
            .width(46)
            .height(30)
            .borderRadius(RADIUS_LG)
            .radialGradient({
              center: [23, 15],
              radius: 23,
              colors: [[TAB_GLOW_START, 0], [TAB_GLOW_END, 1]]
            })
            .shadow(SHADOW_TAB_GLOW)
        }
        Stack({ alignContent: Alignment.TopEnd }) {
          SymbolGlyph(this.itemIcon)
            .fontSize(FONT_DISPLAY)
            .fontColor([this.itemColor()])
          if (this.badgeCount > 0) {
            Text(this.badgeText())
              .fontSize(FONT_CAPTION)
              .fontColor(Color.White)
              .backgroundColor(TABBAR_BADGE_BG)
              .borderRadius(RADIUS_SM)
              .constraintSize({ minWidth: 16 })
              .height(16)
              .padding({ left: 4, right: 4 })
              .textAlign(TextAlign.Center)
              .offset({ x: 7, y: -4 })
          }
        }
        .height(26)
      }
      .height(30)
      Text(this.itemLabel)
        .fontSize(FONT_CAPTION)
        .fontWeight(this.selectedFlag ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.itemColor())
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onSelectEvent(this.itemIndex);
    })
  }

  private itemColor(): string {
    return this.selectedFlag ? COLOR_PRIMARY : COLOR_TEXT_HINT;
  }

  private badgeText(): string {
    if (this.badgeCount > 99) {
      return '99+';
    }
    return this.badgeCount.toString();
  }
}

/**
 * 空态（方向 A 原型）：纯文字一行，次级灰绿、上下 36 留白，居中安静收尾
 */
@ComponentV2
export struct EmptyStateView {
  @Param emptyMessage: string = '暂无数据';

  build() {
    Column() {
      Text(this.emptyMessage)
        .fontSize(FONT_LEAD)
        .fontColor(COLOR_TEXT_HINT)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 36, bottom: 36 })
    .justifyContent(FlexAlign.Center)
  }
}

/**
 * 页签页统一大标题头（首页问候区除外）：20 加粗主标题 + 12 辅助说明，
 * 预警/社区/统计/设备四页签共用，替代各页手写头部，保证首屏节奏一致
 */
@ComponentV2
export struct TabPageHeaderView {
  @Param headerTitle: string = '';
  @Param headerSubtitle: string = '';

  build() {
    Column({ space: SPACE_SM }) {
      Text(this.headerTitle)
        .fontSize(FONT_HEADER)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.headerSubtitle !== '') {
        Text(this.headerSubtitle)
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * 分段滑块弹簧动效曲线（空间美学物理动效）：response 0.4s、阻尼比 0.85，起振敏捷、
 * 轻微自然回弹；springMotion 物理曲线自动决定时长（duration 不生效）并继承上一段
 * 动画速度，快速连点切换也不生硬。
 */
const SEGMENT_PILL_SPRING = curves.springMotion(0.4, 0.85);

/**
 * 分段选择器（方向 A 原型样式）：暖米实底轨道（#EFEAE0）+ 白色胶囊滑块（浮起微影，
 * 切换时按弹簧物理曲线滑动跟随选中项，自然回弹）；激活文字墨色 500、未选次级灰绿 400，
 * 色彩随滑块 240ms 渐变过渡；4 项及以上自动收敛 13 号字防溢出。
 * 预警筛选、社区分类、统计周期切换共用。
 */
@ComponentV2
export struct SegmentTabsView {
  @Param items: string[] = [];
  @Param activeIdx: number = 0;
  @Event onSelectEvent: (idx: number) => void = (idx: number) => {
  };
  // 轨道实测宽度（vp）：滑块位置由 activeIdx 派生（position + 弹簧属性动画），无需缓存横坐标
  @Local trackWidthVp: number = 0;

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // 白色胶囊滑块（底层）：位置派生自 activeIdx，属性变化走弹簧物理动画（速度继承）
      if (this.items.length > 0 && this.trackWidthVp > 0) {
        Column()
          .width(this.pillWidthVp())
          .height('100%')
          .backgroundColor(Color.White)
          .borderRadius(RADIUS_PILL)
          .shadow(SHADOW_SEGMENT)
          .position({ x: this.pillXForIdx(this.activeIdx), y: 0 })
          .animation({ curve: SEGMENT_PILL_SPRING })
      }

      // 文字层（顶层，点击切换）
      Row({ space: SPACE_XS }) {
        ForEach(this.items, (labelText: string, labelIdx: number) => {
          Text(labelText)
            .fontSize(this.itemFontSize())
            .fontColor(this.isActive(labelIdx) ? COLOR_TEXT_MAIN : COLOR_TEXT_SUB)
            .animation({ duration: 240, curve: Curve.EaseOut })
            .fontWeight(this.isActive(labelIdx) ? FontWeight.Medium : FontWeight.Normal)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 7, bottom: 7 })
            .onClick(() => {
              this.onSelectEvent(labelIdx);
            })
        }, (labelText: string) => labelText)
      }
      .width('100%')
      .padding({ left: SPACE_XS, right: SPACE_XS })
    }
    .width('100%')
    .height(SEGMENT_TRACK_H)
    .borderRadius(RADIUS_PILL)
    .backgroundColor(SEGMENT_TRACK_BG)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.updateTrackWidth(newArea.width);
    })
  }

  private updateTrackWidth(width: Length): void {
    let widthVp: number = 0;
    if (typeof width === 'number') {
      widthVp = width;
    } else if (typeof width === 'string') {
      widthVp = parseFloat(width);
    } else {
      return;
    }
    if (Number.isNaN(widthVp) || widthVp <= 0) {
      return;
    }
    if (Math.abs(this.trackWidthVp - widthVp) > 0.5) {
      this.trackWidthVp = widthVp;
    }
  }

  // 滑块宽度 = 单项宽度：轨道内宽按 layoutWeight 均分（扣除左右内边距与项间距）
  private pillWidthVp(): number {
    const n = this.items.length;
    if (n <= 0 || this.trackWidthVp <= 0) {
      return 0;
    }
    const innerWidth = this.trackWidthVp - SPACE_XS * 2;
    return (innerWidth - SPACE_XS * (n - 1)) / n;
  }

  private pillXForIdx(idx: number): number {
    const n = this.items.length;
    if (n <= 0 || idx < 0 || idx >= n) {
      return 0;
    }
    return SPACE_XS + idx * (this.pillWidthVp() + SPACE_XS);
  }

  private itemFontSize(): number {
    return this.items.length >= 4 ? FONT_SUB : FONT_BODY;
  }

  private isActive(labelIdx: number): boolean {
    return this.activeIdx === labelIdx;
  }
}

/**
 * 今日活动路径图（方向 A 首页"今日状态"卡专用）：
 * - 青瓷绿平滑贝塞尔曲线串联逐小时活动量，非零点白色圆点标记，峰值点实心放大 + 柔光晕；
 * - 峰值上方浮动"最活跃 HH 时"软标签（实测宽度后夹取在绘图区内）；
 * - 底部每 3 小时（超过 12 点时每 6 小时）小时轴标，与曲线点位一一对齐；
 * - 曲线坐标按实测宽度换算 px（getUIContext().vp2px）生成 Path commands，首帧布局完成后成型。
 */
class ActivityDotSpec {
  xVp: number = 0;
  yVp: number = 0;
  isPeak: boolean = false;

  dotDiameter(): number {
    return this.isPeak ? 10 : 7.2;
  }

  haloDiameter(): number {
    return this.isPeak ? 18 : 0;
  }

  fillValue(): string {
    return this.isPeak ? COLOR_BRAND : '#FFFFFF';
  }

  strokeValue(): string {
    return this.isPeak ? 'rgba(0,0,0,0)' : COLOR_BRAND;
  }

  strokeWidthValue(): number {
    return this.isPeak ? 0 : 2.5;
  }
}

@ComponentV2
export struct ActivityPathChartView {
  @Param hourValues: number[] = [];
  @Param startHour: number = 0;
  @Param chartHeight: number = 76;
  @Param peakLabelPrefix: string = '最活跃';
  @Local plotWidthVp: number = 0;
  @Local peakChipWidthVp: number = 0;

  build() {
    if (this.hourValues.length >= 2) {
      Column({ space: 6 }) {
        Stack() {
          if (this.peakValue() > 0) {
            Text(this.peakChipText())
              .fontSize(FONT_CAPTION)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_BRAND_TINT)
              .borderRadius(RADIUS_PILL)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .position({ x: this.peakChipXVp(), y: this.peakChipYVp() })
              .onAreaChange((oldArea: Area, newArea: Area) => {
                this.updatePeakChipWidth(newArea.width);
              })
          }
          Column()
            .width('100%')
            .height(1)
            .backgroundColor(COLOR_DIVIDER)
            .position({ x: 0, y: this.chartHeight - 10 })
          Path()
            .commands(this.pathCommands())
            .width('100%')
            .height(this.chartHeight)
            .position({ x: 0, y: 24 })
            .fill(Color.Transparent)
            .stroke(COLOR_BRAND)
            .strokeWidth(2)
            .strokeLineCap(LineCapStyle.Round)
          ForEach(this.dotSpecs(), (dotSpec: ActivityDotSpec, dotIdx: number) => {
            Stack() {
              if (dotSpec.isPeak) {
                Ellipse({ width: dotSpec.haloDiameter(), height: dotSpec.haloDiameter() })
                  .fill(TAB_GLOW_HALO)
              }
              Ellipse({ width: dotSpec.dotDiameter(), height: dotSpec.dotDiameter() })
                .fill(dotSpec.fillValue())
                .stroke(dotSpec.strokeValue())
                .strokeWidth(dotSpec.strokeWidthValue())
            }
            .width(0)
            .height(0)
            .alignContent(Alignment.Center)
            .position({ x: dotSpec.xVp, y: 24 + dotSpec.yVp })
          }, (dotSpec: ActivityDotSpec, dotIdx: number) => `${dotIdx.toString()}-${dotSpec.xVp.toFixed(1)}-${dotSpec.isPeak.toString()}`)
        }
        .width('100%')
        .height(24 + this.chartHeight)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.updatePlotWidth(newArea.width);
        })

        Row() {
          ForEach(this.hourValues, (hourValue: number, hourIdx: number) => {
            Text(this.axisLabelOf(hourIdx))
              .fontSize(FONT_CAPTION)
              .fontColor(COLOR_TEXT_HINT)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
          }, (hourValue: number, hourIdx: number) => `${hourIdx.toString()}-${hourValue.toString()}`)
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  private updatePlotWidth(width: Length): void {
    let widthVp: number = 0;
    if (typeof width === 'number') {
      widthVp = width;
    } else if (typeof width === 'string') {
      widthVp = parseFloat(width);
    } else {
      return;
    }
    if (Number.isNaN(widthVp) || widthVp <= 0) {
      return;
    }
    if (Math.abs(this.plotWidthVp - widthVp) > 0.5) {
      this.plotWidthVp = widthVp;
    }
  }

  private updatePeakChipWidth(width: Length): void {
    let widthVp: number = 0;
    if (typeof width === 'number') {
      widthVp = width;
    } else if (typeof width === 'string') {
      widthVp = parseFloat(width);
    } else {
      return;
    }
    if (Number.isNaN(widthVp) || widthVp <= 0) {
      return;
    }
    if (Math.abs(this.peakChipWidthVp - widthVp) > 0.5) {
      this.peakChipWidthVp = widthVp;
    }
  }

  private hourCount(): number {
    return this.hourValues.length;
  }

  private peakValue(): number {
    let peakVal = 0;
    for (let i = 0; i < this.hourValues.length; i++) {
      if (this.hourValues[i] > peakVal) {
        peakVal = this.hourValues[i];
      }
    }
    return peakVal;
  }

  private peakIdxValue(): number {
    let peakIdx = 0;
    let peakVal = 0;
    for (let i = 0; i < this.hourValues.length; i++) {
      if (this.hourValues[i] > peakVal) {
        peakVal = this.hourValues[i];
        peakIdx = i;
      }
    }
    return peakIdx;
  }

  private xAt(hourIdx: number): number {
    return (hourIdx + 0.5) * this.plotWidthVp / this.hourCount();
  }

  private clampedHour(hourIdx: number): number {
    return Math.min(Math.max(hourIdx, 0), this.hourCount() - 1);
  }

  private plotYOf(hourValue: number): number {
    const topPad = 12;
    const bottomPad = 10;
    const plotH = this.chartHeight - topPad - bottomPad;
    const peakVal = this.peakValue();
    if (peakVal <= 0) {
      return topPad + plotH;
    }
    return topPad + (1 - hourValue / peakVal) * plotH;
  }

  private dotSpecs(): ActivityDotSpec[] {
    const specs: ActivityDotSpec[] = [];
    const peakIdx = this.peakIdxValue();
    for (let i = 0; i < this.hourCount(); i++) {
      const isPeak = this.peakValue() > 0 && i === peakIdx;
      if (!isPeak && this.hourValues[i] <= 0) {
        continue;
      }
      const spec = new ActivityDotSpec();
      spec.xVp = this.xAt(i);
      spec.yVp = this.plotYOf(this.hourValues[i]);
      spec.isPeak = isPeak;
      specs.push(spec);
    }
    return specs;
  }

  private pathCommands(): string {
    const n = this.hourCount();
    if (n < 2 || this.plotWidthVp <= 0) {
      return '';
    }
    const scale = this.getUIContext().vp2px(1);
    const cmds: string[] = [];
    cmds.push(`M ${this.numOf(this.xAt(0) * scale)} ${this.numOf(this.plotYOf(this.hourValues[0]) * scale)}`);
    for (let i = 0; i + 1 < n; i++) {
      const x1 = this.xAt(i);
      const x2 = this.xAt(i + 1);
      const y1 = this.plotYOf(this.hourValues[i]);
      const y2 = this.plotYOf(this.hourValues[i + 1]);
      const beforeIdx = this.clampedHour(i - 1);
      const afterIdx = this.clampedHour(i + 2);
      const c1x = x1 + (x2 - this.xAt(beforeIdx)) / 6;
      const c1y = y1 + (y2 - this.plotYOf(this.hourValues[beforeIdx])) / 6;
      const c2x = x2 - (this.xAt(afterIdx) - x1) / 6;
      const c2y = y2 - (this.plotYOf(this.hourValues[afterIdx]) - y1) / 6;
      cmds.push(
        `C ${this.numOf(c1x * scale)} ${this.numOf(c1y * scale)} ${this.numOf(c2x * scale)} ${this.numOf(c2y * scale)} ${this.numOf(x2 * scale)} ${this.numOf(y2 * scale)}`
      );
    }
    return cmds.join(' ');
  }

  private numOf(value: number): string {
    return (Math.round(value * 100) / 100).toString();
  }

  private peakChipText(): string {
    const peakHour = this.startHour + this.peakIdxValue();
    return `${this.peakLabelPrefix} ${pad2(peakHour)} 时`;
  }

  private peakChipXVp(): number {
    if (this.plotWidthVp <= 0) {
      return 0;
    }
    const rawX = this.xAt(this.peakIdxValue()) - this.peakChipWidthVp / 2;
    const maxX = Math.max(4, this.plotWidthVp - this.peakChipWidthVp - 4);
    return Math.min(Math.max(rawX, 4), maxX);
  }

  // 软标签悬停在峰值圆点正上方（chip 高约 18，与峰值点保留 8vp 间距）
  private peakChipYVp(): number {
    return 24 + this.plotYOf(this.peakValue()) - 26;
  }

  private axisTickStep(): number {
    return this.hourCount() > 12 ? 6 : 3;
  }

  private axisLabelOf(hourIdx: number): string {
    if (hourIdx % this.axisTickStep() === 0) {
      return `${(this.startHour + hourIdx).toString()}时`;
    }
    return '';
  }
}
