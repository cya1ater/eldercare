import { hilog } from '@kit.PerformanceAnalysisKit';
import { AuthStore } from '../service/AuthStore';
import {
  RegisteredAccount,
  RoleDefinition,
  RoleKind,
  ROLE_DEFINITIONS,
  findRoleDefinition
} from '../model/AuthModels';
import {
  CHIP_BLUE,
  CHIP_GRAY,
  COLOR_DANGER,
  COLOR_ICON_BG,
  COLOR_PRIMARY,
  COLOR_STRENGTH_STRONG,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  COLOR_WARNING,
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
  RADIUS_XS
} from '../common/AppTheme';
import { AuthLimits, AuthMessages, FormValidators, PasswordStrengthLevel } from '../common/FormValidators';
import { bottomAvoidInset } from '../common/SafeAreaKit';
import { CardShell, PageHeaderView, SectionHeaderView } from '../components/MonitorWidgets';
import { BrandLogo } from '../components/BrandLogo';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'RegisterPage';
const REGISTER_SIMULATE_DELAY_MS: number = 600;

/**
 * 注册页（NavDestination 路由页，router_map + onReady 模式，由登录页“立即注册”拉起）：
 * - 表单：账户名/真实姓名/被监护人姓名/与老人的关系/身份组/手机号/验证码/密码/确认密码，整体校验 + 字段下逐项错误提示
 * - 身份组下拉数据源取自 ROLE_DEFINITIONS（AuthModels 定义文件，不硬编码）；与老人的关系为自由文本（限汉字与中文标点）
 * - 验证码：mock 生成 6 位数字并 console.log 输出（演示同时 Toast 直显），按钮 60s 倒计时置灰，提交时比对
 * - 密码强度指示：三段式进度条 + 弱/中/强 标签（弱红/中黄/强绿），随输入实时刷新
 * - 交互反馈：输入框聚焦描边、提交按钮按压缩放反馈、页面淡入上移转场、提交中 loading 转圈并禁点
 * - 视觉统一：品牌区与登录页共用 BrandLogo 矢量标识（无渐变头卡）；校验规则/常量/文案集中于 FormValidators（第六类代码质量要求）
 * - 注册成功：写入 AuthStore（本机 Preferences 持久化，密码密文存储）→ 回填登录页手机号并聚焦密码框 → pop 返回
 */
@ComponentV2
export struct RegisterPage {
  navStack: NavPathStack = new NavPathStack();

  // 表单字段（V2 状态驱动，输入即清除对应错误）
  @Local accountNameValue: string = '';
  @Local realNameValue: string = '';
  @Local elderNameValue: string = '';
  @Local relationValue: string = '';
  @Local affiliationValue: string = '';
  @Local roleCodeValue: RoleKind | null = null;
  @Local roleIndex: number = -1;
  @Local phoneValue: string = '';
  @Local smsValue: string = '';
  @Local pwdValue: string = '';
  @Local pwdConfirmValue: string = '';
  @Local pwdVisible: boolean = false;
  @Local pwdConfirmVisible: boolean = false;

  // 逐字段错误文案（空串 = 无错误，字段下方红字提示）
  @Local accountNameError: string = '';
  @Local realNameError: string = '';
  @Local elderNameError: string = '';
  @Local relationError: string = '';
  @Local affiliationError: string = '';
  @Local roleError: string = '';
  @Local phoneError: string = '';
  @Local smsError: string = '';
  @Local pwdError: string = '';
  @Local pwdConfirmError: string = '';

  // 验证码 mock 与提交状态
  @Local mockSmsCode: string = '';
  @Local smsCountdown: number = 0;
  @Local registerBusy: boolean = false;

  // 当前聚焦字段（聚焦描边反馈）：'' | 'accountName' | 'realName' | 'elderName' | 'relation' | 'phone' | 'sms' | 'pwd' | 'pwdConfirm'
  @Local focusedField: string = '';
  // 提交按钮按压反馈 + 页面转场状态
  @Local submitPressed: boolean = false;
  @Local pageOpacity: number = 1;
  @Local pageOffsetY: number = 0;

