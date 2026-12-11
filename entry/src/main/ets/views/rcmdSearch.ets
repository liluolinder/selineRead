import { BookInfoBriefArk, Zlib } from 'libohos_app_cangjie_entry.zlibrary.so'
import { BookCard } from '../components/BookCard'
import { CoverWall } from '../components/CoverWall'
import { HomeToolBar } from '../components/HomeToolBar'
import { WaterFlowLayout } from '../components/WaterFlowLayout'
import { HomeLayoutType } from '../models/HomeTypes'
import { XAnimation } from '../tools/AnimationManager'
import { indexVM } from '../viewmodels'
import { homeVM } from '../viewmodels/home'
import { winVM } from '../viewmodels/window'
import { zlibVM } from '../viewmodels/zlib'

@ComponentV2
  export struct RcmdSearchPage {
  aboutToAppear(): void {
    zlibVM.client.addListen((old, now) => {
      console.log(`meow:老站点为${old}, 新站点为${now}`)
    })
    zlibVM.client.getPopularBooks((res) => {
      homeVM.rcmdBookArray.pushAllData(res)
    }, (message: string) => {
      console.error(`meow:获取推荐图书失败: ${message}`)
    })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      //顶部搜索栏+切换按钮
      if (homeVM.layoutType!=HomeLayoutType.CoverWall){
        HomeToolBar()
      }

      if (homeVM.layoutType!=HomeLayoutType.CoverWall){
        WaterFlowLayout({data:homeVM.rcmdBookArray})
      }else {
         CoverWall({ dataSource: homeVM.rcmdBookArray })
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