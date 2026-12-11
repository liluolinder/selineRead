import { DecorBar } from './components/DecorBar';
import { winVM } from './viewmodels/window';
import { SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { RcmdSearchPage } from './views/rcmdSearch';
import { Zlib } from 'libohos_app_cangjie_entry.zlibrary.so';
import { homeVM } from './viewmodels/home';
import { XAnimation } from './tools/AnimationManager';
import { indexVM } from './viewmodels';
import { HomeLayoutType } from './models/HomeTypes';
import { BookList } from './views/booklist';

@Entry
@ComponentV2
struct Index {
  onBackPress(): boolean | void {
    if (homeVM.searchIsInForce) {
      XAnimation.runWithAnimation(() => {
        homeVM.searchIsInForce = false
      })
      return true
    }
  }


  @Builder
  pageBuilder() {
    Tabs() {
      TabContent() {
        RcmdSearchPage()
      }.tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.house')),
      }, $r('app.string.Home')))

      TabContent() {
        BookList()
      }.tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.bookshelf')),
      }, $r('app.string.BookList')))

      TabContent() {

      }.tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.book')),
      }, $r('app.string.BookShelf')))

      TabContent() {
      }.tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.person')),
      }, $r('app.string.User')))
    }
    .barPosition(BarPosition.End)
    .size({ width: "100%", height: "100%" })
    .layoutWeight(1)
    .scrollable(false)
    .barHeight(indexVM.tabsHeight)
    .barFloatingStyle({
      adaptToHandedness: true,
      systemMaterial: new uiMaterial.ImmersiveMaterial(
        {
          style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
          interactive: true,
          lightEffect: {
            color: Color.White
          }
        }
      ),
      maskColor: Color.Transparent,
      maskHeight: 0
    })
    .barOverlap(homeVM.layoutType != HomeLayoutType.CoverWall)


  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (winVM.pcMode) {
        DecorBar()
          .zIndex(114514)
      }

      Navigation(indexVM.pathStack) {
        //this.pageBuilder()
        //内容区
        Tabs() {
          //
          TabContent().tabBar(this.pageBuilder())
        }
        .barMode(BarMode.Fixed)
        .barPosition(BarPosition.End)
        .barHeight('100%')
        .barWidth('100%')
      }
      .hideTitleBar(true)
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
      .titleMode(NavigationTitleMode.Mini)
      .hideBackButton(true)


    }.size({ width: "100%", height: "100%" })
  }
}