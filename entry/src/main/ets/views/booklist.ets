import {
  ReadlistArk,
  ReadlistPreviewBookArk
} from "libohos_app_cangjie_entry.zlibrary.so";
import { BookListToolBar } from "../components/BookListToolBar";
import { SearchHistoryPanel } from "../components/SearchHistoryPanel";
import { XAnimation } from "../tools/AnimationManager";
import { bookListVM } from "../viewmodels/booklist";
import { indexVM } from "../viewmodels";
import { SearchHistoryItem } from "../viewmodels/searchHistoryItem";
import { winVM } from "../viewmodels/window";

/**
 * 预览封面宽度。
 *
 * 用固定值而不是百分比：预览条在 `Scroll` 里是横向滚动的，
 * 行宽不受父容器约束，百分比算不出实际像素 —— 会退化成父容器的整宽，
 * 再被 `aspectRatio(2/3)` 放大成整屏高。
 */
const PREVIEW_WIDTH: number = 72

@ComponentV2
export struct BookList {

  @Local layoutLanes: number = 2

  aboutToAppear(): void {
    bookListVM.ensureAll()
    bookListVM.loadSearchHistory()
  }

  /** 骨架占位下标：6 张足够铺满一行。 */
  private skeletonSlots(): number[] {
    const result: number[] = []
    for (let i = 0; i < 6; i++) {
      result.push(i)
    }
    return result
  }

