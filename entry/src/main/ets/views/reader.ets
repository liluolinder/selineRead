import { common } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { fileIo } from '@kit.CoreFileKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { display } from '@kit.ArkUI'
import { bookParser, ReadPageComponent, readerCore } from '@kit.ReaderKit'
import { PdfView, pdfService, pdfViewManager } from '@kit.PDFKit'
import { XContext } from '../tools/XContext'
import { winVM } from '../viewmodels/window'
import { indexVM } from '../viewmodels'

const TAG = 'SelineReader'
const DOMAIN = 0xE1E0

/** 从本地书架进入阅读页时携带的参数。 */
export interface ReaderParam {
  path: string
  title?: string
  author?: string
}

/** 阅读页里统一的目录条目：ReadKit 用 spineIndex/domPos，PDF Kit 用 pageIndex。 */
interface TocEntry {
  id: number
  title: string
  level: number
  kind: string
  spineIndex: number
  domPos: string
  pageIndex: number
}

@Builder
function ReaderBuilder() {
  Reader()
}

/**
 * 本地书籍阅读页。
 *
 * - EPUB / TXT：Reader Kit（bookParser 解析 + ReadPageComponent 原生排版）
 * - PDF：PDF Kit（PdfView 渲染 + Bookmark 书签目录）
 *
 * 文件先复制到应用沙箱，再交给系统 Kit 打开；两者都只接受当前 HAP 沙箱路径。
 */
@ComponentV2
export struct Reader {
  @Local title: string = ''
  @Local author: string = ''
  @Local ext: string = ''
  /** loading / readkit / pdf / unsupported / error */
  @Local viewState: string = 'loading'
  @Local loading: boolean = true
  @Local loadingHint: string = '正在准备书籍…'
  @Local errorMessage: string = ''
  @Local toc: TocEntry[] = []
  @Local tocLoading: boolean = false
  @Local showToc: boolean = false
  @Local selectedTocId: number = -1
  @Local pdfPage: number = 0
  @Local pdfPageCount: number = 0
  @Local readKitStarted: boolean = false
  /** ReadPageComponent 的实际排版宽度（vp）；宽屏上限制阅读栏宽度，避免正文行过长和横向拉伸。 */
  @Local readerColumnWidth: number = 0

  private sourcePath: string = ''
  private sandboxPath: string = ''
  private prepared: boolean = false
  private released: boolean = false

  private readerController: readerCore.ReaderComponentController = new readerCore.ReaderComponentController()
  private readKitHandler: bookParser.BookParserHandler | undefined = undefined
  private spineCount: number = 0
  private currentSpineIndex: number = 0
  private coreReady: boolean = false
  private readingStarted: boolean = false
  private startInFlight: boolean = false
  private readViewWidth: number = 0
  private readViewHeight: number = 0
  private pendingSpineIndex: number = 0
  private pendingDomPos: string = ''
  private hasPendingJump: boolean = false

  private pdfController: pdfViewManager.PdfController = new pdfViewManager.PdfController()
  private pdfLoadRequested: boolean = false
  private pdfPageListenerRegistered: boolean = false
  private pdfOutlineLoaded: boolean = false
  private tocTemp: TocEntry[] = []
  private pdfTocLoadingFlag: boolean = false

  aboutToAppear(): void {
    hilog.info(DOMAIN, TAG, 'reader appear')
  }

  aboutToDisappear(): void {
    this.releaseReader()
  }

  private releaseReader(): void {
    if (this.released) {
      return
    }
    this.released = true
    try {
      if (this.readingStarted || this.coreReady) {
        this.readerController.off('pageShow')
        this.readerController.off('resourceRequest')
        this.readerController.releaseBook()
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'release readkit failed: %{public}s', `${error}`)
    }
    try {
      if (this.pdfLoadRequested) {
        this.pdfController.releaseDocument()
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'release pdf failed: %{public}s', `${error}`)
    }
  }

  private goBack(): void {
    indexVM.pathStack.pop()
  }

  private extOf(path: string): string {
    const slash = path.lastIndexOf('/')
    const name = slash < 0 ? path : path.substring(slash + 1)
    const dot = name.lastIndexOf('.')
    if (dot < 0 || dot == name.length - 1) {
      return ''
    }
    return name.substring(dot + 1).toLowerCase()
  }

