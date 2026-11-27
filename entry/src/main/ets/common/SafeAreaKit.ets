/**
 * 全屏沉浸式布局的安全区避让辅助：
 * EntryAbility 在设置窗口全屏布局后，将状态栏/导航条避让高度（vp）写入 AppStorage，
 * 各页面布局时读取并叠加到顶部/底部内边距，保证内容延伸至全屏的同时不被系统栏遮挡。
 */
export function topAvoidInset(): number {
  return AppStorage.get<number>('topAvoidVp') ?? 0;
}

export function bottomAvoidInset(): number {
  return AppStorage.get<number>('bottomAvoidVp') ?? 0;
}