  @Builder
  readlistSkeleton() {
    Column() {
      // 标题行占位
      Row() {
        Column()
          .width(140)
          .height(16)
          .borderRadius(4)
          .backgroundColor($r('sys.color.comp_background_gray'))
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 8 })

      // 预览条占位
      Row({ space: 10 }) {
        ForEach(this.skeletonSlots(), (item: number) => {
          Column({ space: 4 }) {
            // 与真实封面同宽，替换时不跳
            Column()
              .width(PREVIEW_WIDTH)
              .aspectRatio(2 / 3)
              .borderRadius(12)
              .backgroundColor($r('sys.color.comp_background_gray'))

            Column()
              .width(PREVIEW_WIDTH)
              .height(14)
              .borderRadius(6)
              .backgroundColor($r('sys.color.comp_background_gray'))
          }
        }, (item: number) => `skeleton-cover-${item}`)
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 12, top: 4 })
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .clip(true)
  }

  @Builder
  readlistCard(readlist: ReadlistArk) {
    Column() {
      // 标题行
      Row({ space: 8 }) {
        Text(readlist.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(`${readlist.booksCount}`)
          .fontSize(12)
          .opacity(0.5)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 8 })

      // 预览条
      Scroll() {
        Row({ space: 10 }) {
          ForEach(bookListVM.previewsOf(readlist.id), (book: ReadlistPreviewBookArk) => {
            Column({ space: 4 }) {
              Image(book.coverUrl)
                .alt($r('app.media.default_cover'))
                .width(PREVIEW_WIDTH)
                .aspectRatio(2 / 3)
                .objectFit(ImageFit.Cover)
                .autoResize(true)
                .draggable(false)
                .borderRadius(12)
                .clip(true)

              Text(book.title)
                .fontSize(11)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .opacity(0.7)
                .width(PREVIEW_WIDTH)
            }
          }, (book: ReadlistPreviewBookArk) => `${book.id}`)
        }
        .padding({ left: 12, right: 12, bottom: 12 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%')
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .clip(true)
  }

  /**
   * 搜索成功但一条书单都没搜到。
   *
   * 与「首屏失败」分开：失败有图标和重试按钮，这里只是没结果，给一句话即可。
   */
  private searchEmpty(): boolean {
    return bookListVM.isSearching && !bookListVM.loading && !bookListVM.failed &&
      bookListVM.readlists.length === 0
  }

  /**
   * 空结果提示：在列表区域里居中。
   *
   * 上下留出顶栏和 tab 栏的高度，视觉中心才落在真正的内容区中间；
   * `HitTestMode.Transparent` 让它不挡住顶栏的搜索框。
   */
  @Builder
  emptyHint() {
    Column() {
      Text($r('app.string.search_empty_booklist'))
        .fontSize(13)
        .opacity(0.5)
    }
    .width('100%')
    .height('100%')
    .padding({
      left: 16,
      right: 16,
      top: Math.max(winVM.topRectHeight, 16) + 56,
      bottom: Math.max(winVM.bottomRectHeight, 16) + 56
    })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
   Stack({alignContent:Alignment.Top}){
     BookListToolBar()
     Column() {
       if (bookListVM.failed && bookListVM.readlists.length === 0 && !bookListVM.loading) {
         Column({ space: 12 }) {
           SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
             .fontSize(32)
             .fontColor([$r('sys.color.font_secondary')])
             .opacity(0.5)

           Text($r('app.string.booklist_failed'))
             .fontSize(14)
             .opacity(0.45)

           Button($r('app.string.reload'), { type: ButtonType.Capsule })
             .fontSize(13)
             .fontColor($r('sys.color.font_secondary'))
             .backgroundColor($r('sys.color.comp_background_tertiary'))
             .padding({ left: 20, right: 20, top: 8, bottom: 8 })
             .margin({ top: 4 })
             .onClick(() => {
               bookListVM.retry()
             })
         }
         .width('100%')
         .layoutWeight(1)
         .justifyContent(FlexAlign.Center)
       } else {
       List({ space: 10 }) {
         if (bookListVM.loading && bookListVM.readlists.length === 0) {
           ForEach([0, 1, 2, 3, 4, 5], (item: number) => {
             ListItem() {
               this.readlistSkeleton()
             }
           }, (item: number) => `skeleton-${item}`)
         } else {
           ForEach(bookListVM.readlists, (readlist: ReadlistArk) => {
             ListItem() {
               this.readlistCard(readlist)
             }
             .onClick(() => {
               indexVM.pathStack.pushPathByName("BookListDetail", readlist)
             })
           }, (readlist: ReadlistArk) => `${readlist.id}`)
         }
       }
       .height('100%')
       .width('100%')
       .layoutWeight(1)
       .lanes(Math.max(1, this.layoutLanes), 10)
       .contentStartOffset(Math.max(winVM.topRectHeight, 16) + 64)
       .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)
       .padding({ left: 16, right: 16 })
       .edgeEffect(EdgeEffect.Spring)
       .onReachEnd(() => {
         if (bookListVM.isSearching) {
           bookListVM.loadMoreSearch()
         } else {
           bookListVM.loadMoreAll()
         }
       })
       .onAreaChange((_, newSize)=>{
         XAnimation.runWithAnimation(() => {
           this.layoutLanes = Math.max(Math.ceil(new Number(newSize.width).valueOf() / 380), 1)
         }, this.layoutLanes > 0)
       })
       }
     }
      .size({ width: "100%", height: "100%" })

      if (this.searchEmpty()) {
        this.emptyHint()
      }

      if (bookListVM.searchIsInForce) {
       Column()
         .size({ width: '100%', height: '100%' })
         .blur(50)
         .onClick(() => {
           XAnimation.runWithAnimation(() => {
             bookListVM.searchIsInForce = false
           })
         })

       if (bookListVM.searchHistory.length > 0) {
         Column() {
           SearchHistoryPanel({
             history: bookListVM.searchHistory,
             onSelect: (item: SearchHistoryItem) => {
               bookListVM.searchWord = item.value
               bookListVM.startSearch(item.value)
               XAnimation.runWithAnimation(() => {
                 bookListVM.searchIsInForce = false
               })
             },
             onDelete: (item: SearchHistoryItem) => {
               bookListVM.removeSearchHistory(item.value)
             },
             onClear: () => {
               bookListVM.clearSearchHistory()
             }
           })
         }
         .width('100%')
         .padding({ left: 16, right: 16, top: Math.max(winVM.topRectHeight, 16) + 56 })
         .alignItems(HorizontalAlign.Start)
         .transition(XAnimation.getAnimation('bottom'))
       }
     }

   }.size({ width: "100%", height: "100%" })
   .backgroundColor($r('sys.color.comp_background_gray'))
  }
}
