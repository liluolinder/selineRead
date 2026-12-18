
import {
  BookInfoArk,
  ReadlistArk
} from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { ListLayout } from "../components/ListLayout"
import { WaterFlowLayout } from "../components/WaterFlowLayout"
import { bookListVM } from "../viewmodels/booklist"
import { winVM } from "../viewmodels/window"
import { zlibVM } from "../viewmodels/zlib"
import { uiMaterial } from "@kit.ArkUI"
import { XContext } from "../tools/XContext"
import { HuaweiShareContent } from "../tools/HuaweiShare"
import { bookShare } from "../utils/bookShare"
import { bookContinuation } from "../utils/bookContinuation"

@Builder
function BookListDetailBuilder() {
  BookListDetail()
}

@ComponentV2
export struct BookListDetail {
  @Local readlist: ReadlistArk = new ReadlistArk()

  /**
   * 书单内的书籍。
   *
   * 用 `BasicDataSource` 而不是普通数组：`WaterFlowLayout` / `ListLayout` 吃的是
   * `BasicDataSource`，这样书籍区域可以直接复用首页那两个布局组件，
   * 不必在这里重写一套列表 + 卡片。
   */
  @Local books: BasicDataSource<BookInfoArk> = new BasicDataSource<BookInfoArk>()

  @Local loading: boolean = false

  @Local loadingMore: boolean = false

  @Local loadedOnce: boolean = false

  /** 首屏是否加载失败；只有加载成功时才注册碰一碰 / 隔空投送 */
  @Local failed: boolean = false

  private pageVisible: boolean = false
  private shareActive: boolean = false
  private continuationActive: boolean = false
  private sharePreparing: boolean = false
  private shareContent?: HuaweiShareContent

  private page: number = 1

  /**
   * 在途请求序号，用于丢弃过期响应。
   *
   * `loadingMore` 只挡住「上一次还没回来时」的重复调用；但列表重建、
   * 内外层滚动联动等情况下，回调可能比标志复位早触发，所以再用序号兜一层：
   * 回来的结果不是最新请求的直接丢掉。
   */
  private requestId: number = 0

  private scrolled: boolean = false

  private hasMore: boolean = true

  private static readonly PAGE_SIZE: number = 20

  aboutToAppear(): void {
    this.pageVisible = true
    this.registerTransferShareIfReady()
    this.registerContinuationIfReady()
  }

  aboutToDisappear(): void {
    this.pageVisible = false
    this.unregisterTransferShare()
    this.unregisterContinuation()
  }

  /**
   * 首屏加载成功后注册碰一碰 / 隔空投送。
   * 书单没有按 id 拉详情接口，分享内容必须由当前页面的 readlist 预先组装；
   * 简介较长，buildBookListContent 内部会先压缩编码再生成 deep link。
   */
  private async registerTransferShareIfReady(): Promise<void> {
    if (!this.pageVisible || this.shareActive || this.sharePreparing) {
      return
    }
    if (!this.loadedOnce || this.failed || this.readlist.id <= 0) {
      return
    }
    const readlist = this.readlist
    const cover = this.currentCover()
    this.sharePreparing = true
    try {
      // 只同步检查沙箱里是否已有封面，不等网络下载；先保证手势/碰一碰能立刻拿到分享内容
      const localCover = cover.length > 0 ? bookShare.cachedCover(cover) : ''
      const content = await bookShare.buildBookListContent({
        id: readlist.id,
        title: readlist.title ?? '',
        description: readlist.description ?? '',
        hash: readlist.hash ?? '',
        booksCount: readlist.booksCount,
        cover: localCover
      })
      if (!this.pageVisible || !this.loadedOnce || this.failed || this.readlist.id !== readlist.id) {
        return
      }
      this.shareContent = content
      // 监听立即注册，不等待封面；已有沙箱封面就带上，后台缓存完成后重建内容并更新当前分享记录
      bookShare.enablePreparedTransferShare(() => this.shareContent, undefined, this)
      this.shareActive = true
      if (cover.length > 0 && localCover.length === 0) {
        // 绑定本次分享事件的目标：封面缓存完成后只更新收到该事件的 sharableTarget
        content.thumbnailReady = bookShare.cacheCover(cover)
        this.prepareShareCover(readlist.id, cover)
      }
    } finally {
      this.sharePreparing = false
    }
  }

  /** 书单没有独立封面，取首本书封面作为分享预览图。 */
  private currentCover(): string {
    if (this.books.totalCount() > 0) {
      const firstBook = this.books.getData(0)
      return firstBook.cover !== undefined && firstBook.cover !== null ? firstBook.cover : ''
    }
    return ''
  }

