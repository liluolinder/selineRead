import { uiMaterial } from "@kit.ArkUI"
import { LayoutType } from "../models/HomeTypes"

/**
 * 布局切换按钮：列表流 / 瀑布流（首页额外支持封面墙）。
 *
 * 首页、书架、下载共用一个按钮，避免各页各写一套菜单和图标。
 * 只负责「选了哪种布局」，具体怎么排、要不要切屏幕方向由调用方决定。
 */
@ComponentV2
export struct LayoutSwitchButton {
  /** 当前布局，决定菜单里的选中态 */
  @Param layoutType: LayoutType = LayoutType.List

  /** 是否提供「封面墙」选项（首页横屏墙用） */
  @Param allowCoverWall: boolean = false

  @Event onLayoutChange: (type: LayoutType) => void

  @Builder
  layoutMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.home_layout_list') })
        .onClick(() => {
          this.onLayoutChange(LayoutType.List)
        })

      MenuItem({ content: $r('app.string.home_layout_waterfall') })
        .onClick(() => {
          this.onLayoutChange(LayoutType.WaterFlow)
        })

      if (this.allowCoverWall) {
        MenuItem({ content: $r('app.string.home_layout_cover_wall') })
          .onClick(() => {
            this.onLayoutChange(LayoutType.CoverWall)
          })
      }
    }
  }

  build() {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(this.layoutType == LayoutType.List
        ? $r('sys.symbol.list_bullet_square')
        : $r('sys.symbol.square_grid_2x2'))
        .fontSize(24)
        .fontColor([$r('sys.color.font_secondary')])
    }
    .size({ width: 40, height: 40 })
    .backgroundColor($r('sys.color.button_background_color_transparent'))
    .systemMaterial(new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      interactive: true,
      lightEffect: { color: undefined },
    }))
    .useEffect(true)
    .bindMenu(this.layoutMenu())
  }
}
