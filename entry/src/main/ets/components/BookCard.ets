import { BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"

@ComponentV2
export struct WaterFlowBookCard {
  @Param  bookInfo: BookInfoBriefArk | BookInfoArk | undefined = undefined

  /** 骨架态：结构保持不变，只把封面/文字换成同尺寸灰块。 */
  @Param needSkeleton: boolean = false

  /** 一整块圆角灰底，充当占位。 */
  @Builder
  skeletonBlock(height: number, radius: number) {
    Row()
      .width('100%')
      .height(height)
      .borderRadius(radius)
      .backgroundColor($r("sys.color.comp_background_gray"))
  }

  build() {
    Column({ space: 10 }) {
      if (this.needSkeleton) {
        // 与真实封面同比例、同圆角
        Row()
          .width('100%')
          .aspectRatio(2 / 3)
          .borderRadius(12)
          .backgroundColor($r("sys.color.comp_background_gray"))
      } else {
        Image(this.bookInfo?.cover)
          .alt($r('app.media.default_cover'))
          .width('100%')
          .aspectRatio(2 / 3)
          .objectFit(ImageFit.Cover)
          .autoResize(true)
          .draggable(false)
          .borderRadius(12)
          .clip(true)
      }

      Column({ space: 3 }) {
        if (this.needSkeleton) {
          // 书名两行 + 作者一行，高度与真实文本一致，避免骨架切真实时高度跳动
          this.skeletonBlock(21, 6)
          this.skeletonBlock(21, 6)
          this.skeletonBlock(16, 6)
        } else {
          Text(this.bookInfo?.title)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(21)
            .width('100%')
            .constraintSize({ minHeight: 42 })

          if (this.bookInfo!.author.length > 0) {
            Text(this.bookInfo!.author)
              .fontSize(12)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .opacity(0.6)
              .width('100%')
          }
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


@ComponentV2
export struct ListBookCard {
  @Param  bookInfo: BookInfoBriefArk | BookInfoArk | undefined = undefined

  /** 骨架态：结构保持不变，只把封面/文字换成同尺寸灰块。 */
  @Param needSkeleton: boolean = false

  /** 一整块圆角灰底，充当占位。 */
  @Builder
  skeletonBlock(widthPercent: string, height: number) {
    Row()
      .width(widthPercent)
      .height(height)
      .borderRadius(height / 2)
      .backgroundColor($r("sys.color.comp_background_gray"))
  }

  build() {
    Row({ space: 12 }) {
      if (this.needSkeleton) {
        // 与真实封面同比例、同圆角
        Row()
          .height('100%')
          .aspectRatio(2 / 3)
          .borderRadius(12)
          .backgroundColor($r("sys.color.comp_background_gray"))
      } else {
        Image(this.bookInfo?.cover)
          .alt($r('app.media.default_cover'))
          .height('100%')
          .aspectRatio(2 / 3)
          .objectFit(ImageFit.Cover)
          .autoResize(true)
          .draggable(false)
          .borderRadius(12)
          .clip(true)
      }

      Column({ space: 8 }) {
        if (this.needSkeleton) {
          // 书名两行 + 作者一行，高度与真实文本一致，切换时不跳
          this.skeletonBlock('92%', 18)
          this.skeletonBlock('64%', 18)
          this.skeletonBlock('40%', 13)
        } else {
          Text(this.bookInfo?.title)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .lineHeight(21)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(this.bookInfo?.author)
            .fontSize(12)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .opacity(0.6)
            .width('100%')
        }
      }
      .layoutWeight(1)
      .height('100%')
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(10)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
  }
}