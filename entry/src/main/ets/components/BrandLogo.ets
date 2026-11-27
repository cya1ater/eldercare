import {
  COLOR_PRIMARY,
  HERO_GRADIENT_END,
  HERO_GRADIENT_START,
  SHADOW_HERO
} from '../common/AppTheme';

/**
 * 品牌标识组件（第三类视觉要求）：
 * - Path 矢量绘制“盾牌 + 房屋”，无图片资源依赖，登录页/注册页共用，视觉统一
 * - 徽章沿用 Hero 渐变与阴影体系；盾牌寓意安全防护，房屋寓意居家场景
 * - Path commands 坐标单位为物理像素 px，需用 vp2px 将 vp 尺寸换算后传入，保证任意密度下铺满组件
 * - 盾牌垂直中心精确 0.50，房屋组整体下沉 0.03 平衡盾内上下留白；strokeWidth 仍为 vp 单位
 */
class BrandLogoPaths {
  // 盾牌轮廓：顶部平肩 + 底部锥形（Q 二次曲线收底），size 为物理像素单位
  public static shield(size: number): string {
    return `M ${(0.50 * size).toFixed(2)} ${(0.16 * size).toFixed(2)}` +
      ` L ${(0.76 * size).toFixed(2)} ${(0.26 * size).toFixed(2)}` +
      ` L ${(0.76 * size).toFixed(2)} ${(0.48 * size).toFixed(2)}` +
      ` Q ${(0.76 * size).toFixed(2)} ${(0.66 * size).toFixed(2)} ${(0.50 * size).toFixed(2)} ${(0.84 * size).toFixed(2)}` +
      ` Q ${(0.24 * size).toFixed(2)} ${(0.66 * size).toFixed(2)} ${(0.24 * size).toFixed(2)} ${(0.48 * size).toFixed(2)}` +
      ` L ${(0.24 * size).toFixed(2)} ${(0.26 * size).toFixed(2)} Z`;
  }

  // 屋顶三角（白色实心，置于盾牌内部上半）
  public static roof(size: number): string {
    return `M ${(0.50 * size).toFixed(2)} ${(0.33 * size).toFixed(2)}` +
      ` L ${(0.66 * size).toFixed(2)} ${(0.48 * size).toFixed(2)}` +
      ` L ${(0.34 * size).toFixed(2)} ${(0.48 * size).toFixed(2)} Z`;
  }

  // 房身矩形（白色实心）
  public static body(size: number): string {
    return `M ${(0.385 * size).toFixed(2)} ${(0.48 * size).toFixed(2)}` +
      ` L ${(0.615 * size).toFixed(2)} ${(0.48 * size).toFixed(2)}` +
      ` L ${(0.615 * size).toFixed(2)} ${(0.675 * size).toFixed(2)}` +
      ` L ${(0.385 * size).toFixed(2)} ${(0.675 * size).toFixed(2)} Z`;
  }

  // 门（品牌主色实心，形成镂空观感）
  public static door(size: number): string {
    return `M ${(0.455 * size).toFixed(2)} ${(0.555 * size).toFixed(2)}` +
      ` L ${(0.545 * size).toFixed(2)} ${(0.555 * size).toFixed(2)}` +
      ` L ${(0.545 * size).toFixed(2)} ${(0.675 * size).toFixed(2)}` +
      ` L ${(0.455 * size).toFixed(2)} ${(0.675 * size).toFixed(2)} Z`;
  }
}

@ComponentV2
export struct BrandLogo {
  @Param badgeSize: number = 88;
  @Param logoDescription: string = '应用品牌标识';

  build() {
    Stack() {
      Path()
        .commands(BrandLogoPaths.shield(vp2px(this.badgeSize)))
        .fill('rgba(255,255,255,0.16)')
        .stroke(Color.White)
        .strokeWidth(this.badgeSize * 0.032)
        .strokeLineJoin(LineJoinStyle.Round)
        .width(this.badgeSize)
        .height(this.badgeSize)

      Path()
        .commands(BrandLogoPaths.roof(vp2px(this.badgeSize)))
        .fill(Color.White)
        .stroke(Color.Transparent)
        .width(this.badgeSize)
        .height(this.badgeSize)

      Path()
        .commands(BrandLogoPaths.body(vp2px(this.badgeSize)))
        .fill(Color.White)
        .stroke(Color.Transparent)
        .width(this.badgeSize)
        .height(this.badgeSize)

      Path()
        .commands(BrandLogoPaths.door(vp2px(this.badgeSize)))
        .fill(HERO_GRADIENT_END)
        .stroke(Color.Transparent)
        .width(this.badgeSize)
        .height(this.badgeSize)
    }
    .width(this.badgeSize)
    .height(this.badgeSize)
    .borderRadius(this.badgeSize / 2)
    .linearGradient({ angle: 135, colors: [[HERO_GRADIENT_START, 0], [COLOR_PRIMARY, 1]] })
    .shadow(SHADOW_HERO)
    .alignContent(Alignment.Center)
    .accessibilityText(this.logoDescription)
  }
}
