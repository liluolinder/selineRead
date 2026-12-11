import { winVM } from "../viewmodels/window"

/** 宽屏断点：与详情页保持一致（>= 840vp 为宽屏）。 */
const WIDE_BREAKPOINT: number = 840

/**
 * 图书详情页的骨架屏。
 *
 * 按宽/窄屏分别铺占位块，形状与真实布局对齐，加载完成后切换过去不会有明显跳动。
 * 纯展示组件，不持有业务状态：宽窄屏由 `winVM.windowWidth` 决定。
 */
@ComponentV2
export struct BookDetailSkeleton {
  private isWide(): boolean {
    return winVM.windowWidth >= WIDE_BREAKPOINT
  }

  /** 骨架条：一条圆角灰块，宽度按比例伸缩。 */
  @Builder
  bar(widthPercent: string, height: number) {
    Row()
      .width(widthPercent)
      .height(height)
      .borderRadius(height / 2)
      .backgroundColor($r("sys.color.comp_background_gray"))
  }

  /** 封面占位：固定宽高比 2:3，圆角与真实封面一致，不跟随高度做成胶囊。 */
  @Builder
  coverBox(width: number) {
    Row()
      .width(width)
      .height(width * 1.5)
      .borderRadius(10)
      .backgroundColor($r("sys.color.comp_background_gray"))
  }

  /** 右侧/下方的内容卡骨架：页签条 + 分隔线 + 若干正文行。 */
  @Builder
  contentCard() {
    Column({ space: 14 }) {
      this.bar('100%', 32)
      this.bar('100%', 0.5)
      this.bar('92%', 14)
      this.bar('100%', 14)
      this.bar('78%', 14)
      this.bar('100%', 14)
      this.bar('46%', 14)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
    .clip(true)
  }

  build() {
    Column() {
      if (this.isWide()) {
        // 宽屏：左封面+文字，右页签+段落
        Row({ space: 12 }) {
          Column({ space: 12 }) {
            this.coverBox(160)
            this.bar('70%', 20)
            this.bar('40%', 14)
            this.bar('55%', 14)
            this.bar('100%', 0.5)
            this.bar('100%', 14)
            this.bar('100%', 14)
            this.bar('62%', 14)
          }
          .width(300)
          .height('100%')
          .alignItems(HorizontalAlign.Center)
          .padding(14)
          .borderRadius(20)
          .backgroundColor($r("sys.color.comp_background_list_card"))
          .clip(true)

          Column() {
            this.contentCard()
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 16, bottom: 16 })
      } else {
        // 窄屏：头部 + 页签 + 段落
        Column({ space: 12 }) {
          Row({ space: 14 }) {
            this.coverBox(84)
            Column({ space: 10 }) {
              this.bar('100%', 20)
              this.bar('64%', 20)
              this.bar('40%', 14)
              this.bar('55%', 14)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding(12)
          .borderRadius(20)
          .backgroundColor($r("sys.color.comp_background_list_card"))

          this.contentCard()
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    // 骨架整体半透明，淡于真实内容
    .opacity(0.55)
  }
}
