// ============================================================================
// 设计方向 A · 温柔非评判 (Gentle Non-Judgment) 核心设计令牌
// 暖纸底 #F5F2EC · 纯白卡 #FFFFFF · 暖米卡 #FFFDF9 · 发丝线 #EDE7DC
// 主色青瓷绿 brand #5FA8A0 / brandDeep #3E7D77 · 警示暖橙 #C07A4A · 危险 #E84026
// ============================================================================
export const COLOR_PRIMARY: string = '#3E7D77';
export const COLOR_DANGER: string = '#E84026';
export const COLOR_WARNING: string = '#D9A05B';
export const COLOR_SUCCESS: string = '#3E7D77';
export const COLOR_STRENGTH_STRONG: string = '#3E7D77';
export const COLOR_PAGE_BG: string = '#F5F2EC';
export const COLOR_CARD_BG: string = '#FFFFFF';
export const COLOR_TEXT_MAIN: string = '#2B3A38';
export const COLOR_TEXT_SUB: string = '#7A8A87';
export const COLOR_TEXT_HINT: string = '#A8B5B2';
export const COLOR_DIVIDER: string = '#EDE7DC';
export const COLOR_ICON_BG: string = '#EFEAE0';

// —— 方向 A 专属语义色（首页状态卡 / 暖提示横幅 / 等级色）——
export const COLOR_SURFACE_WARM: string = '#FFFDF9';
export const COLOR_BRAND: string = '#5FA8A0';
export const COLOR_BRAND_TINT: string = '#E8F2EE';
export const COLOR_WARM_TINT: string = '#FAE9DC';
export const COLOR_WARM_TEXT: string = '#C07A4A';
export const COLOR_WARM_SOFT: string = '#8A7460';
export const COLOR_LEVEL_HIGH: string = '#E07B4F';

export const HERO_GRADIENT_START: string = '#5FA8A0';
export const HERO_GRADIENT_END: string = '#3E7D77';
export const DANGER_GRADIENT_START: string = '#EE6E4C';
export const DANGER_GRADIENT_END: string = '#E84026';

export const CHIP_BLUE: string = '#E8F2EE';
export const CHIP_ORANGE: string = '#FAE9DC';
export const CHIP_RED: string = '#FCE7E2';
export const CHIP_GREEN: string = '#E8F2EE';
export const CHIP_GRAY: string = '#EFEAE0';

export const COLOR_HOME_ACCENT: string = '#5FA8A0';
export const COLOR_DEVICE_TEAL: string = '#3E7D77';
export const CHIP_TEAL: string = '#E8F2EE';
export const COLOR_STATUS_OK: string = '#3E7D77';
export const CHIP_OK_GREEN: string = '#E8F2EE';
export const COLOR_HOME_BAR_SOFT: string = '#BFDAD5';
export const COLOR_BAR_MUTED: string = '#DFD8CB';
export const ALERT_EMERGENCY_BG: string = '#FCE7E2';

export const HOME_HERO_GRADIENT_START: string = '#5FA8A0';
export const HOME_HERO_GRADIENT_END: string = '#3E7D77';
export const SHADOW_HOME_HERO: ShadowOptions = { radius: 24, color: 'rgba(62,125,119,0.18)', offsetX: 0, offsetY: 8 };

export const HERO_CELL_BG: string = 'rgba(255,255,255,0.20)';
export const HERO_CELL_BG_STRONG: string = 'rgba(255,255,255,0.30)';
export const HERO_TEXT_SUB: string = 'rgba(255,255,255,0.85)';

export const SHADOW_CARD: ShadowOptions = { radius: 24, color: 'rgba(43,58,56,0.07)', offsetX: 0, offsetY: 8 };
export const SHADOW_HERO: ShadowOptions = { radius: 24, color: 'rgba(62,125,119,0.18)', offsetX: 0, offsetY: 8 };
export const SHADOW_HERO_DANGER: ShadowOptions = { radius: 24, color: 'rgba(232,64,38,0.18)', offsetX: 0, offsetY: 8 };
export const SHADOW_TABBAR: ShadowOptions = { radius: 32, color: 'rgba(43,58,56,0.14)', offsetX: 0, offsetY: -12 };
export const SHADOW_PILL: ShadowOptions = { radius: 6, color: 'rgba(43,58,56,0.08)', offsetX: 0, offsetY: 2 };

export const PAGE_GRADIENT: LinearGradientOptions = {
  angle: 180,
  colors: [['#F5F2EC', 0], ['#F5F2EC', 1]]
};
export const PAGE_BG_FALLBACK: string = '#F5F2EC';

