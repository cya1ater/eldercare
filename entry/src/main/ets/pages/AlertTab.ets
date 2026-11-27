import { BusinessError } from '@kit.BasicServicesKit';
import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import { RolePermission } from '../model/AuthModels';
import {
  AlertDetailNavParam,
  AlertLevelName,
  AlertRecord,
  AlertStatusName
} from '../model/MonitorModels';
import {
  CHIP_GRAY,
  CHIP_ORANGE,
  COLOR_BRAND_TINT,
  COLOR_DANGER,
  COLOR_LEVEL_HIGH,
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARM_TEXT,
  COLOR_WARM_TINT,
  COLOR_WARNING,
  FONT_AUX,
  FONT_BODY,
  FONT_TITLE,
  PAGE_PADDING_H,
  RADIUS_MD,
  RADIUS_PILL,
  TABBAR_OVERLAY_INSET
} from '../common/AppTheme';
import { formatDayTimeText } from '../common/FormatUtils';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import { CardShell, EmptyStateView, SegmentTabsView, TabPageHeaderView } from '../components/MonitorWidgets';

/**
 * 预警页（方向 A 原型）：
 * - 页头纯标题「预警」+ 筛选分段条（全部/未处置/已处置，含计数）；
 * - 预警卡（原型 AlertScreenA）：9px 等级圆点 + 标题 16/500 + 「时间 · 地点」14 次级；
 *   右列上「等级」14/500 等级色文字、下状态胶囊（未确认暖底/已确认品牌底/已处置灰底）。
 */
@ComponentV2
export struct AlertTabView {
  @Param navStackValue: NavPathStack = new NavPathStack();
  @Local filterMode: number = 0;

