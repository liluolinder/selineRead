import { BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { XAnimation } from "../tools/AnimationManager"
import { indexVM } from "../viewmodels"
import { winVM } from "../viewmodels/window"
import { WaterFlowBookCard } from "./BookCard"

@ComponentV2
export struct WaterFlowLayout {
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
      this.layoutLanes = Math.max(Math.ceil(new Number(width).valueOf() / 240), 2)
    }, this.layoutLanes > 0)
  }

  /** 骨架占位数量：3 行铺满首屏即可。 */
  private skeletonIndexes(): number[] {
    const result: number[] = []
    const total = Math.max(2, this.layoutLanes) * 3
    for (let i = 0; i < total; i++) {
      result.push(i)
    }
    return result
  }

  build() {
    List({ space: 10 }) {
      if (this.needSkeleton) {
        ForEach(this.skeletonIndexes(), (item: number) => {
          ListItem() {
            WaterFlowBookCard({
              needSkeleton: true
            })
          }
        }, (item: number) => `${item}-${this.layoutLanes}`)
      } else {
        LazyForEach(this.data, (book: BookInfoBriefArk | BookInfoArk) => {
          ListItem() {
            WaterFlowBookCard({ bookInfo: book })
          }.onClick(() => {
            indexVM.pathStack.pushPathByName("BookDetail", book)
          })
        })
      }
    }
    .lanes(Math.max(2, this.layoutLanes), 10)
    .width('100%')
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .contentStartOffset(this.contentStartOffset)
    .contentEndOffset(this.contentEndOffset)
    .onReachEnd(this.onReachEnd)
    .onAreaChange((_, newSize) => {
      this.updateLanes(newSize.width)
    })
  }
}

