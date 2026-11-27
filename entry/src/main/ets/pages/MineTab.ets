import { BusinessError } from '@kit.BasicServicesKit';
import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import { AccountSessionCache, RegisteredAccount } from '../model/AuthModels';
import {
  CHIP_GREEN,
  COLOR_BRAND_TINT,
  COLOR_DIVIDER,
  COLOR_ICON_BG,
  COLOR_MODAL_MASK,
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  FONT_AUX,
  FONT_BODY,
  FONT_CAPTION,
  FONT_HEADER,
  FONT_SUBHEAD,
  FONT_TITLE,
  PAGE_PADDING_H,
  RADIUS_LG,
  RADIUS_MD,
  RADIUS_PILL,
  TABBAR_OVERLAY_INSET
} from '../common/AppTheme';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import { CardShell, TabPageHeaderView } from '../components/MonitorWidgets';

/**
 * 我的页（方向 A 原型 MineScreenA）：
 * - 页头纯标题「我的」；
 * - 账号卡：54px 品牌浅底头像 + 姓名 18/500 + 身份胶囊（pillA 规格 14/500·radius999·2×10 内边距，
 *   后端角色色）+ 手机号展示态打码（138****2096，14 次级灰绿）；
 * - 设置卡（行式列表，行标签 16）：预警推送对象（右侧联系人名单摘要，管理入口在设备页）、
 *   切换账号（底部抽屉，抽屉内手机号同样打码）、退出登录（确认弹窗），行间实线分隔；
 * - 页脚落款「独居老人居家安全监测系统」（14 提示灰、居中、上距 22）。
 */
@ComponentV2
export struct MineTabView {
  @Param navStackValue: NavPathStack = new NavPathStack();
  @Local switchAccountVisible: boolean = false;

