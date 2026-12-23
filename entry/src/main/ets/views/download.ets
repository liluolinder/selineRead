
import { DownloadModel, downloadVM } from "../viewmodels/download"
import { DownloadCard } from "../components/DownloadCard"
import { winVM } from "../viewmodels/window"
import { XPreferencesManager } from "../tools/XPreferences"
import { XAnimation } from "../tools/AnimationManager"
import { SegmentButtonV2Items, TabSegmentButtonV2 } from "@kit.ArkUI"
import { ListLayout } from "../components/ListLayout"
import { WaterFlowLayout } from "../components/WaterFlowLayout"
import { LayoutSwitchButton } from "../components/LayoutSwitchButton"
import { LayoutType } from "../models/HomeTypes"
import { SwipeDeleteAction } from "../components/SwipeDeleteAction"

@ComponentV2
export struct Download {
  /**
   * 本地列表的列数。
   *
   * 单列在宽屏上会拉成一整条，右边大片空白，所以按可用宽度分列：
   * 每列至少 [COLUMN_MIN_WIDTH]，宽度变化时重算。
   */
  @Local layoutLanes: number = 1

  /** 每列的最小宽度；低于它就该加一列而不是继续压窄。 */
  private static readonly COLUMN_MIN_WIDTH: number = 420


  downloadPageSegItem: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.download_tab_local') },
    { text: $r('app.string.download_tab_account') },
  ]);

  /** 左滑露出的删除圆按钮：与长按删除一致，取消任务并移除记录。 */
  @Builder
  downloadSwipeDelete(task: DownloadModel) {
    SwipeDeleteAction({
      onDelete: () => {
        downloadVM.removeEntry(task)
      }
    })
  }


  @Builder
  localList() {
    if (downloadVM.localEntries.totalCount() === 0) {
      Column() {
        Text($r('app.string.download_empty'))
          .fontSize(14)
          .opacity(0.5)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('sys.color.comp_background_gray'))
    } else {
      List({ space: 10 }) {
        LazyForEach(downloadVM.localEntries, (task: DownloadModel, idx: number) => {
          ListItem() {
            DownloadCard({ model: task })
          }
          // 多列时同一行的卡片要等高，否则会参差不齐
          .height(104)
          .swipeAction({
            end: {
              builder: () => {
                this.downloadSwipeDelete(task)
              },
              // 0 表示不启用长距离自动删除区，删除只由用户点击圆按钮触发
              actionAreaDistance: 0
            }
          })
        }, (task: DownloadModel, idx: number) => `${task.bookInfo.id}_${task.downloadTime}_${task.downloadID}`)
      }
      .height('100%')
      .width('100%')
      // 宽屏分成多列：单列会把每行拉到整屏宽，右边空一片
      .lanes(this.layoutLanes, 10)
      .contentStartOffset(Math.max(16, winVM.topRectHeight) + 64 )
      .contentEndOffset(Math.max(16, winVM.bottomRectHeight) + 64)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('sys.color.comp_background_gray'))
      .onAreaChange((_, newSize) => {
        // 扣掉左右 padding 后再算能放几列
        const usable = new Number(newSize.width).valueOf() - 32
        const lanes = Math.max(Math.floor(usable / Download.COLUMN_MIN_WIDTH), 1)
        if (lanes !== this.layoutLanes) {
          XAnimation.runWithAnimation(() => {
            this.layoutLanes = lanes
          })
        }
      })
    }
  }

  /**
   * 账户下载历史。
   *
   * 复用 [ListLayout]：它自带骨架屏与 `onReachEnd`，翻页逻辑与首页一致。
   * `type` 传 `detail`——接口返回的就是完整 `BookInfoArk`，点进去不必再请求。
   */
  @Builder
  accountList() {
    // 只有「拉过一次、已经不在加载、确实没数据」才是空态。
    // 少了 !accountLoading 这一项，重拉首屏的那一瞬间会误判成空。
    if (downloadVM.accountLoadedOnce && !downloadVM.accountLoading &&
      downloadVM.accountBooks.totalCount() === 0) {
      Column({ space: 12 }) {
        // 失败与「确实没有历史」要分得开：前者带个图标，后者只是普通空态
        if (downloadVM.accountFailed) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(32)
            .fontColor([$r('sys.color.font_secondary')])
            .opacity(0.5)

          Text($r('app.string.download_account_failed'))
            .fontSize(14)
            .opacity(0.45)

          Button($r('app.string.reload'), { type: ButtonType.Capsule })
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .padding({ left: 20, right: 20, top: 8, bottom: 8 })
            .margin({ top: 4 })
            .onClick(() => {
              downloadVM.reloadAccountHistory()
            })
        } else {
          Text($r('app.string.download_empty'))
            .fontSize(14)
            .opacity(0.5)
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('sys.color.comp_background_gray'))
    } else if (downloadVM.layoutType == LayoutType.List) {
      ListLayout({
        data: downloadVM.accountBooks,
        type: "detail",
        needSkeleton: downloadVM.accountLoading && downloadVM.accountBooks.totalCount() === 0,
        onReachEnd: () => {
          downloadVM.loadMoreAccountHistory()
        }
      })
        .width('100%')
        .height('100%')
        .backgroundColor($r('sys.color.comp_background_gray'))
    } else {
      WaterFlowLayout({
        data: downloadVM.accountBooks,
        type: "detail",
        needSkeleton: downloadVM.accountLoading && downloadVM.accountBooks.totalCount() === 0,
        onReachEnd: () => {
          downloadVM.loadMoreAccountHistory()
        }
      })
        .width('100%')
        .height('100%')
        .backgroundColor($r('sys.color.comp_background_gray'))
    }
  }

  build() {
   Stack({alignContent:Alignment.Top}){
     Row({ space: 8 }){
       if (downloadVM.segIndex == 1){
        LayoutSwitchButton({
          layoutType: downloadVM.layoutType,
          onLayoutChange: (type: LayoutType) => {
            downloadVM.layoutType = type
            XPreferencesManager.putPreferencesValue("SelineRead", "DownloadLayoutType", type)
          }
        })
       }
        TabSegmentButtonV2({
          items:  this.downloadPageSegItem,
          selectedIndex: downloadVM.segIndex!!,
          enableStateAnimation: true
        }).layoutWeight(1)
     }.justifyContent(FlexAlign.End)
     .width('100%')
     .padding({ top: Math.max(winVM.topRectHeight, 16), left: 16, right: 16 })
     .transition(XAnimation.getAnimation('up'))
     .zIndex(2)

     if (downloadVM.segIndex == 0) {
       // 本地下载固定列表：带进度和操作按钮，不适合瀑布流
       this.localList()
     } else {
       this.accountList()
     }

   }.size({ width: '100%', height: '100%' })
  }
}
