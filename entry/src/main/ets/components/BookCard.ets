import { BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"

@ComponentV2
export struct BookCard {
  @Param @Require bookInfo: BookInfoBriefArk

  build() {
    Column({ space: 10 }) {
      Image(this.bookInfo.cover)
        .alt($r('app.media.default_cover'))
        .width('100%')
        .aspectRatio(2 / 3)
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .borderRadius(12)
        .clip(true)

      Column({ space: 3 }) {
        Text(this.bookInfo.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .lineHeight(21)
          .width('100%')
          .constraintSize({ minHeight: 42 })

        if (this.bookInfo.author.length > 0) {
          Text(this.bookInfo.author)
            .fontSize(12)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .opacity(0.6)
            .width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
  }
}