  /**
   * 后台把首本书封面缓存到沙箱；完成后重建分享内容补上预览图。
   * 不阻塞监听注册，避免网络慢时手势触发被系统判为无内容而回退成截图。
   */
  private async prepareShareCover(readlistId: number, remoteCover: string): Promise<void> {
    const localCover = await bookShare.cacheCover(remoteCover)
    if (localCover.length === 0 || this.readlist.id !== readlistId || !this.pageVisible ||
      !this.shareActive || this.failed) {
      return
    }
    try {
      const readlist = this.readlist
      const content = await bookShare.buildBookListContent({
        id: readlist.id,
        title: readlist.title ?? '',
        description: readlist.description ?? '',
        hash: readlist.hash ?? '',
        booksCount: readlist.booksCount,
        cover: localCover
      })
      if (this.pageVisible && this.shareActive && this.readlist.id === readlistId) {
        this.shareContent = content
      }
    } catch (error) {
      // 封面补全失败保留已有分享内容
    }
  }

  private unregisterTransferShare(): void {
    if (!this.shareActive) {
      return
    }
    bookShare.disableTransferShare(this)
    this.shareActive = false
    this.shareContent = undefined
  }

  /** 书单首屏加载成功后注册应用接续；书单的标题和简介直接随迁移数据携带。 */
  private registerContinuationIfReady(): void {
    if (!this.pageVisible || this.continuationActive || !this.loadedOnce || this.failed || this.readlist.id <= 0) {
      return
    }
    const readlist = this.readlist
    bookContinuation.registerBookList({
      id: readlist.id,
      title: readlist.title ?? '',
      description: readlist.description ?? '',
      hash: readlist.hash ?? '',
      booksCount: readlist.booksCount
    }, this)
    this.continuationActive = true
  }

  private unregisterContinuation(): void {
    if (!this.continuationActive) {
      return
    }
    bookContinuation.unregister(this)
    this.continuationActive = false
  }

