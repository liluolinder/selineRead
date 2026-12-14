import { LengthMetrics, uiMaterial } from '@kit.ArkUI'
import { SearchHistoryItem } from '../viewmodels/SearchHistoryItem'

/**
 * 搜索历史浮层内容（主页搜索 / 书单搜索共用）。
 *
 * 参考 SelineRead 的样式：毛玻璃背景上按行/列自动换行的胶囊标签，
 * 每个标签显示前 8 个字符（超出加省略号），右侧 xmark 删除单条；
 * 末尾垃圾桶清空全部。点击标签由页面触发搜索并把该词刷新到最前。
 */
@ComponentV2
export struct SearchHistoryPanel {
  @Param history: SearchHistoryItem[] = []

  @Event onSelect: (item: SearchHistoryItem) => void = () => {}
  @Event onDelete: (item: SearchHistoryItem) => void = () => {}
  @Event onClear: () => void = () => {}

  private shortText(value: string): string {
    return value.length > 8 ? value.slice(0, 8) + '...' : value
  }

  private panelMaterial(): uiMaterial.ImmersiveMaterial {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      interactive: true,
      lightEffect: { color: undefined },
      applyShadow: false
    })
  }

  build() {
    if (this.history.length > 0) {
      Scroll() {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(10), cross: LengthMetrics.vp(10) } }) {
          ForEach(this.history, (item: SearchHistoryItem) => {
            Button() {
              Row({ space: 6 }) {
                Text(this.shortText(item.value))
                  .fontSize(14)
                  .fontColor($r('sys.color.font'))
                  .maxLines(1)

                Button() {
                  SymbolGlyph($r('sys.symbol.xmark'))
                    .fontColor([$r('sys.color.font')])
                    .fontSize(15)
                }
                .padding(5)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  this.onDelete(item)
                })
              }
            }
            .padding({ left: 12, right: 6, top: 6, bottom: 6 })
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .onClick(() => {
              this.onSelect(item)
            })
            .systemMaterial(this.panelMaterial())
          }, (item: SearchHistoryItem) => `${item.value}-${item.time}`)

          if (this.history.length > 0) {
            Button() {
              SymbolGlyph($r('sys.symbol.trash'))
                .fontColor([$r('sys.color.font')])
                .fontSize(15)
            }
            .padding(9)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .onClick(() => {
              this.onClear()
            })
            .systemMaterial(this.panelMaterial())
          }
        }
        .width('100%')
        .padding({ bottom: 10 })
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
    }
  }
}
