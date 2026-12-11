import { BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { XAnimation } from "../tools/AnimationManager"
import { indexVM } from "../viewmodels"
import { winVM } from "../viewmodels/window"
import { ListBookCard, WaterFlowBookCard } from "./BookCard"

@ComponentV2
export struct ListLayout {
  @Param @Require data: BasicDataSource<BookInfoBriefArk | BookInfoArk>

  /**
   * 顶部留白。首页要避开悬浮工具栏，所以默认叠加顶部安全区 + 64；
   * 详情页嵌在页签卡片里没有工具栏，传 0 即可。
   */
  @Param contentStartOffset: number = Math.max(winVM.topRectHeight, 16) + 64

  /**
   * 底部留白。首页要避开底部 Tab 栏，进度详情页传 0。
   */
  @Param contentEndOffset: number = Math.max(winVM.bottomRectHeight, 16) + 64

  /** 左右内边距。外层已有 padding 时传 0，避免双重留白。 */
  @Param horizontalPadding: number = 16

  @Param needSkeleton: boolean = false

  @Event onReachEnd: () => void | undefined

  @Local layoutLanes: number = 2

  /**
   * 按可用宽度更新列数。
   *
   * `onAreaChange` 在组件首次挂载与尺寸变化时都会触发，所以骨架态与数据态
   * 用的都是同一套计算，切换时列数不会跳。
   */
  private updateLanes(width: Length): void {
    XAnimation.runWithAnimation(() => {
      this.layoutLanes = Math.max(Math.ceil(new Number(width).valueOf() / 380), 1)
    }, this.layoutLanes > 0)
  }

  /** 骨架占位数量：单行卡片较高，铺满首屏 6 张即可。 */
  private skeletonIndexes(): number[] {
    const result: number[] = []
    for (let i = 0; i < 6; i++) {
      result.push(i)
    }
    return result
  }

  /** 列表卡片高度：骨架与真实卡片共用，保证切换高度一致。 */
  private itemHeight: number = 120

  build() {
    if (this.needSkeleton) {
      // 骨架：布局参数与真实列表完全一致，只是卡片切成骨架态
      List({ space: 10 }) {
        ForEach(this.skeletonIndexes(), (item: number) => {
          ListItem() {
            ListBookCard({
              needSkeleton: true
            })
          }
          .height(this.itemHeight)
        }, (item: number) => `${item}-${this.layoutLanes}`)
      }
      .lanes(Math.max(1, this.layoutLanes), 10)
      .width('100%')
      .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
      .contentStartOffset(this.contentStartOffset)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .opacity(0.6)
      // 骨架期间窗口尺寸变化也要重算列数，切数据态时不会跳
      .onAreaChange((_, newSize) => {
        this.updateLanes(newSize.width)
      })
    } else {
      List({ space: 10 }) {
        LazyForEach(this.data, (book: BookInfoBriefArk | BookInfoArk) => {
          ListItem() {
            ListBookCard({ bookInfo: book })
          }
          .height(this.itemHeight)
          .onClick(() => {
            indexVM.pathStack.pushPathByName("BookDetail", book)
          })
        })
      }
      .lanes(Math.max(1, this.layoutLanes), 10)
      .width('100%')
      .nestedScroll({ scrollForward: NestedScrollMode.PARALLEL, scrollBackward: NestedScrollMode.PARALLEL })
      .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
      .contentStartOffset(this.contentStartOffset)
      .contentEndOffset(this.contentEndOffset)
      .onReachEnd(this.onReachEnd)
      .onAreaChange((_, newSize) => {
        this.updateLanes(newSize.width)
      })
    }
  }
}