  private loadFirst(force: boolean = false): void {
    if (this.loading) {
      return
    }
    if (this.loadedOnce && !force) {
      return
    }
    this.loading = true
    this.failed = false
    this.page = 1
    this.hasMore = true
    const seq = ++this.requestId
    zlibVM.client.getBookListBooks(this.readlist.id, this.readlist.hash ?? '', this.page, (books: BookInfoArk[]) => {
      if (seq !== this.requestId) {
        return
      }
      this.loading = false
      this.loadedOnce = true
      this.books.clearData()
      this.books.pushAllData(books)
      this.hasMore = books.length >= BookListDetail.PAGE_SIZE
      this.failed = false
      this.registerTransferShareIfReady()
      this.registerContinuationIfReady()
    }, (message: string) => {
      if (seq !== this.requestId) {
        return
      }
      this.loading = false
      this.loadedOnce = true
      this.failed = true
      this.unregisterTransferShare()
      this.unregisterContinuation()
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: message,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
  }

  private loadMore(): void {
    if (this.loading || this.loadingMore || !this.hasMore) {
      return
    }
    // 还没滚动过就不翻页：首屏撑不满时 `onReachEnd` 也会立刻触发，
    // 那不是用户意图，等他自己往下拉
    if (!this.scrolled) {
      return
    }
    this.loadingMore = true
    const seq = ++this.requestId
    XContext.toast(XContext.getStringFromResource($r('app.string.common_loading_page'), this.page + 1))
    zlibVM.client.getBookListBooks(this.readlist.id, this.readlist.hash ?? '', this.page + 1, (books: BookInfoArk[]) => {
      if (seq !== this.requestId) {
        return
      }
      this.loadingMore = false
      this.page += 1
      // 追加而不是替换，已有内容保持不动
      this.books.pushAllData(books)
      this.hasMore = books.length >= BookListDetail.PAGE_SIZE
    }, (message: string) => {
      if (seq !== this.requestId) {
        return
      }
      this.loadingMore = false
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: message,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
  }

  private stats(): Array<[Resource, string]> {
    const rows: Array<[Resource, string]> = []
    // `booksCount` 服务端经常不回，用已加载条数兜底更可靠
    const count = this.readlist.booksCount > 0 ? this.readlist.booksCount : this.books.totalCount()
    rows.push([$r('app.string.booklist_detail_books'), `${count}`])
    rows.push([$r('app.string.booklist_detail_views'), `${this.readlist.viewsCount}`])
    rows.push([$r('app.string.booklist_detail_comments'), `${this.readlist.commentsCount}`])
    return rows
  }

  /** 书单头部内容：标题 / 作者 / 统计 / 完整简介（容器样式由调用方决定） */
  @Builder
  headerContents() {
    Column({ space: 10 }) {
      Text(this.readlist.title)
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .width('100%')

      if (this.readlist.author.length > 0) {
        Row({ space: 8 }) {
          if (this.readlist.authorAvatar.length > 0) {
            Image(this.readlist.authorAvatar)
              .width(24)
              .height(24)
              .borderRadius(12)
              .objectFit(ImageFit.Cover)
              .autoResize(true)
              .draggable(false)
              .clip(true)
          } else {
            Stack() {
              Text(this.readlist.author.substring(0, 1))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
          }

          Text(this.readlist.author)
            .fontSize(13)
            .opacity(0.7)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }

      Row({ space: 16 }) {
        ForEach(this.stats(), (item: [Resource, string]) => {
          Column({ space: 2 }) {
            Text(item[1])
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
            Text(item[0])
              .fontSize(11)
              .opacity(0.5)
          }
          .alignItems(HorizontalAlign.Center)
        }, (item: [Resource, string]) => `${item[0]}`)
      }
      .width('100%')

      if (this.readlist.description.length > 0) {
        // 不截断：简介完整展示，宽屏由外层 Scroll 滚动查看
        Text(this.readlist.description)
          .fontSize(13)
          .opacity(0.8)
          .lineHeight(20)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 头部卡片：窄屏在列表里按内容高度展示 */
  @Builder
  headerBlock() {
    Column() {
      this.headerContents()
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
  }

  @Builder
  stateBlock() {
    // 错误统一用弹窗提示，这里只留空态
    if (this.loadedOnce && this.books.totalCount() === 0 && !this.loading) {
      Text($r('app.string.booklist_detail_empty'))
        .fontSize(14)
        .opacity(0.6)
        .width('100%')
        .padding(32)
        .textAlign(TextAlign.Center)
    }
  }

  @Builder
  booksLayout() {
    if (winVM.isWide()) {
      // 宽屏空间够，用瀑布流铺满；它独占右栏、自己滚动，翻页由它触发
      WaterFlowLayout({
        type:"detail",
        data: this.books,
        needSkeleton: this.loading && this.books.totalCount() === 0,
        // 嵌在页面卡片里，没有悬浮工具栏与底部 Tab 栏
        contentStartOffset: 0,
        contentEndOffset: 16,
        horizontalPadding: 0,
        onReachEnd: () => {
          // 宽屏没有外层 List，滚动由组件自己产生，触底就是真实用户行为
          this.scrolled = true
          this.loadMore()
        }
      })
    } else {
      ListLayout({
        type:"detail",
        data: this.books,
        needSkeleton: this.loading && this.books.totalCount() === 0,
        contentStartOffset: 0,
        contentEndOffset: 0,
        horizontalPadding: 0,
        onReachEnd: () => {}
      })
    }
  }

  build() {
    NavDestination() {
      if (winVM.isWide()) {
        // 宽屏：左侧头部卡片撑满高度、内容可滚动；右侧书籍区独立滚动
        Row({ space: 12 }) {
          Scroll() {
            Column() {
              this.headerContents()
            }
            .width('100%')
            // 至少和视口一样高（卡片触底），内容更长时随内容增高并可滚动
            .constraintSize({ minHeight: '100%' })
            .alignItems(HorizontalAlign.Start)
            .padding(16)
            .borderRadius(20)
            .backgroundColor($r("sys.color.comp_background_list_card"))
          }
          .width(320)
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Top)

          Column() {
            this.booksLayout()
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 16, bottom: 16 })
      } else {
        // 窄屏：头部与书籍共处一个 List —— 整页一起滚动。
        // `ListLayout` 内部的 List 带 nestedScroll(PARALLEL)，与外层联动，
        // 所以嵌套不会出现「内层吃掉了滚动」的死锁。
        List({ space: 12 }) {
          ListItem() {
            this.headerBlock()
          }

          ListItem() {
            this.stateBlock()
          }

          ListItem() {
            this.booksLayout()
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })
        .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
        .edgeEffect(EdgeEffect.Spring)
        // 翻页由这个占满屏幕的外层 List 负责：
        // 内层组件嵌在 ListItem 里、整块始终可见，报触底等于「一进来就到底」。
        .onReachEnd(() => {
          this.loadMore()
        })
        .onScrollIndex(() => {
          // 只要用户产生过滚动，就说明触底回调是真实的用户行为
          this.scrolled = true
        })
      }
    }
    .title(this.readlist.title, {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .backgroundColor($r("sys.color.comp_background_gray"))
    .onReady((navCtx) => {
      const param = navCtx.pathInfo.param as ReadlistArk
      if (param !== undefined) {
        this.readlist = param
        this.loadFirst()
      }
    })
    .onShown(() => {
      this.pageVisible = true
      this.registerTransferShareIfReady()
      this.registerContinuationIfReady()
    })
    .onHidden(() => {
      this.pageVisible = false
      this.unregisterTransferShare()
      this.unregisterContinuation()
    })
  }
}
