import { hdsEffect } from "@kit.UIDesignKit"
import { ZlibCustomSite } from "../viewmodels/ZlibCustomSite"

/**
 * 自定义站列表项。
 *
 * 选中项的整个节点挂双光源边缘流动光（流光必须和背景同节点）；
 * 每一项都是浅色/深色自适应的圆角行：站点地址 + 选中时的「当前」胶囊，
 * 长按弹出 Menu 提供删除（正在使用 / 列表最后一个站点时置灰）。
 */
@ComponentV2
export struct CustomSiteItem {
  @Param @Require site: ZlibCustomSite
  @Param selected: boolean = false
  /** 是否为列表中最后一个站点（最后一个不允许删除） */
  @Param isLast: boolean = false

  @Event onSelect: () => void = () => {}
  @Event onDelete: () => void = () => {}

  private flowLightController: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController()

  private flowLightEffect(): VisualEffect {
    return new hdsEffect.HdsEffectBuilder()
      .shaderEffect({
        effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
        animation: {
          duration: 4000,
          iterations: -1,
          autoPlay: true
        },
        controller: this.flowLightController,
        params: {
          firstEdgeFlowLight: {
            startPos: 0,
            endPos: 1.0,
            color: '#1AD0F1'
          },
          secondEdgeFlowLight: {
            startPos: 0.5,
            endPos: 1.5,
            color: '#FFA4E5'
          }
        }
      })
      .buildEffect()
  }

  @Builder
  itemContent() {
    Row({ space: 12 }) {
      Text(this.site.address)
        .fontSize(14)
        .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      if (this.selected) {
        Text($r('app.string.settings_current'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_emphasize'))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(999)
          .backgroundColor($r('sys.color.comp_background_list_card'))
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  itemBody() {
    if (this.selected) {
      Column() {
        this.itemContent()
      }
      .width('100%')
      .padding({ left: 14, right: 12, top: 12, bottom: 12 })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .visualEffect(this.flowLightEffect())
    } else {
      Column() {
        this.itemContent()
      }
      .width('100%')
      .padding({ left: 14, right: 12, top: 12, bottom: 12 })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
    }
  }

  /** 每项的删除菜单（长按） */
  @Builder
  deleteMenu() {
    Menu() {
      if (this.selected) {
        // 正在使用的站点不允许删除，菜单里直接置灰并说明原因
        MenuItem({ content: $r('app.string.settings_site_in_use') })
          .enabled(false)
      } else if (this.isLast) {
        // 列表中最后一个站点不允许删除
        MenuItem({ content: $r('app.string.settings_site_last') })
          .enabled(false)
      } else {
        MenuItem({ content: $r('app.string.delete') })
          .contentFontColor($r('sys.color.warning'))
          .onClick(() => {
            this.onDelete()
          })
      }
    }
  }

  build() {
    Column() {
      this.itemBody()
    }
    .width('100%')
    .bindContextMenu(this.deleteMenu(), ResponseType.LongPress)
    .onClick(() => {
      this.onSelect()
    })
  }
}
