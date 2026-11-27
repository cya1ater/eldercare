import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import { RoleKind } from '../model/AuthModels';
import {
  BackendError,
  ElderProfileUpdateBody,
  ProfileData,
  ProfileElderData,
  ProfileUpdateBody,
  getProfile,
  updateElderProfile,
  updateProfile
} from '../service/BackendApi';
import {
  COLOR_CARD_BG,
  COLOR_DANGER,
  COLOR_DIVIDER,
  COLOR_ICON_BG,
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  FONT_AUX,
  FONT_BODY,
  FONT_CAPTION,
  PAGE_BG_FALLBACK,
  PAGE_GRADIENT,
  PAGE_PADDING_H,
  RADIUS_CARD,
  RADIUS_LG,
  RADIUS_MD
} from '../common/AppTheme';
import { AuthLimits, AuthMessages, FormValidators } from '../common/FormValidators';
import { bottomAvoidInset } from '../common/SafeAreaKit';
import { CardShell, PageHeaderView, SectionHeaderView } from '../components/MonitorWidgets';

const NAME_MAX_LENGTH: number = 50;
const AGE_MIN: number = 1;
const AGE_MAX: number = 120;
const AGE_TEXT_MAX_LENGTH: number = 3;
const GENDER_MAX_LENGTH: number = 10;
const ADDRESS_MAX_LENGTH: number = 200;
const AGE_TEXT_REGEX: RegExp = /^\d{1,3}$/;

/**
 * 编辑资料页（NavDestination 路由页，router_map 'EditProfile'）：
 * - 我的资料：真实姓名 + 与老人的关系（本人可改；关系影响角色标签展示，如「亲属 · 女儿」）
 * - 老人档案：姓名/年龄/性别/家庭住址（全家共享；仅亲属/监护人可改，
 *   住址写入后端 elders.address 并同步 homes.address，首页与预警地点展示随之更新）
 * - 非亲属角色：档案只读展示 + 权限提示；未关联老人：提示等待关联审核
 * - 保存链路：本页校验 → PUT /api/profile（+ 亲属 PUT /api/profile/elder）→ 刷新登录态展示
 *   （refreshUser → applyLoginUser）→ 刷新首页老人档案/住址（refreshOverview）→ pop 返回
 */
@ComponentV2
export struct EditProfilePage {
  navStack: NavPathStack = new NavPathStack();
  @Local profileData: ProfileData | null = null;
  // 加载失败文案（空串 = 未失败）：网络异常/后端未启动时展示错误卡 + 重试
  @Local loadFailed: string = '';
  @Local realNameValue: string = '';
  @Local relationValue: string = '';
  @Local elderNameValue: string = '';
  @Local elderAgeValue: string = '';
  @Local genderValue: string = '';
  @Local addressValue: string = '';
  // 保存中状态：按钮禁用 + 文案切换
  @Local saveBusy: boolean = false;
  // 保存失败内联文案（空串 = 不显示）
  @Local saveError: string = '';
  // 当前聚焦字段：'' | 'realName' | 'relation' | 'elderName' | 'elderAge' | 'gender' | 'address'
  @Local focusedField: string = '';

