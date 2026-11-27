import { AuthStore } from '../service/AuthStore';
import { RolePermission } from '../model/AuthModels';
import { AppStore } from '../service/MonitorStore';
import {
  ContactPerson,
  DeviceKind,
  MonitorDevice,
  PUSH_LEVEL_ALL,
  PUSH_LEVEL_EMERGENCY_ONLY,
  PUSH_LEVEL_HIGH_UP
} from '../model/MonitorModels';
import {
  CHIP_GRAY,
  CHIP_OK_GREEN,
  CHIP_TEAL,
  COLOR_BRAND_TINT,
  COLOR_DANGER,
  COLOR_DEVICE_SUB,
  COLOR_DEVICE_TEAL,
  COLOR_DIVIDER,
  GATEWAY_FOOTER_LINE,
  COLOR_ICON_BG,
  COLOR_MODAL_MASK,
  COLOR_STATUS_OK,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARNING,
  FONT_AUX,
  FONT_BODY,
  FONT_CAPTION,
  FONT_HEADER,
  FONT_SUBHEAD,
  FONT_TITLE,
  PAGE_PADDING_H,
  RADIUS_CARD,
  RADIUS_LG,
  RADIUS_MD,
  RADIUS_PILL,
  TABBAR_OVERLAY_INSET
} from '../common/AppTheme';
import { formatAgoText } from '../common/FormatUtils';
import { FormValidators } from '../common/FormValidators';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import {
  BatteryView,
  CardShell,
  TabPageHeaderView
} from '../components/MonitorWidgets';

// 添加推送对象 · 关系/身份预设选项（末位“自定义”选中后展开空白输入框填写）
const CONTACT_ROLE_OPTIONS: string[] =
  ['子女', '老伴', '亲属', '邻居', '朋友', '社区网格员', '物业值班人员', '护工', '自定义'];
const CONTACT_ROLE_CUSTOM_IDX: number = CONTACT_ROLE_OPTIONS.length - 1;

/**
 * 设备管理页（方向 A 原型 DeviceScreenA）：
 * - 页头纯标题「设备」；
 * - 网关 brandTint 英雄卡：brandDeep 状态点 + 标题 18/500 + 白底状态胶囊 +
 *   三列统计（值 16/500 墨色、标签 14 设备次级青）+
 *   页脚单行「云端链路 · 状态 | 最近上报 X」（分隔线为品牌色 35% alpha）；
 * - 传感设备：卡外标题行（X 台 · 在线 Y）+ 卡内纯文本行
 *   （「名称 · 位置」16/500 + 右状态胶囊；次行电源信息 + 实时摘要 14 次级），行间细分隔线；
 * - 预警推送对象：卡外标题行（编辑/完成）+ 卡内联系人行（顺位徽标 + 姓名（身份）+
 *   掩码手机号 · 推送范围 + 接收开关；编辑模式行尾上移/下移/编辑/删除）；
 *   「添加/编辑推送对象」共用底部抽屉（关系/身份标签 + 手机号 3-4-4 实时格式化与活体校验 + 推送范围三档，
 *   编辑模式进入时预填原值）。
 */
@ComponentV2
export struct DeviceTabView {
  @Param navStackValue: NavPathStack = new NavPathStack();
  // 预警推送对象 · 添加抽屉开关（点“添加推送对象”行展开底部抽屉）
  @Local isAddingContact: boolean = false;
  @Local newContactName: string = '';
  @Local newContactRole: string = '';
  // 关系/身份标签选中项（-1 未选，CONTACT_ROLE_CUSTOM_IDX 为“自定义”）
  @Local newContactRoleIdx: number = -1;
  @Local newContactPhone: string = '';
  @Local newContactError: string = '';
  // 推送范围（ALL/HIGH_UP/EMERGENCY_ONLY，默认全部预警）
  @Local newContactPushLevels: string = PUSH_LEVEL_ALL;
  // 预警推送对象 · 编辑模式（右上角“编辑”进入：行尾切换为上移/下移/编辑/删除，点“完成”退出）
  @Local isEditingContacts: boolean = false;
  // 编辑中的联系人原手机号（'' = 添加模式；非空 = 编辑该联系人，复用底部抽屉预填）
  @Local editingContactPhone: string = '';

