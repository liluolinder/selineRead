import { BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { XAnimation } from "../tools/AnimationManager"
import { indexVM } from "../viewmodels"
import { winVM } from "../viewmodels/window"
import { BookCard } from "./BookCard"

@ComponentV2
export struct WaterFlowLayout{
  @Param @Require data:BasicDataSource<BookInfoBriefArk>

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

  @Local layoutLanes:number = 2

  build() {
    List({space:10}) {
      LazyForEach(this.data, (book: BookInfoBriefArk) => {
        ListItem() {
          BookCard({bookInfo:book})
        }.onClick(()=>{
          indexVM.pathStack.pushPathByName("BookDetail",book)
        })
      })
    }
    .lanes(Math.max(2, this.layoutLanes),10)
    .width('100%')
    .nestedScroll({ scrollForward: NestedScrollMode.PARALLEL, scrollBackward: NestedScrollMode.PARALLEL })
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .contentStartOffset(this.contentStartOffset)
    .contentEndOffset(this.contentEndOffset)
    .onAreaChange((_, newSize)=>{
      XAnimation.runWithAnimation(() => {
        this.layoutLanes = Math.max(Math.ceil(new Number(newSize.width).valueOf() / 240), 2)
      }, this.layoutLanes > 0)
    })
  }
}