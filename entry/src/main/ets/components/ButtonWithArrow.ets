import { hdsEffect } from "@kit.UIDesignKit"

@ComponentV2
export struct ButtonWithArrow{

  @Param symbol: Resource | undefined = undefined
  @Param image: Resource | undefined = undefined
  @Param message: ResourceStr = ''
  @Param subMessage: ResourceStr = ''

  @Param showArrow: boolean = true
  @Param arrowDir:'up'|'down'|'right'|'left' ='right'

  /** 行高：单行文本一行即可，带副标题时需要两行的高度。 */
  @Param rowHeight: number = 48

  changeArrowDir():Resource{
    switch (this.arrowDir){
      case 'up':
        return  $r('sys.symbol.chevron_up')
      case 'down':
        return  $r('sys.symbol.chevron_down')
      case 'right':
        return  $r('sys.symbol.chevron_right')
      case 'left':
        return  $r('sys.symbol.chevron_left')
    }
  }

  build() {
    Button({type:ButtonType.Normal}){
      Row({ space: 12 }) {
        if (this.symbol) {
          SymbolGlyph(this.symbol)
            .fontSize(22)
            .fontColor([$r('sys.color.font')])
        }

        if (this.image) {
          Image(this.image)
            .size({ width: 30, height: 30 })
            .borderRadius(10)
            .draggable(false)
            .objectFit(ImageFit.Cover)
        }

        Column({ space: 3 }) {
          Text(this.message)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          if (this.subMessage != '') {
            Text(this.subMessage)
              .fontSize(12)
              .opacity(0.6)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)

        if (this.showArrow) {
          SymbolGlyph(this.changeArrowDir())
            .fontSize(16)
            .fontColor([$r('sys.color.font_secondary')])
            .opacity(0.6)
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height(this.rowHeight)
    .backgroundColor(Color.Transparent)
  }
}
