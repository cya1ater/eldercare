import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, KeyboardAvoidMode, window } from '@kit.ArkUI';
import { AppStore } from '../service/MonitorStore';
import { AuthStore } from '../service/AuthStore';
import { initBackendConfig } from '../service/BackendApi';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    initBackendConfig(this.context);
    AppStore.init(this.context);

    // 沉浸式全屏布局：内容延伸至状态栏与导航条区域（顶部/底部不留白），
    // 避让区高度（vp）写入 AppStorage，供各页面布局叠加内边距
    this.setupImmersiveWindow(windowStage);

    // 先恢复本地登录会话，再加载主页：保证 Index 首帧即可按登录态渲染（未登录则拉起登录页）
    AuthStore.init(this.context).catch(() => {
      hilog.error(DOMAIN, 'testTag', 'init auth store rejected');
    }).then(() => {
      // 会话恢复后同步监测数据层署名（问候语/发帖/处置人），避免冷启动展示种子默认值
      if (AuthStore.isLoggedIn()) {
        AppStore.applyLoginUser(AuthStore.currentUserName(), AuthStore.currentRoleLabel());
        AppStore.startBackendSync();
      }
      windowStage.loadContent('pages/Index', (err) => {
        if (err.code) {
          hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
          return;
        }
        hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
        // 键盘避让采用压缩模式：登录/注册长表单场景下内容区自适配上移，避免整页被键盘顶起
        try {
          windowStage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
        } catch (err) {
          hilog.error(DOMAIN, 'testTag', 'Failed to set keyboard avoid mode. Cause: %{public}s', JSON.stringify(err));
        }
      });
    });

    try {
      // 应用调色板为硬编码浅色体系，强制浅色模式，避免系统深色下拉起混色界面
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  // 全屏沉浸：设置窗口全屏布局 + 深色系统栏图标 + 避让区高度动态同步
  private setupImmersiveWindow(windowStage: window.WindowStage): void {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true)
        .catch((err: BusinessError) => {
          hilog.error(DOMAIN, 'testTag', 'Failed to set full-screen layout. Cause: %{public}s', JSON.stringify(err));
        });
      // 系统栏背景透明：透出页面渐变背景保持视觉一致；浅色背景下使用深色图标保证可读性
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: 'transparent',
        statusBarContentColor: '#17181A',
        navigationBarColor: 'transparent'
      })
        .catch((err: BusinessError) => {
          hilog.error(DOMAIN, 'testTag', 'Failed to set system bar props. Cause: %{public}s', JSON.stringify(err));
        });
      this.syncAvoidInsets(mainWindow);
      mainWindow.on('avoidAreaChange', () => {
        this.syncAvoidInsets(mainWindow);
      });
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to setup immersive window. Cause: %{public}s', JSON.stringify(err));
    }
  }

  // 将状态栏/导航条避让高度（px）换算为 vp 写入 AppStorage，页面布局按需读取
  private syncAvoidInsets(mainWindow: window.Window): void {
    try {
      const displayInfo = display.getDefaultDisplaySync();
      const density = displayInfo.densityPixels > 0 ? displayInfo.densityPixels : 3;
      const topPx = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height;
      const bottomPx = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height;
      AppStorage.setOrCreate('topAvoidVp', topPx / density);
      AppStorage.setOrCreate('bottomAvoidVp', bottomPx / density);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to sync avoid insets. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}