  build() {
    Column() {
      this.HeaderBuilder()
      List() {
        ListItemGroup({ space: 10 }) {
          if (this.filteredAlerts().length === 0) {
            ListItem() {
              EmptyStateView({ emptyMessage: '暂无相关预警' })
            }
            .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H })
          } else {
            ForEach(this.filteredAlerts(), (alertItem: AlertRecord) => {
              ListItem() {
                this.AlertCardBuilder(alertItem)
              }
              .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H })
            }, (alertItem: AlertRecord) => alertItem.alertId)
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .contentEndOffset(TABBAR_OVERLAY_INSET + bottomAvoidInset() + 20)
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
      TabPageHeaderView({ headerTitle: '预警' })

      // 只读角色（无 HANDLE_ALERTS 权限）：明示权限边界，预警处置仍由监护人闭环
      if (!AuthStore.hasPermission(RolePermission.HANDLE_ALERTS)) {
        Text(`当前身份「${AuthStore.currentRoleLabel()}」仅有查看权限，预警确认与处置由监护人完成`)
          .fontSize(FONT_AUX)
          .fontColor(COLOR_WARNING)
          .backgroundColor(CHIP_ORANGE)
          .borderRadius(RADIUS_MD)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      }
      this.FilterBarBuilder()
    }
    .width('100%')
    .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 4, bottom: 8 })
  }

  @Builder
  FilterBarBuilder() {
    Column() {
      SegmentTabsView({
        items: this.filterLabels(),
        activeIdx: this.filterMode,
        onSelectEvent: (idx: number): void => {
          this.filterMode = idx;
        }
      })
    }
    .width('100%')
    .padding({ bottom: 7 })
  }

  @Builder
  AlertCardBuilder(alertItem: AlertRecord) {
    CardShell({
      cardOnTap: (): void => this.openAlertDetail(alertItem.alertId)
    }) {
      this.AlertCardContentBuilder(alertItem)
    }
  }

  // 预警卡内容（原型 AlertScreenA）：圆点 + 标题/时间·地点 + 右列等级文字与状态胶囊
  @Builder
  AlertCardContentBuilder(alertItem: AlertRecord) {
    Row({ space: 9 }) {
      Column()
        .width(9)
        .height(9)
        .borderRadius(RADIUS_PILL)
        .backgroundColor(this.alertLevelColor(alertItem))
        .margin({ top: 6 })

      Column({ space: 3 }) {
        Text(alertItem.title)
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(`${formatDayTimeText(alertItem.occurTime, AppStore.nowMs)} · ${this.alertPlaceText()}`)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        Text(this.alertLevelLabel(alertItem))
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.alertLevelColor(alertItem))
        Text(this.alertStatusLabel(alertItem))
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.alertStatusTextColor(alertItem))
          .backgroundColor(this.alertStatusBgColor(alertItem))
          .borderRadius(RADIUS_PILL)
          .padding({ left: 10, right: 10, top: 2, bottom: 2 })
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  // 9px 等级圆点与右列等级文字：紧急红/高危橙红/中危橙/低危灰（不随处置状态褪色）
  private alertLevelColor(alertItem: AlertRecord): string {
    if (alertItem.level === AlertLevelName.EMERGENCY) {
      return COLOR_DANGER;
    }
    if (alertItem.level === AlertLevelName.HIGH) {
      return COLOR_LEVEL_HIGH;
    }
    if (alertItem.level === AlertLevelName.MEDIUM) {
      return COLOR_WARNING;
    }
    return COLOR_TEXT_HINT;
  }

  private alertLevelLabel(alertItem: AlertRecord): string {
    if (alertItem.level === AlertLevelName.EMERGENCY) {
      return '紧急';
    }
    if (alertItem.level === AlertLevelName.HIGH) {
      return '高危';
    }
    if (alertItem.level === AlertLevelName.MEDIUM) {
      return '中危';
    }
    return '低危';
  }

  // 状态胶囊：未确认暖底/已确认品牌底/已处置灰底（原型 STATUS_LABEL_A + stTint）
  private alertStatusLabel(alertItem: AlertRecord): string {
    if (alertItem.status === AlertStatusName.PENDING) {
      return '未确认';
    }
    if (alertItem.status === AlertStatusName.CONFIRMED) {
      return '已确认';
    }
    return '已处置';
  }

  private alertStatusBgColor(alertItem: AlertRecord): string {
    if (alertItem.status === AlertStatusName.PENDING) {
      return COLOR_WARM_TINT;
    }
    if (alertItem.status === AlertStatusName.CONFIRMED) {
      return COLOR_BRAND_TINT;
    }
    return CHIP_GRAY;
  }

  private alertStatusTextColor(alertItem: AlertRecord): string {
    if (alertItem.status === AlertStatusName.PENDING) {
      return COLOR_WARM_TEXT;
    }
    if (alertItem.status === AlertStatusName.CONFIRMED) {
      return COLOR_PRIMARY;
    }
    return COLOR_TEXT_SUB;
  }

  // 副行「时间 · 地点」：地点取老人居住地址，未上报时兜底「家中」
  private alertPlaceText(): string {
    const address = AppStore.elderAddress.trim();
    return address.length > 0 ? address : '家中';
  }

  private filterLabels(): string[] {
    const labels: string[] = [];
    labels.push(`全部 ${AppStore.alerts.length.toString()}`);
    labels.push(`未处置 ${AppStore.getUnhandledCount().toString()}`);
    labels.push(`已处置 ${AppStore.getHandledCount().toString()}`);
    return labels;
  }

  private filteredAlerts(): AlertRecord[] {
    if (this.filterMode === 1) {
      return AppStore.getUnhandledAlerts();
    }
    if (this.filterMode === 2) {
      return AppStore.getHandledAlerts();
    }
    return AppStore.alerts;
  }

  private openAlertDetail(alertId: string): void {
    const navParam: AlertDetailNavParam = { alertId: alertId };
    this.navStackValue.pushDestination({ name: 'AlertDetail', param: navParam })
      .catch((err: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({ message: `页面打开失败：${err.message}` });
      });
  }
}