  build() {
    Stack() {
      Column() {
        this.HeaderBuilder()
        List() {
          ListItemGroup() {
            ListItem() {
              Column() {
                this.AccountCardBuilder()
                this.SettingsCardBuilder()
                Text('独居老人居家安全监测系统')
                  .fontSize(FONT_BODY)
                  .fontColor(COLOR_TEXT_HINT)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .margin({ top: 22 })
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

      if (this.switchAccountVisible) {
        this.SwitchAccountOverlayBuilder()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: topAvoidInset() + 8 })
  }

  @Builder
  HeaderBuilder() {
    Column({ space: 12 }) {
      TabPageHeaderView({ headerTitle: '我的' })
    }
    .width('100%')
    .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 4, bottom: 8 })
  }

  // 账号信息卡：54px 品牌浅底头像 + 姓名 18/500 + 身份胶囊 + 手机号
  @Builder
  AccountCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Row({ space: 14 }) {
        Column() {
          Text(this.accountAvatarText())
            .fontSize(FONT_HEADER)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
        }
        .width(54)
        .height(54)
        .borderRadius(RADIUS_PILL)
        .backgroundColor(COLOR_BRAND_TINT)
        .justifyContent(FlexAlign.Center)

        Column({ space: 6 }) {
          Row({ space: 8 }) {
            Text(AuthStore.currentUserName())
              .fontSize(FONT_SUBHEAD)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(AuthStore.currentRoleLabel())
              .fontSize(FONT_BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.roleBadgeColor())
              .backgroundColor(this.roleBadgeBg())
              .borderRadius(RADIUS_PILL)
              .padding({ left: 10, right: 10, top: 2, bottom: 2 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(this.accountPhoneText())
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
  }

  // 设置卡：编辑资料 / 预警推送对象（信息行）/ 切换账号 / 退出登录（行式列表 + 实线分隔）
  @Builder
  SettingsCardBuilder() {
    CardShell() {
      Column() {
        Row({ space: 8 }) {
          Text('编辑资料')
            .fontSize(FONT_TITLE)
            .fontColor(COLOR_TEXT_MAIN)
          Blank()
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(FONT_BODY)
            .fontColor([COLOR_TEXT_HINT])
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.openEditProfile();
        })

        Divider()
          .color(COLOR_DIVIDER)
          .strokeWidth(1)

        Row({ space: 8 }) {
          Text('预警推送对象')
            .fontSize(FONT_TITLE)
            .fontColor(COLOR_TEXT_MAIN)
          Blank()
          Text(this.pushTargetSummaryText())
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '55%' })
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .alignItems(VerticalAlign.Center)

        Divider()
          .color(COLOR_DIVIDER)
          .strokeWidth(1)

        Row({ space: 8 }) {
          Text('切换账号')
            .fontSize(FONT_TITLE)
            .fontColor(COLOR_TEXT_MAIN)
          Blank()
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(FONT_BODY)
            .fontColor([COLOR_TEXT_HINT])
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.switchAccountVisible = true;
        })

        Divider()
          .color(COLOR_DIVIDER)
          .strokeWidth(1)

        Row({ space: 8 }) {
          Text('退出登录')
            .fontSize(FONT_TITLE)
            .fontColor(COLOR_TEXT_MAIN)
          Blank()
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(FONT_BODY)
            .fontColor([COLOR_TEXT_HINT])
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.confirmLogout();
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  SwitchAccountOverlayBuilder() {
    Column() {
      Blank()
        .layoutWeight(1)
        .onClick(() => {
          this.switchAccountVisible = false;
        })
      Column({ space: 14 }) {
        Row() {
          Text('切换账号')
            .fontSize(FONT_HEADER)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT_MAIN)
          Blank()
          Text('取消')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .onClick(() => {
              this.switchAccountVisible = false;
            })
        }
        .width('100%')

        Text('免密账号点击即切，其他账号需重新登录')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')

        Column({ space: 8 }) {
          this.SwitchAccountRowBuilder(AuthStore.currentUserName(), AuthStore.currentRoleLabel(),
            AuthStore.currentUser === null ? '' : AuthStore.currentUser.phoneNumber, true, false)
          ForEach(AuthStore.savedLoginSessions(), (session: AccountSessionCache) => {
            this.SwitchAccountRowBuilder(session.userName.length > 0 ? session.userName : session.phoneNumber,
              session.roleLabel.length > 0 ? session.roleLabel : '上次登录', session.phoneNumber, false, true)
          }, (session: AccountSessionCache) => session.phoneNumber)
          ForEach(AuthStore.savedAccounts(), (account: RegisteredAccount) => {
            if (account.phoneNumber !== (AuthStore.currentUser === null ? '' : AuthStore.currentUser.phoneNumber) &&
              !AuthStore.hasLoginSession(account.phoneNumber)) {
              this.SwitchAccountRowBuilder(account.accountName, '已保存账号', account.phoneNumber, false, false)
            }
          }, (account: RegisteredAccount) => account.phoneNumber)
        }
        .width('100%')

        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(18)
            .fontColor([COLOR_PRIMARY])
          Text('使用其他账号登录')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_PRIMARY)
        }
        .width('100%')
        .height(48)
        .justifyContent(FlexAlign.Center)
        .border({ width: 1, color: COLOR_PRIMARY })
        .borderRadius(RADIUS_MD)
        .onClick(() => {
          this.openLoginForAccount('');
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

  // quick=true：本机免密会话（点击免密直登）；quick=false：注册账号（走密码登录页）
  @Builder
  SwitchAccountRowBuilder(name: string, role: string, phone: string, active: boolean, quick: boolean) {
    Row({ space: 12 }) {
      Column() {
        Text(name.length > 0 ? name.substring(0, 1) : '我')
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
      }
      .width(40)
      .height(40)
      .borderRadius(RADIUS_PILL)
      .backgroundColor(active ? COLOR_PRIMARY : CHIP_GREEN)
      .justifyContent(FlexAlign.Center)
      Column({ space: 3 }) {
        Text(name.length > 0 ? name : '当前账号')
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
        Text(phone.length > 0 ? `${role} · ${this.maskPhoneText(phone)}` : role)
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (active) {
        Text('当前')
          .fontSize(FONT_CAPTION)
          .fontColor(COLOR_PRIMARY)
      } else if (quick) {
        Text('免密')
          .fontSize(FONT_CAPTION)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(RADIUS_PILL)
          .backgroundColor(COLOR_BRAND_TINT)
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 10, right: 10 })
    .backgroundColor(active ? COLOR_ICON_BG : Color.White)
    .borderRadius(RADIUS_MD)
    .onClick(() => {
      if (active) {
        return;
      }
      if (quick) {
        this.quickSwitchAccount(phone);
      } else {
        this.openLoginForAccount(phone);
      }
    })
  }

  private accountAvatarText(): string {
    const name = AuthStore.currentUserName();
    if (name.length > 0) {
      return name.substring(0, 1);
    }
    return '我';
  }

  // 账号卡手机号：展示态打码（原型「138****2096」）
  private accountPhoneText(): string {
    const user = AuthStore.currentUser;
    if (user === null) {
      return '';
    }
    if (user.phoneNumber.length === 11) {
      return `${user.phoneNumber.substring(0, 3)}****${user.phoneNumber.substring(7)}`;
    }
    return user.phoneNumber;
  }

  private roleBadgeColor(): string {
    return AuthStore.currentRole().roleColor;
  }

  // 切换账号抽屉内手机号打码（与账号卡同规则）
  private maskPhoneText(phone: string): string {
    if (phone.length === 11) {
      return `${phone.substring(0, 3)}****${phone.substring(7)}`;
    }
    return phone;
  }

  private roleBadgeBg(): string {
    return AuthStore.currentRole().roleChipBg;
  }

  // 推送对象名单摘要（管理入口保留在设备页）
  private pushTargetSummaryText(): string {
    if (AppStore.contacts.length === 0) {
      return '未设置';
    }
    const names: string[] = [];
    for (let i = 0; i < AppStore.contacts.length; i++) {
      names.push(AppStore.contacts[i].contactName);
    }
    return names.join('、');
  }

  // 「使用其他账号登录」：走密码登录页；已登录场景保留当前登录态，登录页顶部可取消返回（不做登出）
  private openLoginForAccount(phone: string): void {
    this.switchAccountVisible = false;
    AuthStore.pendingLoginPhone = phone;
    this.navStackValue.pushDestination({ name: 'LoginPage' })
      .catch((err: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({ message: `页面打开失败：${err.message}` });
      });
  }

  // 免密切换（B）：停同步防 tick 竞态 → 用缓存会话免密直登 → 成功后重启同步（scope 变化自动重载新账号数据）
  private quickSwitchAccount(phone: string): void {
    this.switchAccountVisible = false;
    this.showToast('正在切换账号…', 1000);
    AppStore.stopBackendSync();
    AuthStore.switchAccount(phone).then((err: string) => {
      if (err !== '') {
        // 免密失败（未登录过/已过期/已失效/网络异常）：当前登录态未动，重启同步并提示；可再走密码登录
        AppStore.startBackendSync();
        this.showToast(err, 2000);
        return;
      }
      AppStore.applyLoginUser(AuthStore.currentUserName(), AuthStore.currentRoleLabel());
      AppStore.startBackendSync();
      this.showToast(`已切换到 ${AuthStore.currentUserName()}（${AuthStore.currentRoleLabel()}）`, 2000);
    }).catch((err: BusinessError) => {
      AppStore.startBackendSync();
      this.showToast(`切换账号异常：${err.message}`, 2000);
    });
  }

  private showToast(message: string, duration: number): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: duration });
    } catch (err) {
      // toast 失败不阻断切换/登录流程
    }
  }

  // 编辑资料（A）：我的资料 + 老人档案与家庭住址（亲属/监护人可改）
  private openEditProfile(): void {
    this.navStackValue.pushDestination({ name: 'EditProfile' })
      .catch((err: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({ message: `页面打开失败：${err.message}` });
      });
  }

  private confirmLogout(): void {
    this.getUIContext().showAlertDialog({
      message: `确认退出当前账号（${AuthStore.currentUserName()} · ${AuthStore.currentRoleLabel()}）？退出后需重新登录才能继续查看监测数据。`,
      buttons: [
        {
          value: '取消',
          action: () => {
          }
        },
        {
          value: '确认退出',
          action: () => {
            this.performLogout();
          }
        }
      ]
    });
  }

  private performLogout(): void {
    AppStore.stopBackendSync();
    AuthStore.logout();
    this.navStackValue.pushDestination({ name: 'LoginPage' })
      .catch((err: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({ message: `退出登录异常：${err.message}` });
      });
  }
}
