import { DecorBar } from './components/DecorBar';
import { winVM } from './viewmodels/window';
import { SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { RcmdSearchPage } from './views/rcmdSearch';
import { homeVM } from './viewmodels/home';
import { XAnimation } from './tools/AnimationManager';
import { indexVM } from './viewmodels';
import { LayoutType, HomePageMode } from './models/HomeTypes';
import { BookListPageMode } from './models/BookListTypes';
import { BookList } from './views/booklist';
import { User } from './views/user';
import { Download } from './views/download';
import { BookShelf } from './views/bookShelf';
import { bookShelfVM } from './viewmodels/bookshelf';
import { downloadVM } from './viewmodels/download';
import { bookListVM } from './viewmodels/booklist';
import { versionInfoVM } from './viewmodels/versionInfo';
import { VersionUpdateSheetBuilder } from './views/versionUpdateSheet';
import { webdavService } from './viewmodels/webdavService';


@Entry
@ComponentV2
struct Index {
  async aboutToAppear(): Promise<void> {
    versionInfoVM.checkVersionUpdate()
    // 首选项 WebdavEnabled 为 true 时恢复 WebDAV 服务并持有后台保活；为 false 时什么都不做。
    // 不阻塞首屏：服务在内部等待启动结果，失败/超时会自行回滚开关与保活。
    webdavService.startIfEnabled().catch((error: Error) => {
      console.error(`恢复 WebDAV 服务失败: ${error.message}`)
    })
  }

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
         BookShelf({ refreshTick: indexVM.bookshelfRefreshTick })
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
      .onChange((index: number) => {
        // 切页签时书架/下载都回到「本地」页签，不强制请求：
        // 期间可能切换过账号，回到账户页签时由它自己按需重拉
        if (index === 2) {
          bookShelfVM.segIndex = 0
          // 本地文件可能已在应用外被删除，切到书架页签时强制重扫
          indexVM.bookshelfRefreshTick++
        }
        if (index === 3) {
          downloadVM.segIndex = 0
        }
      })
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
     .barOverlap(homeVM.layoutType != LayoutType.CoverWall)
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
      .bindSheet(versionInfoVM.showUpdateSheet!!, VersionUpdateSheetBuilder(), {
        preferType: SheetType.CENTER,
        height: SheetSize.LARGE,
        showClose: false,
        title: { title: $r('app.string.version_update_title') },
        dragBar: true,
        backgroundColor: $r('sys.color.comp_background_gray'),
        onDisappear: () => {
          versionInfoVM.onUpdateSheetDisappear()
        }
      })
    }.size({ width: "100%", height: "100%" })
  }
}