export const TABBAR_GLASS_BG: string = 'rgba(255,253,249,0.78)';
export const TABBAR_LIGHT_EDGE: string = 'rgba(255,255,255,0.65)';
export const TAB_GLOW_START: string = 'rgba(95,168,160,0.18)';
export const TAB_GLOW_END: string = 'rgba(95,168,160,0.04)';
export const TAB_GLOW_HALO: string = 'rgba(95,168,160,0.16)';
export const DANGER_GLOW_HALO: string = 'rgba(232,64,38,0.16)';
export const TABBAR_OVERLAY_INSET: number = 92;
export const TABBAR_FLOAT_HEIGHT: number = 56;
export const TABBAR_FLOAT_BOTTOM_GAP: number = 20;
export const TABBAR_BADGE_BG: string = '#E07B4F';
export const SHADOW_TABBAR_GLASS: ShadowOptions = { radius: 32, color: 'rgba(43,58,56,0.14)', offsetX: 0, offsetY: -12 };
export const SHADOW_TAB_GLOW: ShadowOptions = { radius: 8, color: 'rgba(95,168,160,0.20)', offsetX: 0, offsetY: 0 };

// ============================================================================
// 统一设计令牌（方向 A 视觉节奏：圆角 20-28 卡片 + 柔和落影 + 暖纸底）
// 全项目 UI 仅允许使用下列刻度，禁止散落魔法数字，保证视觉节奏统一
// ============================================================================

// —— 圆角刻度：微标记 4 / 小件 8 / 芯片输入 12 / 按钮卡片内件 16 / 浮层 20 / 标准卡 24 / 主视觉 28 / 胶囊 ——
export const RADIUS_XS: number = 4;
export const RADIUS_SM: number = 8;
export const RADIUS_MD: number = 12;
export const RADIUS_LG: number = 16;
export const RADIUS_XL: number = 20;
export const RADIUS_CARD: number = 24;
export const RADIUS_HERO: number = 28;
export const RADIUS_PILL: number = 999;

// —— 字号刻度（鸿蒙层级：辅助 10/12，正文 14，标题 16，页头 20，展示 24）——
export const FONT_CAPTION: number = 10;
export const FONT_AUX: number = 12;
export const FONT_BODY: number = 14;
export const FONT_TITLE: number = 16;
export const FONT_HEADER: number = 20;
export const FONT_DISPLAY: number = 24;
// 方向 A 原型补充刻度：分段条四项收敛 13 / 说明性正文 15 / 小节标题 18 / 统计大数字 36（配 w300）
export const FONT_SUB: number = 13;
export const FONT_LEAD: number = 15;
export const FONT_SUBHEAD: number = 18;
export const FONT_STAT: number = 36;

// —— 间距刻度（8vp 栅格）——
export const SPACE_XS: number = 4;
export const SPACE_SM: number = 8;
export const SPACE_MD: number = 12;
export const SPACE_LG: number = 16;
export const SPACE_XL: number = 20;
export const SPACE_XXL: number = 28;
// 页面水平边距 / 卡片内边距：全局单点维护
export const PAGE_PADDING_H: number = 20;
export const CARD_PADDING: number = 20;

// —— 方向 A 卡片材质：实色白卡 + 暖墨柔和落影（0 8px 24px rgba(43,58,56,0.07)）——
export const CARD_GLASS_BG: string = '#FFFFFF';
export const CARD_GLASS_EDGE: string = 'rgba(43,58,56,0.05)';
export const CARD_GLASS_BLUR: number = 24;
// 互动控件底色（返回键/退出胶囊/悬浮按钮等，实色白 + 柔影）
export const GLASS_CONTROL_BG: string = 'rgba(255,255,255,0.92)';
// 模态浮层遮罩（登录/注册页演示账号、找回密码面板共用）
export const COLOR_MODAL_MASK: string = 'rgba(43,58,56,0.35)';

// —— 分段选择器（页签内筛选/周期切换统一控件）：暖米轨道 + 白色滑块 ——
export const SEGMENT_TRACK_BG: string = '#EFEAE0';
// 轨道固定高（vp）：滑块高度按 100% 解析依赖显式轨道高，自适应父级会把 '100%' 解析成
// 整页剩余高度，导致轨道撑满全页、挤掉同页 List/Scroll 的 layoutWeight 空间
export const SEGMENT_TRACK_H: number = 38;
export const SHADOW_SEGMENT: ShadowOptions = { radius: 8, color: 'rgba(43,58,56,0.08)', offsetX: 0, offsetY: 2 };
export const SHADOW_NONE: ShadowOptions = { radius: 0, color: 'rgba(0,0,0,0)', offsetX: 0, offsetY: 0 };

// —— 方向 A 原型补充：设备网关浅色副文案 / 网关卡页脚分隔线 / 圆头柱图配色 ——
export const COLOR_DEVICE_SUB: string = '#5F7A75';
export const GATEWAY_FOOTER_LINE: string = 'rgba(95,168,160,0.35)';
export const CHART_BAR_SOFT: string = 'rgba(95,168,160,0.72)';
export const CHART_BAR_NOW: string = 'rgba(95,168,160,0.30)';
