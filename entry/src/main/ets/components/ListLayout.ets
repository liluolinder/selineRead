import { BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { BookInfoParam } from "../models/BookInfoParam"
import { XAnimation } from "../tools/AnimationManager"
import { indexVM } from "../viewmodels"
import { winVM } from "../viewmodels/window"
import { ListBookCard, WaterFlowBookCard } from "./BookCard"

@ComponentV2
export struct ListLayout {
  @Param @Require data: BasicDataSource<BookInfoBriefArk | BookInfoArk>
  @Param @Require type: "brief" | "detail"


  @Param contentStartOffset: number = Math.max(winVM.topRectHeight, 16) + 64

  @Param contentEndOffset: number = Math.max(winVM.bottomRectHeight, 16) + 64

  @Param horizontalPadding: number = 16

  @Param needSkeleton: boolean = false

  @Event onReachEnd: () => void

  @Local layoutLanes: number = 1

  private skeletonIndexes(): number[] {
    const result: number[] = []
    for (let i = 0; i < 6; i++) {
      result.push(i)
    }
    return result
  }

  build() {
    List({ space: 10 }) {
      if (this.needSkeleton){
        ForEach(this.skeletonIndexes(), (item: number) => {
          ListItem() {
            ListBookCard({
              needSkeleton: true
            })
          }
          .height(120)
        }, (item: number) => `${item}-${this.layoutLanes}`)
      }else{
        LazyForEach(this.data, (book: BookInfoBriefArk | BookInfoArk) => {
          ListItem() {
            ListBookCard({ bookInfo: book })
          }
          .height(120)
          .onClick(() => {
            let param = {
              type: this.type,
              data: book
            } as BookInfoParam
            indexVM.pathStack.pushPathByName("BookDetail", param)
          })
        })
      }
    }
    .scrollBar(BarState.Off)
    .lanes(Math.max(1, this.layoutLanes), 10)
    .width('100%')
    .nestedScroll({ scrollForward: NestedScrollMode.PARALLEL, scrollBackward: NestedScrollMode.PARALLEL })
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .contentStartOffset(this.contentStartOffset)
    .contentEndOffset(this.contentEndOffset)
    .onReachEnd(this.onReachEnd)
    .onAreaChange((_, newSize) => {
      XAnimation.runWithAnimation(() => {
        this.layoutLanes = Math.max(Math.ceil(new Number(newSize.width).valueOf() / 380), 1)
      }, this.layoutLanes > 0)
    })
  }
}

