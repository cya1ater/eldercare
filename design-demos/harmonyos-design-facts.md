# HarmonyOS 7 空间美学与官方设计规范事实摘要

> 来源：华为开发者官网（`design-guides` / `guidebook` / `harmonyos-releases` / `arkts-immersive-light-sense` / `ui-design-hdseffect`，检索于 2026-11-09）。所有数字与接口均出自官方文档原文。

## 一、HarmonyOS 7 空间美学核心理念（Spatial Aesthetics）

设计哲学「One Harmonious Universe」，核心在于将物理世界的光影、材质与空间深度映射至数字世界：

1. **沉浸光感材质（Immersive Light-Sense Material，`@kit.ArkUI` `uiMaterial`）**：
   - 通过**材质滤镜、折射、高光、阴影**多层效果叠加，让底层环境光与内容透过材质层自然透出，建立**Z 轴空间纵深连续性**，消除控件与内容层的生硬割裂感。
   - **五级空间厚度（`uiMaterial.ImmersiveStyle`）**：`ULTRA_THIN`（0 超薄，强透射）、`THIN`（1 薄）、`REGULAR`（2 常规）、`THICK`（3 厚）、`ULTRA_THICK`（4 超厚，强模糊）。
   - **空间交互反馈（API 26.0.0+）**：
     - `interactive: true`：开启**弹性交互形变**，按压时材质产生空间弹性缩放，松手回弹。
     - `lightEffect`（`LightEffectOptions`）：开启**光感流光跟随**，手指触摸或状态激活时，材质表面呈现动态光感折射。
     - `materialColor`：为半透明材质滤镜混合一层色调，保持通透感同时表达语义。
   - **最佳实践红线**：开启 `systemMaterial` 的组件必须将 `backgroundColor` 设为 `Color.Transparent`（或高透色彩），否则不透明纯色会遮挡折射层；沉浸光感作为稀缺视觉资源，优先用于**底部悬浮页签栏（`barFloatingStyle` + `barOverlap(true)`）、顶部导航栏（`BarStyle.STACK`）、关键状态浮层与气泡（`TipsOptions.systemMaterial`）**，避免大面积滥用导致功耗上升。

2. **HDS 空间光影视效（`@kit.UIDesignKit` `hdsEffect`）**：
   - **组件点光源（`pointLight`）**：支持 `PointLightSourceType`（`SOFT` 柔和光源 / `BRIGHT` 明亮光源）照亮自身及周围标记为受光（`illuminatedType: BORDER | CONTENT | BORDER_CONTENT | DEFAULT_FEATHERING_BORDER`）的组件，最多 12 个光源交互，营造真实物理空间中的边缘受光高光（Rim Light）与羽化光晕。
   - **双边边缘流光与背景流光（`shaderEffect`）**：`DUAL_EDGE_FLOW_LIGHT`（沿容器周长流动的双边流光）与 `UV_BACKGROUND_FLOW_LIGHT`（空间环境背景流光），适用于守护状态环、紧急报警态势感知。
   - **按压空间阴影（`pressShadow`）**：`BLEND_GRADIENT`（椭圆形径向高光叠加）与 `BLEND_WHITE`，赋予按钮真实的 Z 轴按压深度。
   - **空间模糊过渡**：`Gradient Blur`（空间维度渐强/渐弱模糊）与 `Transition Blur`（均匀过渡模糊）。

## 二、字体排版规范

- 系统默认字体 **HarmonyOS Sans（鸿蒙黑体）**：无衬线字体，禁止衬线体与花体。
- 字号层级（phone，vp）：
  - `Display_L / M / S`（Light 300）：56 / 48 / 38 vp（大数字焦点）
  - `Title_L / M / S`（Bold 700）：30 / 24 / 20 vp
  - `Subtitle_L / M / S`（Medium 500）：18 / 16 / 14 vp
  - `Body_L / M / S`（Medium / Regular）：16 / 14 / 12 vp
  - `Caption_L / M / S`（Medium）：12 / 10 vp

## 三、色彩与对比度规范

- 默认高亮色：**宇宙蓝** `#0A59F7`（深色 `#1F71FF`），支持应用自定义品牌色（主题换肤）。
- 官方语义色：Warning `#E84026`、Alert `#ED6F21`、Confirm `#64BB5C`。
- 对比度硬底线：浅色正文 >4.5:1、深色正文 >5:1；大字号及辅助文本 >3:1；可交互控件背板 ≥2.2:1。

## 四、布局栅格、圆角与动效

- 断点：`[320, 600, 840, 1440]` vp；点击热区推荐 ≥48vp×48vp（必须 ≥40vp）。
- 圆角刻度：菜单 20vp、卡片 20–28vp、半模态面板 `bindSheet` 32vp、弹窗背板 32vp、悬浮胶囊 `RADIUS_PILL`。
- 空间动效：弹簧物理曲线优先；转场 ≥200ms；共享元素 `geometryTransition` 一镜到底。
