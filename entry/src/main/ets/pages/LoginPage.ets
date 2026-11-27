import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import {
  AuthAccount,
  DEMO_ACCOUNTS,
  findRoleDefinition
} from '../model/AuthModels';
import {
  CARD_PADDING,
  CHIP_BLUE,
  CHIP_RED,
  COLOR_CARD_BG,
  COLOR_DANGER,
  COLOR_DIVIDER,
  COLOR_ICON_BG,
  COLOR_MODAL_MASK,
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  FONT_AUX,
  FONT_BODY,
  FONT_CAPTION,
  FONT_HEADER,
  FONT_TITLE,
  PAGE_BG_FALLBACK,
  PAGE_GRADIENT,
  PAGE_PADDING_H,
  RADIUS_CARD,
  RADIUS_LG,
  RADIUS_MD,
  RADIUS_PILL
} from '../common/AppTheme';
import { AuthLimits, AuthMessages, FormValidators } from '../common/FormValidators';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import { CardShell, SectionHeaderView } from '../components/MonitorWidgets';
import { BrandLogo } from '../components/BrandLogo';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'LoginPage';
const LOGIN_SIMULATE_DELAY_MS: number = 600;

/**
 * 登录页（NavDestination 路由页，沿用 router_map + onReady 模式）：
 * - 布局分层：Logo 区置顶 / 表单区视觉居中 / 其他登录方式 + 注册入口贴底；不足一屏时 Blank 弹性分配，超屏可滚动
 * - 手机号直登：身份组由手机号绑定关系自动判定（注册时写入），页面不再选择角色
 * - 品牌标识：Path 矢量盾牌+房屋 Logo（BrandLogo 组件，双页共用）；长按标识 3s 唤出隐藏演示账号面板
 * - 体验细节：手机号 200ms 防抖即时校验、登录失败内联错误横幅 + “重新登录”快捷操作、忘记密码 mock 重置流程
 * - 交互反馈：输入框聚焦描边、按钮按压缩放反馈、页面淡入上移转场、登录中 loading 转圈并禁点
 * - 安全：密码框聚焦开启窗口防截屏（隐私模式），失焦恢复；会话 7 天过期；密码密文比对
 * - 无障碍：关键控件 accessibilityText 标注，标题/文案 maxFontScale 限幅防大字号乱版
 * - 未登录时拦截系统返回键（浮层打开时优先关闭浮层），登录成功后 pop 返回主框架
 */
@ComponentV2
export struct LoginPage {
  navStack: NavPathStack = new NavPathStack();
  @Local phoneValue: string = '';
  @Local pwdValue: string = '';
  @Local pwdVisible: boolean = false;
  @Local loginBusy: boolean = false;
  // 手机号防抖校验提示（红字，输入停顿 200ms 后刷新）
  @Local phoneHint: string = '';
  // 登录失败内联横幅文案（空串 = 不显示），右侧提供“重新登录”快捷操作
  @Local loginError: string = '';
  // 当前聚焦字段：'' | 'phone' | 'pwd'，用于聚焦描边
  @Local focusedField: string = '';
  // 登录按钮按压反馈（按下缩放至 0.97）
  @Local loginPressed: boolean = false;
  // 自定义转场状态：进场淡入 + 上移 24vp
  @Local pageOpacity: number = 1;
  @Local pageOffsetY: number = 0;
  // 隐藏演示账号面板 / 忘记密码重置面板（页内模态浮层）
  @Local demoPanelVisible: boolean = false;
  @Local resetPanelVisible: boolean = false;
  // 忘记密码面板状态
  @Local resetPhoneValue: string = '';
  @Local resetSmsValue: string = '';
  @Local resetMockCode: string = '';
  @Local resetPwdValue: string = '';
  @Local resetPhoneError: string = '';
  @Local resetSmsError: string = '';
  @Local resetPwdError: string = '';
  @Local resetCountdown: number = 0;
  @Local resetBusy: boolean = false;
  private resetTargetPhone: string = '';
  private resetCountdownTimerId: number = -1;
  private phoneDebounceTimerId: number = -1;
  // 自动登录兜底每页实例只静默尝试一次（冷启动后端未就绪时进入本页的场景）
  private silentRestoreDone: boolean = false;