  build() {
    NavDestination() {
      Column() {
        PageHeaderView({ headerTitle: '编辑资料', navStackValue: this.navStack })

        Scroll() {
          Column() {
            if (this.loadFailed !== '') {
              this.LoadErrorBuilder()
            } else if (this.profileData === null) {
              this.LoadingBuilder()
            } else {
              this.SelfCardBuilder()
              this.ElderCardBuilder()
              this.SaveSectionBuilder()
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
      this.loadProfileData();
    })
  }

  // —— 我的资料 ——

  @Builder
  SelfCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.person'), sectionTitle: '我的资料' })

        Row() {
          Text('手机号')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
          Blank()
          Text(this.maskPhoneNumber())
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_HINT)
        }
        .width('100%')

        Divider()
          .color(COLOR_DIVIDER)
          .strokeWidth(1)

        Column({ space: 8 }) {
          Text('真实姓名')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
          TextInput({ text: this.realNameValue, placeholder: '请输入真实姓名' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder('realName') })
            .padding({ left: 16, right: 16 })
            .maxLength(NAME_MAX_LENGTH)
            .accessibilityText('真实姓名输入框')
            .onFocus(() => {
              this.setFieldFocus('realName', true);
            })
            .onBlur(() => {
              this.setFieldFocus('realName', false);
            })
            .onChange((textValue: string) => {
              this.realNameValue = textValue;
              this.saveError = '';
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          Text('与老人的关系（选填）')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
          TextInput({ text: this.relationValue, placeholder: '如：女儿、老伴' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder('relation') })
            .padding({ left: 16, right: 16 })
            .maxLength(AuthLimits.RELATION_MAX)
            .accessibilityText('与老人的关系输入框')
            .onFocus(() => {
              this.setFieldFocus('relation', true);
            })
            .onBlur(() => {
              this.setFieldFocus('relation', false);
            })
            .onChange((textValue: string) => {
              this.relationValue = textValue;
              this.saveError = '';
            })
          Text('仅支持汉字与中文标点，保存后角色展示为「身份 · 关系」')
            .fontSize(FONT_CAPTION)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // —— 老人档案与家庭住址 ——

  @Builder
  ElderCardBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 14 }) {
        SectionHeaderView({ sectionIcon: $r('sys.symbol.house'), sectionTitle: '老人档案与家庭住址' })

        if (this.elderData() === null) {
          Text('当前账号尚未关联老人档案，暂无可编辑内容。亲属账号完成老人关联审核后即可在此维护档案与家庭住址。')
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
            .lineHeight(24)
        } else if (this.canEditElder()) {
          this.ElderEditFieldsBuilder()
        } else {
          this.ElderReadonlyRowsBuilder()
          Divider()
            .color(COLOR_DIVIDER)
            .strokeWidth(1)
          Text('老人档案与家庭住址为家庭共享信息，仅亲属/监护人可以修改')
            .fontSize(FONT_CAPTION)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  ElderEditFieldsBuilder() {
    Column({ space: 14 }) {
      Column({ space: 8 }) {
        Text('老人姓名')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')
        TextInput({ text: this.elderNameValue, placeholder: '请输入老人姓名' })
          .width('100%')
          .height(48)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_MAIN)
          .placeholderColor(COLOR_TEXT_HINT)
          .caretColor(COLOR_PRIMARY)
          .backgroundColor(COLOR_ICON_BG)
          .borderRadius(RADIUS_LG)
          .border({ width: 1, color: this.fieldBorder('elderName') })
          .padding({ left: 16, right: 16 })
          .maxLength(NAME_MAX_LENGTH)
          .accessibilityText('老人姓名输入框')
          .onFocus(() => {
            this.setFieldFocus('elderName', true);
          })
          .onBlur(() => {
            this.setFieldFocus('elderName', false);
          })
          .onChange((textValue: string) => {
            this.elderNameValue = textValue;
            this.saveError = '';
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Row({ space: 12 }) {
        Column({ space: 8 }) {
          Text('年龄（选填）')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
          TextInput({ text: this.elderAgeValue, placeholder: '如：78' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder('elderAge') })
            .padding({ left: 16, right: 16 })
            .maxLength(AGE_TEXT_MAX_LENGTH)
            .type(InputType.Number)
            .accessibilityText('老人年龄输入框')
            .onFocus(() => {
              this.setFieldFocus('elderAge', true);
            })
            .onBlur(() => {
              this.setFieldFocus('elderAge', false);
            })
            .onChange((textValue: string) => {
              this.elderAgeValue = textValue;
              this.saveError = '';
            })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          Text('性别（选填）')
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_HINT)
            .width('100%')
          TextInput({ text: this.genderValue, placeholder: '如：女' })
            .width('100%')
            .height(48)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_LG)
            .border({ width: 1, color: this.fieldBorder('gender') })
            .padding({ left: 16, right: 16 })
            .maxLength(GENDER_MAX_LENGTH)
            .accessibilityText('老人性别输入框')
            .onFocus(() => {
              this.setFieldFocus('gender', true);
            })
            .onBlur(() => {
              this.setFieldFocus('gender', false);
            })
            .onChange((textValue: string) => {
              this.genderValue = textValue;
              this.saveError = '';
            })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Column({ space: 8 }) {
        Text('家庭住址（选填，全家共享）')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')
        TextInput({ text: this.addressValue, placeholder: '街道、楼栋、门牌号' })
          .width('100%')
          .height(48)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_MAIN)
          .placeholderColor(COLOR_TEXT_HINT)
          .caretColor(COLOR_PRIMARY)
          .backgroundColor(COLOR_ICON_BG)
          .borderRadius(RADIUS_LG)
          .border({ width: 1, color: this.fieldBorder('address') })
          .padding({ left: 16, right: 16 })
          .maxLength(ADDRESS_MAX_LENGTH)
          .accessibilityText('家庭住址输入框')
          .onFocus(() => {
            this.setFieldFocus('address', true);
          })
          .onBlur(() => {
            this.setFieldFocus('address', false);
          })
          .onChange((textValue: string) => {
            this.addressValue = textValue;
            this.saveError = '';
          })
        Text('保存后同步更新首页老人档案与预警地点展示')
          .fontSize(FONT_CAPTION)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ElderReadonlyRowsBuilder() {
    Column({ space: 0 }) {
      this.ReadOnlyRowBuilder('老人姓名', this.displayElderName())
      Divider()
        .color(COLOR_DIVIDER)
        .strokeWidth(1)
      this.ReadOnlyRowBuilder('年龄', this.displayElderAge())
      Divider()
        .color(COLOR_DIVIDER)
        .strokeWidth(1)
      this.ReadOnlyRowBuilder('性别', this.displayElderGender())
      Divider()
        .color(COLOR_DIVIDER)
        .strokeWidth(1)
      this.ReadOnlyRowBuilder('家庭住址', this.displayElderAddress())
    }
    .width('100%')
  }

  @Builder
  ReadOnlyRowBuilder(rowLabel: string, rowValue: string) {
    Row({ space: 12 }) {
      Text(rowLabel)
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_SUB)
      Blank()
      Text(rowValue)
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_MAIN)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '62%' })
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
  }

  // —— 保存区 ——

  @Builder
  SaveSectionBuilder() {
    Column({ space: 10 }) {
      if (this.saveError !== '') {
        Text(this.saveError)
          .fontSize(FONT_AUX)
          .fontColor(COLOR_DANGER)
          .width('100%')
          .textAlign(TextAlign.Center)
          .maxFontScale(1.4)
      }
      Button(this.saveBusy ? '保存中…' : '保存修改')
        .width('100%')
        .height(46)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(COLOR_PRIMARY)
        .fontColor(Color.White)
        .opacity(this.saveBusy ? 0.6 : 1)
        .enabled(!this.saveBusy)
        .accessibilityText('保存资料修改')
        .onClick(() => {
          this.performSave();
        })
      Text('保存后「我的」页姓名与身份标签即时更新，家庭住址同步首页与预警地点')
        .fontSize(FONT_CAPTION)
        .fontColor(COLOR_TEXT_HINT)
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .margin({ top: 4 })
  }

  // —— 加载态 ——

  @Builder
  LoadingBuilder() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(32)
        .height(32)
        .color(COLOR_PRIMARY)
      Text('资料加载中…')
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_HINT)
    }
    .width('100%')
    .padding({ top: 96 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  LoadErrorBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 12 }) {
        Text(this.loadFailed)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_DANGER)
          .width('100%')
          .textAlign(TextAlign.Center)
          .maxFontScale(1.4)
        Button('重试')
          .fontSize(FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
          .backgroundColor(COLOR_CARD_BG)
          .borderRadius(RADIUS_MD)
          .border({ width: 1, color: COLOR_PRIMARY })
          .padding({ left: 28, right: 28, top: 8, bottom: 8 })
          .accessibilityText('重新加载资料')
          .onClick(() => {
            this.loadProfileData();
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ top: 8, bottom: 8 })
    }
  }

  // —— 交互与流程 ——

  private async loadProfileData(): Promise<void> {
    this.loadFailed = '';
    try {
      const data: ProfileData = await getProfile();
      this.profileData = data;
      this.realNameValue = data.profile.userName;
      this.relationValue = data.profile.relation;
      if (data.elder !== null) {
        this.elderNameValue = data.elder.elderName;
        this.elderAgeValue = data.elder.ageAvailable ? `${data.elder.elderAge}` : '';
        this.genderValue = data.elder.gender;
        this.addressValue = data.elder.address;
      }
    } catch (err) {
      this.profileData = null;
      this.loadFailed = err instanceof BackendError ? err.message : '资料加载失败，请确认后端已启动';
    }
  }

  // 老人档案仅亲属/监护人（KINSMAN 身份组）可编辑；其余角色只读展示
  private canEditElder(): boolean {
    return this.elderData() !== null && AuthStore.currentRole().roleCode === RoleKind.KINSMAN;
  }

  private elderData(): ProfileElderData | null {
    return this.profileData === null ? null : this.profileData.elder;
  }

  private async performSave(): Promise<void> {
    if (this.saveBusy || this.profileData === null) {
      return;
    }
    // —— 本页校验（与后端规则一致，先拦住再发请求）——
    const realName = this.realNameValue.trim();
    const relation = this.relationValue.trim();
    if (realName.length === 0) {
      this.saveError = '请输入真实姓名';
      return;
    }
    if (realName.length > NAME_MAX_LENGTH) {
      this.saveError = `姓名不能超过 ${NAME_MAX_LENGTH} 个字`;
      return;
    }
    if (relation.length > 0) {
      if (relation.length > AuthLimits.RELATION_MAX) {
        this.saveError = `与老人的关系不能超过 ${AuthLimits.RELATION_MAX} 个字`;
        return;
      }
      if (!FormValidators.isRelationFormatOk(relation)) {
        this.saveError = AuthMessages.RELATION_FORMAT_ERROR;
        return;
      }
    }
    const editElder = this.canEditElder();
    const elderName = this.elderNameValue.trim();
    const ageText = this.elderAgeValue.trim();
    if (editElder) {
      if (elderName.length === 0) {
        this.saveError = '请输入老人姓名';
        return;
      }
      if (elderName.length > NAME_MAX_LENGTH) {
        this.saveError = `老人姓名不能超过 ${NAME_MAX_LENGTH} 个字`;
        return;
      }
      if (ageText.length > 0 && (!AGE_TEXT_REGEX.test(ageText) || parseInt(ageText, 10) < AGE_MIN ||
        parseInt(ageText, 10) > AGE_MAX)) {
        this.saveError = `年龄需为 ${AGE_MIN}-${AGE_MAX} 的整数`;
        return;
      }
      if (this.genderValue.trim().length > GENDER_MAX_LENGTH) {
        this.saveError = `性别不能超过 ${GENDER_MAX_LENGTH} 个字`;
        return;
      }
      if (this.addressValue.trim().length > ADDRESS_MAX_LENGTH) {
        this.saveError = `住址不能超过 ${ADDRESS_MAX_LENGTH} 个字`;
        return;
      }
    }
    // —— 提交保存 ——
    this.saveBusy = true;
    this.saveError = '';
    try {
      const profileBody: ProfileUpdateBody = {
        realName: realName,
        relation: relation
      };
      await updateProfile(profileBody);
      if (editElder) {
        const elderBody: ElderProfileUpdateBody = {
          elderName: elderName,
          elderAge: ageText.length === 0 ? null : parseInt(ageText, 10),
          gender: this.genderValue.trim(),
          address: this.addressValue.trim()
        };
        await updateElderProfile(elderBody);
      }
      // 保存成功：刷新登录态展示（姓名/关系 → 角色标签）与首页老人档案/住址，再返回
      await AuthStore.refreshUser();
      AppStore.applyLoginUser(AuthStore.currentUserName(), AuthStore.currentRoleLabel());
      await AppStore.refreshOverview();
      this.showToast('资料已保存');
      this.navStack.pop();
    } catch (err) {
      this.saveBusy = false;
      this.saveError = err instanceof BackendError ? err.message : '保存失败，请稍后重试';
    }
  }

  private setFieldFocus(field: string, focused: boolean): void {
    this.focusedField = focused ? field : '';
  }

  // 字段描边：保存失败红优先，其次聚焦品牌蓝，常态透明
  private fieldBorder(field: string): ResourceColor {
    if (this.saveError !== '') {
      return COLOR_DANGER;
    }
    if (this.focusedField === field) {
      return COLOR_PRIMARY;
    }
    return Color.Transparent;
  }

  private maskPhoneNumber(): string {
    const user = AuthStore.currentUser;
    if (user === null) {
      return '';
    }
    if (user.phoneNumber.length === 11) {
      return `${user.phoneNumber.substring(0, 3)}****${user.phoneNumber.substring(7)}`;
    }
    return user.phoneNumber;
  }

  private displayElderName(): string {
    const elder = this.elderData();
    return elder === null || elder.elderName.length === 0 ? '未填写' : elder.elderName;
  }

  private displayElderAge(): string {
    const elder = this.elderData();
    if (elder === null) {
      return '未填写';
    }
    return elder.ageAvailable ? `${elder.elderAge} 岁` : '未填写';
  }

  private displayElderGender(): string {
    const elder = this.elderData();
    return elder === null || elder.gender.length === 0 ? '未填写' : elder.gender;
  }

  private displayElderAddress(): string {
    const elder = this.elderData();
    return elder === null || elder.address.length === 0 ? '未填写' : elder.address;
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (err) {
      // toast 失败不打断保存流程
    }
  }
}

@Builder
export function EditProfileBuilder(): void {
  EditProfilePage()
}
