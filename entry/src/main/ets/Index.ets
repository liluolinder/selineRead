import { DecorBar } from './components/DecorBar';
import { winVM } from './viewmodels/window';
import { SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { RcmdSearchPage } from './views/rcmdSearch';
import { homeVM } from './viewmodels/home';
import { XAnimation } from './tools/AnimationManager';
import { indexVM } from './viewmodels';
import { HomeLayoutType, HomePageMode } from './models/HomeTypes';
import { BookListPageMode } from './models/BookListTypes';
import { BookList } from './views/booklist';
import { XContext } from './tools/XContext';
import { User } from './views/user';
import { Download } from './views/download';
import { BookShelf } from './views/bookShelf';
import { initDatabase, readAccount, readLocalDownloadHistory } from './utils/database';
import { bookListVM } from './viewmodels/booklist';

@Entry
@ComponentV2
struct Index {

  onBackPress(): boolean | void {
    if (homeVM.searchIsInForce || homeVM.pageMode == HomePageMode.Search) {
      XAnimation.runWithAnimation(() => {
        homeVM.searchIsInForce = false
        homeVM.searchWord = ""
        homeVM.pageMode = HomePageMode.Recommend
      })
      return true
    }

    if (bookListVM.searchIsInForce || bookListVM.pageMode == BookListPageMode.Search) {
      XAnimation.runWithAnimation(() => {
        bookListVM.searchIsInForce = false
        bookListVM.searchWord = ""
        bookListVM.pageMode = BookListPageMode.All
      })
      return true
    }
  }


  @Builder
  pageBuilder() {
   Row(){
     //  Column(){
     //
     //  }.size({ width: 64, height: "100%" })
     // .backgroundColor(Color.Red)
     Tabs({index:indexVM.tabIndex!!, controller:indexVM.tabController}) {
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
         BookShelf()
       }.tabBar(new BottomTabBarStyle({
         normal: new SymbolGlyphModifier($r('sys.symbol.book')),
       }, $r('app.string.BookShelf')))

       TabContent() {
          Download()
       }.tabBar(new BottomTabBarStyle({
         normal: new SymbolGlyphModifier($r('sys.symbol.download')),
       }, $r('app.string.Download')))

       TabContent() {
         User()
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
   }.size({ width: "100%", height: "100%" })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (winVM.pcMode) {
        DecorBar()
          .zIndex(114514)
      }

      Navigation(indexVM.pathStack) {
        //this.pageBuilder()
        Tabs() {
          TabContent().height(0).tabBar(this.pageBuilder())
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
      .navBarWidth(400)


    }.size({ width: "100%", height: "100%" })
  }
}
