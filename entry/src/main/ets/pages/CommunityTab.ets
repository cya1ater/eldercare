import { AuthStore } from '../service/AuthStore';
import { RoleKind, RolePermission } from '../model/AuthModels';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../service/MonitorStore';
import { CommunityPost, CommunityTopicKind, PostComment } from '../model/MonitorModels';
import {
  COLOR_BRAND_TINT,
  COLOR_DANGER,
  COLOR_DIVIDER,
  COLOR_ICON_BG,
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  COLOR_TEXT_MAIN,
  COLOR_TEXT_SUB,
  FONT_AUX,
  FONT_BODY,
  FONT_LEAD,
  FONT_SUBHEAD,
  FONT_TITLE,
  PAGE_PADDING_H,
  RADIUS_LG,
  RADIUS_MD,
  RADIUS_PILL,
  TABBAR_OVERLAY_INSET
} from '../common/AppTheme';
import { formatAgoText } from '../common/FormatUtils';
import { bottomAvoidInset, topAvoidInset } from '../common/SafeAreaKit';
import { CardShell, EmptyStateView, SegmentTabsView, TabPageHeaderView } from '../components/MonitorWidgets';

/**
 * 社区页（方向 A 原型）：
 * - 页头纯标题「社区」+ 四分类分段条（自动收敛 13 号字防溢出）；
 * - 发布入口：全宽 1.5 虚线安静按钮（提示语居左 + 加号居右），点开白卡发布表单；
 * - 帖子：白卡独立成块，30px 品牌色头像 + 「姓名 15/500 + 身份 + 时间」单行头，
 *   正文 14 次级灰绿（行高 23），页脚文字化「赞 X · 评论 Y」（点赞保留粒子动效）。
 */
@ComponentV2
export struct CommunityTabView {
  @Param navStackValue: NavPathStack = new NavPathStack();
  @Local publisherOpen: boolean = false;
  @Local publishText: string = '';
  @Local publishTopicIdx: number = 0;
  @Local filterMode: number = 0;
  @Local expandedPostId: string = '';
  @Local commentDraft: string = '';
  @Local commentSending: boolean = false;

