import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import { RolePermission } from '../model/AuthModels';
import { HomeTabView } from './HomeTab';
import { AlertTabView } from './AlertTab';
import { CommunityTabView } from './CommunityTab';
import { StatsTabView } from './StatsTab';
import { DeviceTabView } from './DeviceTab';
import { MineTabView } from './MineTab';
import {
  COLOR_PRIMARY,
  COLOR_TEXT_HINT,
  FONT_CAPTION,
  PAGE_BG_FALLBACK,
  PAGE_GRADIENT,
  RADIUS_PILL,
  TABBAR_BADGE_BG,
  TABBAR_FLOAT_BOTTOM_GAP,
  TABBAR_FLOAT_HEIGHT
} from '../common/AppTheme';
import { bottomAvoidInset } from '../common/SafeAreaKit';

const LOG_DOMAIN: number = 0x0501;
const LOG_TAG: string = 'Index';

/**
 * 主框架：登录门禁 + 按角色权限过滤的多角色实时监测入口（方向 A 温柔非评判 + HdsTabs 悬浮胶囊）。
 * - 未登录：主内容区渲染空占位，onPageShow 拉起 LoginPage（系统路由表）；
 *   登录成功由 LoginPage pop 返回，退出登录由 HomeTab 再次 push LoginPage。
 * - 已登录：HdsTabs 承载首页/预警/社区/统计/设备/我的六个页签，开启 barFloatingStyle
 *   悬浮胶囊样式 + 沉浸光感系统材质（设备支持 IMMERSIVE 时取官方最高档 EXQUISITE，
 *   不支持时按官方最佳实践回退 ADAPTIVE + SMOOTH，避免卡顿发热）；
 *   页签为逐项 CustomBuilder：选中态品牌青绿、未选灰绿，预警项叠加未处置数角标；
 * - 键盘唤起时 barHeight 归零隐藏悬浮页签，避免被窗口压缩后浮到键盘上方；
 * - 窗口为全屏沉浸布局，渐变背景自状态栏延伸至导航条；
 *   页签列表由 AuthStore.hasPermission 动态过滤，监测入口随角色自动收敛。
 */
@Entry
@ComponentV2
struct Index {
  navStack: NavPathStack = new NavPathStack();
  @Local activeTabIndex: number = 0;
  // 键盘唤起时隐藏底部悬浮页签
  @Local keyboardVisible: boolean = false;
  private hdsController: HdsTabsController = new HdsTabsController();
  private mainWindow: window.Window | null = null;
  // 沉浸光感材质参数：aboutToAppear 按设备能力解析（IMMERSIVE→EXQUISITE，否则 ADAPTIVE→SMOOTH）
  private materialTypeValue: hdsMaterial.MaterialType = hdsMaterial.MaterialType.ADAPTIVE;
  private materialLevelValue: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.SMOOTH;

  aboutToAppear(): void {
    this.resolveSystemMaterial();
    this.registerKeyboardListener();
  }