  // 非渲染态：验证码绑定手机号 + 倒计时定时器句柄
  private smsTargetPhone: string = '';
  private countdownTimerId: number = -1;

  build() {
    NavDestination() {
      Column() {
        // 自定义页头：顶部对齐状态栏底部，返回按钮 + 标题，内容区在下方独立滚动
        PageHeaderView({ headerTitle: '注册账号', navStackValue: this.navStack })

        Scroll() {
          Column() {
          Column() {
            this.LogoHeaderBuilder()
              this.AccountSectionBuilder()
              this.IdentitySectionBuilder()
              this.ContactSectionBuilder()
              this.SecuritySectionBuilder()
              this.SubmitSectionBuilder()
              Text('注册信息仅保存在本机演示环境，注册后可使用手机号 + 密码登录')
                .fontSize(FONT_CAPTION)
                .fontColor(COLOR_TEXT_HINT)
                .textAlign(TextAlign.Center)
                .width('100%')
                .maxFontScale(1.4)
            }
            .width('100%')
            .constraintSize({ maxWidth: AuthLimits.FORM_MAX_WIDTH })
            .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, top: 8, bottom: bottomAvoidInset() + 28 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
      .opacity(this.pageOpacity)
      .translate({ y: this.pageOffsetY })
    }
    .hideTitleBar(true)
    .backgroundColor(PAGE_BG_FALLBACK)
    .linearGradient(PAGE_GRADIENT)
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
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

  // 品牌区：去渐变头卡，只保留 Logo + 纯文本说明（与登录页共用 BrandLogo 矢量标识）
  @Builder
  LogoHeaderBuilder() {
    Column({ space: 8 }) {
      BrandLogo({ badgeSize: 56, logoDescription: '独居老人居家安全监测系统品牌标识' })

      Text('创建监护账号')
        .fontSize(FONT_HEADER)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT_MAIN)
        .maxFontScale(1.3)
      Text('填写被监护人信息，建立您与老人的守护绑定')
        .fontSize(FONT_AUX)
        .fontColor(COLOR_TEXT_HINT)
        .maxLines(2)
        .maxFontScale(1.3)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .margin({ top: 12, bottom: 24 })
  }

  // 账户信息：账户名（唯一/无空格/4-20位）+ 真实姓名
  @Builder
  AccountSectionBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.person'), sectionTitle: '账户信息' })

        Column({ space: 6 }) {
          Text('账户名')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          TextInput({ text: this.accountNameValue, placeholder: '4-20 位字符，不可包含空格' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorderColor(this.accountNameError !== '', this.focusedField === 'accountName') })
            .onFocus(() => {
              this.focusedField = 'accountName';
            })
            .onBlur(() => {
              this.clearFieldFocus('accountName');
            })
            .padding({ left: 16, right: 16 })
            .type(InputType.Normal)
            .maxLength(AuthLimits.ACCOUNT_NAME_MAX)
            .accessibilityText('账户名输入框')
            .onChange((textValue: string) => {
              // 输入即过滤空白字符，从源头阻断空格
              this.accountNameValue = textValue.replace(/\s/g, '');
              this.accountNameError = '';
            })
          if (this.accountNameError !== '') {
            Text(this.accountNameError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text('真实姓名')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          TextInput({ text: this.realNameValue, placeholder: '请输入真实姓名' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorderColor(this.realNameError !== '', this.focusedField === 'realName') })
            .onFocus(() => {
              this.focusedField = 'realName';
            })
            .onBlur(() => {
              this.clearFieldFocus('realName');
            })
            .padding({ left: 16, right: 16 })
            .type(InputType.Normal)
            .maxLength(20)
            .accessibilityText('真实姓名输入框')
            .onChange((textValue: string) => {
              this.realNameValue = textValue;
              this.realNameError = '';
            })
          if (this.realNameError !== '') {
            Text(this.realNameError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 身份信息：被监护人姓名（守护绑定）+ 与老人的关系（自由文本，限汉字与中文标点）+ 身份组（ROLE_DEFINITIONS 数据驱动，不硬编码）
  @Builder
  IdentitySectionBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.person_shield'), sectionTitle: '身份信息' })

        Column({ space: 6 }) {
          Text('被监护人姓名')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          TextInput({ text: this.elderNameValue, placeholder: '请输入被监护人姓名' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorderColor(this.elderNameError !== '', this.focusedField === 'elderName') })
            .onFocus(() => {
              this.focusedField = 'elderName';
            })
            .onBlur(() => {
              this.clearFieldFocus('elderName');
            })
            .padding({ left: 16, right: 16 })
            .type(InputType.Normal)
            .maxLength(20)
            .accessibilityText('被监护人姓名输入框')
            .onChange((textValue: string) => {
              this.elderNameValue = textValue;
              this.elderNameError = '';
            })
          if (this.elderNameError !== '') {
            Text(this.elderNameError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text('与老人的关系')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          TextInput({ text: this.relationValue, placeholder: '请输入与老人的关系，如：女儿、老伴、邻居' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorderColor(this.relationError !== '', this.focusedField === 'relation') })
            .onFocus(() => {
              this.focusedField = 'relation';
            })
            .onBlur(() => {
              this.clearFieldFocus('relation');
            })
            .padding({ left: 16, right: 16 })
            .type(InputType.Normal)
            .maxLength(AuthLimits.RELATION_MAX)
            .accessibilityText('与老人的关系输入框')
            .onChange((textValue: string) => {
              this.relationValue = textValue;
              this.relationError = '';
            })
          if (this.relationError !== '') {
            Text(this.relationError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text('申请身份（需后台核验）')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          Select(this.roleSelectOptions())
            .selected(this.roleIndex)
            .value(this.roleSelectValue())
            .width('100%')
            .height(48)
            .font({ size: 14 })
            .fontColor(this.roleSelectFontColor())
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorderColor(this.roleError !== '', false) })
            .optionFontColor(COLOR_TEXT_MAIN)
            .selectedOptionBgColor(CHIP_BLUE)
            .selectedOptionFontColor(COLOR_PRIMARY)
            .onSelect((index: number) => {
              this.applyRoleSelection(index);
            })
          if (this.roleCodeValue !== null) {
            Text(this.roleSelectedDesc())
              .fontSize(11)
              .fontColor(COLOR_TEXT_HINT)
              .width('100%')
              .maxFontScale(1.4)
          }
          if (this.roleError !== '') {
            Text(this.roleError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        if (this.roleNeedsAffiliation()) {
          Column({ space: 6 }) {
            Text('身份界定申报')
              .fontSize(FONT_AUX)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT_SUB)
            TextInput({ text: this.affiliationValue, placeholder: this.affiliationPlaceholder() })
              .width('100%')
              .height(48)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .border({ width: 1, color: this.fieldBorderColor(this.affiliationError !== '', this.focusedField === 'affiliation') })
              .onFocus(() => {
                this.focusedField = 'affiliation';
              })
              .onBlur(() => {
                this.clearFieldFocus('affiliation');
              })
              .padding({ left: 16, right: 16 })
              .type(InputType.Normal)
              .maxLength(AuthLimits.AFFILIATION_MAX)
              .accessibilityText('身份界定申报输入框')
              .onChange((textValue: string) => {
                this.affiliationValue = textValue;
                this.affiliationError = '';
              })
            Text('提交后将由后台按申报信息核验身份边界（地缘/合同/行政授权）')
              .fontSize(11)
              .fontColor(COLOR_TEXT_HINT)
              .width('100%')
              .maxFontScale(1.4)
            if (this.affiliationError !== '') {
              Text(this.affiliationError)
                .fontSize(FONT_AUX)
                .fontColor(COLOR_DANGER)
                .width('100%')
                .maxFontScale(1.4)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 联系方式：手机号（大陆手机号正则校验）+ 验证码（mock 发码 + 60s 倒计时置灰）
  @Builder
  ContactSectionBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.phone'), sectionTitle: '联系方式' })

        Column({ space: 6 }) {
          Text('手机号')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          TextInput({ text: this.phoneValue, placeholder: '请输入 11 位中国大陆手机号' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorderColor(this.phoneError !== '', this.focusedField === 'phone') })
            .onFocus(() => {
              this.focusedField = 'phone';
            })
            .onBlur(() => {
              this.clearFieldFocus('phone');
            })
            .padding({ left: 16, right: 16 })
            .type(InputType.PhoneNumber)
            .maxLength(AuthLimits.PHONE_LENGTH)
            .accessibilityText('手机号输入框')
            .onChange((textValue: string) => {
              this.onPhoneChanged(textValue);
            })
          if (this.phoneError !== '') {
            Text(this.phoneError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text('验证码')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          Row({ space: 10 }) {
            TextInput({ text: this.smsValue, placeholder: '请输入 6 位数字验证码' })
              .layoutWeight(1)
              .height(48)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .border({ width: 1, color: this.fieldBorderColor(this.smsError !== '', this.focusedField === 'sms') })
              .onFocus(() => {
                this.focusedField = 'sms';
              })
              .onBlur(() => {
                this.clearFieldFocus('sms');
              })
              .padding({ left: 16, right: 16 })
              .type(InputType.Number)
              .maxLength(AuthLimits.SMS_CODE_LENGTH)
              .accessibilityText('验证码输入框')
              .onChange((textValue: string) => {
                this.smsValue = textValue.replace(/\D/g, '');
                this.smsError = '';
              })
            Button(this.smsBtnText())
              .height(48)
              .fontSize(FONT_AUX)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.smsBtnFontColor())
              .backgroundColor(this.smsBtnBgColor())
              .borderRadius(RADIUS_LG)
              .padding({ left: 14, right: 14 })
              .enabled(this.smsCountdown === 0)
              .accessibilityText('获取验证码')
              .onClick(() => {
                this.requestSmsCode();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          if (this.smsError !== '') {
            Text(this.smsError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
          Text('演示环境：验证码为 mock 生成，点击按钮后输出到控制台并直接提示')
            .fontSize(FONT_CAPTION)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
            .maxFontScale(1.4)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 安全设置：密码（强度指示 + 小眼睛）+ 确认密码（一致性校验），均支持小眼睛图标切换明暗文
  @Builder
  SecuritySectionBuilder() {
    CardShell({ cardMarginBottom: 16 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.checkmark_circle'), sectionTitle: '安全设置' })

        Column({ space: 6 }) {
          Text('登录密码')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          Row({ space: 10 }) {
            TextInput({ text: this.pwdValue, placeholder: '请输入密码（至少 6 位）' })
              .layoutWeight(1)
              .height(48)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .border({ width: 1, color: this.fieldBorderColor(this.pwdError !== '', this.focusedField === 'pwd') })
              .onFocus(() => {
                this.focusedField = 'pwd';
              })
              .onBlur(() => {
                this.clearFieldFocus('pwd');
              })
              .padding({ left: 16, right: 16 })
              .type(this.pwdInputType())
              .showPasswordIcon(false)
              .accessibilityText('登录密码输入框')
              .onChange((textValue: string) => {
                this.onPwdChanged(textValue);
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
          if (this.pwdValue.length > 0) {
            Row({ space: 6 }) {
              Row()
                .layoutWeight(1)
                .height(4)
                .borderRadius(RADIUS_XS)
                .backgroundColor(this.strengthSegmentColor(1))
              Row()
                .layoutWeight(1)
                .height(4)
                .borderRadius(RADIUS_XS)
                .backgroundColor(this.strengthSegmentColor(2))
              Row()
                .layoutWeight(1)
                .height(4)
                .borderRadius(RADIUS_XS)
                .backgroundColor(this.strengthSegmentColor(3))
              Text(this.strengthLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.strengthLabelColor())
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text('建议包含字母与数字组合，8 位以上更安全')
              .fontSize(FONT_CAPTION)
              .fontColor(COLOR_TEXT_HINT)
              .width('100%')
              .maxFontScale(1.4)
          }
          if (this.pwdError !== '') {
            Text(this.pwdError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text('确认密码')
            .fontSize(FONT_AUX)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_SUB)
          Row({ space: 10 }) {
            TextInput({ text: this.pwdConfirmValue, placeholder: '请再次输入密码' })
              .layoutWeight(1)
              .height(48)
              .fontSize(FONT_BODY)
              .fontColor(COLOR_TEXT_MAIN)
              .placeholderColor(COLOR_TEXT_HINT)
              .caretColor(COLOR_PRIMARY)
              .backgroundColor(COLOR_ICON_BG)
              .borderRadius(RADIUS_LG)
              .border({ width: 1, color: this.fieldBorderColor(this.pwdConfirmError !== '', this.focusedField === 'pwdConfirm') })
              .onFocus(() => {
                this.focusedField = 'pwdConfirm';
              })
              .onBlur(() => {
                this.clearFieldFocus('pwdConfirm');
              })
              .padding({ left: 16, right: 16 })
              .type(this.pwdConfirmInputType())
              .showPasswordIcon(false)
              .accessibilityText('确认密码输入框')
              .onChange((textValue: string) => {
                this.pwdConfirmValue = textValue;
                this.pwdConfirmError = '';
              })
            Column() {
              SymbolGlyph(this.pwdConfirmEyeIcon())
                .fontSize(FONT_HEADER)
                .fontColor([this.pwdConfirmEyeColor()])
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .accessibilityText(this.pwdConfirmVisible ? '隐藏确认密码' : '显示确认密码')
            .onClick(() => {
              this.pwdConfirmVisible = !this.pwdConfirmVisible;
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          if (this.pwdConfirmError !== '') {
            Text(this.pwdConfirmError)
              .fontSize(FONT_AUX)
              .fontColor(COLOR_DANGER)
              .width('100%')
              .maxFontScale(1.4)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 提交区：注册按钮（loading 转圈 + 按压反馈）+ 返回登录入口
  @Builder
  SubmitSectionBuilder() {
    Column({ space: 14 }) {
      Button() {
        Row({ space: 8 }) {
          if (this.registerBusy) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color(Color.White)
          }
          Text(this.registerBtnText())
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
      .opacity(this.registerBtnOpacity())
      .enabled(!this.registerBusy)
      .scale({ x: this.submitPressed ? 0.97 : 1, y: this.submitPressed ? 0.97 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .onTouch((event: TouchEvent) => {
        this.handleSubmitTouch(event);
      })
      .accessibilityText(this.registerBusy ? '正在提交注册' : '注册并加入守护圈')
      .onClick(() => {
        this.submitRegister();
      })

      Row({ space: 4 }) {
        Text('已有账号？')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .maxFontScale(1.4)
        Text('返回登录')
          .fontSize(FONT_AUX)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
          .maxFontScale(1.4)
          .onClick(() => {
            this.navStack.pop();
          })
      }
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
  }

  aboutToDisappear(): void {
    this.stopCountdown();
  }

  // —— 交互与流程 ——

  private onPhoneChanged(textValue: string): void {
    this.phoneValue = textValue.replace(/\D/g, '');
    this.phoneError = '';
    // 验证码与手机号绑定：换号后已发送的验证码作废，需重新获取
    if (this.smsTargetPhone.length > 0 && this.phoneValue !== this.smsTargetPhone) {
      this.mockSmsCode = '';
      this.smsError = '';
    }
  }

  private onPwdChanged(textValue: string): void {
    this.pwdValue = textValue;
    this.pwdError = '';
    // 密码变更时联动复核确认密码，避免残留“不一致”错误
    if (this.pwdConfirmValue.length > 0) {
      this.pwdConfirmError = this.validatePasswordConfirm();
    }
  }

  private applyRoleSelection(index: number): void {
    if (index < 0 || index >= ROLE_DEFINITIONS.length) {
      return;
    }
    this.roleIndex = index;
    this.roleCodeValue = ROLE_DEFINITIONS[index].roleCode;
    this.roleError = '';
    this.affiliationError = '';
  }

  // 身份界定申报（affiliation）：网格员/物业/邻居需申报对应边界信息，亲属以关系自证
  private roleNeedsAffiliation(): boolean {
    return this.roleCodeValue === RoleKind.GRID_WORKER ||
      this.roleCodeValue === RoleKind.PROPERTY ||
      this.roleCodeValue === RoleKind.OTHER;
  }

  private affiliationPlaceholder(): string {
    if (this.roleCodeValue === RoleKind.GRID_WORKER) {
      return '所属社区网格，如：幸福社区第二网格';
    }
    if (this.roleCodeValue === RoleKind.PROPERTY) {
      return '物业公司名称，如：幸福物业服务中心';
    }
    return '所在小区/楼栋，如：幸福社区12栋';
  }

  private validateAffiliation(): string {
    if (!this.roleNeedsAffiliation()) {
      return '';
    }
    if (this.affiliationValue.trim().length === 0) {
      return '请填写身份界定申报信息';
    }
    return '';
  }

  private requestSmsCode(): void {
    if (this.smsCountdown > 0) {
      return;
    }
    // 发码前先校验手机号格式，不合法则不发码
    const phoneCheck = this.validatePhone();
    this.phoneError = phoneCheck;
    if (phoneCheck !== '') {
      return;
    }
    this.mockSmsCode = this.createMockSmsCode();
    this.smsTargetPhone = this.phoneValue;
    this.smsValue = '';
    this.smsError = '';
    this.smsCountdown = AuthLimits.SMS_COUNTDOWN_SECONDS;
    // mock 验证码输出到控制台（console.log），便于测试查看
    console.log(`[RegisterPage] mock 验证码已发送：手机号=${this.phoneValue}，验证码=${this.mockSmsCode}`);
    hilog.info(LOG_DOMAIN, LOG_TAG, 'mock sms code sent: %{public}s', this.mockSmsCode);
    this.showToast(`验证码已发送（演示直显：${this.mockSmsCode}）`);
    this.countdownTimerId = setInterval(() => {
      this.smsCountdown -= 1;
      if (this.smsCountdown <= 0) {
        this.smsCountdown = 0;
        this.stopCountdown();
      }
    }, 1000);
  }

  private createMockSmsCode(): string {
    return (Math.floor(Math.random() * 900000) + 100000).toString();
  }

  private stopCountdown(): void {
    if (this.countdownTimerId >= 0) {
      clearInterval(this.countdownTimerId);
      this.countdownTimerId = -1;
    }
  }

  private submitRegister(): void {
    if (this.registerBusy) {
      return;
    }
    // 整体校验：任一字段不通过即标记错误并终止提交
    this.accountNameError = this.validateAccountName();
    this.realNameError = this.validateRealName();
    this.elderNameError = this.validateElderName();
    this.relationError = this.validateRelation();
    this.affiliationError = this.validateAffiliation();
    this.roleError = this.validateRole();
    this.phoneError = this.validatePhone();
    this.smsError = this.validateSmsCode();
    this.pwdError = this.validatePassword();
    this.pwdConfirmError = this.validatePasswordConfirm();
    if (this.hasAnyFieldError()) {
      this.showToast('请检查表单中标红提示的字段');
      return;
    }
    this.registerBusy = true;
    // 模拟注册请求耗时，保留 loading 态反馈
    setTimeout(() => {
      this.finishRegister();
    }, REGISTER_SIMULATE_DELAY_MS);
  }

  private async finishRegister(): Promise<void> {
    const roleCode = this.roleCodeValue;
    if (roleCode === null) {
      this.registerBusy = false;
      return;
    }
    const account = new RegisteredAccount(
      this.accountNameValue.trim(),
      this.realNameValue.trim(),
      this.elderNameValue.trim(),
      this.relationValue.trim(),
      this.affiliationValue.trim(),
      roleCode,
      this.phoneValue,
      this.pwdValue
    );
    const backendError = await AuthStore.addRegisteredAccount(account);
    this.registerBusy = false;
    if (backendError !== '') {
      if (backendError.indexOf('账户名') >= 0) {
        this.accountNameError = backendError;
      } else if (backendError.indexOf('手机号') >= 0) {
        this.phoneError = backendError;
      }
      this.showToast(backendError);
      return;
    }
    const roleLabel = findRoleDefinition(roleCode).roleLabel;
    hilog.info(LOG_DOMAIN, LOG_TAG, 'registration request submitted');
    this.stopCountdown();
    this.showToast('注册申请已提交，管理员核验老人关联和身份后生效；可先登录查看社区');
    // 注册成功回填：登录页 onShown 消费 pendingLoginPhone，预填手机号并聚焦密码框
    AuthStore.pendingLoginPhone = this.phoneValue;
    this.navStack.pop();
  }

  // —— 字段校验（返回空串 = 通过，规则集中于 FormValidators/AuthLimits/AuthMessages）——

  private validateAccountName(): string {
    const value = this.accountNameValue.trim();
    if (value.length === 0) {
      return '请输入账户名';
    }
    if (value.length < AuthLimits.ACCOUNT_NAME_MIN || value.length > AuthLimits.ACCOUNT_NAME_MAX) {
      return `账户名长度需为 ${AuthLimits.ACCOUNT_NAME_MIN}-${AuthLimits.ACCOUNT_NAME_MAX} 个字符`;
    }
    if (value.indexOf(' ') >= 0) {
      return '账户名不能包含空格';
    }
    if (AuthStore.isAccountNameTaken(value)) {
      return '该账户名已被注册，请更换';
    }
    return '';
  }

  private validateRealName(): string {
    if (this.realNameValue.trim().length === 0) {
      return '请输入真实姓名';
    }
    return '';
  }

  private validateElderName(): string {
    if (this.elderNameValue.trim().length === 0) {
      return '请输入被监护人姓名';
    }
    return '';
  }

  private validateRelation(): string {
    const value = this.relationValue.trim();
    if (value.length === 0) {
      return '请输入与老人的关系';
    }
    if (!FormValidators.isRelationFormatOk(value)) {
      return AuthMessages.RELATION_FORMAT_ERROR;
    }
    return '';
  }

  private validateRole(): string {
    if (this.roleCodeValue === null) {
      return '请选择身份组';
    }
    return '';
  }

  private validatePhone(): string {
    if (!FormValidators.isPhoneFormatOk(this.phoneValue)) {
      return '请输入正确的中国大陆手机号（11位，1开头）';
    }
    // 手机号为唯一登录标识，注册前校验唯一性（演示账号 + 已注册账号均视为占用）
    if (AuthStore.isPhoneRegistered(this.phoneValue)) {
      return '该手机号已注册，请更换或直接登录';
    }
    return '';
  }

  private validateSmsCode(): string {
    if (this.mockSmsCode.length === 0) {
      return '请先获取验证码';
    }
    if (this.smsValue.length === 0) {
      return '请输入验证码';
    }
    if (this.smsValue !== this.mockSmsCode) {
      return '验证码不正确，请重新输入';
    }
    return '';
  }

  private validatePassword(): string {
    if (this.pwdValue.length === 0) {
      return '请输入密码';
    }
    if (this.pwdValue.length < AuthLimits.PASSWORD_MIN) {
      return `密码最少 ${AuthLimits.PASSWORD_MIN} 位`;
    }
    return '';
  }

  private validatePasswordConfirm(): string {
    if (this.pwdConfirmValue.length === 0) {
      return '请再次输入密码';
    }
    if (this.pwdConfirmValue !== this.pwdValue) {
      return '两次输入的密码不一致';
    }
    return '';
  }

  private hasAnyFieldError(): boolean {
    return this.accountNameError.length > 0 || this.realNameError.length > 0 || this.elderNameError.length > 0 ||
      this.relationError.length > 0 || this.affiliationError.length > 0 || this.roleError.length > 0 ||
      this.phoneError.length > 0 || this.smsError.length > 0 || this.pwdError.length > 0 ||
      this.pwdConfirmError.length > 0;
  }

  // —— 下拉选项与展示文案 ——

  private roleSelectOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    ROLE_DEFINITIONS.forEach((roleItem: RoleDefinition) => {
      options.push({ value: roleItem.roleLabel });
    });
    return options;
  }

  private roleSelectValue(): string {
    const roleCode = this.roleCodeValue;
    if (roleCode === null) {
      return '请选择身份组';
    }
    return findRoleDefinition(roleCode).roleLabel;
  }

  private roleSelectFontColor(): string {
    return this.roleCodeValue !== null ? COLOR_TEXT_MAIN : COLOR_TEXT_HINT;
  }

  private roleSelectedDesc(): string {
    const roleCode = this.roleCodeValue;
    if (roleCode === null) {
      return '';
    }
    return findRoleDefinition(roleCode).roleDesc;
  }

  // —— 样式与文案 ——

  // 字段描边：错误红优先，其次聚焦品牌蓝，常态透明
  private fieldBorderColor(hasError: boolean, focused: boolean): ResourceColor {
    if (hasError) {
      return COLOR_DANGER;
    }
    if (focused) {
      return COLOR_PRIMARY;
    }
    return Color.Transparent;
  }

  private clearFieldFocus(field: string): void {
    if (this.focusedField === field) {
      this.focusedField = '';
    }
  }

  private handleSubmitTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.submitPressed = true;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.submitPressed = false;
    }
  }

  // —— 密码强度指示（第一类体验要求）——

  private pwdStrengthLevel(): number {
    return FormValidators.passwordStrength(this.pwdValue);
  }

  // 三段进度条：已达档位前的分段点亮，档位色 弱红/中黄/强绿
  private strengthSegmentColor(index: number): string {
    const level = this.pwdStrengthLevel();
    if (index > level) {
      return COLOR_ICON_BG;
    }
    if (level === PasswordStrengthLevel.WEAK) {
      return COLOR_DANGER;
    }
    if (level === PasswordStrengthLevel.MEDIUM) {
      return COLOR_WARNING;
    }
    return COLOR_STRENGTH_STRONG;
  }

  private strengthLabel(): string {
    const level = this.pwdStrengthLevel();
    if (level === PasswordStrengthLevel.WEAK) {
      return '弱';
    }
    if (level === PasswordStrengthLevel.MEDIUM) {
      return '中';
    }
    return '强';
  }

  private strengthLabelColor(): string {
    const level = this.pwdStrengthLevel();
    if (level === PasswordStrengthLevel.WEAK) {
      return COLOR_DANGER;
    }
    if (level === PasswordStrengthLevel.MEDIUM) {
      return COLOR_WARNING;
    }
    return COLOR_STRENGTH_STRONG;
  }

  private smsBtnText(): string {
    return this.smsCountdown > 0 ? `${this.smsCountdown}s 后重发` : '获取验证码';
  }

  private smsBtnBgColor(): string {
    return this.smsCountdown > 0 ? CHIP_GRAY : CHIP_BLUE;
  }

  private smsBtnFontColor(): string {
    return this.smsCountdown > 0 ? COLOR_TEXT_HINT : COLOR_PRIMARY;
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

  private pwdConfirmInputType(): InputType {
    return this.pwdConfirmVisible ? InputType.Normal : InputType.Password;
  }

  private pwdConfirmEyeIcon(): Resource {
    return this.pwdConfirmVisible ? $r('sys.symbol.eye_slash') : $r('sys.symbol.eye');
  }

  private pwdConfirmEyeColor(): string {
    return this.pwdConfirmVisible ? COLOR_PRIMARY : COLOR_TEXT_HINT;
  }

  private registerBtnText(): string {
    return this.registerBusy ? '正在提交…' : '注册并加入守护圈';
  }

  private registerBtnOpacity(): number {
    return this.registerBusy ? 0.6 : 1;
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'show toast failed: %{public}s', JSON.stringify(err));
    }
  }
}

@Builder
export function RegisterPageBuilder(): void {
  RegisterPage()
}