  build() {
    Column() {
      this.HeaderBuilder()
      List() {
        ListItemGroup() {
          ListItem() {
            Column() {
              if (AuthStore.hasPermission(RolePermission.POST_COMMUNITY)) {
                if (this.publisherOpen) {
                  this.PublisherFormBuilder()
                } else {
                  this.PublisherEntryBuilder()
                }
              }

              if (this.filteredPosts().length === 0) {
                EmptyStateView({ emptyMessage: '该分类下暂无内容，快来抢沙发吧' })
              } else {
                ForEach(this.filteredPosts(), (postItem: CommunityPost) => {
                  this.PostCardBuilder(postItem)
                }, (postItem: CommunityPost) => postItem.postId)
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
    .padding({ top: topAvoidInset() + 8 })
  }

  @Builder
  HeaderBuilder() {
    Column({ space: 12 }) {
      TabPageHeaderView({ headerTitle: '社区' })
      if (AuthStore.bindingStatus !== 'APPROVED') {
        Text('老人关联与身份申请待后台核验，当前社区只读')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
      }
      this.FilterTabsBuilder()
    }
    .width('100%')
    .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H, bottom: 8 })
  }

  // 发布入口：全宽 1.5 虚线安静按钮（原型 CommunityScreenA：提示语居左 + 加号居右）
  @Builder
  PublisherEntryBuilder() {
    Row() {
      Text('和大家分享照护经验，或向邻居求助')
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_SUB)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(FONT_SUBHEAD)
        .fontColor([COLOR_TEXT_SUB])
        .margin({ left: 12 })
    }
    .width('100%')
    .height(46)
    .padding({ left: 15, right: 15 })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
    .borderRadius(RADIUS_LG)
    .border({ width: 1.5, color: COLOR_DIVIDER, style: BorderStyle.Dashed })
    .margin({ bottom: 12 })
    .onClick(() => {
      this.publisherOpen = true;
    })
  }

  @Builder
  PublisherFormBuilder() {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 12 }) {
        Text('发布新动态')
          .fontSize(FONT_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT_MAIN)
          .width('100%')

        TextArea({ text: this.publishText, placeholder: '分享你的照护经验，或说说遇到的问题…' })
          .width('100%')
          .height(88)
          .fontSize(FONT_BODY)
          .backgroundColor(COLOR_ICON_BG)
          .borderRadius(RADIUS_MD)
          .onChange((textValue: string) => {
            this.publishText = textValue;
          })

        Row({ space: 8 }) {
          Text('经验分享')
            .fontSize(FONT_AUX)
            .fontWeight(this.publishTopicWeight(0))
            .fontColor(this.publishTopicColor(0))
            .backgroundColor(this.publishTopicBg(0))
            .borderRadius(RADIUS_MD)
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .onClick(() => {
              this.publishTopicIdx = 0;
            })
          Text('求助问答')
            .fontSize(FONT_AUX)
            .fontWeight(this.publishTopicWeight(1))
            .fontColor(this.publishTopicColor(1))
            .backgroundColor(this.publishTopicBg(1))
            .borderRadius(RADIUS_MD)
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .onClick(() => {
              this.publishTopicIdx = 1;
            })
          // 社区通知：网格员/管理员/物业专属（物业服务通知是“物业+养老”的关键触点）
          if (this.canPublishNotice()) {
            Text('社区通知')
              .fontSize(FONT_AUX)
              .fontWeight(this.publishTopicWeight(2))
              .fontColor(this.publishTopicColor(2))
              .backgroundColor(this.publishTopicBg(2))
              .borderRadius(RADIUS_MD)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .onClick(() => {
                this.publishTopicIdx = 2;
              })
          }
        }
        .width('100%')

        Row({ space: 10 }) {
          Button('取消')
            .fontSize(FONT_BODY)
            .height(38)
            .borderRadius(RADIUS_PILL)
            .padding({ left: PAGE_PADDING_H, right: PAGE_PADDING_H })
            .backgroundColor(COLOR_ICON_BG)
            .fontColor(COLOR_TEXT_SUB)
            .onClick(() => {
              this.closePublisher();
            })
          Button('发布')
            .fontSize(FONT_BODY)
            .height(38)
            .borderRadius(RADIUS_PILL)
            .layoutWeight(1)
            .backgroundColor(COLOR_PRIMARY)
            .fontColor(Color.White)
            .onClick(() => {
              this.submitPublish();
            })
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  FilterTabsBuilder() {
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

  // 帖子白卡：30px 品牌色头像 + 「姓名 + 身份 + 时间」单行头（原型 CommunityScreenA）
  @Builder
  PostCardBuilder(postItem: CommunityPost) {
    CardShell({ cardMarginBottom: 12 }) {
      Column({ space: 8 }) {
        Row({ space: 10 }) {
          Column() {
            Text(this.avatarText(postItem.authorName))
              .fontSize(FONT_BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_PRIMARY)
          }
          .width(30)
          .height(30)
          .borderRadius(RADIUS_PILL)
          .backgroundColor(COLOR_BRAND_TINT)
          .justifyContent(FlexAlign.Center)

          Text(postItem.authorName)
            .fontSize(FONT_LEAD)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(postItem.authorRole)
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Text(formatAgoText(postItem.publishTime, AppStore.nowMs))
            .fontSize(FONT_BODY)
            .fontColor(COLOR_TEXT_HINT)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(postItem.content)
          .fontSize(FONT_BODY)
          .fontColor(COLOR_TEXT_SUB)
          .lineHeight(23)
          .width('100%')

        this.PostFooterBuilder(postItem)

        if (this.expandedPostId === postItem.postId) {
          this.ExpandedCommentsBuilder(postItem)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // 页脚：文字化「赞 X · 评论 Y」（原型无胶囊底图，点赞保留粒子动效）
  @Builder
  PostFooterBuilder(postItem: CommunityPost) {
    Row({ space: 6 }) {
      LikeActionView({
        post: postItem,
        onLike: (): void => {
          AppStore.togglePostLike(postItem.postId);
        }
      })
      Text('·')
        .fontSize(FONT_BODY)
        .fontColor(COLOR_TEXT_HINT)
      Text(this.commentActionText(postItem))
        .fontSize(FONT_BODY)
        .fontColor(this.expandedPostId === postItem.postId ? COLOR_TEXT_MAIN : COLOR_TEXT_SUB)
        .onClick(() => {
          this.toggleComments(postItem.postId);
        })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  // 展开态：评论气泡列表 + 评论输入行（无发布权限仅展示评论）
  @Builder
  ExpandedCommentsBuilder(postItem: CommunityPost) {
    Column({ space: 8 }) {
      if (postItem.comments.length > 0) {
        Column({ space: 6 }) {
          ForEach(postItem.comments, (commentItem: PostComment) => {
            Column({ space: 2 }) {
              Text(commentItem.authorName)
                .fontSize(FONT_AUX)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT_MAIN)
              Text(commentItem.content)
                .fontSize(FONT_AUX)
                .fontColor(COLOR_TEXT_SUB)
                .lineHeight(18)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(8)
            .borderRadius(RADIUS_MD)
            .backgroundColor(COLOR_ICON_BG)
          }, (commentItem: PostComment) => commentItem.commentId)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      } else {
        Text('还没有评论，来抢第一条回复吧')
          .fontSize(FONT_AUX)
          .fontColor(COLOR_TEXT_HINT)
          .width('100%')
      }

      if (AuthStore.hasPermission(RolePermission.POST_COMMUNITY)) {
        Row({ space: 6 }) {
          TextInput({ text: this.commentDraft, placeholder: '写评论，和邻居交流…' })
            .layoutWeight(1)
            .height(36)
            .fontSize(FONT_AUX)
            .fontColor(COLOR_TEXT_MAIN)
            .placeholderColor(COLOR_TEXT_HINT)
            .caretColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_ICON_BG)
            .borderRadius(RADIUS_MD)
            .padding({ left: 10, right: 10 })
            .onChange((value: string): void => {
              this.commentDraft = value;
            })
          Button(this.commentSendText())
            .fontSize(FONT_AUX)
            .height(36)
            .borderRadius(RADIUS_PILL)
            .padding({ left: 12, right: 12 })
            .backgroundColor(COLOR_PRIMARY)
            .fontColor(Color.White)
            .enabled(!this.commentSending)
            .onClick(() => {
              this.submitComment(postItem.postId);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 2 })
  }

  private closePublisher(): void {
    this.publisherOpen = false;
    this.publishText = '';
    this.publishTopicIdx = 0;
  }

  private async submitPublish(): Promise<void> {
    if (this.publishText.trim().length === 0) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: '请先输入要发布的内容', duration: 2000 });
      } catch (err) {
        hilog.error(0x0501, 'CommunityTab', 'show toast failed: %{public}s', JSON.stringify(err));
      }
      return;
    }
    if (this.publishTopicIdx === 2 && !this.canPublishNotice()) {
      this.publishTopicIdx = 0;
    }
    let topicKind: CommunityTopicKind = CommunityTopicKind.SHARE;
    if (this.publishTopicIdx === 1) {
      topicKind = CommunityTopicKind.HELP;
    } else if (this.publishTopicIdx === 2) {
      topicKind = CommunityTopicKind.NOTICE;
    }
    const publishError = await AppStore.addCommunityPost(this.publishText, topicKind);
    if (publishError !== '') {
      try {
        this.getUIContext().getPromptAction().showToast({ message: publishError, duration: 2500 });
      } catch (err) {
        hilog.error(0x0501, 'CommunityTab', 'show toast failed: %{public}s', JSON.stringify(err));
      }
      return;
    }
    this.closePublisher();
    try {
      this.getUIContext().getPromptAction().showToast({ message: '发布成功，感谢你的分享', duration: 2000 });
    } catch (err) {
      hilog.error(0x0501, 'CommunityTab', 'show toast failed: %{public}s', JSON.stringify(err));
    }
  }

  // 社区通知发布门槛：与后端 community.js 一致（网格员/管理员/物业）
  private canPublishNotice(): boolean {
    const roleCode = AuthStore.currentRoleCode();
    return roleCode === RoleKind.GRID_WORKER || roleCode === RoleKind.ADMIN ||
      roleCode === RoleKind.PROPERTY;
  }

  private publishTopicWeight(idx: number): FontWeight {
    return this.publishTopicIdx === idx ? FontWeight.Medium : FontWeight.Normal;
  }

  private publishTopicColor(idx: number): string {
    return this.publishTopicIdx === idx ? COLOR_PRIMARY : COLOR_TEXT_HINT;
  }

  private publishTopicBg(idx: number): string {
    return this.publishTopicIdx === idx ? COLOR_BRAND_TINT : COLOR_ICON_BG;
  }

  private filterLabels(): string[] {
    const labels: string[] = [];
    labels.push(`全部 ${AppStore.communityPosts.length.toString()}`);
    labels.push(`经验分享 ${this.countByTopic(CommunityTopicKind.SHARE).toString()}`);
    labels.push(`求助问答 ${this.countByTopic(CommunityTopicKind.HELP).toString()}`);
    labels.push(`社区公告 ${this.countByTopic(CommunityTopicKind.NOTICE).toString()}`);
    return labels;
  }

  private countByTopic(topicKind: CommunityTopicKind): number {
    let count = 0;
    for (let i = 0; i < AppStore.communityPosts.length; i++) {
      if (AppStore.communityPosts[i].topicKind === topicKind) {
        count += 1;
      }
    }
    return count;
  }

  private filteredPosts(): CommunityPost[] {
    if (this.filterMode === 1) {
      return AppStore.communityPosts.filter((p: CommunityPost): boolean => p.topicKind === CommunityTopicKind.SHARE);
    }
    if (this.filterMode === 2) {
      return AppStore.communityPosts.filter((p: CommunityPost): boolean => p.topicKind === CommunityTopicKind.HELP);
    }
    if (this.filterMode === 3) {
      return AppStore.communityPosts.filter((p: CommunityPost): boolean => p.topicKind === CommunityTopicKind.NOTICE);
    }
    return AppStore.communityPosts;
  }

  private toggleComments(postId: string): void {
    this.commentDraft = '';
    if (this.expandedPostId === postId) {
      this.expandedPostId = '';
    } else {
      this.expandedPostId = postId;
    }
  }

  private commentSendText(): string {
    return this.commentSending ? '发送中…' : '发送';
  }

  private async submitComment(postId: string): Promise<void> {
    if (this.commentSending) {
      return;
    }
    const text = this.commentDraft.trim();
    if (text.length === 0) {
      this.showCommentToast('请先输入评论内容');
      return;
    }
    this.commentSending = true;
    const commentError = await AppStore.addComment(postId, text);
    this.commentSending = false;
    if (commentError !== '') {
      this.showCommentToast(commentError);
      return;
    }
    this.commentDraft = '';
    this.showCommentToast('评论已发布');
  }

  private showCommentToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (err) {
      hilog.error(0x0501, 'CommunityTab', 'show toast failed: %{public}s', JSON.stringify(err));
    }
  }

  private commentActionText(postItem: CommunityPost): string {
    if (this.expandedPostId === postItem.postId && postItem.comments.length > 0) {
      return '收起评论';
    }
    return `评论 ${postItem.comments.length.toString()}`;
  }

  private avatarText(authorName: string): string {
    if (authorName.length > 0) {
      return authorName.substring(0, 1);
    }
    return '友';
  }
}

/**
 * 点赞粒子：以按钮中心为原点向外飞散。
 * 初始 dx/dy = 0、opacity = 1、scale = 1，animateTo 时写入目标位移并淡出缩小。
 */
@ObservedV2
class LikeParticle {
  id: string;
  targetX: number;
  targetY: number;
  @Trace dx: number = 0;
  @Trace dy: number = 0;
  @Trace opacity: number = 1;
  @Trace scale: number = 1;
  @Trace color: string;
  @Trace size: number;

  constructor(id: string, targetX: number, targetY: number, color: string, size: number) {
    this.id = id;
    this.targetX = targetX;
    this.targetY = targetY;
    this.color = color;
    this.size = size;
  }
}

/**
 * 点赞文字按钮（原型 CommunityScreenA 页脚「赞 X」）：
 * 纯文字无底图，未点赞次级灰绿、已点赞红色 500；点击先回写后端，
 * 未点赞状态下触发心形粒子爆开（动效保留）。
 */
@ComponentV2
struct LikeActionView {
  // 直接持有帖子对象：likedByMe / likeCount 是 @Trace 字段，
  // 配合 fetchCommunity 复用同一对象，点赞修改后子组件能直接刷新。
  @Param post: CommunityPost = new CommunityPost('', '', '', CommunityTopicKind.SHARE, '', 0, 0, false, []);
  @Event onLike: () => void = (): void => {};
  @Local particles: LikeParticle[] = [];

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.likeText())
        .fontSize(FONT_BODY)
        .fontWeight(this.post.likedByMe ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.post.likedByMe ? COLOR_DANGER : COLOR_TEXT_SUB)
        .zIndex(1)
        .onClick(() => {
          this.handleTap();
        })

      ForEach(this.particles, (particle: LikeParticle) => {
        SymbolGlyph($r('sys.symbol.heart_fill'))
          .fontSize(particle.size)
          .fontColor([particle.color])
          .opacity(particle.opacity)
          .scale({ x: particle.scale, y: particle.scale })
          .translate({ x: particle.dx, y: particle.dy })
          .zIndex(2)
          .hitTestBehavior(HitTestMode.None)
      }, (particle: LikeParticle) => particle.id)
    }
    .clip(false)
  }

  private likeText(): string {
    return `赞 ${this.post.likeCount.toString()}`;
  }

  private handleTap(): void {
    const wasLiked = this.post.likedByMe;
    this.onLike();
    if (!wasLiked) {
      this.spawnBurst();
    }
  }

  private spawnBurst(): void {
    const colors: string[] = [
      COLOR_DANGER, COLOR_PRIMARY, '#FF8A80', '#FFC15E'
    ];
    const list: LikeParticle[] = [];
    for (let i = 0; i < 16; i++) {
      const angle = (Math.PI * 2 * i) / 16 + (Math.random() - 0.5) * 0.4;
      const distance = 28 + Math.random() * 24;
      const color = colors[i % colors.length];
      const size = 10 + Math.floor(Math.random() * 8);
      list.push(new LikeParticle(`lp-${Date.now()}-${i}`,
        Math.cos(angle) * distance, Math.sin(angle) * distance, color, size));
    }
    this.particles = list;
    // 先让粒子以初始状态渲染一帧，再启动位移动画，避免首帧直接落在终点
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 1300, curve: Curve.EaseOut }, () => {
        for (let i = 0; i < list.length; i++) {
          const particle = list[i];
          particle.dx = particle.targetX;
          particle.dy = particle.targetY;
          particle.opacity = 0;
          particle.scale = 0.2;
        }
      });
    }, 16);
    setTimeout(() => {
      this.particles = [];
    }, 1500);
  }
}
