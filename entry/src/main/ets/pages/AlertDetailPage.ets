import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { call } from '@kit.TelephonyKit';
import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import { RolePermission } from '../model/AuthModels';
import {
  AlertDetailNavParam,
  AlertKind,
  AlertLevelName,
  AlertRecord,
  AlertStatusName,
  ContactPerson,
  HANDLE_RESULT_PRESETS,
  PushTargetRecord
} from '../model/MonitorModels';
import {
  CHIP_BLUE,
  CHIP_ORANGE,
  COLOR_DANGER,
  COLOR_ICON_BG,
  COLOR_LEVEL_HIGH,
  COLOR_PRIMARY,
  COLOR_SUCCESS,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARNING,
  FONT_AUX,
  FONT_BODY,
  FONT_HEADER,
  FONT_LEAD,
  FONT_TITLE,
  PAGE_BG_FALLBACK,
  PAGE_GRADIENT,
  PAGE_PADDING_H,
  RADIUS_MD,
  RADIUS_PILL
} from '../common/AppTheme';
import { formatFullDateTime, maskPhone } from '../common/FormatUtils';
import { bottomAvoidInset } from '../common/SafeAreaKit';
import { AlertTagView, CardShell, EmptyStateView, PageHeaderView, SectionHeaderView, StatusDotTextView } from '../components/MonitorWidgets';

@ComponentV2
export struct AlertDetailPage {
  navStack: NavPathStack = new NavPathStack();
  @Local alertIdValue: string = '';
  @Local selectedResultIdx: number = -1;
  @Local noteValue: string = '';

