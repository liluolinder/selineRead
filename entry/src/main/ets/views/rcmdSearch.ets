import { CoverWall } from '../components/CoverWall'
import { HomeToolBar } from '../components/HomeToolBar'
import { ListLayout } from '../components/ListLayout'
import { SearchHistoryPanel } from '../components/SearchHistoryPanel'
import { WaterFlowLayout } from '../components/WaterFlowLayout'
import { LayoutType, HomePageMode } from '../models/HomeTypes'
import { BookBriefWallSource, CoverWallSource } from '../models/CoverWallSource'
import { XAnimation } from '../tools/AnimationManager'
import { homeVM } from '../viewmodels/home'
import { SearchHistoryItem } from '../viewmodels/searchHistoryItem'
import { zlibVM } from '../viewmodels/zlib'
import { winVM } from '../viewmodels/window'
import { LinderLog, setLogCallback } from 'libohos_app_cangjie_entry.applog.so'
import { initDownloadLog } from 'libohos_app_cangjie_entry.download.so'
import { LogInfo, logVM } from '../viewmodels/logInfo'

@ComponentV2
export struct RcmdSearchPage {

  private wallSource: CoverWallSource = new BookBriefWallSource(homeVM.rcmdBookArray)

  aboutToAppear(): void {
    homeVM.ensureRecommend()
    homeVM.loadSearchHistory()
  }

  /**
   * 当前模式是否处于「首屏失败且没有任何数据」的状态。
   *
   * 已有数据时不显示失败占位——翻页失败的情况用户还能看到旧内容，
   * 弹窗已经提示过了，没必要把整屏换成错误态。
   */
  private firstLoadFailed(): boolean {
    if (homeVM.pageMode == HomePageMode.Recommend) {
      return homeVM.rcmdFailed && homeVM.rcmdBookArray.totalCount() == 0 &&
        !homeVM.rcmdLoading
    }
    return homeVM.searchFailed && homeVM.searchBookArray.totalCount() == 0 &&
      !homeVM.searchLoading
  }

  /**
   * 搜索成功但一条都没搜到。
   *
   * 与「首屏失败」分开：请求失败会弹错误框并给重试入口，
   * 而这里只是没有结果，页面顶上给一句提示就够。
   */
  private searchEmpty(): boolean {
    return homeVM.pageMode == HomePageMode.Search && !homeVM.searchLoading &&
      !homeVM.searchFailed && homeVM.searchBookArray.totalCount() == 0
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
      Text($r('app.string.search_empty_books'))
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
    Stack({ alignContent: Alignment.Top }) {
      //顶部搜索栏+切换按钮
      if (homeVM.layoutType != LayoutType.CoverWall) {
        HomeToolBar()
      }

      if (this.firstLoadFailed()) {
        // 推荐 / 搜索拿到不到数据时的占位。与「确实没有结果」分开：
        // 带个图标，比纯文字更容易被注意到
        Column({ space: 12 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(32)
            .fontColor([$r('sys.color.font_secondary')])
            .opacity(0.5)

          Text(homeVM.pageMode == HomePageMode.Recommend ?
            $r('app.string.home_rcmd_failed') : $r('app.string.search_failed'))
            .fontSize(14)
            .opacity(0.45)

          Button($r('app.string.reload'), { type: ButtonType.Capsule })
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .padding({ left: 20, right: 20, top: 8, bottom: 8 })
            .margin({ top: 4 })
            .onClick(() => {
              homeVM.retryFirstPage()
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else if (homeVM.layoutType == LayoutType.WaterFlow) {
        // 推荐流和搜索结果拆成两个分支，切模式时列表整个重建。
        // 写成三元表达式共用同一个 LazyForEach 的话，内部数据源只是被替换，
        // 列表不会重新拉取，清空搜索词后屏幕上还是上一次的搜索结果。
        if (homeVM.pageMode == HomePageMode.Recommend) {
          WaterFlowLayout({
            type: "brief",
            data: homeVM.rcmdBookArray,
            needSkeleton: homeVM.rcmdLoading && homeVM.rcmdBookArray.totalCount() == 0,
            onReachEnd: () => {
            }
          })
        } else {
          WaterFlowLayout({
            type: "detail",
            data: homeVM.searchBookArray,
            needSkeleton: homeVM.searchLoading && homeVM.searchBookArray.totalCount() == 0,
            // 用箭头函数包一层：直接把 homeVM.loadMoreSearch 当值传会丢 this 绑定
            onReachEnd: () => {
              homeVM.loadMoreSearch()
            }
          })
        }
      } else if (homeVM.layoutType == LayoutType.List) {
        if (homeVM.pageMode == HomePageMode.Recommend) {
          ListLayout({
            type: "brief",
            data: homeVM.rcmdBookArray,
            needSkeleton: homeVM.rcmdLoading && homeVM.rcmdBookArray.totalCount() == 0,
            onReachEnd: () => {
            }
          })
        } else {
          ListLayout({
            type: "detail",
            data: homeVM.searchBookArray,
            needSkeleton: homeVM.searchLoading && homeVM.searchBookArray.totalCount() == 0,
            onReachEnd: () => {
              homeVM.loadMoreSearch()
            }
          })
        }
      } else {
        // 封面墙只展示推荐流：它要的是 `BookInfoBriefArk`，必要时再支持搜索
        CoverWall({ source: this.wallSource })
          .size({ width: "100%", height: "100%" })
      }


      if (homeVM.searchIsInForce) {
        Column()
          .size({ width: "100%", height: "100%" })
          .blur(50)
          .onClick(() => {
            XAnimation.runWithAnimation(() => {
              homeVM.searchIsInForce = false
            })
          })

        if (homeVM.searchHistory.length > 0) {
          Column() {
            SearchHistoryPanel({
              history: homeVM.searchHistory,
              onSelect: (item: SearchHistoryItem) => {
                homeVM.searchWord = item.value
                homeVM.startSearch(item.value)
                XAnimation.runWithAnimation(() => {
                  homeVM.searchIsInForce = false
                })
              },
              onDelete: (item: SearchHistoryItem) => {
                homeVM.removeSearchHistory(item.value)
              },
              onClear: () => {
                homeVM.clearSearchHistory()
              }
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: Math.max(winVM.topRectHeight, 16) + 56 })
          .alignItems(HorizontalAlign.Start)
          .transition(XAnimation.getAnimation('bottom'))
        }
      }

      if (this.searchEmpty()) {
        this.emptyHint()
      }


    }.size({ width: "100%", height: "100%" })
    .backgroundColor($r("sys.color.comp_background_gray"))
  }
}
