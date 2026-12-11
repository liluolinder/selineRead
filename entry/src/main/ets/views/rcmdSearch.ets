import { CoverWall } from '../components/CoverWall'
import { HomeToolBar } from '../components/HomeToolBar'
import { ListLayout } from '../components/ListLayout'
import { WaterFlowLayout } from '../components/WaterFlowLayout'
import { HomeLayoutType, HomePageMode } from '../models/HomeTypes'
import { BookBriefWallSource, CoverWallSource } from '../models/CoverWallSource'
import { XAnimation } from '../tools/AnimationManager'
import { homeVM } from '../viewmodels/home'
import { zlibVM } from '../viewmodels/zlib'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'

@ComponentV2
export struct RcmdSearchPage {

  private wallSource: CoverWallSource = new BookBriefWallSource(homeVM.rcmdBookArray)



  aboutToAppear(): void {
    let logger: LinderLog = new LinderLog("SearchPage")
    logger.info("咕咕嘎嘎")
    zlibVM.client.addListen((old, now) => {
      console.log(`meow:老站点为${old}, 新站点为${now}`)
    })
    // 首次进入才拉推荐流，返回首页不会重复请求
    homeVM.ensureRecommend()
  }


  build() {
    Stack({ alignContent: Alignment.Top }) {
      //顶部搜索栏+切换按钮
      if (homeVM.layoutType != HomeLayoutType.CoverWall) {
        HomeToolBar()
      }

      if (homeVM.layoutType == HomeLayoutType.WaterFlow) {
        WaterFlowLayout({
          data: homeVM.pageMode == HomePageMode.Recommend ? homeVM.rcmdBookArray : homeVM.searchBookArray,
          // 首次拉推荐时显示骨架屏；已有数据后不再闪
          needSkeleton: homeVM.pageMode == HomePageMode.Recommend ?
            homeVM.rcmdLoading && homeVM.rcmdBookArray.totalCount() == 0 :
            homeVM.searchLoading && homeVM.searchBookArray.totalCount() == 0,
          onReachEnd: homeVM.pageMode == HomePageMode.Recommend ? undefined : () => {
            homeVM.loadMoreSearch()
          }
        })
      } else if (homeVM.layoutType == HomeLayoutType.List) {
        ListLayout({
          data: homeVM.pageMode == HomePageMode.Recommend ? homeVM.rcmdBookArray : homeVM.searchBookArray,
          // 首次拉推荐时显示骨架屏；已有数据后不再闪
          needSkeleton: homeVM.pageMode == HomePageMode.Recommend ?
            homeVM.rcmdLoading && homeVM.rcmdBookArray.totalCount() == 0 :
            homeVM.searchLoading && homeVM.searchBookArray.totalCount() == 0,
          onReachEnd: homeVM.pageMode == HomePageMode.Recommend ? undefined : () => {
            homeVM.loadMoreSearch()
          }
        })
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
      }


    }.size({ width: "100%", height: "100%" })
    .backgroundColor($r("sys.color.comp_background_gray"))
  }
}