  build() {
    Stack() {
      Column() {
        this.HeaderBuilder()
        List() {
          ListItemGroup() {
            ListItem() {
              Column() {
                this.GatewayHeroBuilder()
                this.SensorDevicesCardBuilder()
                if (AuthStore.hasPermission(RolePermission.MANAGE_CONTACTS)) {
                  this.PushTargetsCardBuilder()
                }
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

      if (this.isAddingContact) {
        this.AddContactOverlayBuilder()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: topAvoidInset() + 8 })
  }

  @Builder
  HeaderBuilder() {
    Column({ space: 12 }) {
      TabPageHeaderView({ headerTitle: '设备' })
    }
    .width('100%')
    .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 4, bottom: 8 })
  }

  // 网关 brandTint 英雄卡（原型 DeviceScreenA 顶部 hero）
  @Builder
  GatewayHeroBuilder() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column()
          .width(8)
          .height(8)
          .borderRadius(RADIUS_PILL)
          .backgroundColor(AppStore.gatewayOnline ? COLOR_DEVICE_TEAL : COLOR_TEXT_HINT)
        Text('星闪网关 · 主控开发板')
          .fontSize(FONT_SUBHEAD)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.gatewayStatusText())
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppStore.gatewayOnline ? COLOR_DEVICE_TEAL : COLOR_TEXT_HINT)
          .backgroundColor(Color.White)
          .borderRadius(RADIUS_PILL)
          .padding({ left: 12, right: 12, top: 3, bottom: 3 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('实时采集传感器数据 · 阈值算法本地研判')
        .fontSize(FONT_BODY)
        .fontColor(COLOR_DEVICE_SUB)
        .width('100%')

      // 三列统计：在线设备 / 今日上报 / 服务运行（值上标签下）
      Row() {
        Column({ space: 3 }) {
          Row({ space: 1 }) {
            Text(AppStore.getOnlineDeviceCount().toString())
              .fontSize(FONT_TITLE)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT_MAIN)
            Text(`/${AppStore.devices.length.toString()}`)
              .fontSize(FONT_TITLE)
              .fontColor(COLOR_DEVICE_SUB)
          }
          .alignItems(VerticalAlign.Bottom)
          Text('在线设备')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_DEVICE_SUB)
        }
        .alignItems(HorizontalAlign.Start)

        Column({ space: 3 }) {
          Text(AppStore.reportTotalCount.toString())
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_MAIN)
          Text('今日上报')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_DEVICE_SUB)
        }
        .alignItems(HorizontalAlign.Start)

