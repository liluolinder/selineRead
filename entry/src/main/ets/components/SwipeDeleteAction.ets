/**
 * 左滑后露出的删除操作区：一个带间距的圆形垃圾桶按钮。
 *
 * 由宿主 `ListItem` 的 `.swipeAction({ end: { builder, actionAreaDistance: 0 } })` 使用。
 * 删除只由用户点击这个圆按钮触发，不提供大幅滑动自动删除；`onDelete` 与原有菜单删除走同一份逻辑。
 */
@ComponentV2
export struct SwipeDeleteAction {
  /** 操作区总宽度（vp）：左侧留出与卡片的间距，右侧留出按钮到屏幕边缘的间距。 */
  private static readonly ACTION_WIDTH: number = 72

  /** 圆形按钮直径（vp）。 */
  private static readonly BUTTON_SIZE: number = 48

  /** 点击删除按钮时执行。 */
  @Event onDelete: () => void = () => {}

  build() {
    Row() {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(20)
          .fontColor([Color.White])
      }
      .width(SwipeDeleteAction.BUTTON_SIZE)
      .height(SwipeDeleteAction.BUTTON_SIZE)
      .backgroundColor($r('app.color.swipe_delete'))
      .accessibilityText($r('app.string.delete'))
      .onClick(() => {
        this.onDelete()
      })
    }
    .width(SwipeDeleteAction.ACTION_WIDTH)
    .height('100%')
    .padding({ left: 16, right: 8 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
  }
}