  aboutToDisappear(): void {
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('keyboardHeightChange');
      } catch (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'off keyboard listener failed: %{public}s', JSON.stringify(err));
      }
      this.mainWindow = null;
    }
    AppStore.stopTick();
  }

  onPageShow(): void {
    this.ensureLoginIfNeeded();
    this.activeTabIndex = this.effectiveTabIndex();
    // 首帧布局/状态恢复后强制对齐一次（登录返回/角色切换后索引可能变化）
    setTimeout(() => {
      this.activeTabIndex = this.effectiveTabIndex();
      this.hdsController.changeIndex(this.activeTabIndex);
    }, 120);
  }

  build() {
    Navigation(this.navStack) {
      if (!AuthStore.isLoggedIn()) {
        // 未登录占位：登录页以 NavDestination 覆盖于其上，避免监测数据直出
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(PAGE_BG_FALLBACK)
          .linearGradient(PAGE_GRADIENT)
      } else {
        HdsTabs({ controller: this.hdsController, index: this.effectiveTabIndex() }) {
          ForEach(this.visibleTabs(), (tabItem: MainTabSpec, tabIdx: number) => {
            TabContent() {
              Column() {
                this.TabContentHost(tabItem)
              }
              .width('100%')
              .height('100%')
            }
            .tabBar(this.TabBarItemHost(tabItem, tabIdx))
          }, (tabItem: MainTabSpec) => tabItem.tabId.toString())
        }
        .width('100%')
        .height('100%')
        // 悬浮样式三约束（官方指南）：页签栏置底 + 横向布局 + 悬浮于内容之上
        .barPosition(BarPosition.End)
        .vertical(false)
        .barOverlap(true)
        .barHeight(this.keyboardVisible ? 0 : TABBAR_FLOAT_HEIGHT)
        // 关闭自带整页横滑动效，页面切换只走轻推淡入
        .animationDuration(0)
        // 支持在页面内容区左右滑动切页；上下滚动仍由各页 Scroll/List 处理
        .scrollable(true)
        .backgroundColor(PAGE_BG_FALLBACK)
        .linearGradient(PAGE_GRADIENT)
        .barFloatingStyle({
          barBottomMargin: Math.max(TABBAR_FLOAT_BOTTOM_GAP, bottomAvoidInset()),
          systemMaterialEffect: {
            materialType: this.materialTypeValue,
            materialLevel: this.materialLevelValue
          }
        })
        .onChange((index: number) => {
          if (index === this.activeTabIndex) {
            return;
          }
          this.activeTabIndex = index;
        })
      }
    }
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
  }

  // 页签内容宿主：按 tabId 装载对应监测视图
  @Builder
  TabContentHost(tabItem: MainTabSpec) {
    if (tabItem.tabId === 0) {
      HomeTabView({ navStackValue: this.navStack })
    } else if (tabItem.tabId === 1) {
      AlertTabView({ navStackValue: this.navStack })
    } else if (tabItem.tabId === 2) {
      CommunityTabView({ navStackValue: this.navStack })
    } else if (tabItem.tabId === 3) {
      StatsTabView({ navStackValue: this.navStack })
    } else if (tabItem.tabId === 4) {
      DeviceTabView({ navStackValue: this.navStack })
    } else {
      MineTabView({ navStackValue: this.navStack })
    }
  }

  /**
   * 底栏页签项（渲染于 HdsTabs 悬浮玻璃背板之上，逐项 CustomBuilder）：
   * 图标 22 + 文字 12，选中态品牌青绿、未选灰绿；
   * 预警项在图标右上角叠加未处置数角标（#E07B4F 白字）；
   * 背板沉浸光感材质由 barFloatingStyle 的 systemMaterialEffect 统一接管。
   */
  @Builder
  TabBarItemHost(tabItem: MainTabSpec, tabIdx: number) {
    Column({ space: 3 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        SymbolGlyph(tabItem.tabIcon)
          .fontSize(22)
          .fontColor([this.isTabSelected(tabIdx) ? COLOR_PRIMARY : COLOR_TEXT_HINT])
          .animation({ duration: 400, curve: Curve.EaseInOut })

        if (tabItem.tabId === 1 && this.alertBadgeCount() > 0) {
          Text(this.alertBadgeText())
            .fontSize(FONT_CAPTION)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .backgroundColor(TABBAR_BADGE_BG)
            .borderRadius(RADIUS_PILL)
            .constraintSize({ minWidth: 14 })
            .height(14)
            .padding({ left: 3, right: 3 })
            .textAlign(TextAlign.Center)
            .offset({ x: 4, y: -3 })
        }
      }
      .width(24)
      .height(24)

      Text(tabItem.tabLabel)
        .fontSize(FONT_CAPTION)
        .fontWeight(this.isTabSelected(tabIdx) ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.isTabSelected(tabIdx) ? COLOR_PRIMARY : COLOR_TEXT_HINT)
        .animation({ duration: 400, curve: Curve.EaseInOut })
    }
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .accessibilityText(`${tabItem.tabLabel}页签${this.isTabSelected(tabIdx) ? '，当前选中' : ''}`)
  }

  /**
   * 沉浸光感材质档位解析（官方最佳实践）：
   * 设备支持 IMMERSIVE 材质 → IMMERSIVE + EXQUISITE（官方最高档）；
   * 不支持或查询失败 → ADAPTIVE + SMOOTH，降低低算力设备卡顿发热风险。
   */
  private resolveSystemMaterial(): void {
    this.materialTypeValue = hdsMaterial.MaterialType.ADAPTIVE;
    this.materialLevelValue = hdsMaterial.MaterialLevel.SMOOTH;
    try {
      const supportedTypes: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
      if (supportedTypes.includes(hdsMaterial.MaterialType.IMMERSIVE)) {
        this.materialTypeValue = hdsMaterial.MaterialType.IMMERSIVE;
        this.materialLevelValue = hdsMaterial.MaterialLevel.EXQUISITE;
      }
      hilog.info(LOG_DOMAIN, LOG_TAG,
        'system material: supported=%{public}s type=%{public}d level=%{public}d',
        JSON.stringify(supportedTypes), this.materialTypeValue, this.materialLevelValue);
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'getSystemMaterialTypes failed: %{public}s', JSON.stringify(err));
    }
  }

  // 键盘高度监听：>0 时隐藏悬浮底栏，避免底栏被压缩后浮到键盘上方
  private registerKeyboardListener(): void {
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext === undefined) {
        return;
      }
      window.getLastWindow(hostContext).then((win: window.Window) => {
        this.mainWindow = win;
        try {
          win.on('keyboardHeightChange', (height: number) => {
            this.keyboardVisible = height > 0;
          });
        } catch (err) {
          hilog.error(LOG_DOMAIN, LOG_TAG, 'on keyboard listener failed: %{public}s', JSON.stringify(err));
        }
      }).catch((err: BusinessError) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, 'getLastWindow failed: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'register keyboard listener failed: %{public}s', JSON.stringify(err));
    }
  }

  // 冷启动/回到页面时校验登录态：未登录且栈内无页面时拉起登录页（防重复压栈）
  private ensureLoginIfNeeded(): void {
    if (AuthStore.isLoggedIn() || this.navStack.size() > 0) {
      return;
    }
    this.navStack.pushDestination({ name: 'LoginPage' })
      .catch((err: BusinessError) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, 'push login page failed: %{public}s', JSON.stringify(err));
      });
  }

  // 页签定义与权限过滤：新增角色/调整权限无需改此结构，ROLE_DEFINITIONS 单点维护。
  // 「我的」是账号管理入口（切换账号/退出登录/个人资料），任何已登录用户都必须可见，
  // requiredPerm 为 null 表示不设权限门槛——否则低权限角色（如最小数据范围的邻居）
  // 会被困在应用里，无法进入「我的」切换账号或退出登录。
  private visibleTabs(): MainTabSpec[] {
    const allTabs: MainTabSpec[] = [
      new MainTabSpec(0, $r('sys.symbol.house'), '首页', RolePermission.VIEW_REALTIME),
      new MainTabSpec(1, $r('sys.symbol.bell'), '预警', RolePermission.VIEW_ALERTS),
      new MainTabSpec(2, $r('sys.symbol.person'), '社区', RolePermission.VIEW_COMMUNITY),
      new MainTabSpec(3, $r('sys.symbol.doc_text'), '统计', RolePermission.VIEW_STATS),
      new MainTabSpec(4, $r('sys.symbol.house_equipment'), '设备', RolePermission.VIEW_DEVICES),
      new MainTabSpec(5, $r('sys.symbol.person_fill'), '我的', null)
    ];
    return allTabs.filter((t: MainTabSpec): boolean =>
      t.requiredPerm === null || AuthStore.hasPermission(t.requiredPerm));
  }

  // 角色切换后 activeTabIndex 可能越界，统一收敛到合法区间
  private effectiveTabIndex(): number {
    const tabs = this.visibleTabs();
    if (this.activeTabIndex >= 0 && this.activeTabIndex < tabs.length) {
      return this.activeTabIndex;
    }
    return 0;
  }

  private isTabSelected(tabIdx: number): boolean {
    return this.effectiveTabIndex() === tabIdx;
  }

  private alertBadgeCount(): number {
    return AppStore.getUnhandledCount();
  }

  private alertBadgeText(): string {
    const count = this.alertBadgeCount();
    return count > 99 ? '99+' : count.toString();
  }
}

// 底栏页签描述：tabId 唯一标识 + 可见性所需权限点（null = 无门槛，任何已登录用户可见）
class MainTabSpec {
  tabId: number;
  tabIcon: Resource;
  tabLabel: string;
  requiredPerm: RolePermission | null;

  constructor(tabId: number, tabIcon: Resource, tabLabel: string, requiredPerm: RolePermission | null) {
    this.tabId = tabId;
    this.tabIcon = tabIcon;
    this.tabLabel = tabLabel;
    this.requiredPerm = requiredPerm;
  }
}