        Column({ space: 3 }) {
          Text(AppStore.getGatewayUptimeText())
            .fontSize(FONT_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_MAIN)
          Text('服务运行')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_DEVICE_SUB)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)

      // 页脚：云端链路一行（左链路状态 · 右最近上报），分隔线为品牌色 35% alpha
      Row() {
        Text(this.cloudLinkLeftText())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_DEVICE_SUB)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.gatewayLastReportText())
          .fontSize(FONT_BODY)
          .fontColor(COLOR_DEVICE_SUB)
          .margin({ left: 12 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 10 })
      .border({ width: { top: 1 }, color: { top: GATEWAY_FOOTER_LINE } })
    }
    .width('100%')
    .padding(16)
    .borderRadius(RADIUS_CARD)
    .backgroundColor(COLOR_BRAND_TINT)
    .margin({ bottom: 12 })
  }

  // 传感设备：卡外标题行（X 台 · 在线 Y）+ 卡内纯文本设备行（行间细分隔线）
  @Builder
  SensorDevicesCardBuilder() {
    Row() {
      Text('传感设备')
        .fontSize(FONT_TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_MAIN)
      Blank()
      Text(this.sensorCountText())
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_SUB)
    }
    .width('100%')
    .alignItems(VerticalAlign.Bottom)
    .margin({ top: 4, bottom: 9 })

    CardShell({ cardMarginBottom: 12 }) {
      Column() {
        if (this.sensorDevices().length === 0) {
          Text('暂无设备')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
            .margin({ top: 8, bottom: 8 })
        } else {
          ForEach(this.sensorDevices(), (deviceItem: MonitorDevice, deviceIdx: number) => {
            Column() {
              this.DeviceRowBuilder(deviceItem)
              if (deviceIdx < this.sensorDevices().length - 1) {
                Divider()
                  .color(COLOR_DIVIDER)
                  .strokeWidth(1)
              }
            }
            .width('100%')
          }, (deviceItem: MonitorDevice) => deviceItem.deviceId)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  /**
   * 单台设备行（原型 DeviceScreenA）：
   * - 首行「名称 · 位置」16/500，整行垂直居中，右侧连接状态胶囊；
   * - 次行：电源信息（市电 / 电量内联条）+ 实时状态摘要（14 次级灰绿）。
   */
  @Builder
  DeviceRowBuilder(deviceItem: MonitorDevice) {
    Row() {
      Column({ space: 3 }) {
        Text(this.deviceTitleText(deviceItem))
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 6 }) {
          if (deviceItem.mainsPowered) {
            Text('市电供电')
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_SUB)
          } else if (deviceItem.batteryAvailable) {
            if (deviceItem.online) {
              BatteryView({ batteryPercent: deviceItem.batteryPercent })
            } else {
              // 离线设备不再展示实时电量条：仅说明离线前最后一次上报的电量
              Text(`离线前电量 ${deviceItem.batteryPercent.toString()}%`)
                .fontSize(FONT_BODY)
                .fontColor(COLOR_TEXT_HINT)
            }
          }
          Text(this.deviceLiveText(deviceItem))
            .fontSize(FONT_BODY)
            .fontColor(this.deviceLiveColor(deviceItem))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.deviceConnectText(deviceItem))
        .fontSize(FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.deviceConnectColor(deviceItem))
        .backgroundColor(this.deviceConnectBg(deviceItem))
        .borderRadius(RADIUS_PILL)
        .padding({ left: 11, right: 11, top: 3, bottom: 3 })
        .margin({ left: 12 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 12, bottom: 12 })
  }

  // 预警推送对象：卡外标题行（编辑/完成）+ 卡内联系人行
  // （顺位徽标 + 姓名（身份）+ 掩码手机号 · 推送范围 + 接收开关；编辑模式行尾上移/下移/删除）
  @Builder
  PushTargetsCardBuilder() {
    Row() {
      Text('预警推送对象')
        .fontSize(FONT_TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT_MAIN)
      Blank()
      Text(this.contactEditButtonText())
        .fontSize(FONT_BODY)
        .fontColor(COLOR_DEVICE_TEAL)
        .onClick(() => {
          this.toggleContactEditing();
        })
    }
    .width('100%')
    .alignItems(VerticalAlign.Bottom)
    .margin({ top: 4, bottom: 9 })

    CardShell() {
      Column() {
        ForEach(AppStore.contacts, (contactItem: ContactPerson, contactIdx: number) => {
          Column() {
            Row() {
              Column() {
                Text(contactItem.sortOrder.toString())
                  .fontSize(FONT_AUX)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_DEVICE_TEAL)
              }
              .width(20)
              .height(20)
              .borderRadius(RADIUS_PILL)
              .backgroundColor(CHIP_TEAL)
              .justifyContent(FlexAlign.Center)

              Column({ space: 4 }) {
                Row({ space: 4 }) {
                  Text(contactItem.contactName)
                    .fontSize(FONT_TITLE)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(COLOR_TEXT_MAIN)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (contactItem.role.length > 0) {
                    Text(`（${contactItem.role}）`)
                      .fontSize(FONT_BODY)
                      .fontColor(COLOR_TEXT_SUB)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                .alignItems(VerticalAlign.Bottom)
                .width('100%')

                Text(`${this.maskPhoneText(contactItem.phoneNumber)} · ${this.pushLevelLabel(contactItem.pushLevels)}`)
                  .fontSize(FONT_BODY)
                  .fontColor(COLOR_TEXT_SUB)
                  .maxLines(1)
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 8 })

              if (this.isEditingContacts) {
                Row({ space: 2 }) {
                  SymbolGlyph($r('sys.symbol.square_and_pencil'))
                    .fontSize(16)
                    .fontColor([COLOR_DEVICE_TEAL])
                    .padding(7)
                    .onClick(() => {
                      this.openEditContact(contactItem);
                    })
                  SymbolGlyph($r('sys.symbol.chevron_up'))
                    .fontSize(16)
                    .fontColor([contactIdx > 0 ? COLOR_TEXT_SUB : COLOR_TEXT_HINT])
                    .padding(7)
                    .onClick(() => {
                      AppStore.moveContact(contactItem.phoneNumber, -1);
                    })
                  SymbolGlyph($r('sys.symbol.chevron_down'))
                    .fontSize(16)
                    .fontColor([contactIdx < AppStore.contacts.length - 1 ? COLOR_TEXT_SUB : COLOR_TEXT_HINT])
                    .padding(7)
                    .onClick(() => {
                      AppStore.moveContact(contactItem.phoneNumber, 1);
                    })
                  SymbolGlyph($r('sys.symbol.trash'))
                    .fontSize(16)
                    .fontColor([COLOR_DANGER])
                    .padding(7)
                    .onClick(() => {
                      AppStore.removeContact(contactItem.phoneNumber);
                    })
                }
              } else {
                Toggle({ type: ToggleType.Switch, isOn: contactItem.notifyEnabled })
                  .selectedColor(COLOR_DEVICE_TEAL)
                  .margin(0)
                  .onChange((isOn: boolean): void => {
                    AppStore.toggleContactNotify(contactItem.phoneNumber);
                  })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 12, bottom: 12 })

            if (contactIdx < AppStore.contacts.length - 1) {
              Divider()
                .color(COLOR_DIVIDER)
                .strokeWidth(1)
            }
          }
          .width('100%')
        }, (contactItem: ContactPerson) => contactItem.phoneNumber)

        if (AppStore.contacts.length === 0) {
          Text('暂无推送对象，点击下方添加')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
            .margin({ top: 4, bottom: 4 })
        }

        if (!this.isEditingContacts) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(16)
              .fontColor([COLOR_DEVICE_TEAL])
            Text('添加推送对象')
              .fontSize(FONT_BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_DEVICE_TEAL)
          }
          .width('100%')
          .height(48)
          .justifyContent(FlexAlign.Center)
          .borderRadius(RADIUS_MD)
          .border({ width: 1, color: COLOR_DIVIDER, style: BorderStyle.Dashed })
          .margin({ top: 12 })
          .onClick(() => {
            this.resetAddContactForm();
            this.isAddingContact = true;
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 添加推送对象 · 底部抽屉（复用切换账号抽屉视觉：全屏遮罩 + 白底顶部圆角面板 + 蒙层点击关闭）
  @Builder
  AddContactOverlayBuilder() {
    Column() {
      Blank()
        .layoutWeight(1)
        .onClick(() => {
          this.isAddingContact = false;
        })
      Column({ space: 14 }) {
        Row() {
          Text(this.contactFormTitleText())
            .fontSize(FONT_HEADER)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT_MAIN)
          Blank()
          Text('取消')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .onClick(() => {
              this.isAddingContact = false;
            })
        }
        .width('100%')

        Scroll() {
          Column({ space: 14 }) {
            TextInput({ text: this.newContactName, placeholder: '姓名（必填）' })
              .width('100%')
              .height(44)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_DEVICE_TEAL)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .padding({ left: 14, right: 14 })
              .maxLength(12)
              .onChange((value: string): void => {
                this.newContactName = value;
              })

            Text('关系 / 身份（选填）')
              .fontSize(FONT_AUX)
              .fontColor(COLOR_TEXT_HINT)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(CONTACT_ROLE_OPTIONS, (option: string, optionIdx: number) => {
                Text(option)
                  .fontSize(FONT_BODY)
                  .fontWeight(this.newContactRoleIdx === optionIdx ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.newContactRoleIdx === optionIdx ? COLOR_DEVICE_TEAL : COLOR_TEXT_SUB)
                  .backgroundColor(this.newContactRoleIdx === optionIdx ? CHIP_TEAL : COLOR_ICON_BG)
                  .borderRadius(RADIUS_PILL)
                  .padding({ left: 13, right: 13, top: 7, bottom: 7 })
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.newContactRoleIdx = optionIdx;
                    // 切回预设项时清空自定义身份输入，避免残留提交
                    if (optionIdx !== CONTACT_ROLE_CUSTOM_IDX) {
                      this.newContactRole = '';
                    }
                  })
              }, (option: string) => option)
            }
            .width('100%')

            if (this.newContactRoleIdx === CONTACT_ROLE_CUSTOM_IDX) {
              TextInput({ text: this.newContactRole, placeholder: '请输入自定义身份' })
                .width('100%')
                .height(44)
                .fontSize(FONT_BODY)
                .fontColor(COLOR_TEXT_MAIN)
                .placeholderColor(COLOR_TEXT_HINT)
                .caretColor(COLOR_DEVICE_TEAL)
                .backgroundColor(COLOR_ICON_BG)
                .borderRadius(RADIUS_LG)
                .padding({ left: 14, right: 14 })
                .maxLength(20)
                .onChange((value: string): void => {
                  this.newContactRole = value;
                })
            }

            TextInput({ text: this.newContactPhone, placeholder: '11 位手机号（必填）' })
              .width('100%')
              .height(44)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_DEVICE_TEAL)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .padding({ left: 14, right: 14 })
              .maxLength(13)
              .type(InputType.PhoneNumber)
              .onChange((value: string): void => {
                this.newContactPhone = this.formatPhoneInput(value);
              })

            if (this.phoneHintText() !== '') {
              Text(this.phoneHintText())
                .fontSize(FONT_CAPTION)
                .fontColor(this.phoneHintColor())
                .width('100%')
            }

            Text('推送范围')
              .fontSize(FONT_AUX)
              .fontColor(COLOR_TEXT_HINT)
              .width('100%')

            Row({ space: 8 }) {
              this.PushLevelCardBuilder('全部预警', '所有等级均推送', PUSH_LEVEL_ALL)
              this.PushLevelCardBuilder('高危及以上', '高危/紧急预警', PUSH_LEVEL_HIGH_UP)
              this.PushLevelCardBuilder('仅紧急事件', '仅紧急时推送', PUSH_LEVEL_EMERGENCY_ONLY)
            }
            .width('100%')

            if (this.newContactError !== '') {
              Text(this.newContactError)
                .fontSize(FONT_CAPTION)
                .fontColor(COLOR_DANGER)
                .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .constraintSize({ maxHeight: '58%' })
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        Button(this.contactFormButtonText())
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .width('100%')
          .height(46)
          .borderRadius(RADIUS_PILL)
          .backgroundColor(COLOR_DEVICE_TEAL)
          .fontColor(Color.White)
          .onClick(() => {
            this.submitContactForm();
          })
      }
      .width('100%')
      .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 20, bottom: TABBAR_OVERLAY_INSET + bottomAvoidInset() + 18 })
      .backgroundColor(Color.White)
      .borderRadius({ topLeft: RADIUS_LG, topRight: RADIUS_LG })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_MODAL_MASK)
    .justifyContent(FlexAlign.End)
  }

  // 推送范围可选卡（选中态品牌青描边 + 浅青底）
  @Builder
  PushLevelCardBuilder(cardTitle: string, cardDesc: string, levels: string) {
    Column({ space: 4 }) {
      Text(cardTitle)
        .fontSize(FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.newContactPushLevels === levels ? COLOR_DEVICE_TEAL : COLOR_TEXT_MAIN)
        .maxLines(1)
      Text(cardDesc)
        .fontSize(FONT_AUX)
        .fontColor(this.newContactPushLevels === levels ? COLOR_DEVICE_TEAL : COLOR_TEXT_HINT)
        .maxLines(1)
    }
    .layoutWeight(1)
    .padding({ top: 12, bottom: 12 })
    .borderRadius(RADIUS_MD)
    .backgroundColor(this.newContactPushLevels === levels ? CHIP_TEAL : COLOR_ICON_BG)
    .border({
      width: this.newContactPushLevels === levels ? 1.5 : 1,
      color: this.newContactPushLevels === levels ? COLOR_DEVICE_TEAL : COLOR_DIVIDER
    })
    .onClick(() => {
      this.newContactPushLevels = levels;
    })
  }

  private resetAddContactForm(): void {
    this.editingContactPhone = '';
    this.newContactName = '';
    this.newContactRole = '';
    this.newContactRoleIdx = -1;
    this.newContactPhone = '';
    this.newContactError = '';
    this.newContactPushLevels = PUSH_LEVEL_ALL;
  }

  // 手机号 3-4-4 实时格式化：仅保留数字（至多 11 位），按「XXX XXXX XXXX」分组
  private formatPhoneInput(raw: string): string {
    const digits = raw.replace(/[^0-9]/g, '').substring(0, 11);
    if (digits.length <= 3) {
      return digits;
    }
    if (digits.length <= 7) {
      return `${digits.substring(0, 3)} ${digits.substring(3)}`;
    }
    return `${digits.substring(0, 3)} ${digits.substring(3, 7)} ${digits.substring(7)}`;
  }

  private phoneDigits(): string {
    return this.newContactPhone.replace(/[^0-9]/g, '');
  }

  // 手机号活体校验提示：位数不足灰、格式/重复红、可用绿
  private phoneHintText(): string {
    const digits = this.phoneDigits();
    if (digits.length === 0) {
      return '';
    }
    if (digits.length < 11) {
      return `还差 ${(11 - digits.length).toString()} 位`;
    }
    if (!FormValidators.isPhoneFormatOk(digits)) {
      return '手机号格式不正确，请检查后重填';
    }
    if (this.phoneAlreadyAdded(digits)) {
      return '该手机号已是推送对象，请勿重复添加';
    }
    return '手机号可用';
  }

  private phoneHintColor(): string {
    const digits = this.phoneDigits();
    if (digits.length > 0 && digits.length < 11) {
      return COLOR_TEXT_HINT;
    }
    if (digits.length === 11 && FormValidators.isPhoneFormatOk(digits) && !this.phoneAlreadyAdded(digits)) {
      return COLOR_STATUS_OK;
    }
    return COLOR_DANGER;
  }

  // 推送范围展示文案（联系人行与推送范围卡共用）
  private pushLevelLabel(levels: string): string {
    if (levels === PUSH_LEVEL_EMERGENCY_ONLY) {
      return '仅紧急事件';
    }
    if (levels === PUSH_LEVEL_HIGH_UP) {
      return '高危及以上';
    }
    return '全部预警';
  }

  private selectedRoleText(): string {
    if (this.newContactRoleIdx === CONTACT_ROLE_CUSTOM_IDX) {
      return this.newContactRole.trim();
    }
    if (this.newContactRoleIdx >= 0 && this.newContactRoleIdx < CONTACT_ROLE_OPTIONS.length) {
      return CONTACT_ROLE_OPTIONS[this.newContactRoleIdx];
    }
    return '';
  }

  private contactEditButtonText(): string {
    return this.isEditingContacts ? '完成' : '编辑';
  }

  private toggleContactEditing(): void {
    this.isEditingContacts = !this.isEditingContacts;
    // 进入编辑模式时收起添加表单，避免同屏双表单操作
    if (this.isEditingContacts) {
      this.isAddingContact = false;
    }
  }

  // 抽屉标题/按钮按模式分流：添加推送对象 vs 编辑推送对象（复用同一抽屉）
  private contactFormTitleText(): string {
    return this.editingContactPhone === '' ? '添加推送对象' : '编辑推送对象';
  }

  private contactFormButtonText(): string {
    return this.editingContactPhone === '' ? '确认添加' : '保存修改';
  }

  // 行内「编辑」入口：预填原值后复用底部抽屉（身份命中预设项选预设，否则走自定义回填）
  private openEditContact(contact: ContactPerson): void {
    this.editingContactPhone = contact.phoneNumber;
    this.newContactName = contact.contactName;
    this.newContactPhone = this.formatPhoneInput(contact.phoneNumber);
    this.newContactPushLevels = contact.pushLevels;
    this.newContactRoleIdx = this.roleIdxForEdit(contact.role);
    this.newContactRole = this.newContactRoleIdx === CONTACT_ROLE_CUSTOM_IDX ? contact.role : '';
    this.newContactError = '';
    this.isAddingContact = true;
  }

  private roleIdxForEdit(role: string): number {
    const idx = CONTACT_ROLE_OPTIONS.indexOf(role);
    return idx >= 0 ? idx : CONTACT_ROLE_CUSTOM_IDX;
  }

  private async submitContactForm(): Promise<void> {
    const name = this.newContactName.trim();
    const phone = this.phoneDigits();
    const role = this.selectedRoleText();
    if (name.length === 0) {
      this.newContactError = '请填写姓名';
      return;
    }
    if (this.newContactRoleIdx === CONTACT_ROLE_CUSTOM_IDX && role.length === 0) {
      this.newContactError = '请填写自定义身份';
      return;
    }
    if (phone.length < 11) {
      this.newContactError = '请填写完整的 11 位手机号';
      return;
    }
    if (!FormValidators.isPhoneFormatOk(phone)) {
      this.newContactError = '手机号格式不正确，请检查后重填';
      return;
    }
    if (this.phoneAlreadyAdded(phone)) {
      this.newContactError = '该手机号已是推送对象，请勿重复添加';
      return;
    }
    const finalRole = role.length > 0 ? role : '亲属';
    if (this.editingContactPhone === '') {
      const addError = await AppStore.addContact(name, finalRole, phone, this.newContactPushLevels);
      if (addError !== '') {
        this.newContactError = addError;
        return;
      }
    } else {
      // 编辑模式：改手机号不冲突（重复校验已排除自身），保存成功即关抽屉
      const editError = await AppStore.editContact(this.editingContactPhone, name, finalRole,
        phone, this.newContactPushLevels);
      if (editError !== '') {
        this.newContactError = editError;
        return;
      }
    }
    this.isAddingContact = false;
    this.resetAddContactForm();
  }

  private phoneAlreadyAdded(phone: string): boolean {
    for (let i = 0; i < AppStore.contacts.length; i++) {
      // 编辑模式排除自身：未改号时不算重复，改为他人已用号才提示冲突
      if (AppStore.contacts[i].phoneNumber === phone &&
        AppStore.contacts[i].phoneNumber !== this.editingContactPhone) {
        return true;
      }
    }
    return false;
  }

  private gatewayStatusText(): string {
    return AppStore.gatewayOnline ? '在线' : '离线';
  }

  // 云端链路左文案（原型「云端链路 · 开发板实时同步」）
  private cloudLinkLeftText(): string {
    if (!AppStore.cloudConfigured) {
      return '云端链路 · 此居所尚未接入开发板';
    }
    if (!AppStore.cloudOnline) {
      return '云端链路 · 等待开发板回传';
    }
    return '云端链路 · 开发板实时同步';
  }

  // 最近上报右文案（原型「最近上报 1 分钟前」）
  private gatewayLastReportText(): string {
    if (!AppStore.cloudConfigured || !AppStore.cloudOnline || !AppStore.cloudReportTimeAvailable) {
      return '最近上报 等待中';
    }
    return `最近上报 ${formatAgoText(AppStore.envUpdatedTime, AppStore.nowMs)}`;
  }

  private sensorDevices(): MonitorDevice[] {
    return AppStore.devices.filter((d: MonitorDevice): boolean => d.kind !== DeviceKind.GATEWAY);
  }

  // 设备连接状态来自后端真实上报与有效期判定。
  private isDeviceConnected(deviceItem: MonitorDevice): boolean {
    return deviceItem.online;
  }

  private connectedDeviceCount(): number {
    const list = this.sensorDevices();
    let count = 0;
    for (let i = 0; i < list.length; i++) {
      if (this.isDeviceConnected(list[i])) {
        count += 1;
      }
    }
    return count;
  }

  private deviceConnectText(deviceItem: MonitorDevice): string {
    if (!deviceItem.cloudBound) { return '未接入'; }
    // 离线优先显示“离线”，避免 freshness 抖动时在“在线/上报过期”之间闪烁。
    if (!deviceItem.online) { return '离线'; }
    if (deviceItem.freshness === 'STALE') { return '上报过期'; }
    return '在线';
  }

  private deviceConnectColor(deviceItem: MonitorDevice): string {
    return this.isDeviceConnected(deviceItem) ? COLOR_STATUS_OK : COLOR_TEXT_HINT;
  }

  private deviceConnectBg(deviceItem: MonitorDevice): string {
    return this.isDeviceConnected(deviceItem) ? CHIP_OK_GREEN : CHIP_GRAY;
  }

  // 卡外标题行右注（原型「8 台 · 在线 7」）
  private sensorCountText(): string {
    return `${this.sensorDevices().length.toString()} 台 · 在线 ${this.connectedDeviceCount().toString()}`;
  }

  // 设备行首行「名称 · 位置」（原型 d.name · d.loc）
  private deviceTitleText(deviceItem: MonitorDevice): string {
    return `${deviceItem.name} · ${deviceItem.roomName}`;
  }

  // 设备行次行实时摘要：未接入→提示、离线→等待上报、在线→实时状态
  private deviceLiveText(deviceItem: MonitorDevice): string {
    if (!deviceItem.cloudBound) {
      return '尚未接入真实数据';
    }
    if (!deviceItem.online) {
      return '等待上报';
    }
    return this.deviceStatusLineText(deviceItem);
  }

  // 已连接设备的实时数据行：传感器展示实时值/状态，门窗磁展示启闭状态
  private deviceStatusLineText(deviceItem: MonitorDevice): string {
    if (deviceItem.kind === DeviceKind.DOOR) {
      return deviceItem.openedState ? '门/窗开启中' : '门/窗已关闭';
    }
    if (deviceItem.kind === DeviceKind.SOS_BUTTON) {
      return `SOS：${AppStore.sosAvailable ? (AppStore.sosPressed ? '报警中' : '正常') : '等待开发板上报'}`;
    }
    return this.sensorRealtimeText(deviceItem);
  }

  private sensorRealtimeText(deviceItem: MonitorDevice): string {
    if (deviceItem.kind === DeviceKind.TEMP_HUMIDITY) {
      const temperature = AppStore.temperatureAvailable ? `${AppStore.temperature.toString()}℃` : '待上报';
      const humidity = AppStore.humidityAvailable ? `${AppStore.humidity.toString()}%` : '待上报';
      return `温度 ${temperature} · 湿度 ${humidity}`;
    }
    if (deviceItem.kind === DeviceKind.GAS) {
      return `易燃气体：${AppStore.gasAlarmAvailable ?
        (AppStore.gasAlarm ? '报警中' : '正常') : '等待开发板上报'}`;
    }
    if (deviceItem.kind === DeviceKind.SMOKE) {
      return `烟雾：${AppStore.smokeAlarmAvailable ?
        (AppStore.smokeAlarm ? '报警中' : '正常') : '等待开发板上报'}`;
    }
    if (deviceItem.kind === DeviceKind.PIR) {
      if (AppStore.motionStateAvailable) {
        return `人体活动：${AppStore.motionDetected ? '检测到' : '未检测到'}`;
      }
      if (AppStore.motionTimestampAvailable) {
        return `最近活动：${formatAgoText(AppStore.lastActivityTime, AppStore.nowMs)}`;
      }
      return '人体传感器：等待开发板上报';
    }
    return '';
  }

  // 次行实时摘要配色：报警态红/警示橙黄，常态次级灰绿（原型统一 secondary，报警强调保留）
  private deviceLiveColor(deviceItem: MonitorDevice): string {
    if (deviceItem.kind === DeviceKind.GAS && AppStore.gasAlarmAvailable && AppStore.gasAlarm) {
      return COLOR_DANGER;
    }
    if (deviceItem.kind === DeviceKind.SMOKE && AppStore.smokeAlarmAvailable && AppStore.smokeAlarm) {
      return COLOR_DANGER;
    }
    if (deviceItem.kind === DeviceKind.SOS_BUTTON && AppStore.sosAvailable && AppStore.sosPressed) {
      return COLOR_DANGER;
    }
    if (deviceItem.kind === DeviceKind.TEMP_HUMIDITY && AppStore.temperatureAvailable &&
      (AppStore.temperature > 32 || AppStore.temperature < 10)) {
      return COLOR_DANGER;
    }
    if (deviceItem.kind === DeviceKind.TEMP_HUMIDITY && AppStore.humidityAvailable &&
      (AppStore.humidity > 80 || AppStore.humidity < 30)) {
      return COLOR_WARNING;
    }
    if (deviceItem.kind === DeviceKind.DOOR && deviceItem.openedState) {
      return COLOR_WARNING;
    }
    return COLOR_TEXT_SUB;
  }

  // 手机号展示打码（原型「139****5678」）
  private maskPhoneText(phone: string): string {
    if (phone.length === 11) {
      return `${phone.substring(0, 3)}****${phone.substring(7)}`;
    }
    return phone;
  }
}