  private baseNameOf(path: string): string {
    const slash = path.lastIndexOf('/')
    const name = slash < 0 ? path : path.substring(slash + 1)
    const dot = name.lastIndexOf('.')
    let result = dot <= 0 ? name : name.substring(0, dot)
    const suffixIndex = result.toLowerCase().lastIndexOf('(z-library)')
    if (suffixIndex > 0) {
      result = result.substring(0, suffixIndex).trim()
    }
    return result
  }

  private extensionLabel(): string {
    if (this.ext.length == 0) {
      return ''
    }
    return this.ext.toUpperCase()
  }

  private shortError(error: Object): string {
    const biz = error as BusinessError
    if (biz !== undefined && biz !== null && biz.message !== undefined && biz.message !== null &&
      `${biz.message}`.length > 0) {
      return `${biz.message}`
    }
    return `${error}`
  }

  private fail(message: string): void {
    hilog.error(DOMAIN, TAG, 'reader failed: %{public}s', message)
    this.errorMessage = message
    this.loading = false
    this.viewState = 'error'
  }

  private async copyToSandbox(source: string, ext: string): Promise<string> {
    if (!fileIo.accessSync(source)) {
      throw new Error('文件不存在或已被移动')
    }
    const dir = XContext.getFilesDir() + '/reader_cache'
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true)
    }
    let hash = 5381
    for (let i = 0; i < source.length; i++) {
      hash = ((Math.imul(hash, 33) ^ source.charCodeAt(i)) >>> 0)
    }
    const dest = `${dir}/book_${hash.toString(16)}.${ext}`
    const srcStat = fileIo.statSync(source)
    if (fileIo.accessSync(dest)) {
      try {
        const destStat = fileIo.statSync(dest)
        if (destStat.size === srcStat.size && destStat.size > 0) {
          hilog.info(DOMAIN, TAG, 'sandbox cache hit, size=%{public}d', destStat.size)
          return dest
        }
      } catch (error) {
        // 缓存文件读不到就当未命中，下面重新复制
      }
    }
    hilog.info(DOMAIN, TAG, 'copy to sandbox, bytes=%{public}d', srcStat.size)
    await fileIo.copyFile(source, dest, 0)
    return dest
  }

  private async prepareBook(param: ReaderParam): Promise<void> {
    this.ext = this.extOf(param.path)
    hilog.info(DOMAIN, TAG, 'open local book, ext=%{public}s', this.ext)
    if (this.ext !== 'pdf' && this.ext !== 'epub' && this.ext !== 'txt') {
      this.viewState = 'unsupported'
      this.loading = false
      return
    }
    try {
      this.loadingHint = '正在准备本地书籍…'
      this.sandboxPath = await this.copyToSandbox(param.path, this.ext)
      if (this.released) {
        return
      }
      if (this.ext === 'pdf') {
        this.viewState = 'pdf'
        this.loadingHint = '正在载入 PDF…'
        this.pdfTocLoadingFlag = true
        return
      }
      this.loadingHint = this.ext === 'txt' ? '正在解析 TXT…' : '正在解析 EPUB…'
      const handler = await bookParser.getDefaultHandler(this.sandboxPath)
      if (this.released) {
        return
      }
      this.readKitHandler = handler
      let bookTitle = ''
      try {
        const info = handler.getBookInfo()
        if (info !== undefined && info !== null) {
          bookTitle = `${info.bookTitle ?? ''}`.trim()
          if (this.author.length == 0) {
            const creator = `${info.bookCreator ?? ''}`.trim()
            if (creator.length > 0) {
              this.author = creator
            }
          }
        }
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'getBookInfo failed: %{public}s', `${error}`)
      }
      if (this.title.length == 0 && bookTitle.length > 0) {
        this.title = bookTitle
      }
      let catalogs: bookParser.CatalogItem[] = []
      let spines: bookParser.SpineItem[] = []
      try {
        catalogs = handler.getCatalogList() ?? []
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'getCatalogList failed: %{public}s', `${error}`)
      }
      try {
        spines = handler.getSpineList() ?? []
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'getSpineList failed: %{public}s', `${error}`)
      }
      this.spineCount = spines.length
      this.toc = this.buildReadKitToc(handler, catalogs, spines)
      hilog.info(DOMAIN, TAG, 'readkit parsed: spine=%{public}d toc=%{public}d title=%{public}s',
        spines.length, catalogs.length, bookTitle)
      this.viewState = 'readkit'
      this.loadingHint = '正在排版页面…'
    } catch (error) {
      this.fail(`打开失败：${this.shortError(error as Object)}`)
    }
  }

  private cleanHref(href: string): string {
    let value = href.split('#')[0]
    while (value.startsWith('./')) {
      value = value.substring(2)
    }
    if (value.startsWith('/')) {
      value = value.substring(1)
    }
    return value
  }

  private resolveSpineIndex(cat: bookParser.CatalogItem, spines: bookParser.SpineItem[]): number {
    const idRef = `${cat.idRef ?? ''}`.trim()
    for (let i = 0; i < spines.length; i++) {
      const spine = spines[i]
      if (idRef.length > 0 && `${spine.idRef ?? ''}` === idRef) {
        return spine.index ?? i
      }
    }
    const target = this.cleanHref(`${cat.resourceFile ?? cat.href ?? ''}`)
    if (target.length > 0) {
      for (let i = 0; i < spines.length; i++) {
        const spine = spines[i]
        const href = this.cleanHref(`${spine.href ?? ''}`)
        if (href.length > 0 && (href === target || href.endsWith('/' + target) || target.endsWith('/' + href))) {
          return spine.index ?? i
        }
      }
      const base = target.substring(target.lastIndexOf('/') + 1)
      if (base.length > 0) {
        for (let i = 0; i < spines.length; i++) {
          const href = this.cleanHref(`${spines[i].href ?? ''}`)
          if (href === base || href.endsWith('/' + base)) {
            return spines[i].index ?? i
          }
        }
      }
    }
    return 0
  }

  private buildReadKitToc(handler: bookParser.BookParserHandler, catalogs: bookParser.CatalogItem[],
    spines: bookParser.SpineItem[]): TocEntry[] {
    const entries: TocEntry[] = []
    if (catalogs.length == 0) {
      return entries
    }
    let minLevel = 2147483647
    for (let i = 0; i < catalogs.length; i++) {
      const level = catalogs[i].catalogLevel
      if (level !== undefined && level !== null && level < minLevel) {
        minLevel = level
      }
    }
    if (minLevel == 2147483647) {
      minLevel = 0
    }
    for (let i = 0; i < catalogs.length; i++) {
      const cat = catalogs[i]
      const rawTitle = `${cat.catalogName ?? ''}`.trim()
      const title = rawTitle.length > 0 ? rawTitle : `章节 ${i + 1}`
      const rawLevel = cat.catalogLevel !== undefined && cat.catalogLevel !== null ? cat.catalogLevel : minLevel
      const level = Math.max(0, rawLevel - minLevel)
      const spineIndex = this.resolveSpineIndex(cat, spines)
      let domPos = ''
      const href = `${cat.href ?? cat.resourceFile ?? ''}`.trim()
      if (href.length > 0) {
        try {
          domPos = `${handler.getDomPosByCatalogHref(href) ?? ''}`
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'getDomPosByCatalogHref failed idx=%{public}d: %{public}s', i, `${error}`)
        }
      }
      if (i < 4) {
        hilog.info(DOMAIN, TAG,
          'toc[%{public}d] id=%{public}d level=%{public}d spine=%{public}d idRef=%{public}s href=%{public}s dom=%{public}s',
          i, cat.catalogId, level, spineIndex, idRefOf(cat), href, domPos)
      }
      entries.push({
        id: entries.length,
        title: title,
        level: Math.min(level, 8),
        kind: 'readkit',
        spineIndex: spineIndex,
        domPos: domPos,
        pageIndex: -1
      })
    }
    return entries
  }

  private readResource(path: string): ArrayBuffer {
    const handler = this.readKitHandler
    if (handler === undefined) {
      return new ArrayBuffer(0)
    }
    const tryOrder: number[] = []
    tryOrder.push(this.currentSpineIndex)
    for (let i = 0; i < this.spineCount && i < 240; i++) {
      if (i !== this.currentSpineIndex) {
        tryOrder.push(i)
      }
    }
    for (let i = 0; i < tryOrder.length; i++) {
      try {
        const data = handler.getResourceContent(tryOrder[i], path)
        if (data !== undefined && data !== null && data.byteLength > 0) {
          return data
        }
      } catch (error) {
        // 这个 spine 里没有该资源，继续尝试后面的 spine
      }
    }
    hilog.warn(DOMAIN, TAG, 'resource not found: %{public}s', path)
    return new ArrayBuffer(0)
  }

  private makeReaderSetting(): readerCore.ReaderSetting {
    const width = this.readViewWidth > 0 ? this.readViewWidth : Math.max(winVM.windowWidth - 32, 320)
    const height = this.readViewHeight > 0 ? this.readViewHeight : Math.max(winVM.windowHeight - 140, 480)
    let scaledDensity = 3
    try {
      const metrics = display.getDefaultDisplaySync()
      if (metrics.scaledDensity > 0) {
        scaledDensity = metrics.scaledDensity
      } else if (metrics.densityPixels > 0) {
        scaledDensity = metrics.densityPixels
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'read display density failed: %{public}s', `${error}`)
    }
    return {
      fontName: 'HarmonyOS Sans SC',
      fontSize: 20,
      fontWeight: 400,
      fontColor: '#2C241C',
      fontPath: '',
      lineHeight: 1.8,
      nightMode: false,
      themeColor: '#F7F1E5',
      themeBgImg: '',
      flipMode: 'horizontal',
      scaledDensity: scaledDensity,
      viewPortWidth: width,
      viewPortHeight: height
    }
  }

  /** 手机保持全宽；平板/2in1 收窄到舒适的阅读栏，并保留屏幕密度对应的字号比例。 */
  private readingColumnMaxWidth(): number {
    const screenWidth = winVM.windowWidth > 0 ? winVM.windowWidth : 1280
    return screenWidth >= 900 ? 680 : 100000
  }

  /** ReadPageComponent 初始化回调。 */
  private async onReaderComponentReady(err: BusinessError, controller: readerCore.ReaderComponentController): Promise<void> {
    if (this.released) {
      return
    }
    if (err !== undefined && err !== null) {
      this.fail(`阅读组件初始化失败：${this.shortError(err as Object)}`)
      return
    }
    hilog.info(DOMAIN, TAG, 'ReadPageComponent ready callback')
    try {
      if (controller !== undefined && controller !== null) {
        this.readerController = controller
      }
      if (this.coreReady) {
        return
      }
      await this.readerController.init(XContext.getAbilityContext() as common.UIAbilityContext)
      hilog.info(DOMAIN, TAG, 'ReadKit controller initialized')
      this.readerController.on('pageShow', (info: readerCore.PageDataInfo) => {
        this.onReadPageShow(info)
      })
      this.readerController.on('resourceRequest', (path: string): ArrayBuffer => {
        return this.readResource(path)
      })
      this.coreReady = true
      this.tryStartReadKit()
    } catch (error) {
      this.fail(`阅读组件初始化失败：${this.shortError(error as Object)}`)
    }
  }

  private onReadPageShow(info: readerCore.PageDataInfo): void {
    if (info !== undefined && info !== null) {
      hilog.info(DOMAIN, TAG, 'pageShow state=%{public}d resource=%{public}d offset=%{public}d start=%{public}s',
        info.state, info.resourceIndex, info.pageOffset, `${info.startDomPos ?? ''}`)
      if (this.loading) {
        this.loading = false
      }
    }
  }

  private tryStartReadKit(): void {
    if (this.released || this.readingStarted || this.startInFlight) {
      return
    }
    if (!this.coreReady || this.readKitHandler === undefined) {
      return
    }
    if (this.readViewWidth <= 0 || this.readViewHeight <= 0) {
      return
    }
    const handler = this.readKitHandler
    const startIndex = this.hasPendingJump ? this.pendingSpineIndex : 0
    const startDom = this.hasPendingJump ? this.pendingDomPos : ''
    this.hasPendingJump = false
    this.startInFlight = true
    try {
      this.readerController.setPageConfig(this.makeReaderSetting())
      this.readerController.registerBookParser(handler)
      this.currentSpineIndex = startIndex
      hilog.info(DOMAIN, TAG, 'startPlay spine=%{public}d dom=%{public}s viewport=%{public}sx%{public}s',
        startIndex, startDom, `${this.readViewWidth}`, `${this.readViewHeight}`)
      this.readerController.startPlay(startIndex, startDom).then(() => {
        this.startInFlight = false
        this.readingStarted = true
        this.readKitStarted = true
        this.loading = false
        hilog.info(DOMAIN, TAG, 'startPlay resolved')
      }).catch((error: BusinessError) => {
        this.startInFlight = false
        this.fail(`打开书籍失败：${this.shortError(error as Object)}`)
      })
    } catch (error) {
      this.startInFlight = false
      this.fail(`打开书籍失败：${this.shortError(error as Object)}`)
    }
  }

  // ---------------------------------------------------------------------------
  // PDF Kit
  // ---------------------------------------------------------------------------

  private async onPdfViewAppear(): Promise<void> {
    if (this.released || this.pdfLoadRequested || this.viewState !== 'pdf' || this.sandboxPath.length == 0) {
      return
    }
    this.pdfLoadRequested = true
    try {
      hilog.info(DOMAIN, TAG, 'load pdf: %{public}s', this.sandboxPath)
      const result = await this.pdfController.loadDocument(this.sandboxPath, '', 0,
        (progress: number) => {
          hilog.info(DOMAIN, TAG, 'pdf progress=%{public}d', progress)
        })
      if (this.released) {
        return
      }
      if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
        this.fail(this.pdfErrorText(result))
        return
      }
      this.pdfPageCount = this.pdfController.getPageCount()
      this.pdfPage = Math.max(0, this.pdfController.getPageIndex())
      if (!this.pdfPageListenerRegistered) {
        this.pdfPageListenerRegistered = true
        this.pdfController.registerPageChangedListener((page: number) => {
          this.onPdfPageChanged(page)
        })
      }
      this.loading = false
      hilog.info(DOMAIN, TAG, 'pdf loaded pages=%{public}d current=%{public}d', this.pdfPageCount, this.pdfPage)
      setTimeout(() => {
        this.loadPdfOutline()
      }, 60)
    } catch (error) {
      this.fail(`PDF 加载失败：${this.shortError(error as Object)}`)
    }
  }

  private pdfErrorText(result: pdfService.ParseResult): string {
    if (result === pdfService.ParseResult.PARSE_ERROR_PASSWORD) {
      return '这份 PDF 受密码保护，暂时无法打开'
    }
    if (result === pdfService.ParseResult.PARSE_ERROR_FILE) {
      return 'PDF 文件损坏或已被移动'
    }
    if (result === pdfService.ParseResult.PARSE_ERROR_FORMAT) {
      return 'PDF 文件格式不正确'
    }
    if (result === pdfService.ParseResult.PARSE_ERROR_CERT) {
      return 'PDF 证书校验失败'
    }
    return 'PDF 加载失败，请稍后重试'
  }

  private onPdfPageChanged(page: number): void {
    this.pdfPage = page
    hilog.info(DOMAIN, TAG, 'pdf page changed=%{public}d', page)
    for (let i = 0; i < this.toc.length; i++) {
      if (this.toc[i].kind === 'pdf' && this.toc[i].pageIndex === page) {
        this.selectedTocId = this.toc[i].id
        break
      }
    }
  }

  private loadPdfOutline(): void {
    if (this.released || this.pdfOutlineLoaded) {
      return
    }
    this.pdfOutlineLoaded = true
    const doc = new pdfService.PdfDocument()
    let loaded = false
    try {
      const res = doc.loadDocument(this.sandboxPath)
      if (res === pdfService.ParseResult.PARSE_SUCCESS) {
        loaded = true
        this.tocTemp = []
        const roots = doc.getRootBookmarks() ?? []
        hilog.info(DOMAIN, TAG, 'pdf outline roots=%{public}d', roots.length)
        for (let i = 0; i < roots.length; i++) {
          this.collectPdfBookmark(roots[i], 0, 0)
        }
        this.toc = this.tocTemp
        this.tocTemp = []
        hilog.info(DOMAIN, TAG, 'pdf outline entries=%{public}d', this.toc.length)
      } else {
        hilog.warn(DOMAIN, TAG, 'pdf outline load result=%{public}d', res)
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'load pdf outline failed: %{public}s', `${error}`)
    } finally {
      if (loaded) {
        try {
          doc.releaseDocument()
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'release outline doc failed: %{public}s', `${error}`)
        }
      }
      this.pdfTocLoadingFlag = false
      this.tocLoading = false
    }
  }

  private collectPdfBookmark(bookmark: pdfService.Bookmark, level: number, depth: number): void {
    if (bookmark === undefined || bookmark === null || depth > 12 || this.tocTemp.length > 3000) {
      return
    }
    let title = '未命名目录'
    let pageIndex = -1
    try {
      const info = bookmark.getBookmarkInfo()
      if (info !== undefined && info !== null) {
        const raw = `${info.title ?? ''}`.trim()
        if (raw.length > 0) {
          title = raw
        }
      }
      const dest = bookmark.getDestInfo()
      if (dest !== undefined && dest !== null) {
        pageIndex = dest.pageIndex
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'read bookmark failed: %{public}s', `${error}`)
    }
    if (pageIndex >= 0 && pageIndex < this.pdfPageCount) {
      this.tocTemp.push({
        id: this.tocTemp.length,
        title: title,
        level: Math.min(level, 8),
        kind: 'pdf',
        spineIndex: -1,
        domPos: '',
        pageIndex: pageIndex
      })
    }
    try {
      if (bookmark.hasChild()) {
        const children = bookmark.getChildren() ?? []
        for (let i = 0; i < children.length; i++) {
          this.collectPdfBookmark(children[i], level + 1, depth + 1)
        }
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'read bookmark children failed: %{public}s', `${error}`)
    }
  }

  // ---------------------------------------------------------------------------
  // 目录
  // ---------------------------------------------------------------------------

  private openToc(): void {
    if (this.viewState !== 'pdf' && this.viewState !== 'readkit') {
      return
    }
    this.showToc = true
  }

  private jumpToToc(item: TocEntry): void {
    this.selectedTocId = item.id
    this.showToc = false
    if (item.kind === 'pdf') {
      try {
        this.pdfController.goToPage(item.pageIndex)
        this.pdfPage = item.pageIndex
        hilog.info(DOMAIN, TAG, 'jump pdf toc page=%{public}d', item.pageIndex)
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'jump pdf toc failed: %{public}s', `${error}`)
        XContext.toast('目录跳转失败')
      }
      return
    }
    this.jumpReadKit(item.spineIndex, item.domPos, item.title)
  }

  private async jumpReadKit(spineIndex: number, domPos: string, title: string): Promise<void> {
    this.currentSpineIndex = spineIndex
    if (!this.readingStarted) {
      this.pendingSpineIndex = spineIndex
      this.pendingDomPos = domPos
      this.hasPendingJump = true
      return
    }
    try {
      hilog.info(DOMAIN, TAG, 'jump readkit toc spine=%{public}d dom=%{public}s title=%{public}s',
        spineIndex, domPos, title)
      await this.readerController.startPlay(spineIndex, domPos)
      hilog.info(DOMAIN, TAG, 'jump readkit done')
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'jump readkit failed: %{public}s', `${error}`)
      XContext.toast('目录跳转失败')
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @Builder
  headerBar() {
    Row({ space: 10 }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(22)
          .fontColor(['#3B3027'])
      }
      .width(42)
      .height(42)
      .backgroundColor('#F0E7D8')
      .onClick(() => {
        this.goBack()
      })

      Column({ space: 2 }) {
        Text(this.title.length > 0 ? this.title : '阅读')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2F261F')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (this.author.length > 0) {
          Text(this.author)
            .fontSize(12)
            .fontColor('#8B7B69')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.viewState === 'pdf' || this.viewState === 'readkit') {
        Text(this.extensionLabel())
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(0.8)
          .fontColor('#9A5A2C')
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .backgroundColor('#F3E3CE')
          .borderRadius(8)

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.list_bullet_square'))
            .fontSize(18)
            .fontColor(['#FFF8EB'])
          Text('目录')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFF8EB')
        }
        .height(40)
        .padding({ left: 13, right: 16 })
        .borderRadius(20)
        .backgroundColor('#3E2F23')
        .onClick(() => {
          this.openToc()
        })
      }
    }
    .width('100%')
    .height(64)
    .padding({ left: 14, right: 16 })
    .backgroundColor('#FBF7EF')
  }

  @Builder
  loadingView() {
    Column({ space: 14 }) {
      LoadingProgress()
        .width(38)
        .height(38)
        .color('#B86B35')
      Text(this.loadingHint)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#3E2F23')
      if (this.title.length > 0) {
        Text(this.title)
          .fontSize(13)
          .fontColor('#8B7B69')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 32, right: 32 })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#F7F1E5')
  }

  @Builder
  errorView() {
    Column({ space: 14 }) {
      SymbolGlyph($r('sys.symbol.book'))
        .fontSize(42)
        .fontColor(['#B8A48B'])
      Text('暂时无法打开这本书')
        .fontSize(19)
        .fontWeight(FontWeight.Medium)
        .fontColor('#3E2F23')
      Text(this.errorMessage)
        .fontSize(13.5)
        .fontColor('#8B7B69')
        .textAlign(TextAlign.Center)
        .padding({ left: 36, right: 36 })
      Button('返回书架')
        .fontSize(15)
        .fontColor('#FFF8EB')
        .backgroundColor('#3E2F23')
        .height(42)
        .padding({ left: 26, right: 26 })
        .borderRadius(21)
        .margin({ top: 6 })
        .onClick(() => {
          this.goBack()
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#F7F1E5')
  }

  @Builder
  unsupportedView() {
    Column({ space: 14 }) {
      SymbolGlyph($r('sys.symbol.doc_text'))
        .fontSize(42)
        .fontColor(['#B8A48B'])
      Text('暂不支持该格式的内置阅读')
        .fontSize(19)
        .fontWeight(FontWeight.Medium)
        .fontColor('#3E2F23')
      Text('当前支持 EPUB、TXT 与 PDF。其他格式可以返回书架，长按书籍选择用其他阅读应用打开。')
        .fontSize(13.5)
        .lineHeight(21)
        .fontColor('#8B7B69')
        .textAlign(TextAlign.Center)
        .padding({ left: 36, right: 36 })
      Button('返回书架')
        .fontSize(15)
        .fontColor('#FFF8EB')
        .backgroundColor('#3E2F23')
        .height(42)
        .padding({ left: 26, right: 26 })
        .borderRadius(21)
        .margin({ top: 6 })
        .onClick(() => {
          this.goBack()
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#F7F1E5')
  }

  @Builder
  readKitViewport() {
    Column() {
      Column() {
        ReadPageComponent({
          controller: this.readerController,
          readerCallback: (err: BusinessError, controller: readerCore.ReaderComponentController) => {
            this.onReaderComponentReady(err, controller)
          }
        })
          .width('100%')
          .height('100%')
      }
      .width(this.readerColumnWidth > 0 ? this.readerColumnWidth : '100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#F7F1E5')
    .onAreaChange((oldValue: Area, newValue: Area) => {
      if (typeof newValue.width === 'number' && typeof newValue.height === 'number') {
        const columnWidth = Math.min(newValue.width, this.readingColumnMaxWidth())
        this.readerColumnWidth = columnWidth
        this.readViewWidth = columnWidth
        this.readViewHeight = newValue.height
        hilog.info(DOMAIN, TAG, 'readkit viewport %{public}sx%{public}s column=%{public}s',
          `${this.readViewWidth}`, `${this.readViewHeight}`, `${this.readerColumnWidth}`)
        this.tryStartReadKit()
      }
    })
  }

  @Builder
  pdfViewport() {
    Column() {
      PdfView({
        controller: this.pdfController,
        pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
        isContinuous: true,
        showScroll: false,
        pageFit: pdfService.PageFit.FIT_PAGE
      })
        .width('100%')
        .height('100%')
        .onAppear(() => {
          this.onPdfViewAppear()
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#DCD4C5')
  }

  @Builder
  tocRow(item: TocEntry) {
    Row({ space: 10 }) {
      if (item.level > 0) {
        Row()
          .width(4)
          .height(4)
          .borderRadius(2)
          .backgroundColor(item.id === this.selectedTocId ? '#C26B32' : '#C7B59D')
          .margin({ top: 1 })
      }
      Text(item.title)
        .fontSize(item.level === 0 ? 16 : 15)
        .fontWeight(item.level === 0 ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(item.id === this.selectedTocId ? '#B05722' : '#33291F')
        .lineHeight(22)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (item.kind === 'pdf') {
        Text(`${item.pageIndex + 1}`)
          .fontSize(12)
          .fontColor(item.id === this.selectedTocId ? '#B05722' : '#9A8874')
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .backgroundColor('#F4EBDD')
          .borderRadius(8)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({
      left: 18 + Math.min(item.level, 6) * 15,
      right: 14,
      top: 11,
      bottom: 11
    })
    .backgroundColor(item.id === this.selectedTocId ? '#FBEFD9' : Color.Transparent)
    .borderRadius(12)
    .onClick(() => {
      this.jumpToToc(item)
    })
  }

  @Builder
  tocEmptyView() {
    Column({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.doc_text'))
        .fontSize(36)
        .fontColor(['#C7B59D'])
      Text('这本书没有可用目录')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#4A3829')
      Text(this.viewState === 'pdf' ? '这份 PDF 未包含书签目录' : '未在 EPUB / TXT 中解析到目录信息')
        .fontSize(13)
        .fontColor('#9A8874')
        .textAlign(TextAlign.Center)
        .padding({ left: 28, right: 28 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  /** 目录半模态内容：由 bindSheet 从底部弹出，可拖动关闭。 */
  @Builder
  tocSheetContent() {
    Column() {
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text('目录')
            .fontSize(25)
            .fontWeight(FontWeight.Bold)
            .fontColor('#2F261F')
          Text(this.toc.length > 0 ? `${this.toc.length} 个目录项` : (this.viewState === 'pdf' ? 'PDF 书签' : 'EPUB / TXT 目录'))
            .fontSize(12.5)
            .fontColor('#8B7B69')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor(['#4A3829'])
        }
        .width(38)
        .height(38)
        .backgroundColor('#F1E7D8')
        .onClick(() => {
          this.showToc = false
        })
      }
      .width('100%')
      .padding({ left: 22, right: 16, top: 10, bottom: 12 })

      Divider()
        .strokeWidth(0.6)
        .color('#E8DDCC')
        .margin({ left: 20, right: 20 })

      if (this.tocLoading) {
        Column({ space: 12 }) {
          LoadingProgress()
            .width(32)
            .height(32)
            .color('#B86B35')
          Text('正在读取目录…')
            .fontSize(14)
            .fontColor('#8B7B69')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.toc.length === 0) {
        this.tocEmptyView()
      } else {
        List({ space: 2 }) {
          ForEach(this.toc, (item: TocEntry) => {
            ListItem() {
              this.tocRow(item)
            }
          }, (item: TocEntry) => `toc_${item.id}_${item.title}`)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        .padding({ left: 10, right: 10, top: 8, bottom: 14 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFBF4')
  }

  build() {
    NavDestination() {
      Column() {
        this.headerBar()

        Divider()
          .strokeWidth(0.6)
          .color('#E8DDCC')

        Stack({ alignContent: Alignment.Center }) {
          if (this.viewState === 'readkit') {
            this.readKitViewport()
            if (this.loading) {
              this.loadingView()
            }
          } else if (this.viewState === 'pdf') {
            this.pdfViewport()
            if (this.loading) {
              this.loadingView()
            }
          } else if (this.viewState === 'unsupported') {
            this.unsupportedView()
          } else if (this.viewState === 'error') {
            this.errorView()
          } else {
            this.loadingView()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor('#F7F1E5')

      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F1E5')
    }
    .hideTitleBar(true)
    .backgroundColor('#F7F1E5')
    .padding({ top: Math.max(winVM.topRectHeight, 12), bottom: Math.max(winVM.bottomRectHeight, 0) })
    .bindSheet(this.showToc, this.tocSheetContent(), {
      preferType: SheetType.BOTTOM,
      height: SheetSize.MEDIUM,
      dragBar: true,
      showClose: false,
      backgroundColor: '#FFFBF4',
      onDisappear: () => {
        this.showToc = false
      }
    })
    .onReady((navCtx) => {
      if (this.prepared) {
        return
      }
      this.prepared = true
      const param = navCtx.pathInfo.param as ReaderParam
      if (param === undefined || param === null || `${param.path ?? ''}`.length == 0) {
        this.fail('没有找到要阅读的本地文件')
        return
      }
      this.sourcePath = `${param.path}`
      this.title = `${param.title ?? ''}`.trim()
      if (this.title.length == 0) {
        this.title = this.baseNameOf(this.sourcePath)
      }
      this.author = `${param.author ?? ''}`.trim()
      this.ext = this.extOf(this.sourcePath)
      this.prepareBook(param)
    })
  }
}

function idRefOf(cat: bookParser.CatalogItem): string {
  return `${cat.idRef ?? ''}`
}
