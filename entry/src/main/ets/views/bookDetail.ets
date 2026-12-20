import { BookCommentArk, BookFormatArk, BookInfoArk, BookInfoBriefArk, DownloadInfoArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { winVM } from "../viewmodels/window"
import { LengthMetrics, SegmentButtonV2Items, SymbolGlyphModifier, TabSegmentButtonV2, uiMaterial } from '@kit.ArkUI';
import { BookDetailVM } from "../viewmodels/bookDetail";
import { BookDetailSkeleton } from "../components/BookDetailSkeleton";
import { WaterFlowLayout } from "../components/WaterFlowLayout";
import { ListLayout } from "../components/ListLayout";
import { zlibVM } from "../viewmodels/zlib";
import { BookInfoParam } from "../models/BookInfoParam";
import { XContext } from "../tools/XContext";
import { DownloadConfigArk, DownloadTaskArk } from "libohos_app_cangjie_entry.download.so";
import { DownloadModel, downloadVM } from "../viewmodels/download";
import { saveLocalDownload } from "../utils/database";
import { bookShare, BookShareInfo } from "../utils/bookShare";
import { bookContinuation, BookContinuationBook } from "../utils/bookContinuation";

@Builder
function BookDetailBuilder() {
  BookDetail()
}

@ComponentV2
export struct BookDetail {
  @Local bookDetailVM: BookDetailVM = new BookDetailVM()
  /** 页面是否处于可见状态；只有可见且详情加载成功时才注册碰一碰 / 隔空投送 */
  private pageVisible: boolean = false
  private shareActive: boolean = false
  private continuationActive: boolean = false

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

  /** 详情加载成功后注册跨设备分享；加载失败/重试过程中注销。 */
  @Monitor('bookDetailVM.detailLoadedOnce')
  onDetailLoadedChange(): void {
    if (!this.pageVisible) {
      return
    }
    if (this.buildShareInfo() === undefined) {
      this.unregisterTransferShare()
      this.unregisterContinuation()
    } else {
      this.registerTransferShareIfReady()
      this.registerContinuationIfReady()
    }
  }

  private buildShareInfo(): BookShareInfo | undefined {
    if (!this.bookDetailVM.detailLoadedOnce || this.bookDetailVM.detailFailed) {
      return undefined
    }
    const info = this.bookDetailVM.bookInfo
    const id = info.id
    const hash = this.text(info.hash)
    if (id <= 0 || hash.length === 0) {
      return undefined
    }
    const shared: BookShareInfo = { id: id, hash: hash }
    const title = this.text(info.title)
    if (title.length > 0) {
      shared.title = title
    }
    const author = this.text(info.author)
    if (author.length > 0) {
      shared.author = author
    }
    return shared
  }

  private buildTransferShareInfo(): BookShareInfo | undefined {
    const shared = this.buildShareInfo()
    if (shared === undefined) {
      return undefined
    }
    // 已有沙箱封面就立即带上；还在下载时把同一个下载任务交给本次分享回调，
    // 缓存完成后直接更新触发该事件的 sharableTarget，不依赖全局 target 表。
    const remoteCover = this.text(this.bookDetailVM.bookInfo.cover)
    const localCover = bookShare.cachedCover(remoteCover)
    if (localCover.length > 0) {
      shared.cover = localCover
    } else if (remoteCover.length > 0) {
      shared.coverReady = bookShare.cacheCover(remoteCover)
    }
    return shared
  }

  private registerTransferShareIfReady(): void {
    if (!this.pageVisible || this.shareActive || this.buildShareInfo() === undefined) {
      return
    }
    const info = this.bookDetailVM.bookInfo
    const remoteCover = this.text(info.cover)
    // 监听立即注册并立即分享，不等封面下载；已有沙箱封面就带上，缓存完成后更新本次事件的目标
    bookShare.enableTransferShare(() => this.buildTransferShareInfo(), undefined, this)
    this.shareActive = true
    if (remoteCover.length > 0 && bookShare.cachedCover(remoteCover).length === 0) {
      bookShare.cacheCover(remoteCover).catch(() => {
        // 封面缓存失败不影响书籍链接分享；cacheCover 内部已记录日志
      })
    }
  }

  private unregisterTransferShare(): void {
    if (!this.shareActive) {
      return
    }
    bookShare.disableTransferShare(this)
    this.shareActive = false
  }

  private buildContinuationBook(): BookContinuationBook | undefined {
    const shared = this.buildShareInfo()
    if (shared === undefined) {
      return undefined
    }
    const info = this.bookDetailVM.bookInfo
    return {
      id: shared.id,
      hash: shared.hash,
      title: shared.title ?? '',
      author: shared.author ?? '',
      cover: this.text(info.cover)
    }
  }

  /** 书籍详情加载成功后注册应用接续；只有当前可见且数据有效才可接续。 */
  private registerContinuationIfReady(): void {
    if (!this.pageVisible || this.continuationActive) {
      return
    }
    const book = this.buildContinuationBook()
    if (book === undefined) {
      return
    }
    bookContinuation.registerBook(book, this)
    this.continuationActive = true
  }

  private unregisterContinuation(): void {
    if (!this.continuationActive) {
      return
    }
    bookContinuation.unregister(this)
    this.continuationActive = false
  }

  bookInfoSegButtonItem: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.book_detail_tab_basic') },
    { text: $r('app.string.book_detail_tab_intro') },
    { text: $r('app.string.book_detail_tab_comments') },
    { text: $r('app.string.book_detail_tab_related') },
  ]);

  bookInfoSegButtonItemWide: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.book_detail_tab_basic') },
    { text: $r('app.string.book_detail_tab_comments') },
    { text: $r('app.string.book_detail_tab_related') },
  ]);


  /**
   * 仓颉侧的对象字段没有初值，接口缺字段时读出来是 undefined。
   *
   * 详情、简介、格式这些字段都可能为空，直接 `.length` 会抛
   * `Cannot read property length of undefined`，所以统一兜一层。
   */
  private text(value: string | undefined): string {
    return value !== undefined && value !== null ? value : ''
  }

  /** `sizeText()` 内部要拼字段，空详情时调用会抛，兜住。 */
  private sizeText(): string {
    try {
      return this.text(this.bookDetailVM.bookInfo.sizeText())
    } catch (error) {
      return ''
    }
  }

  /** 简介正文同理。 */
  private plainDescription(): string {
    try {
      return this.text(this.bookDetailVM.bookInfo.plainDescription())
    } catch (error) {
      return ''
    }
  }

  private yearText(): string {
    return this.bookDetailVM.bookInfo.year > 0 ? `${this.bookDetailVM.bookInfo.year}` : ""
  }

  private extensionText(): string {
    const ext = this.text(this.bookDetailVM.bookInfo.extension)
    return ext.length > 0 ? ext.toUpperCase() : ""
  }

  /** 弹窗提示下载流程中的错误。 */
  private showDownloadError(message: ResourceStr): void {
    XContext.openTextDialog({
      title: $r('app.string.common_error'),
      message: message,
      primaryButton: {
        value: $r('app.string.common_ok'),
        action: () => {
        }
      }
    })
  }

  /**
   * 拿到下载地址后创建下载任务：落到应用下载目录、写入历史并启动。
   * 主书与其它格式版本共用这一条链路。
   */
  private enqueueDownload(downloadInfo: DownloadInfoArk, fallbackExtension: string): void {
    if (!downloadInfo.available) {
      this.showDownloadError($r('app.string.book_detail_download_unavailable'))
      return
    }
    const bookInfo: BookInfoArk = this.bookDetailVM.bookInfo
    XContext.getDownloadFolderPath().then((downloadPath: string) => {
      // DownloadInfo.fileName 的扩展名来自服务端；缺失时退回当前点击的格式
      let fileName: string = downloadInfo.fileName
      if ((fileName === undefined || fileName.length === 0) && fallbackExtension.length > 0) {
        fileName = `book.${fallbackExtension}`
      }
      const savePath: string = downloadPath + fileName
      const downloadConfig = new DownloadConfigArk().setUrl(downloadInfo.downloadLink)
        .setSavePath(savePath)
        .setThreadCount(1)
        .setReadTimeoutH(1)
        .setWriteTimeoutH(1)
      const downloadTask = new DownloadTaskArk(downloadConfig)
      const downloadModel = new DownloadModel(bookInfo, downloadTask)
      downloadModel.downloadTime = Date.now()
      downloadModel.filePath = savePath
      downloadModel.fileName = fileName
      downloadVM.localEntries.pushUnshiftData(downloadModel)
      saveLocalDownload(downloadModel).then((downloadID: number) => {
        downloadModel.downloadID = downloadID
        XContext.toast($r('app.string.book_detail_prepare_download'))
        downloadModel.start()
      }).catch((error: Error) => {
        this.showDownloadError(`${error}`)
      })
    }).catch((error: Error) => {
      this.showDownloadError(`${error}`)
    })
  }

  /** 点击菜单里的主书版本：按图书详情换取签名下载地址后入队下载。 */
  private async downloadMainBook(): Promise<void> {
    // 取下载地址要带账号凭证，未登录先拦
    if (!await zlibVM.requireLogin()) {
      return
    }
    XContext.toast($r('app.string.book_detail_getting_download'))
    zlibVM.client.getDownloadUrlByBook(this.bookDetailVM.bookInfo, (downloadInfo: DownloadInfoArk) => {
      this.enqueueDownload(downloadInfo, this.text(this.bookDetailVM.bookInfo.extension))
    }, (error: string) => {
      this.showDownloadError(error)
    })
  }

  /** 点击菜单里的其它格式版本：用该版本的 id/hash 换取签名下载地址后入队下载。 */
  private downloadOtherFormat(item: BookFormatArk): void {
    XContext.toast($r('app.string.book_detail_getting_download'))
    zlibVM.client.getDownloadUrlByID(item.id, item.hash, (downloadInfo: DownloadInfoArk) => {
      this.enqueueDownload(downloadInfo, this.text(item.extension))
    }, (error: string) => {
      this.showDownloadError(error)
    })
  }

  private languageText(): string {
    const lang = this.text(this.bookDetailVM.bookInfo.language)
    return lang.length > 0 ? lang.toUpperCase() : ""
  }

  private infoColumns(): number {
    const w = winVM.windowWidth
    if (w >= 600) {
      return 2
    }
    return 1
  }

  private infoEntries(): Array<[Resource, Resource | string]> {
    const rows: Array<[Resource, Resource | string]> = []
    const dash = (v: string): Resource | string => v.length > 0 ? v : $r('app.string.book_detail_placeholder')
    rows.push([$r('app.string.book_detail_isbn'), dash(this.text(this.bookDetailVM.bookInfo.identifier))])
    rows.push([$r('app.string.book_detail_publisher'), dash(this.text(this.bookDetailVM.bookInfo.publisher))])
    rows.push([$r('app.string.book_detail_year'), dash(this.yearText())])
    rows.push([$r('app.string.book_detail_language'), dash(this.text(this.bookDetailVM.bookInfo.language))])
    rows.push([$r('app.string.book_detail_pages'),
      this.bookDetailVM.bookInfo.pages > 0 ? `${this.bookDetailVM.bookInfo.pages}` :
        $r('app.string.book_detail_placeholder')])
    rows.push([$r('app.string.book_detail_edition'), dash(this.text(this.bookDetailVM.bookInfo.edition))])
    rows.push([$r('app.string.book_detail_series'), dash(this.text(this.bookDetailVM.bookInfo.series))])
    rows.push([$r('app.string.book_detail_format'), dash(this.extensionText())])
    rows.push([$r('app.string.book_detail_filesize'), dash(this.sizeText())])
    rows.push([$r('app.string.book_detail_author'), dash(this.text(this.bookDetailVM.bookInfo.author))])
    return rows
  }

  private infoRowsByColumn(col: number): Array<[Resource, Resource | string]> {
    const all = this.infoEntries()
    const columns = this.infoColumns()
    const perColumn = Math.ceil(all.length / columns)
    const result: Array<[Resource, Resource | string]> = []
    const start = col * perColumn
    for (let i = start; i < start + perColumn && i < all.length; i++) {
      result.push(all[i])
    }
    return result
  }

  private columnIndexes(): Array<number> {
    const result: Array<number> = []
    for (let i = 0; i < this.infoColumns(); i++) {
      result.push(i)
    }
    return result
  }

  @Builder
  infoItem(label: Resource, value: Resource | string) {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(13)
        .opacity(0.5)
        .width(64)
      Text(value)
        .fontSize(13)
        .opacity(0.9)
        .layoutWeight(1)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  infoColumn(index: number) {
    Column({ space: 12 }) {
      ForEach(this.infoRowsByColumn(index), (item: [Resource, Resource | string]) => {
        this.infoItem(item[0], item[1])
      }, (item: [Resource, Resource | string]) => `${index}-${item[1]}`)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  basicInfoBlock() {
    Column({ space: 14 }) {
      Text($r('app.string.book_detail_section_info'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Row({ space: 0 }) {
        ForEach(this.columnIndexes(), (col: number) => {
          this.infoColumn(col)
        }, (col: number) => `${col}-${this.infoColumns()}`)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({
      left: 14,
      right: 14,
      top: 14,
      bottom: 16
    })
  }

  @Builder
  coverImage() {
    Image(this.bookDetailVM.bookInfo.cover)
      .alt($r('app.media.default_cover'))
      .width(winVM.isWide() ? 160 : 84)
      .height(winVM.isWide() ? 240 : 126)
      .borderRadius(10)
      .objectFit(ImageFit.Cover)
      .autoResize(true)
      .draggable(false)
      .clip(true)
  }

  @Builder
  titleMetaBlock() {
    Column({ space: 8 }) {
      Text(this.text(this.bookDetailVM.bookInfo.title))
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .lineHeight(24)
        .maxLines(winVM.isWide() ? 3 : 2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (this.text(this.bookDetailVM.bookInfo.author).length > 0) {
        Text(this.text(this.bookDetailVM.bookInfo.author))
          .fontSize(13)
          .opacity(0.65)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      // 语言 / 年份 / 格式 / 大小 依次排开，只为有值的项留位
      Row({ space: 6 }) {
        if (this.languageText().length > 0) {
          Text(this.languageText())
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .padding({
              left: 6,
              right: 6,
              top: 2,
              bottom: 2
            })
            .borderRadius(5)
            .backgroundColor($r("sys.color.comp_background_gray"))
            .opacity(0.75)
        }
        if (this.yearText().length > 0) {
          Text(this.yearText())
            .fontSize(11)
            .opacity(0.5)
        }
        if (this.extensionText().length > 0) {
          Text(this.extensionText())
            .fontSize(11)
            .opacity(0.5)
        }
        if (this.sizeText().length > 0) {
          Text(this.sizeText())
            .fontSize(11)
            .opacity(0.5)
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  bookSummaryBlock() {
    Column({ space: 12 }) {
      this.coverImage()
      this.titleMetaBlock()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  wideInfoBlock() {
    Scroll() {
      Column({ space: 12 }) {
        this.bookSummaryBlock()

        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor($r("sys.color.comp_background_gray"))

        this.introBlock()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width(300)
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
    .padding(14)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
    .clip(true)
  }

  @Builder
  headerBlock() {
    Row({ space: 14 }) {
      this.coverImage()

      Column() {
        this.titleMetaBlock()
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(VerticalAlign.Top)
    .padding(12)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
  }

  @Builder
  segTabs() {
    Column({ space: 10 }) {
      TabSegmentButtonV2({
        items: winVM.isWide() ? this.bookInfoSegButtonItemWide : this.bookInfoSegButtonItem,
        // selectedIndex 是双向绑定，必须传变量（VM 里的 @Trace 字段）
        selectedIndex: this.bookDetailVM.segIndex!!,
        enableStateAnimation: true
      })

      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor($r("sys.color.comp_background_gray"))
    }
    .width('100%')
    .systemMaterial(new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      interactive: true,
      lightEffect: { color: undefined },
    }))
  }

  @Builder
  tabContent() {
    Column() {
      if (this.bookDetailVM.bookInfoIndex == 0) {
        this.basicInfoBlock()
      } else if (this.bookDetailVM.bookInfoIndex == 1) {
        // 宽屏时简介已在左栏，这里不重复渲染
        if (!winVM.isWide()) {
          this.introBlock()
        }
      } else if (this.bookDetailVM.bookInfoIndex == 2) {
        this.commentsBlock()
      } else {
        this.similarBlock()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  introBlock() {
    Column({ space: 10 }) {
      // 简介正文：给足行高与宽度，否则长段中文会贴边、行距过密
      if (this.plainDescription().length > 0) {
        Text(this.plainDescription())
          .fontSize(14)
          .lineHeight(23)
          .opacity(0.85)
          .width('100%')
      } else {
        this.emptyBlock($r('app.string.book_detail_empty_intro'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: 4 })
  }

  @Builder
  emptyBlock(text: Resource) {
    Column() {
      Text(text)
        .fontSize(13)
        .opacity(0.45)
    }
    .width('100%')
    .padding({ top: 40, bottom: 40 })
    .justifyContent(FlexAlign.Center)
  }

  /**
   * 加载失败的占位。
   *
   * 与 [emptyBlock] 的区别是多一个图标：失败是「可以再试一次」的状态，
   * 比「本来就是空的」更需要被注意到，纯文字容易被当成普通空态划过去。
   *
   * @param text 失败提示
   * @param onRetry 传了就给一个「重新加载」按钮；翻页失败不需要
   *        （用户继续滑动本来就会重试），所以是可选的
   */
  @Builder
  errorBlock(text: Resource, onRetry?: () => void) {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(32)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)

      Text(text)
        .fontSize(13)
        .opacity(0.45)
        .textAlign(TextAlign.Center)

      if (onRetry !== undefined) {
        Button($r('app.string.reload'), { type: ButtonType.Capsule })
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })
          .margin({ top: 4 })
          .onClick(() => {
            onRetry()
          })
      }
    }
    .width('100%')
    .padding({ top: 40, bottom: 40 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  commentItem(comment: BookCommentArk) {
    Row({ space: 10 }) {
      Image(comment.user.avatar)
        .alt($r('app.media.default_cover'))
        .width(36)
        .height(36)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .clip(true)

      Column({ space: 5 }) {
        Row({ space: 8 }) {
          Text(comment.user.name)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (comment.user.isAdmin) {
            Text($r('app.string.book_detail_comment_admin'))
              .fontSize(9)
              .opacity(0.5)
          }

          Text(comment.timeText())
            .fontSize(11)
            .opacity(0.4)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(comment.text)
          .fontSize(13)
          .lineHeight(20)
          .opacity(0.8)
          .width('100%')

        if (comment.likes > 0) {
          Row({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.hand_thumbsup'))
              .fontSize(11)
              .fontColor([$r("sys.color.font_secondary")])
            Text(`${comment.likes}`)
              .fontSize(11)
              .opacity(0.45)
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  commentsBlock() {
    if (this.bookDetailVM.commentsDisabled) {
      this.emptyBlock($r('app.string.book_detail_comments_disabled'))
    } else if (this.bookDetailVM.commentLoading && this.bookDetailVM.commendArray.totalCount() == 0) {
      // 列表为空且正在请求 —— 首屏加载和失败重试都走这里。
      // 不再叠加 `!commentLoadedOnce`：那个条件让重试时进不来，
      // 请求还没回来就落到下面的「暂无评论」。
      // 已有评论时由下方列表尾部的加载提示负责，不会走到这个分支。
      this.emptyBlock($r('app.string.book_detail_loading'))
    } else if (this.bookDetailVM.commentFailed && this.bookDetailVM.commendArray.totalCount() == 0) {
      // 只提示失败，不展示具体原因（原因走日志）
      this.errorBlock($r('app.string.book_detail_comments_failed'), () => {
        this.bookDetailVM.retryComments()
      })
    } else if (this.bookDetailVM.commendArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_empty_comments'))
    } else {
      Column({ space: 0 }) {
        ForEach(this.bookDetailVM.commendArray.dataArray, (comment: BookCommentArk) => {
          this.commentItem(comment)
        }, (comment: BookCommentArk) => `${comment.id}`)

        if (this.bookDetailVM.commentLoading) {
          Text($r('app.string.book_detail_loading'))
            .fontSize(12)
            .opacity(0.4)
            .width('100%')
            .padding({ top: 12, bottom: 12 })
        } else if (!this.bookDetailVM.commentHasMore) {
          Text($r('app.string.book_detail_comments_end'))
            .fontSize(11)
            .opacity(0.35)
            .width('100%')
            .padding({ top: 12, bottom: 12 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  similarBlock() {
    if (this.bookDetailVM.similarLoading && this.bookDetailVM.similarArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_loading'))
    } else if (this.bookDetailVM.similarFailed && this.bookDetailVM.similarArray.totalCount() == 0) {
      this.errorBlock($r('app.string.book_detail_similar_failed'), () => {
        this.bookDetailVM.retrySimilarBooks()
      })
    } else if (this.bookDetailVM.similarArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_empty_related'))
    } else {
      if (winVM.isWide()) {
        WaterFlowLayout({
          type: "brief",
          data: this.bookDetailVM.similarArray,
          contentStartOffset: 0,
          contentEndOffset: 0,
          horizontalPadding: 8
        })
          .width('100%')
      } else {
        ListLayout({
          type: "brief",
          data: this.bookDetailVM.similarArray,
          contentStartOffset: 0,
          contentEndOffset: 0,
          horizontalPadding: 0
        })
          .width('100%')
      }
    }
  }

  @Builder
  downloadFormatsMenu() {
    Menu() {
      MenuItem({
        content: this.extensionText(),
        labelInfo: this.sizeText()
      }).onClick(async () => {
        await this.downloadMainBook()
      })

      // 格式列表还在请求中：给出明确的加载提示，避免菜单看起来是空的
      if (this.bookDetailVM.formatsLoading) {
        MenuItem({
          content: $r('app.string.book_detail_formats_loading'),
          labelInfo: this.bookDetailVM.formatsLoadedOnce ? $r('app.string.book_detail_formats_refreshing') : ''
        })
          .enabled(false)
      } else if (this.bookDetailVM.formatsFailed) {
        MenuItem({
          content: $r('app.string.book_detail_formats_retry')
        }).onClick(() => {
          this.bookDetailVM.loadDownloadFormats()
        })
      }

      ForEach(this.bookDetailVM.downloadFormats, (item: BookFormatArk) => {
        MenuItem({
          content: item.extension,
          labelInfo: item.sizeText
        }).onClick(() => {
          this.downloadOtherFormat(item)
        })
      }, (item: BookFormatArk) => `${item.id}-${item.hash}`)
    }
  }

  @Builder
  navigationMenus() {
    // 与 build() 里同一个判断取反：骨架撤掉、且详情确实拿到了才显示按钮。
    // 失败时 `detailLoadedOnce` 也是 true，但数据是空的，收藏/下载点了没意义。
    if (!(this.bookDetailVM.detailLoading && !this.bookDetailVM.detailLoadedOnce) &&
      !this.bookDetailVM.detailFailed) {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          // 已收藏显示实心粉红心，未收藏显示空心灰心
          SymbolGlyph(this.bookDetailVM.saved ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
            .fontSize(24)
            .fontColor([this.bookDetailVM.saved ? $r('app.color.bilibili_pink') : $r('sys.color.font_secondary')])
        }
        .onClick(() => {
          this.bookDetailVM.toggleSaved()
        })
        .size({ width: 40, height: 40 })
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          interactive: true,
          lightEffect: { color: undefined },
        }))
        .useEffect(true)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.download'))
            .fontSize(24)
            .fontColor([$r('sys.color.font_secondary')])
        }
        .bindMenu(this.downloadFormatsMenu())
        .onClick(() => {
          // 展开菜单时才去拉格式列表，避免进详情页就多打一个接口
          this.bookDetailVM.ensureDownloadFormats()
        })
        .size({ width: 40, height: 40 })
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          interactive: true,
          lightEffect: { color: undefined },
        }))
        .useEffect(true)

      }.justifyContent(FlexAlign.Center)
      .margin({ right: 16 })
      .height(56)
    }
  }


  build() {
    NavDestination() {
      // 详情还没回来时显示骨架屏；加载完（成功或失败）再切换真实布局
      if (this.bookDetailVM.detailLoading && !this.bookDetailVM.detailLoadedOnce) {
        BookDetailSkeleton()
          .width('100%')
          .height('100%')
      } else if (this.bookDetailVM.detailFailed) {
        // 详情没拿到：bookInfo 里只有一个 id，渲染真实布局会是一整屏空字段。
        // 评论与相关书籍依赖详情里的 hash，这里也不显示页签。
        Column() {
          this.errorBlock($r('app.string.book_detail_failed'), () => {
            this.bookDetailVM.retryDetail()
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else if (winVM.isWide()) {
        // 宽屏：左侧封面 + 简介（自身可滚动），右侧页签固定在顶、只有内容滚动
        Row({ space: 12 }) {
          this.wideInfoBlock()

          Row() {
            Column({ space: 10 }) {
              // 页签固定在顶部，不随内容滚动
              Row() {
                this.segTabs()
              }.padding({ left: 16, right: 16 })

              if (this.bookDetailVM.bookInfoIndex == 3) {
                // 相关书籍：WaterFlowLayout 自带 List，再套 Scroll 会双层滚动导致内容被截断
                Row() {
                  this.similarBlock()
                }
                .layoutWeight(1)
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .padding({ left: 16, right: 16, bottom: 16 })
              } else {
                Scroll() {
                  this.tabContent()
                }
                .layoutWeight(1)
                .width('100%')
                .align(Alignment.Top)
                .scrollBar(BarState.Auto)
                .edgeEffect(EdgeEffect.Spring)
                // 滚到底继续翻页；loadComments 内部已做防重入，重复触发是安全的
                .onReachEnd(() => {
                  if (this.bookDetailVM.bookInfoIndex == 2) {
                    this.bookDetailVM.loadComments()
                  }
                })
                // padding 挂在 Scroll 上，滚动条贴着内容区走
                .padding({ left: 16, right: 16, bottom: 16 })
              }
            }
            .layoutWeight(1)
            .height('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 16 })
            .borderRadius(20)
            .backgroundColor($r("sys.color.comp_background_list_card"))
            .clip(true)
          }
          .layoutWeight(1)
          .height('100%')
          // 卡片与窗口右边缘的间距
          .padding({ right: 16 })
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, bottom: 16 })
      } else {
        List({ space: 12 }) {
          ListItem() {
            this.headerBlock()
          }

          ListItem() {
            Column({ space: 10 }) {
              this.segTabs()
              this.tabContent()
            }
            .padding(16)
            .width('100%')
            .borderRadius(20)
            .backgroundColor($r("sys.color.comp_background_list_card"))
            .clip(true)
          }
        }
        .height('100%')
        .width('100%')
        .padding({ left: 16, right: 16 })
        .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        // 滚到底继续翻页；loadComments 内部已做防重入，重复触发是安全的
        .onReachEnd(() => {
          if (this.bookDetailVM.bookInfoIndex == 2) {
            this.bookDetailVM.loadComments()
          }
        })
      }
    }
    .title(this.text(this.bookDetailVM.bookInfo.title), {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD,
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .backgroundColor($r("sys.color.comp_background_gray"))
    .menus(this.navigationMenus())
    .onAreaChange((_, __) => {
      this.bookDetailVM.setWide(winVM.isWide())
    })
    .onReady((navCtx) => {
      let param = navCtx.pathInfo.param as BookInfoParam
      let coverUrl = ''
      if (param.type == 'detail') {
        const detail = param.data as BookInfoArk
        coverUrl = this.text(detail.cover)
        this.bookDetailVM.applyDetail(detail)
      } else {
        const brief = param.data as BookInfoBriefArk
        coverUrl = this.text(brief.cover)
        this.bookDetailVM.loadDetail(brief)
      }
      // 进入页面就提前缓存封面，不等详情接口返回，尽量缩短触发分享时的等待
      if (coverUrl.length > 0 && bookShare.cachedCover(coverUrl).length === 0) {
        bookShare.cacheCover(coverUrl).catch(() => {
          // 预热失败由后续注册/分享流程重试
        })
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
