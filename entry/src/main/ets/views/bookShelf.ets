import { bundleManager, Want, wantConstant } from "@kit.AbilityKit"
import { fileIo, fileUri } from "@kit.CoreFileKit"
import { LinderLog } from "libohos_app_cangjie_entry.applog.so"
import { ShelfBook } from "../models/ShelfBook"
import { XContext } from "../tools/XContext"
import { XPreferencesManager } from "../tools/XPreferences"
import { DownloadModel, downloadVM } from "../viewmodels/download"
import { winVM } from "../viewmodels/window"
import { SegmentButtonV2Items, TabSegmentButtonV2, uiMaterial } from "@kit.ArkUI"
import { XAnimation } from "../tools/AnimationManager"
import { WaterFlowLayout } from "../components/WaterFlowLayout"
import { ListLayout } from "../components/ListLayout"
import { WaterFlowBookCard } from "../components/BookCard"
import { LayoutSwitchButton } from "../components/LayoutSwitchButton"
import { SwipeDeleteAction } from "../components/SwipeDeleteAction"
import { LayoutType } from "../models/HomeTypes"
import { bookShelfVM } from "../viewmodels/bookshelf"
import { BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { indexVM } from "../viewmodels"
import { ReaderParam } from "./reader"
import { productViewManager } from "@kit.AppGalleryKit"

/** 书架认得的电子书后缀。 */
const BOOK_SUFFIX: string[] = ['epub', 'pdf', 'mobi', 'azw3', 'azw', 'fb2', 'txt', 'djvu',
  'cbz', 'cbr', 'rtf', 'lit', 'pdb', 'chm', 'html', 'htm']

const log = new LinderLog("BookShelf")

/**
 * 书架：扫下载目录里的实际文件，而不是只信下载记录。
 *
 * 只看数据库的话，用户手动删了文件、或者把书挪走了，卡片还会赖在书架上；
 * 反过来只看目录的话，又拿不到封面和作者。所以两边结合：
 * 目录决定「有哪些书」，下载记录只负责补封面 / 作者 / 正确书名。
 */
@ComponentV2
export struct BookShelf {
  /** Index 切到书架页签时递增，用于强制重扫本地文件 */
  @Param refreshTick: number = 0
  @Local books: ShelfBook[] = []

  /** 本地列表的列数：与 ListLayout 一致，按可用宽度动态计算。 */
  @Local localListLanes: number = 1

  /** 本地瀑布流的列数：与 WaterFlowLayout 一致，按可用宽度动态计算。 */
  @Local localWaterFlowLanes: number = 1

  /** 最近一次扫描的目录。 */
  @Local scannedDir: string = ''

  /** 扫不到书时的原因，显示在空态里方便排查。 */
  @Local diagnostic: string = ''

  downloadPageSegItem: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.bookshelf_tab_local') }, // 本地
    { text: $r('app.string.bookshelf_tab_account') },// 账户收藏
  ]);

  aboutToAppear(): void {
    this.refresh()
  }

  @Monitor('refreshTick')
  onRefreshTick(): void {
    this.refresh()
  }

  /** 后缀是否是可展示的电子书。 */
  private isBookFile(name: string): boolean {
    const dot = name.lastIndexOf('.')
    if (dot < 0 || dot == name.length - 1) {
      return false
    }
    const suffix = name.substring(dot + 1).toLowerCase()
    return BOOK_SUFFIX.includes(suffix)
  }

  /** 去掉后缀、以及下载站加在末尾的 `(Z-Library)`，剩下的当书名。 */
  private nameWithoutSuffix(name: string): string {
    const dot = name.lastIndexOf('.')
    let result = dot < 0 ? name : name.substring(0, dot)
    const suffixIndex = result.toLowerCase().lastIndexOf('(z-library)')
    if (suffixIndex > 0) {
      result = result.substring(0, suffixIndex).trim()
    }
    return result
  }

  /** 从完整路径里取文件名。 */
  private fileNameOf(path: string): string {
    const slash = path.lastIndexOf('/')
    return slash < 0 ? path : path.substring(slash + 1)
  }

  /**
   * 归一化后再比名字。
   *
   * 下载器会把标题里的 `:`、`_`、`()` 这类字符处理掉，所以文件名和库里
   * 存的标题基本不可能逐字相等——统一去掉括号、冒号、下划线、横线、
   * 点号、空格再比，才能对上。
   */
  private normalizeName(text: string): string {
    let result = text.toLowerCase()
    const drop: string[] = ['(', ')', '[', ']', ':', '_', '-', '.', ' ', '\u3000']
    for (const ch of drop) {
      result = result.split(ch).join('')
    }
    return result
  }

  /** 切成小写单词，标点当分隔符；单字符的碎片（如 `a`）丢掉，避免噪音。 */
  private tokenize(text: string): string[] {
    let cleaned = text.toLowerCase()
    const separators: string[] = ['(', ')', '[', ']', ':', '_', '-', '.', ',', '/', '|', '&',
      '，', '。', '：', '（', '）', '、', '\u3000', ' ']
    for (const ch of separators) {
      cleaned = cleaned.split(ch).join(' ')
    }
    const words: string[] = []
    for (const part of cleaned.split(' ')) {
      if (part.length > 1) {
        words.push(part)
      }
    }
    return words
  }

  /**
   * 给一个本地文件找对应的下载记录。
   *
   * 按可靠度从高到低逐层退：
   * 1. 落盘路径完全一致；
   * 2. 文件名里带这本书的 hash；
   * 3. 归一化后互相包含（文件名可能带 `(Z-Library)`、标点被替换）；
   * 4. 词命中：书名超过一半的单词出现在文件名里。
   *
   * 只做 1、3 两层的话，标题被截断、词序变了、或者中间夹了年份之类的
   * 都会漏，所以补了 4。
   */
  private findRecord(path: string, fileName: string): DownloadModel | undefined {
    const list = downloadVM.localEntries
    const target = this.normalizeName(fileName)
    const fileWords = this.tokenize(fileName)

    // 1. 路径精确
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      if (model.filePath.length > 0 && model.filePath === path) {
        return model
      }
    }

    // 2. hash
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      const hash = model.bookInfo.hash
      if (hash.length >= 8 && fileName.toLowerCase().includes(hash.toLowerCase())) {
        return model
      }
    }

    // 3. 归一化互含
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      const title = this.normalizeName(model.bookInfo.title)
      if (title.length == 0) {
        continue
      }
      if (target.includes(title) || title.includes(target)) {
        return model
      }
    }

    // 4. 词命中：书名过半的词出现在文件名里
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      const titleWords = this.tokenize(model.bookInfo.title)
      if (titleWords.length == 0) {
        continue
      }
      let hit = 0
      for (const word of titleWords) {
        if (fileWords.includes(word)) {
          hit++
        }
      }
      if (hit >= 2 && hit * 2 >= titleWords.length) {
        return model
      }
    }
    return undefined
  }

  /** 扫下载目录，重建书架；扫不到书时把原因留在页面上。 */
  private async refresh(): Promise<void> {
    let dir = ''
    try {
      dir = await XContext.getDownloadFolderPath()
    } catch (error) {
      this.books = []
      this.diagnostic = XContext.getStringFromResource($r('app.string.bookshelf_diag_no_dir'), `${error}`)
      return
    }
    this.scannedDir = dir

    let names: string[] = []
    try {
      names = fileIo.listFileSync(dir)
    } catch (error) {
      this.books = []
      this.diagnostic = XContext.getStringFromResource($r('app.string.bookshelf_diag_read_fail'), dir, `${error}`)
      return
    }

    this.books = this.pickBooks(dir, names)
    this.diagnostic = this.books.length > 0 ? '' :
      XContext.getStringFromResource($r('app.string.bookshelf_diag_empty'), dir, names.length)
  }

  /** 文件是否仍然存在（应用外被删除 / 移动时返回 false）。 */
  private fileExists(path: string): boolean {
    try {
      return fileIo.accessSync(path)
    } catch (error) {
      return false
    }
  }

  /**
   * 操作前检查目标文件是否还存在。
   * 发现文件不存在时不继续操作，提示并整表重新扫描本地目录。
   */
  private refreshIfMissing(path: string): boolean {
    if (this.fileExists(path)) {
      return false
    }
    XContext.toast($r('app.string.bookshelf_file_missing_refresh'))
    this.refresh()
    return true
  }

  /** 从目录列表里挑出电子书，并用下载记录补元数据。 */
  private pickBooks(dir: string, names: string[]): ShelfBook[] {
    const result: ShelfBook[] = []
    for (const name of names) {
      if (!this.isBookFile(name)) {
        continue
      }
      const path = dir.endsWith('/') ? dir + name : dir + '/' + name
      const record = this.findRecord(path, name)
      if (record === undefined) {
        // 记下来方便对：哪个文件没匹配上、库里前几条标题长什么样
        const titles: string[] = []
        const total = downloadVM.localEntries.totalCount()
        for (let i = 0; i < Math.min(5, total); i++) {
          titles.push(downloadVM.localEntries.getData(i).bookInfo.title)
        }
        log.warn(`未匹配到下载记录: ${name} | 候选 ${total} 条: ${titles.join(' / ')}`)
      }
      const book: ShelfBook = {
        path: path,
        title: record !== undefined && record.bookInfo.title.length > 0
          ? record.bookInfo.title : this.nameWithoutSuffix(name),
        author: record !== undefined ? record.bookInfo.author : '',
        cover: record !== undefined ? record.bookInfo.cover : undefined
      }
      result.push(book)
    }
    return result
  }

  /**
   * 用第三方应用打开本地文件。
   *
   * 传 `bundleName` 就指定应用，不传则交给系统选。
   * 带上读写授权，否则对方拿到 URI 也读不了。
   */
  private openWith(book: ShelfBook, bundleName?: string): void {
    // 文件可能已在系统文件管理等应用外被删除，先检查再打开
    if (this.refreshIfMissing(book.path)) {
      return
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      uri: fileUri.getUriFromPath(book.path),
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION |
        wantConstant.Flags.FLAG_AUTH_WRITE_URI_PERMISSION
    }
    if (bundleName !== undefined) {
      want.bundleName = bundleName
    }
    XContext.getAbilityContext().startAbility(want).catch(() => {
      XContext.toast($r('app.string.bookshelf_no_app'))
    })
  }

  /** 点击本地书架里的书：进入应用内的原生阅读页。 */
  private openReader(book: ShelfBook): void {
    // 文件可能已在系统文件管理等应用外被删除，先检查再进入阅读页
    if (this.refreshIfMissing(book.path)) {
      return
    }
    const param: ReaderParam = {
      path: book.path,
      title: book.title,
      author: book.author
    }
    indexVM.pathStack.pushPathByName('Reader', param)
  }

  /**
   * 删除本地书籍文件：确认后只从本机移除文件并重新扫描书架。
   * 本地下载数据库记录保留（下载页的历史记录不随书架删除而清掉）。
   */
  private deleteBook(book: ShelfBook): void {
    if (this.refreshIfMissing(book.path)) {
      return
    }
    XContext.openTextDialog({
      title: $r('app.string.delete'),
      message: XContext.getStringFromResource($r('app.string.bookshelf_delete_message'), book.title),
      primaryButton: {
        value: $r('app.string.common_cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: $r('sys.color.warning'),
        action: () => {
          // 弹窗确认期间文件也可能被外部删掉，再检查一次
          if (this.refreshIfMissing(book.path)) {
            return
          }
          try {
            fileIo.unlinkSync(book.path)
          } catch (error) {
          }
          this.refresh()
        }
      }
    })
  }

  /** 长按 / 右键菜单。 */
  @Builder
  bookMenu(book: ShelfBook) {
    Menu() {
      MenuItem({ content: $r('app.string.bookshelf_menu_open') })
        .onClick(() => {
          this.openWith(book)
        })

      MenuItem({ content: $r('app.string.bookshelf_menu_open_gewu') })
        .onClick(() => {
          this.openWith(book, 'com.hm.ultimate.reader')
        })

      MenuItem({ content: $r('app.string.bookshelf_menu_open_huawei') })
        .onClick(() => {
          this.openWith(book, 'com.huawei.hmsapp.books')
        })

      MenuItem({ content: $r('app.string.delete') })
        .contentFontColor($r('sys.color.warning'))
        .onClick(() => {
          this.deleteBook(book)
        })
    }
  }

  /** 左滑露出的删除圆按钮：与长按菜单里的删除走同一份确认与清理逻辑。 */
  @Builder
  bookSwipeDelete(book: ShelfBook) {
    SwipeDeleteAction({
      onDelete: () => {
        this.deleteBook(book)
      }
    })
  }

  /** 列表行：封面 + 书名 / 作者 / 文件名。 */
  @Builder
  bookRow(book: ShelfBook) {
    Row({ space: 12 }) {
      Image(book.cover ?? $r('app.media.default_cover'))
        .alt($r('app.media.default_cover'))
        .width(48)
        .aspectRatio(2 / 3)
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .borderRadius(8)
        .clip(true)

      Column({ space: 6 }) {
        Text(book.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(book.author)
          .fontSize(12)
          .opacity(0.55)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(this.fileNameOf(book.path))
          .fontSize(11)
          .opacity(0.35)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .onClick(() => {
      //this.openReader(book)
    })
  }

  @Builder
  emptyBlock() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.book'))
        .fontSize(32)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)

      Text($r('app.string.bookshelf_empty'))
        .fontSize(14)
        .opacity(0.5)

      if (this.diagnostic.length > 0) {
        Text(this.diagnostic)
          .fontSize(11)
          .opacity(0.35)
          .textAlign(TextAlign.Center)
          .padding({ left: 32, right: 32 })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 打开账户收藏里的书：直接带上完整信息进详情 */
  /** 首屏失败：整页重试 */
  @Builder
  savedRetry() {
    Column({ space: 12 }) {
      Text($r('app.string.bookshelf_saved_failed'))
        .fontSize(14)
        .opacity(0.5)

      Button($r('app.string.reload'))
        .fontSize(13)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .fontColor($r('sys.color.font'))
        .onClick(() => {
          bookShelfVM.reloadSaved()
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 账户收藏为空 */
  @Builder
  savedEmpty() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.book'))
        .fontSize(32)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)

      Text($r('app.string.bookshelf_saved_empty'))
        .fontSize(14)
        .opacity(0.5)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 账户收藏按当前布局渲染：列表流用 ListLayout，瀑布流用 WaterFlowLayout */
  @Builder
  savedLayout(needSkeleton: boolean) {
    if (bookShelfVM.layoutType == LayoutType.List) {
      ListLayout({
        data: bookShelfVM.savedBooks,
        type: 'detail',
        needSkeleton: needSkeleton,
        onReachEnd: () => {
          bookShelfVM.loadMoreSaved()
        }
      })
        .width('100%')
        .height('100%')
    } else {
      WaterFlowLayout({
        data: bookShelfVM.savedBooks,
        type: 'detail',
        needSkeleton: needSkeleton,
        onReachEnd: () => {
          bookShelfVM.loadMoreSaved()
        }
      })
        .width('100%')
        .height('100%')
    }
  }

  /** 账户收藏页签内容 */
  @Builder
  savedContent() {
    if (bookShelfVM.savedLoading && !bookShelfVM.savedLoadedOnce) {
      this.savedLayout(true)
    } else if (bookShelfVM.savedFailed) {
      this.savedRetry()
    } else if (bookShelfVM.savedBooks.totalCount() == 0) {
      this.savedEmpty()
    } else {
      Stack({ alignContent: Alignment.Bottom }) {
        this.savedLayout(false)

        if (bookShelfVM.savedLoadMoreFailed) {
          this.savedStatusBar($r('app.string.bookshelf_saved_load_more_failed'), true)
        } else if (bookShelfVM.savedLoading) {
          this.savedStatusBar($r('app.string.bookshelf_saved_loading'), false)
        }
      }
      .width('100%')
      .height('100%')
    }
  }

  /** 把本地书归一成卡片数据，直接复用首页同款 WaterFlowBookCard */
  private toBrief(book: ShelfBook): BookInfoBriefArk {
    const brief = new BookInfoBriefArk()
    brief.id = 0
    brief.title = book.title
    brief.author = book.author
    brief.cover = typeof book.cover === 'string' ? book.cover : ''
    return brief
  }

  /** 本地书的瀑布流 */
  @Builder
  localWaterFlow() {
    List({ space: 10 }) {
      ForEach(this.books, (book: ShelfBook) => {
        ListItem() {
          WaterFlowBookCard({
            bookInfo: this.toBrief(book)
          })
        }
        .bindContextMenu(this.bookMenu(book), ResponseType.RightClick)
        .bindContextMenu(this.bookMenu(book), ResponseType.LongPress)
        .swipeAction({
          end: {
            builder: () => {
              this.bookSwipeDelete(book)
            },
            // 0 表示不启用长距离自动删除区，删除只由用户点击圆按钮触发
            actionAreaDistance: 0
          }
        })
        .onClick(() => {
          //this.openReader(book)
        })
      }, (book: ShelfBook) => book.path)
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height('100%')
    .lanes(Math.max(2, this.localWaterFlowLanes), 10)
    .padding({ left: 16, right: 16 })
    .contentStartOffset(Math.max(winVM.topRectHeight, 16) + 64)
    .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)
    .onAreaChange((_, newSize) => {
      // 与 WaterFlowLayout 相同：每列至少 240vp，宽屏自动增加列数
      const lanes = Math.max(Math.ceil(new Number(newSize.width).valueOf() / 240), 2)
      if (lanes !== this.localWaterFlowLanes) {
        XAnimation.runWithAnimation(() => {
          this.localWaterFlowLanes = lanes
        })
      }
    })
  }

  /** 列表底部的状态条（加载中 / 重试 / 到底） */
  @Builder
  savedStatusBar(text: ResourceStr, canRetry: boolean) {
    Text(text)
      .fontSize(12)
      .fontColor($r('sys.color.font_secondary'))
      .padding({
        left: 16,
        right: 16,
        top: 8,
        bottom: 8
      })
      .borderRadius(16)
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .margin({ bottom: Math.max(winVM.bottomRectHeight, 16) + 72 })
      .onClick(() => {
        if (canRetry) {
          bookShelfVM.retrySaved()
        }
      })
  }

  /** 本地书的列表流 */
  @Builder
  localList() {
    List({ space: 10 }) {
      ForEach(this.books, (book: ShelfBook) => {
        ListItem() {
          this.bookRow(book)
        }
        // 多列时同一行卡片需要等高，避免高矮参差
        .height(120)
        .bindContextMenu(this.bookMenu(book), ResponseType.RightClick)
        .bindContextMenu(this.bookMenu(book), ResponseType.LongPress)
        .swipeAction({
          end: {
            builder: () => {
              this.bookSwipeDelete(book)
            },
            // 0 表示不启用长距离自动删除区，删除只由用户点击圆按钮触发
            actionAreaDistance: 0
          }
        })
      }, (book: ShelfBook) => book.path)
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height('100%')
    .lanes(Math.max(1, this.localListLanes), 10)
    .padding({ left: 16, right: 16 })
    .contentStartOffset(Math.max(winVM.topRectHeight, 16) + 64)
    .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)
    .onAreaChange((_, newSize) => {
      // 与 ListLayout 相同：每列至少 380vp，宽屏从单列自动扩成多列
      const lanes = Math.max(Math.ceil(new Number(newSize.width).valueOf() / 380), 1)
      if (lanes !== this.localListLanes) {
        XAnimation.runWithAnimation(() => {
          this.localListLanes = lanes
        })
      }
    })
  }

  /** 本地书页签内容：按布局在列表流 / 瀑布流之间切换 */
  @Builder
  localContent() {
    if (this.books.length == 0) {
      this.emptyBlock()
    } else if (bookShelfVM.layoutType == LayoutType.List) {
      this.localList()
    } else {
      this.localWaterFlow()
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {

      Row({ space: 8 }) {
        LayoutSwitchButton({
          layoutType: bookShelfVM.layoutType,
          onLayoutChange: (type: LayoutType) => {
            bookShelfVM.layoutType = type
            XPreferencesManager.putPreferencesValue("SelineRead", "ShelfLayoutType", type)
          }
        })
        TabSegmentButtonV2({
          items: this.downloadPageSegItem,
          // selectedIndex 是双向绑定，必须传变量
          selectedIndex: bookShelfVM.segIndex!!,
          enableStateAnimation: true
        }).layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.gewu'))

        }
        .clip(true)
        .size({ width: 40, height: 40 })
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          interactive: true,
          lightEffect: { color: undefined },
        }))
        .useEffect(true)
        .onClick(async () => {
          let link =
            `gewureader://open/v1/link-directory?dirUri=${encodeURIComponent(await XContext.getDownloadFolderURI())}&sourceApp=${"SelineRead"}&sourceId=${"seline.book.read"}&groupName=${"SelineRead"}&mode=bind_or_sync`
          if (!bundleManager.canOpenLink(link)) {
            productViewManager.loadProduct(XContext.getAbilityContext(), {
              parameters: { bundleName: 'com.hm.ultimate.reader' }
            })
          } else {
            XContext.startAbility({
              uri: link
            })
          }
        })

      }
      .justifyContent(FlexAlign.End)
      .width('100%')
      .padding({ top: Math.max(winVM.topRectHeight, 16), left: 16, right: 16 })
      .transition(XAnimation.getAnimation('up'))
      .zIndex(2)

      Column() {
        if (bookShelfVM.segIndex == 0) {
          this.localContent()
        } else {
          this.savedContent()
        }
      }
      .size({ width: "100%", height: '100%' })
    }.backgroundColor($r('sys.color.comp_background_gray'))
    .size({ width: "100%", height: '100%' })
  }
}