  build() {
    NavDestination() {
      Column() {
        // 自定义页头：素雅原生风（裸 chevron 返回 + 标题），内容区在下方独立滚动
        PageHeaderView({ headerTitle: '预警详情', navStackValue: this.navStack })

        Scroll() {
          Column() {
            if (this.currentAlert() === undefined) {
              EmptyStateView({ emptyMessage: '预警记录不存在或已被清理' })
            } else {
              this.HeaderBuilder()
              this.NotifyCardBuilder()
              // 处置动作按角色权限收敛：无 HANDLE_ALERTS 权限仅可查看，不渲染处置表单
              if (this.currentStatus() === AlertStatusName.PENDING ||
                this.currentStatus() === AlertStatusName.CONFIRMED) {
                if (this.canHandleAlerts()) {
                  this.ActionBuilder()
                } else {
                  this.ReadOnlyNoticeBuilder()
                }
              } else {
                this.HandleResultBuilder()
              }
              this.ContactCardBuilder()
            }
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
      const navParam = ctx.pathInfo.param as AlertDetailNavParam;
      if (navParam !== null && navParam !== undefined) {
        this.alertIdValue = navParam.alertId;
      }
    })
  }

  // —— 预警主卡：左缘严重度色条 + 等级标签 + 标题 + 详情 + 发生时间 ——
  @Builder
  HeaderBuilder() {
    CardShell({ cardMarginBottom: 12, cardBarColorValue: this.severityBarColor() }) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          AlertTagView({
            levelValue: this.currentLevel(),
            statusValue: this.currentStatus()
          })
          Row()
            .layoutWeight(1)
          Text(formatFullDateTime(this.currentOccurTime()))
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
        }
        .width('100%')

        Text(this.currentTitle())
          .fontSize(FONT_HEADER)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_MAIN)
          .width('100%')

        Text(this.currentDetail())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
          .lineHeight(22)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // —— 通知触达：谁收到了预警、是否送达（真实推送：联系人手机号匹配账号，App 收到即已送达）——
  @Builder
  NotifyCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 12 }) {
        SectionHeaderView({
          sectionIcon: $r('sys.symbol.bell'),
          sectionTitle: '通知触达',
          iconColorValue: COLOR_PRIMARY,
          iconBgValue: CHIP_BLUE
        })

        if (this.currentPushTargets().length === 0) {
          Text('本次预警未匹配到推送联系人')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
        } else {
          Text('预警发生后已通过 5G 链路实时推送至以下联系人')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_SUB)
            .width('100%')
          ForEach(this.currentPushTargets(), (targetItem: PushTargetRecord) => {
            Row({ space: 8 }) {
              Text(`${targetItem.contactName}（${targetItem.role}）`)
                .fontSize(FONT_BODY)
                .fontColor(COLOR_TEXT_MAIN)
                .layoutWeight(1)
              StatusDotTextView({
                dotColorValue: this.deliverColor(targetItem),
                dotTextValue: this.deliverStateText(targetItem)
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }, (targetItem: PushTargetRecord) => `${targetItem.contactName}-${targetItem.delivered.toString()}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // —— 处置行动区：家人视角的处置结论单选（按预警类型智能排序）+ 补充说明 ——
  // 待确认状态下选择结论即「确认 + 记录处置结果」一步完成；也可仅确认、稍后处置。
  @Builder
  ActionBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 12 }) {
        Text(this.actionIntroText())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
          .lineHeight(22)
          .width('100%')

        ForEach(this.handleOptionsForKind(), (optionText: string, optionIdx: number) => {
          Row({ space: 10 }) {
            Column()
              .width(18)
              .height(18)
              .borderRadius(RADIUS_PILL)
              .border(this.optionRadioBorder(optionIdx))

            Text(optionText)
              .fontSize(FONT_BODY)
              .fontColor(this.selectedResultIdx === optionIdx ? COLOR_TEXT_MAIN : COLOR_TEXT_SUB)
              .layoutWeight(1)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 12, right: 12, top: 11, bottom: 11 })
          .borderRadius(RADIUS_MD)
          .backgroundColor(this.selectedResultIdx === optionIdx ? CHIP_BLUE : COLOR_ICON_BG)
          .onClick(() => {
            this.selectedResultIdx = optionIdx;
          })
        }, (optionText: string) => optionText)

        TextArea({ text: this.noteValue, placeholder: '补充说明（选填）：如现场情况、后续安排等' })
          .width('100%')
          .height(84)
          .fontSize(FONT_BODY)
          .backgroundColor(COLOR_ICON_BG)
          .borderRadius(RADIUS_MD)
          .onChange((textValue: string) => {
            this.noteValue = textValue;
          })

        Button(this.actionSubmitText())
          .width('100%')
          .height(48)
          .fontSize(FONT_LEAD)
          .fontWeight(FontWeight.Medium)
          .borderRadius(RADIUS_PILL)
          .backgroundColor(COLOR_PRIMARY)
          .onClick(() => {
            this.submitHandleResult();
          })

        if (this.currentStatus() === AlertStatusName.PENDING) {
          Text('仅确认预警，稍后处置')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 2, bottom: 2 })
            .onClick(() => {
              this.confirmOnlyCurrentAlert();
            })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 只读角色提示条：与 AlertTab 权限提示同风格
  @Builder
  ReadOnlyNoticeBuilder() {
    Column() {
      Text(`当前身份「${AuthStore.currentRoleLabel()}」仅有查看权限，如需确认或处置本次预警，请联系监护人处理`)
        .fontSize(FONT_AUX)
        .fontColor(COLOR_WARNING)
        .lineHeight(20)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(RADIUS_MD)
    .backgroundColor(CHIP_ORANGE)
    .margin({ bottom: 12 })
  }

  // —— 处置完成：结果/处置人/时间/补充说明 ——
  @Builder
  HandleResultBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(FONT_HEADER)
            .fontColor([COLOR_SUCCESS])
          Text('本次预警已处置')
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT_MAIN)
            .layoutWeight(1)
        }
        .width('100%')

        this.ResultRowBuilder('处置结果', this.currentHandleResult())
        this.ResultRowBuilder('处置人', this.currentHandlerName())
        this.ResultRowBuilder('处置时间', formatFullDateTime(this.currentHandleTime()))
        this.ResultRowBuilder('补充说明', this.currentHandleNote())
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  ResultRowBuilder(rowLabel: string, rowContent: string) {
    Column({ space: 3 }) {
      Text(rowLabel)
        .fontSize(FONT_AUX)
        .fontColor(COLOR_TEXT_HINT)
      Text(this.resultRowText(rowContent))
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_MAIN)
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ContactCardBuilder() {
    CardShell() {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.person'), sectionTitle: '紧急联系人' })
        ForEach(AppStore.contacts, (contactItem: ContactPerson) => {
          Row({ space: 12 }) {
            SymbolGlyph($r('sys.symbol.person'))
              .fontSize(FONT_HEADER)
              .fontColor([COLOR_TEXT_SUB])
            Column({ space: 2 }) {
              Text(contactItem.contactName)
                .fontSize(FONT_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT_MAIN)
              Text(`${contactItem.role} · ${this.contactPhoneText(contactItem)}`)
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_HINT)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button('呼叫')
              .fontSize(FONT_AUX)
              .fontWeight(FontWeight.Medium)
              .height(36)
              .padding({ left: 16, right: 16 })
              .borderRadius(RADIUS_PILL)
              .backgroundColor(Color.Transparent)
              .fontColor(COLOR_PRIMARY)
              .border({ width: 1, color: COLOR_PRIMARY })
              .onClick(() => {
                this.callContact(contactItem);
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }, (contactItem: ContactPerson) => contactItem.phoneNumber)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  private deliverStateText(targetItem: PushTargetRecord): string {
    return targetItem.delivered ? '已送达' : '送达中';
  }

  private deliverColor(targetItem: PushTargetRecord): string {
    return targetItem.delivered ? COLOR_SUCCESS : COLOR_TEXT_HINT;
  }

  private canHandleAlerts(): boolean {
    return AuthStore.hasPermission(RolePermission.HANDLE_ALERTS);
  }

  // 联系电话数据脱敏：无 VIEW_CONTACTS 权限角色（物业/其他）仅见 139****5678
  private contactPhoneText(contactItem: ContactPerson): string {
    if (AuthStore.hasPermission(RolePermission.VIEW_CONTACTS)) {
      return contactItem.phoneNumber;
    }
    return maskPhone(contactItem.phoneNumber);
  }

  // 一键拨号：拉起系统拨号界面并预填号码（三方应用免权限），失败时降级为 Toast 提示
  private callContact(contactItem: ContactPerson): void {
    if (!AuthStore.hasPermission(RolePermission.VIEW_CONTACTS)) {
      this.showToast('当前角色无权查看完整联系方式，号码已脱敏显示');
      return;
    }
    call.makeCall(contactItem.phoneNumber).then(() => {
      hilog.info(0x0501, 'AlertDetailPage', 'makeCall success: %{public}s', contactItem.phoneNumber);
    }).catch((err: BusinessError) => {
      hilog.error(0x0501, 'AlertDetailPage', 'makeCall failed: %{public}s', JSON.stringify(err));
      this.showToast('拉起拨号界面失败，请检查设备是否支持通话功能');
    });
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (err) {
      hilog.error(0x0501, 'AlertDetailPage', 'show toast failed: %{public}s', JSON.stringify(err));
    }
  }

  private resultRowText(rowContent: string): string {
    return rowContent === '' ? '无' : rowContent;
  }

  private currentAlert(): AlertRecord | undefined {
    return AppStore.findAlert(this.alertIdValue);
  }

  private currentStatus(): AlertStatusName {
    const r = this.currentAlert();
    return r === undefined ? AlertStatusName.PENDING : r.status;
  }

  private currentLevel(): AlertLevelName {
    const r = this.currentAlert();
    return r === undefined ? AlertLevelName.MEDIUM : r.level;
  }

  private currentKind(): AlertKind {
    const r = this.currentAlert();
    return r === undefined ? AlertKind.NO_ACTIVITY : r.kind;
  }

  private currentTitle(): string {
    const r = this.currentAlert();
    return r === undefined ? '' : r.title;
  }

  private currentDetail(): string {
    const r = this.currentAlert();
    return r === undefined ? '' : r.detail;
  }

  private currentOccurTime(): number {
    const r = this.currentAlert();
    return r === undefined ? 0 : r.occurTime;
  }

  private currentHandleResult(): string {
    const r = this.currentAlert();
    return r === undefined ? '' : r.handleResult;
  }

  private currentHandlerName(): string {
    const r = this.currentAlert();
    return r === undefined ? '' : r.handlerName;
  }

  private currentHandleTime(): number {
    const r = this.currentAlert();
    return r === undefined ? 0 : r.handleTime;
  }

  private currentHandleNote(): string {
    const r = this.currentAlert();
    return r === undefined ? '' : r.handleNote;
  }

  private currentPushTargets(): PushTargetRecord[] {
    const r = this.currentAlert();
    return r === undefined ? [] : r.pushTargets;
  }

  // 主卡左缘严重度色条：紧急红 / 高危橙 / 中危琥珀 / 低危灰
  private severityBarColor(): string {
    const level = this.currentLevel();
    if (level === AlertLevelName.EMERGENCY) {
      return COLOR_DANGER;
    }
    if (level === AlertLevelName.HIGH) {
      return COLOR_LEVEL_HIGH;
    }
    if (level === AlertLevelName.MEDIUM) {
      return COLOR_WARNING;
    }
    return COLOR_TEXT_HINT;
  }

  // 处置结论智能排序：危险环境类（烟感/燃气/门窗）优先「到场处置/专业救援」，
  // 人员状态类（SOS/无活动）与温湿度漂移优先「误报核销」，与家人实际决策顺序一致
  private handleOptionsForKind(): string[] {
    const kind = this.currentKind();
    const base = HANDLE_RESULT_PRESETS;
    if (kind === AlertKind.SMOKE_DETECTED || kind === AlertKind.GAS_LEAK ||
      kind === AlertKind.DOOR_ABNORMAL_OPEN) {
      return [base[1], base[2], base[0], base[3]];
    }
    if (kind === AlertKind.TEMP_ABNORMAL || kind === AlertKind.HUMIDITY_ABNORMAL) {
      return [base[0], base[1], base[3], base[2]];
    }
    return [base[0], base[1], base[2], base[3]];
  }

  private actionIntroText(): string {
    if (this.currentStatus() === AlertStatusName.PENDING) {
      return '收到预警后，建议先电话联系老人确认情况，再记录处置结果。';
    }
    return '本次预警已确认，请继续记录处置结果。';
  }

  private actionSubmitText(): string {
    return this.currentStatus() === AlertStatusName.PENDING ? '确认并记录处置结果' : '记录处置结果';
  }

  // 单选圆环描边：选中 5px 主色实环，未选中 1.5px 浅灰空心
  private optionRadioBorder(idx: number): BorderOptions {
    if (this.selectedResultIdx === idx) {
      return { width: 5, color: COLOR_PRIMARY };
    }
    return { width: 1.5, color: COLOR_TEXT_HINT };
  }

  private async confirmOnlyCurrentAlert(): Promise<void> {
    const confirmError = await AppStore.confirmAlert(this.alertIdValue);
    this.showToast(confirmError === '' ? '已确认预警，可稍后记录处置结果' : confirmError);
  }

  // 提交处置结果：待确认状态先自动确认再记录（一步闭环），已确认状态直接记录
  private async submitHandleResult(): Promise<void> {
    const options = this.handleOptionsForKind();
    if (this.selectedResultIdx < 0 || this.selectedResultIdx >= options.length) {
      this.showToast('请先选择处置结果');
      return;
    }
    const resultText = options[this.selectedResultIdx];
    if (this.currentStatus() === AlertStatusName.PENDING) {
      const confirmError = await AppStore.confirmAlert(this.alertIdValue);
      if (confirmError !== '') {
        this.showToast(confirmError);
        return;
      }
    }
    const handleError = await AppStore.submitHandling(this.alertIdValue, resultText, this.noteValue);
    if (handleError !== '') {
      this.showToast(handleError);
      return;
    }
    this.selectedResultIdx = -1;
    this.noteValue = '';
    this.showToast('处置结果已记录');
  }
}

@Builder
export function AlertDetailBuilder(): void {
  AlertDetailPage()
}
