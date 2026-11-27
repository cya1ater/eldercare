# 已批准方向记录

## 决定
用户选择了 **方向 A · 温柔非评判**（`design-demos/dir-a.html`）。

## 用户原话（2026-11-12）
> "a，然后我觉得首页下面有点太空了，你可以加点什么"
> "然后底栏需要支持华为沉浸光感效果的最高档位"
> "我希望低栏悬浮起来"

## 解读
- 批准方向 A：晨光粉彩、#5FA8A0 品牌色、暖纸底 #F5F2EC、大圆角 22-28、非评判文案、软性数据呈现。
- 追加修改请求 1：首页底部留白过多，需要补充内容模块。
- 追加修改请求 2：底栏支持「沉浸光感」最高档位。
- 追加修改请求 3：底栏悬浮（悬浮圆角胶囊形态，对应官方空间化「悬浮组件」：底部导航栏从贴底色块变为悬浮圆角胶囊）。

## 官方「沉浸光感」结论（devecocli docs 已核验）
- 档位枚举 MaterialLevel：强 **EXQUISITE**（完整光感特性，最高档）/ 均衡 GENTLE（默认）/ 弱 SMOOTH / 系统自适应 ADAPTIVE。
- 底栏生效区：普通 Tabs（barPosition 为 BarPosition.End 的底部 TabBar）→ `.systemMaterial(new uiMaterial.ImmersiveMaterial())`；或 HdsTabs `barFloatingStyle.systemMaterialEffect`（materialType + materialLevel）。
- 前提：targetAPIVersion ≥ 26.0.0（本项目 compileSdkVersion 26.0.0 ✓）。
- 注意事项（ArkTS 落地时执行）：
  1. 亮色模式下 EXQUISITE 可能覆盖白色叠层，本项目暖纸底 #F5F2EC 为非白纯色 → 真机验证，若冲突降级 GENTLE；
  2. 先 `getSystemMaterialTypes` 查询设备能力，再优雅降级（官方推荐）；
  3. 沉浸光感仅在标题栏与底部 TabBar 区域生效（弹窗/Slider/Toggle 除外）。

## 原型层实现（dir-a.html）
1. 首页底部新增「她的一天」横向时间线卡（06:00 前起床 / 07:00–08:00 晨间最活跃 / 09:46 最近一次活动 · 12 分钟前），内容全部来自 content-pack，不编造。
2. 底栏改为沉浸光感材质：半透明暖白渐变 + `backdrop-filter: blur(32px) saturate(1.6)`（对应 EXQUISITE 视觉），内容滚动时可透过毛玻璃隐约可见。
3. 底栏悬浮胶囊化（第 3 项请求）：脱离贴底 — bottom 20、左右 inset 16、borderRadius 999、白色发丝描边 + 顶部内高光 + 柔和投影，内容从胶囊后方穿过（空间化层次）；内容区 padding-bottom 112→96。

## 后续
1. 重新验证（shot_debug / interact_check / recognize QA）。
2. 用户确认后进入 ArkTS 实现。底栏路线：悬浮胶囊 + EXQUISITE 材质 → HdsTabs（`barOverlap(true)` + `barFloatingStyle.systemMaterialEffect`，materialLevel EXQUISITE，`barBottomMargin` 调间距）；若 HdsTabs 在目标 SDK 不可用，回退普通 Tabs（barPosition End + systemMaterial EXQUISITE）并自绘胶囊容器。