  build() {
    NavDestination() {
      Stack() {
        Scroll() {
          Column() {
            Column() {
              if (AuthStore.isLoggedIn()) {
                // 「添加账号」场景（已登录态进入本页）：顶部右侧提供取消入口，直接返回上一页
                Row() {
                  Blank()
                  Text('取消')
                    .fontSize(FONT_BODY)
                    .fontColor(COLOR_TEXT_HINT)
                    .padding({ left: 12, right: 4, top: 4, bottom: 4 })
                    .accessibilityText('取消登录，返回上一页')
                    .onClick(() => {
                      this.cancelLogin();
                    })
                }
                .width('100%')
                .margin({ bottom: 4 })
              }
              this.LogoBuilder()
              Blank()
                .layoutWeight(1)
              this.FormSectionBuilder()
              Blank()
                .layoutWeight(1)
              this.MoreLoginBuilder()
              Row({ space: 4 }) {
                Text('还没有账号？')
                  .fontSize(FONT_AUX)
                  .fontColor(COLOR_TEXT_HINT)
                  .maxFontScale(1.4)
                Text('立即注册')
                  .fontSize(FONT_AUX)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_PRIMARY)
                  .maxFontScale(1.4)
                  .onClick(() => {
                    this.openRegister();
                  })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .margin({ bottom: 12 })
              Text('登录即代表同意《用户协议》与《隐私政策》')
                .fontSize(FONT_CAPTION)
                .fontColor(COLOR_TEXT_HINT)
                .textAlign(TextAlign.Center)
                .width('100%')
                .maxFontScale(1.4)
            }
            .width('100%')
            .constraintSize({ minHeight: '100%', maxWidth: AuthLimits.FORM_MAX_WIDTH })
            .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: topAvoidInset() + 24, bottom: bottomAvoidInset() + 24 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
        .opacity(this.pageOpacity)
        .translate({ y: this.pageOffsetY })

        if (this.resetPanelVisible) {
          this.ResetPanelOverlayBuilder()
        }
        if (this.demoPanelVisible) {
          this.DemoPanelOverlayBuilder()
        }
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor(PAGE_BG_FALLBACK)
    .linearGradient(PAGE_GRADIENT)
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
    })
    .onShown(() => {
      this.consumePendingPhone();
      this.trySilentRestore();
    })
    .onBackPressed(() => {
      // 浮层打开时返回键优先关闭浮层；未登录时拦截返回，避免绕过登录直达监测数据
      if (this.resetPanelVisible || this.demoPanelVisible) {
        this.resetPanelVisible = false;
        this.demoPanelVisible = false;
        return true;
      }
      return !AuthStore.isLoggedIn();
    })
    .customTransition((operation: NavigationOperation, isEnter: boolean): Array<NavDestinationTransition> => {
      if (isEnter) {
        this.pageOpacity = 0;
        this.pageOffsetY = 24;
        return [{
          event: (): void => {
            this.pageOpacity = 1;
            this.pageOffsetY = 0;
          },
          duration: 360,
          curve: Curve.EaseOut
        }];
      }
      return [{
        event: (): void => {
          this.pageOpacity = 0;
        },
        duration: 300,
        curve: Curve.EaseIn
      }];
    })
  }

  // 品牌标识：矢量盾牌+房屋 Logo（长按 3s 唤出隐藏演示账号面板）+ 应用名 + 标语
  @Builder
  LogoBuilder() {
    Column({ space: 14 }) {
      BrandLogo({ badgeSize: 88, logoDescription: '独居老人居家安全监测系统品牌标识' })
        .gesture(LongPressGesture({ repeat: false, duration: 3000 })
          .onAction(() => {
            hilog.info(LOG_DOMAIN, LOG_TAG, 'logo long press detected, open demo panel');
            this.demoPanelVisible = DEMO_ACCOUNTS.length > 0;
          }))

      Column({ space: 6 }) {
        Text('独居老人居家安全监测系统')
          .fontSize(FONT_HEADER)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_MAIN)
          .maxFontScale(1.3)
        Text('多角色实时守护 · 让安全始终在线')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .maxFontScale(1.3)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .margin({ bottom: 20 })
  }

  // 账号表单：手机号（防抖即时校验）+ 密码（聚焦防截屏）+ 忘记密码入口 + 失败横幅 + 登录按钮
  @Builder
  FormSectionBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.person'), sectionTitle: '账号登录' })

        Column({ space: 6 }) {
          TextInput({ text: this.phoneValue, placeholder: '请输入手机号' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder(this.phoneHint !== '', this.focusedField === 'phone') })
            .padding({ left: 16, right: 16 })
            .type(InputType.Normal)
            .maxLength(AuthLimits.PHONE_LENGTH)
            .accessibilityText('登录账号输入框')
            .onChange((textValue: string) => {
              this.onPhoneChanged(textValue);
            })
            .onFocus(() => {
              this.focusedField = 'phone';
            })
            .onBlur(() => {
              this.clearFieldFocus('phone');
            })
          if (this.phoneHint !== '') {
            Text(this.phoneHint)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Row({ space: 10 }) {
            TextInput({ text: this.pwdValue, placeholder: '请输入登录密码' })
              .layoutWeight(1)
              .height(48)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .border({ width: 1, color: this.fieldBorder(false, this.focusedField === 'pwd') })
              .padding({ left: 16, right: 16 })
              .type(this.pwdInputType())
              .showPasswordIcon(false)
              .id('loginPwdInput')
              .accessibilityText('登录密码输入框')
              .onChange((textValue: string) => {
                this.onPwdChanged(textValue);
              })
              .onFocus(() => {
                this.focusedField = 'pwd';
                this.setPrivacyMode(true);
              })
              .onBlur(() => {
                this.clearFieldFocus('pwd');
                this.setPrivacyMode(false);
              })
            Column() {
              SymbolGlyph(this.pwdEyeIcon())
                .fontSize(FONT_HEADER)
                .fontColor([this.pwdEyeColor()])
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .accessibilityText(this.pwdVisible ? '隐藏密码' : '显示密码')
            .onClick(() => {
              this.pwdVisible = !this.pwdVisible;
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row() {
            Text('忘记密码？')
              .fontSize(FONT_AUX)
              .fontColor(COLOR_PRIMARY)
              .maxFontScale(1.4)
              .onClick(() => {
                this.openResetPanel();
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        if (this.loginError !== '') {
          Row({ space: 10 }) {
            Text(this.loginError)
              .layoutWeight(1)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .maxFontScale(1.4)
            Text('重新登录')
              .fontSize(FONT_AUX)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_PRIMARY)
              .maxFontScale(1.4)
              .onClick(() => {
                this.retryLogin();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .borderRadius(RADIUS_MD)
          .backgroundColor(CHIP_RED)
        }

        Button() {
          Row({ space: 8 }) {
            if (this.loginBusy) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(Color.White)
            }
            Text(this.loginBtnText())
              .fontSize(FONT_TITLE)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .maxFontScale(1.3)
          }
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height(48)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(COLOR_PRIMARY)
        .opacity(this.loginBtnOpacity())
        .enabled(!this.loginBusy)
        .scale({ x: this.loginPressed ? 0.97 : 1, y: this.loginPressed ? 0.97 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .onTouch((event: TouchEvent) => {
          this.handleLoginTouch(event);
        })
        .accessibilityText(this.loginBusy ? '正在登录' : '登录并开始实时监测')
        .onClick(() => {
          this.doLogin();
        })
        .margin({ top: 4 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 更多登录方式（占位入口）：生物识别/短信验证码登录/一键登录/第三方登录，统一提示功能开发中
  @Builder
  MoreLoginBuilder() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Row()
          .layoutWeight(1)
          .height(1)
          .backgroundColor(COLOR_DIVIDER)
        Text('其他登录方式')
          .fontSize(11)
          .fontColor(COLOR_TEXT_HINT)
          .maxFontScale(1.3)
        Row()
          .layoutWeight(1)
          .height(1)
          .backgroundColor(COLOR_DIVIDER)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 20 }) {
        this.MoreLoginEntryBuilder($r('sys.symbol.lock_shield'), '生物识别')
        this.MoreLoginEntryBuilder($r('sys.symbol.message'), '短信验证码登录')
        this.MoreLoginEntryBuilder($r('sys.symbol.bolt'), '一键登录')
        this.MoreLoginEntryBuilder($r('sys.symbol.link'), '第三方登录')
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .margin({ bottom: 4 })
  }

  @Builder
  MoreLoginEntryBuilder(entryIcon: Resource, entryLabel: string) {
    Column({ space: 6 }) {
      Column() {
        SymbolGlyph(entryIcon)
          .fontSize(22)
          .fontColor([COLOR_PRIMARY])
      }
      .width(48)
      .height(48)
      .borderRadius(RADIUS_CARD)
      .backgroundColor(COLOR_ICON_BG)
      .justifyContent(FlexAlign.Center)

      Text(entryLabel)
        .fontSize(11)
        .fontColor(COLOR_TEXT_HINT)
        .maxFontScale(1.3)
    }
    .alignItems(HorizontalAlign.Center)
    .accessibilityText(`${entryLabel}（功能开发中）`)
    .onClick(() => {
      this.showToast(`${entryLabel}功能开发中，敬请期待`);
    })
  }

  // 隐藏演示账号面板（页内模态浮层）：长按 Logo 3s 唤出，点按账号自动填入
  @Builder
  DemoPanelOverlayBuilder() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(COLOR_MODAL_MASK)
        .onClick(() => {
          hilog.info(LOG_DOMAIN, LOG_TAG, 'demo panel mask clicked, close panel');
          this.demoPanelVisible = false;
        })

      Column({ space: 12 }) {
        Text('演示账号')
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_MAIN)
          .maxFontScale(1.3)
        Text('请使用后端管理员分配的账号，点按账号即可自动填入')
          .fontSize(11)
          .fontColor(COLOR_TEXT_HINT)
          .maxFontScale(1.3)

        ForEach(DEMO_ACCOUNTS, (acctItem: AuthAccount) => {
          Row({ space: 12 }) {
            Column() {
              Text(this.accountAvatarText(acctItem))
                .fontSize(FONT_BODY)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.accountRoleColor(acctItem))
            }
            .width(36)
            .height(36)
            .borderRadius(RADIUS_PILL)
            .backgroundColor(this.accountRoleBg(acctItem))
            .justifyContent(FlexAlign.Center)

            Column({ space: 2 }) {
              Text(`${acctItem.userName} · ${this.accountRoleLabel(acctItem)}`)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT_MAIN)
                .maxFontScale(1.3)
              Text(acctItem.phoneNumber)
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_HINT)
                .maxFontScale(1.3)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Text('填入')
              .fontSize(FONT_AUX)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_PRIMARY)
              .backgroundColor(CHIP_BLUE)
              .borderRadius(RADIUS_MD)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ top: 8, bottom: 8, left: 10, right: 10 })
          .borderRadius(RADIUS_MD)
          .backgroundColor(COLOR_ICON_BG)
          .accessibilityText(`演示账号 ${acctItem.userName} ${this.accountRoleLabel(acctItem)}，点按自动填入`)
          .onClick(() => {
            this.applyDemoAccount(acctItem);
          })
        }, (acctItem: AuthAccount) => acctItem.phoneNumber)
      }
      .width('86%')
      .constraintSize({ maxHeight: '72%' })
      .backgroundColor(COLOR_CARD_BG)
      .borderRadius(RADIUS_CARD)
      .padding(CARD_PADDING)
    }
    .width('100%')
    .height('100%')
  }

  // 忘记密码面板（页内模态浮层）：手机号 + mock 验证码（60s 倒计时）+ 新密码，演示直显验证码
  @Builder
  ResetPanelOverlayBuilder() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(COLOR_MODAL_MASK)
        .onClick(() => {
          this.closeResetPanel();
        })

      Column({ space: 14 }) {
        Text('找回密码')
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_MAIN)
          .maxFontScale(1.3)
        Text('输入注册手机号获取验证码，验证后设置新密码')
          .fontSize(11)
          .fontColor(COLOR_TEXT_HINT)
          .maxFontScale(1.3)

        Column({ space: 6 }) {
          TextInput({ text: this.resetPhoneValue, placeholder: '请输入注册手机号' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder(this.resetPhoneError !== '', false) })
            .padding({ left: 16, right: 16 })
            .type(InputType.PhoneNumber)
            .maxLength(AuthLimits.PHONE_LENGTH)
            .accessibilityText('找回密码，手机号输入框')
            .onChange((textValue: string) => {
              this.resetPhoneValue = textValue.replace(/\D/g, '');
              this.resetPhoneError = '';
            })
          if (this.resetPhoneError !== '') {
            Text(this.resetPhoneError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Row({ space: 10 }) {
            TextInput({ text: this.resetSmsValue, placeholder: '请输入 6 位数字验证码' })
              .layoutWeight(1)
              .height(48)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .border({ width: 1, color: this.fieldBorder(this.resetSmsError !== '', false) })
              .padding({ left: 16, right: 16 })
              .type(InputType.Number)
              .maxLength(AuthLimits.SMS_CODE_LENGTH)
              .accessibilityText('找回密码，验证码输入框')
              .onChange((textValue: string) => {
                this.resetSmsValue = textValue.replace(/\D/g, '');
                this.resetSmsError = '';
              })
            Button(this.resetSmsBtnText())
              .height(48)
              .fontSize(FONT_AUX)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.resetSmsBtnFontColor())
              .backgroundColor(this.resetSmsBtnBgColor())
              .borderRadius(RADIUS_LG)
              .padding({ left: 14, right: 14 })
              .enabled(this.resetCountdown === 0)
              .accessibilityText('获取验证码')
              .onClick(() => {
                this.requestResetSms();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          if (this.resetMockCode !== '') {
            Text(`本地模拟验证码：${this.resetMockCode}`)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_PRIMARY)
              .width('100%')
          }
          if (this.resetSmsError !== '') {
            Text(this.resetSmsError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          TextInput({ text: this.resetPwdValue, placeholder: '设置新密码（至少 6 位）' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder(this.resetPwdError !== '', false) })
            .padding({ left: 16, right: 16 })
            .type(InputType.Password)
            .accessibilityText('找回密码，新密码输入框')
            .onChange((textValue: string) => {
              this.resetPwdValue = textValue;
              this.resetPwdError = '';
            })
          if (this.resetPwdError !== '') {
            Text(this.resetPwdError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Button(this.resetBusy ? '正在重置…' : '确认重置')
          .width('100%')
          .height(46)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .borderRadius(RADIUS_CARD)
          .backgroundColor(COLOR_PRIMARY)
          .fontColor(Color.White)
          .opacity(this.resetBusy ? 0.6 : 1)
          .enabled(!this.resetBusy)
          .accessibilityText('确认重置密码')
          .onClick(() => {
            this.submitReset();
          })

        Text('演示环境：验证码为 mock 生成，点击按钮后直接提示')
          .fontSize(FONT_CAPTION)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')
          .textAlign(TextAlign.Center)
          .maxFontScale(1.4)
      }
      .width('86%')
      .constraintSize({ maxHeight: '80%' })
      .backgroundColor(COLOR_CARD_BG)
      .borderRadius(RADIUS_CARD)
      .padding(CARD_PADDING)
    }
    .width('100%')
    .height('100%')
  }

  aboutToDisappear(): void {
    this.stopResetCountdown();
    if (this.phoneDebounceTimerId >= 0) {
      clearTimeout(this.phoneDebounceTimerId);
      this.phoneDebounceTimerId = -1;
    }
    this.setPrivacyMode(false);
  }

  // —— 交互与流程 ——

  // 注册成功返回后回填手机号并聚焦密码框（第一类体验要求）
  private consumePendingPhone(): void {
    if (AuthStore.pendingLoginPhone.length === 0) {
      return;
    }
    this.phoneValue = AuthStore.pendingLoginPhone;
    AuthStore.pendingLoginPhone = '';
    this.pwdValue = '';
    this.loginError = '';
    this.phoneHint = '';
    setTimeout(() => {
      this.focusPwdInput();
    }, 150);
  }

  // 「添加账号」取消：已登录态进入本页时直接返回上一页（登录态不受影响）
  private cancelLogin(): void {
    this.navStack.pop();
  }

  /**
   * 自动登录兜底（D）：冷启动时后端未就绪导致 init 未能恢复会话（token 已保留），
   * 进入登录页后再静默尝试一次免密找回；成功则同步监测层并 pop 回主框架。
   * 已登录的「添加账号」场景跳过（用户明确要登录其他账号）；每页实例仅尝试一次。
   */
  private trySilentRestore(): void {
    if (this.silentRestoreDone || AuthStore.isLoggedIn()) {
      return;
    }
    this.silentRestoreDone = true;
    AuthStore.tryRestoreSession().then((err: string) => {
      if (err !== '') {
        hilog.info(LOG_DOMAIN, LOG_TAG, 'silent restore unavailable: %{public}s', err);
        return;
      }
      AppStore.applyLoginUser(AuthStore.currentUserName(), AuthStore.currentRoleLabel());
      AppStore.startBackendSync();
      this.showToast(`已自动登录，${AuthStore.currentUserName()}`);
      this.navStack.pop();
    }).catch((err: BusinessError) => {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'silent restore failed: %{public}s', JSON.stringify(err));
    });
  }

  private onPhoneChanged(textValue: string): void {
    // admin 演示账号唯一豁免手机号规则：含字母的输入原样保留（转小写），其余仍过滤为纯数字
    if (/[a-zA-Z]/.test(textValue)) {
      this.phoneValue = textValue.trim().toLowerCase();
    } else {
      this.phoneValue = textValue.replace(/\D/g, '');
    }
    this.loginError = '';
    if (this.phoneDebounceTimerId >= 0) {
      clearTimeout(this.phoneDebounceTimerId);
    }
    // 防抖 200ms 后即时校验：空串静默，格式错误红字提示
    this.phoneDebounceTimerId = setTimeout(() => {
      this.phoneDebounceTimerId = -1;
      this.refreshPhoneHint();
    }, AuthLimits.PHONE_DEBOUNCE_MS);
  }

  private refreshPhoneHint(): void {
    if (this.phoneValue.length === 0) {
      this.phoneHint = '';
      return;
    }
    this.phoneHint = FormValidators.isPhoneFormatOk(this.phoneValue) ||
      FormValidators.isAdminLogin(this.phoneValue) ? '' : AuthMessages.PHONE_FORMAT_ERROR;
  }

  private onPwdChanged(textValue: string): void {
    this.pwdValue = textValue;
    this.loginError = '';
  }

  private clearFieldFocus(field: string): void {
    if (this.focusedField === field) {
      this.focusedField = '';
    }
  }

  private focusPwdInput(): void {
    try {
      this.getUIContext().getFocusController().requestFocus('loginPwdInput');
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'request pwd focus failed: %{public}s', JSON.stringify(err));
    }
  }

  // 密码框聚焦时开启窗口隐私模式（防截屏/录屏），失焦恢复；权限缺失或失败静默降级
  private setPrivacyMode(enabled: boolean): void {
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext === undefined) {
        return;
      }
      window.getLastWindow(hostContext).then((win: window.Window) => {
        return win.setWindowPrivacyMode(enabled);
      }).catch((err: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'set privacy mode failed: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'get last window failed: %{public}s', JSON.stringify(err));
    }
  }

  private openRegister(): void {
    this.navStack.pushDestination({ name: 'RegisterPage' })
      .catch((err: BusinessError) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, 'push register page failed: %{public}s', JSON.stringify(err));
      });
  }

  private applyDemoAccount(acctItem: AuthAccount): void {
    this.phoneValue = acctItem.phoneNumber;
    this.pwdValue = acctItem.password;
    this.phoneHint = '';
    this.loginError = '';
    this.demoPanelVisible = false;
  }

  private openResetPanel(): void {
    this.resetPanelVisible = true;
    this.loginError = '';
  }

  private closeResetPanel(): void {
    this.resetPanelVisible = false;
    this.stopResetCountdown();
    this.resetTargetPhone = '';
    this.resetPhoneValue = '';
    this.resetSmsValue = '';
    this.resetMockCode = '';
    this.resetPwdValue = '';
    this.resetPhoneError = '';
    this.resetSmsError = '';
    this.resetPwdError = '';
  }

  private async requestResetSms(): Promise<void> {
    if (this.resetCountdown > 0) {
      return;
    }
    const err = await AuthStore.requestResetCode(this.resetPhoneValue);
    this.resetPhoneError = err;
    if (err !== '') {
      return;
    }
    this.resetTargetPhone = this.resetPhoneValue.trim();
    this.resetSmsValue = '';
    this.resetMockCode = '';
    this.resetSmsError = '';
    this.resetPwdError = '';
    const code = AuthStore.takeResetCode(this.resetTargetPhone);
    this.resetMockCode = code;
    this.showToast(`验证码已发送（演示直显：${code}）`);
    this.resetCountdown = AuthLimits.SMS_COUNTDOWN_SECONDS;
    this.resetCountdownTimerId = setInterval(() => {
      this.resetCountdown -= 1;
      if (this.resetCountdown <= 0) {
        this.resetCountdown = 0;
        this.stopResetCountdown();
      }
    }, 1000);
  }

  private stopResetCountdown(): void {
    if (this.resetCountdownTimerId >= 0) {
      clearInterval(this.resetCountdownTimerId);
      this.resetCountdownTimerId = -1;
    }
    this.resetCountdown = 0;
  }

  private submitReset(): void {
    if (this.resetBusy) {
      return;
    }
    if (this.resetTargetPhone.length === 0) {
      this.resetPhoneError = '请先获取验证码';
      return;
    }
    if (this.resetSmsValue.length === 0) {
      this.resetSmsError = '请输入验证码';
      return;
    }
    if (this.resetPwdValue.length === 0) {
      this.resetPwdError = AuthMessages.PWD_EMPTY;
      return;
    }
    this.resetBusy = true;
    setTimeout(async () => {
      const err = await AuthStore.resetPassword(this.resetTargetPhone, this.resetSmsValue, this.resetPwdValue);
      this.resetBusy = false;
      if (err !== '') {
        if (err.indexOf('验证码') >= 0) {
          this.resetSmsError = err;
        } else {
          this.resetPwdError = err;
        }
        return;
      }
      this.showToast(AuthMessages.RESET_PWD_OK);
      this.phoneValue = this.resetTargetPhone;
      this.pwdValue = '';
      this.loginError = '';
      this.closeResetPanel();
      setTimeout(() => {
        this.focusPwdInput();
      }, 150);
    }, 400);
  }

  private doLogin(): void {
    if (this.loginBusy) {
      return;
    }
    if (!FormValidators.isPhoneFormatOk(this.phoneValue) && !FormValidators.isAdminLogin(this.phoneValue)) {
      this.phoneHint = AuthMessages.PHONE_EMPTY;
      this.showToast(AuthMessages.PHONE_EMPTY);
      return;
    }
    if (this.pwdValue.length === 0) {
      this.showToast(AuthMessages.PWD_EMPTY);
      return;
    }
    this.loginBusy = true;
    // 后端登录校验（保留原 loading 态与 600ms 最短展示时长）
    setTimeout(async () => {
      const loginErr = await AuthStore.login(this.phoneValue.trim(), this.pwdValue);
      this.loginBusy = false;
      if (loginErr !== '') {
        // 失败以内联横幅呈现（含剩余机会/锁定提示），并提供“重新登录”快捷操作
        this.loginError = loginErr;
        return;
      }
      // 登录成功：同步当前用户到监测数据层（处置人/发帖人署名），并启动后端数据同步
      AppStore.applyLoginUser(AuthStore.currentUserName(), AuthStore.currentRoleLabel());
      AppStore.startBackendSync();
      this.showToast(`欢迎回来，${AuthStore.currentUserName()}（${AuthStore.currentRoleLabel()}）`);
      this.navStack.pop();
    }, LOGIN_SIMULATE_DELAY_MS);
  }

  // “重新登录”快捷操作：清空密码并聚焦密码框，引导直接重试
  private retryLogin(): void {
    this.pwdValue = '';
    this.loginError = '';
    setTimeout(() => {
      this.focusPwdInput();
    }, 100);
  }

  private handleLoginTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.loginPressed = true;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.loginPressed = false;
    }
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'show toast failed: %{public}s', JSON.stringify(err));
    }
  }

  // —— 样式与文案 ——

  // 字段描边：错误红优先，其次聚焦品牌蓝，常态透明
  private fieldBorder(hasError: boolean, focused: boolean): ResourceColor {
    if (hasError) {
      return COLOR_DANGER;
    }
    if (focused) {
      return COLOR_PRIMARY;
    }
    return Color.Transparent;
  }

  private pwdInputType(): InputType {
    return this.pwdVisible ? InputType.Normal : InputType.Password;
  }

  // 密文态显示 eye（点击查看），明文态显示 eye_slash（点击隐藏）
  private pwdEyeIcon(): Resource {
    return this.pwdVisible ? $r('sys.symbol.eye_slash') : $r('sys.symbol.eye');
  }

  private pwdEyeColor(): string {
    return this.pwdVisible ? COLOR_PRIMARY : COLOR_TEXT_HINT;
  }

  private loginBtnText(): string {
    return this.loginBusy ? '正在登录…' : '登录并开始实时监测';
  }

  private loginBtnOpacity(): number {
    return this.loginBusy ? 0.6 : 1;
  }

  private resetSmsBtnText(): string {
    return this.resetCountdown > 0 ? `${this.resetCountdown}s 后重发` : '获取验证码';
  }

  private resetSmsBtnBgColor(): string {
    return this.resetCountdown > 0 ? COLOR_ICON_BG : CHIP_BLUE;
  }

  private resetSmsBtnFontColor(): string {
    return this.resetCountdown > 0 ? COLOR_TEXT_HINT : COLOR_PRIMARY;
  }

  private accountAvatarText(acctItem: AuthAccount): string {
    if (acctItem.userName.length > 0) {
      return acctItem.userName.substring(0, 1);
    }
    return '客';
  }

  private accountRoleLabel(acctItem: AuthAccount): string {
    return findRoleDefinition(acctItem.roleCode).roleLabel;
  }

  private accountRoleColor(acctItem: AuthAccount): string {
    return findRoleDefinition(acctItem.roleCode).roleColor;
  }

  private accountRoleBg(acctItem: AuthAccount): string {
    return findRoleDefinition(acctItem.roleCode).roleChipBg;
  }
}

@Builder
export function LoginPageBuilder(): void {
  LoginPage()
}
