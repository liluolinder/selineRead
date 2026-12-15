import {
  BooklistPageArk,
  BookListParam,
  ReadlistArk,
  ReadlistPreviewBookArk
} from "libohos_app_cangjie_entry.zlibrary.so"
import { LinderLog } from "libohos_app_cangjie_entry.applog.so"
import { BookListOrderOption, BookListPageMode } from "../models/BookListTypes"
import { XAnimation } from "../tools/AnimationManager"
import { XContext } from "../tools/XContext"
import {
  readBookListSearchHistory,
  removeBookListSearchHistory,
  saveBookListSearchHistory,
  wipeBookListSearchHistory
} from "../utils/database"
import { SearchHistoryItem } from "./searchHistoryItem"
import { zlibVM } from "./zlib"

/**
 * 书单页的状态与分页逻辑。
 *
 * 组织方式与 `HomeVM` 保持一致：**扁平字段 + 前缀区分**，全部书单与搜索结果
 * 各存一份数据与状态，切模式时不互相清空。
 *
 * | 前缀 | 含义 |
 * | --- | --- |
 * | `all*` | 全部书单（非搜索态） |
 * | `search*` | 当前关键词的搜索结果 |
 *
 * `previewBoks(readlistId)` 是**分页结果对象**上的方法，换页后旧对象失效，
 * 所以预览书目按「书单 id」缓存，而不是挂到 `ReadlistArk` 上。
 */
@ObservedV2
class BookListVM {
  /** 第一页页码。 */
  private static readonly PAGE_FIRST: number = 1

  /**
   * 全部排序选项，顺序即下拉菜单的展示顺序。
   *
   * 服务端取值与界面文案绑在一项里（[BookListOrderOption]），
   * 视图只需要按下标取，不用再各自维护一份数组。
   */
  orderOption: BookListOrderOption[] = [
    new BookListOrderOption("popular", $r('app.string.order_popular')),
    new BookListOrderOption("date_created", $r('app.string.order_date_created')),
    new BookListOrderOption("date_updated", $r('app.string.order_date_updated')),
    new BookListOrderOption("bestmatch", $r('app.string.order_bestmatch'))
  ]

  /** 当前展示哪一份数据。 */
  @Trace pageMode: BookListPageMode = BookListPageMode.All

  /** 搜索框里的实时文字（只做展示与清空判断，不直接触发请求）。 */
  @Trace searchWord: string = ""

  @Trace searchIsInForce:boolean = false

  /** 书单搜索历史：最新搜索在最前面，同一关键词只保留一条 */
  @Trace searchHistory: SearchHistoryItem[] = []

  /** 搜索历史是否已经从数据库读过一次 */
  private searchHistoryLoaded: boolean = false

  /** 当前排序方式；切换后重新拉第一页。 */
  @Trace order: string = this.orderOption[0].value

  /** 当前排序在 [ORDER_OPTIONS] 里的下标（下拉框用）。 */
  @Trace orderIndex: number = 0

  // ---------- 全部书单 ----------

  @Trace allReadlists: ReadlistArk[] = []

  @Trace allLoading: boolean = false

  /** 全部书单是否正在加载下一页。 */

  /** 全部书单的下一页页码；`0` 表示没有更多。 */
  @Trace allNextPage: number = 0

  /** 全部书单是否已经拉过一次（切页签回来不重复请求）。 */
  @Trace allLoadedOnce: boolean = false

  /** 全部书单首屏是否加载失败。 */
  @Trace allFailed: boolean = false

  // ---------- 搜索结果 ----------

  @Trace searchReadlists: ReadlistArk[] = []

  @Trace searchLoading: boolean = false

  /** 搜索结果的下一页页码；`0` 表示没有更多。 */
  @Trace searchNextPage: number = 0

  /** 搜索态是否正在加载更多。 */

  /** 结果是哪个关键词的；换词才重建，同词直接复用。 */
  @Trace activeQuery: string = ""

  /** 搜索结果是否已经拉过一次。 */
  @Trace searchLoadedOnce: boolean = false

  /** 搜索首屏是否加载失败。 */
  @Trace searchFailed: boolean = false

  // ---------- 共用 ----------

  /** 每个书单的预览书目，key 是书单 id（两种模式共用一个池）。 */
  @Trace previews: Map<number, ReadlistPreviewBookArk[]> = new Map()

  /**
   * 请求序号，用于丢弃过期响应。
   *
   * 连续提交两次搜索时，先发的请求可能后返回；只认最后一次发出的，
   * 否则结果会被旧关键词覆盖。与 `HomeVM.searchRequestId` 同一个作用。
   */
  private searchRequestId: number = 0

  private logger: LinderLog = new LinderLog("BookListVM")

  /** 当前模式对应的书单列表。 */
  get readlists(): ReadlistArk[] {
    return this.pageMode === BookListPageMode.Search ? this.searchReadlists : this.allReadlists
  }

  /** 当前模式的加载中状态。 */
  get loading(): boolean {
    return this.pageMode === BookListPageMode.Search ? this.searchLoading : this.allLoading
  }

  /** 当前模式是否已经拉过一次。 */
  get loadedOnce(): boolean {
    return this.pageMode === BookListPageMode.Search ? this.searchLoadedOnce : this.allLoadedOnce
  }

  /**
   * 当前模式是否加载失败。
   *
   * 与 `loadedOnce` 分开：失败时 `loadedOnce` 也是 `true`（为了不再自动重试），
   * 光看它分不清「确实没有书单」和「没拿到书单」。
   */
  get failed(): boolean {
    return this.pageMode === BookListPageMode.Search ? this.searchFailed : this.allFailed
  }

  /**
   * 当前模式是否正在加载**下一页**。
   *
   * 不需要单独的字段：首屏加载时列表还是空的，只有已经有数据还在加载，
   * 才说明是触底翻页。组件据此决定要不要在底部显示「加载中…」。
   */
  get loadingMore(): boolean {
    return this.loading && this.readlists.length > 0
  }

  /** 是否处于搜索态。 */
  get isSearching(): boolean {
    return this.pageMode === BookListPageMode.Search
  }

  /** 取某书单的预览书目（没有时返回空数组，调用方不用判空）。 */
  previewsOf(readlistId: number): ReadlistPreviewBookArk[] {
    const books = this.previews.get(readlistId)
    return books === undefined ? [] : books
  }

  // ---------- 全部书单 ----------

  /**
   * 切换排序方式并重新拉当前模式的第一页。
   *
   * 排序变了，已有的列表与分页进度都不再成立，所以两种缓存都要作废：
   * 浏览态直接清空重拉；搜索态的 `activeQuery` 保留，下次切回搜索时按新排序重拉。
   *
   * @param index 选项在 [ORDER_OPTIONS] 里的下标
   */
  changeOrder(index: number): void {
    if (index < 0 || index >= this.orderOption.length) {
      return
    }
    const order = this.orderOption[index].value
    if (this.order === order) {
      return
    }
    this.orderIndex = index
    this.order = order
    // 浏览态：旧列表作废，按新排序重拉
    this.allReadlists = []
    this.allNextPage = 0
    this.allLoadedOnce = false
    // 在途请求作废：不复位的话 `loadAll` 会被重入判断挡掉，列表停在空白
    this.allLoading = false
    // 搜索态：同样作废；`activeQuery` 保留，当前就在搜索态则立刻按新排序重拉
    this.searchReadlists = []
    this.searchNextPage = 0
    this.searchLoadedOnce = false
    this.searchLoading = false
    if (this.pageMode === BookListPageMode.Search && this.activeQuery.length > 0) {
      this.loadSearch(this.activeQuery, BookListVM.PAGE_FIRST)
    } else {
      this.loadAll(true)
    }
  }

  /**
   * 失败占位上的「重新加载」：按当前模式重拉第一页。
   *
   * 浏览态 `loadAll(true)` 会强制重拉；搜索态走 `loadSearch`，
   * 因为 `startSearch` 遇到同关键词且 `loadedOnce` 为真时会直接切缓存。
   */
  retry(): void {
    if (this.pageMode === BookListPageMode.Search && this.activeQuery.length > 0) {
      this.searchLoadedOnce = false
      this.searchReadlists = []
      this.loadSearch(this.activeQuery, BookListVM.PAGE_FIRST)
    } else {
      this.loadAll(true)
    }
  }

  /**
   * 进入页面时调用：只在还没数据时才请求。
   *
   * 对应首页的 `ensureRecommend`。
   */
  ensureAll(): void {
    if (this.allLoadedOnce) {
      return
    }
    this.loadAll()
  }

  /**
   * 拉全部书单第一页。
   *
   * @param force 忽略「已加载」判断强制重拉（错误重试）
   */
  loadAll(force: boolean = false): void {
    if (this.allLoading) {
      return
    }
    if (this.allLoadedOnce && !force) {
      return
    }
    this.allLoading = true
    this.allFailed = false
    zlibVM.client.getBookList(this.paramOf("", BookListVM.PAGE_FIRST),
      (page: BooklistPageArk) => {
        this.allLoading = false
        this.allLoadedOnce = true
        this.allReadlists = page.readlists
        this.allNextPage = page.nextPage
        this.cachePreviews(page)
      }, (message: string) => {
        this.allLoading = false
        this.allLoadedOnce = true
        this.allFailed = true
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

  /** 全部书单触底加载下一页。 */
  loadMoreAll(): void {
    if (this.allLoading || this.allNextPage <= 0) {
      return
    }
    this.allLoading = true
    XContext.toast(XContext.getStringFromResource($r('app.string.common_loading_page'), this.allNextPage))
    zlibVM.client.getBookList(this.paramOf("", this.allNextPage),
      (page: BooklistPageArk) => {
        this.allLoading = false
        // 追加而不是替换，已有书单保持不动
        this.allReadlists = this.allReadlists.concat(page.readlists)
        this.allNextPage = page.nextPage
        this.cachePreviews(page)
      }, (message: string) => {
        this.allLoading = false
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

  // ---------- 搜索 ----------

  /** 从数据库读取书单搜索历史（按时间倒序，最新在最前）。 */
  async loadSearchHistory(): Promise<void> {
    if (this.searchHistoryLoaded) {
      return
    }
    const rows = await readBookListSearchHistory()
    this.searchHistoryLoaded = true
    this.searchHistory = rows
  }

  /**
   * 记录一次书单搜索：先移除同关键词旧记录，再把新记录放到数组最前并更新 time，
   * 随后写入 BookListSearchHistory 表（同 value 覆盖 time，排序刷新到最前）。
   */
  async addSearchHistory(value: string): Promise<void> {
    const keyword = value.trim()
    if (keyword.length === 0) {
      return
    }
    const time = Date.now()
    const item = new SearchHistoryItem(keyword, time)
    this.searchHistoryLoaded = true
    XAnimation.runWithAnimation(() => {
      this.searchHistory = [item].concat(this.searchHistory.filter((old: SearchHistoryItem) => old.value !== keyword))
    })
    await saveBookListSearchHistory(keyword, time)
  }

  /** 删除单条书单搜索历史。 */
  async removeSearchHistory(value: string): Promise<void> {
    XAnimation.runWithAnimation(() => {
      this.searchHistory = this.searchHistory.filter((item: SearchHistoryItem) => item.value !== value)
    })
    await removeBookListSearchHistory(value)
  }

  /** 清空书单搜索历史。 */
  async clearSearchHistory(): Promise<void> {
    XAnimation.runWithAnimation(() => {
      this.searchHistory = []
    })
    await wipeBookListSearchHistory()
  }

  /**
   * 提交搜索。
   *
   * 同一个关键词且已有结果时**直接切回缓存**，不重新请求；换关键词才重建。
   * 无论走缓存还是重新请求，都记录搜索历史，让该关键词排到最前面。
   *
   * @param word 关键词；空串表示退出搜索态，回到全部书单
   */
  startSearch(word: string): void {
    const keyword = word.trim()
    if (keyword.length === 0) {
      this.pageMode = BookListPageMode.All
      this.searchWord = ""
      // 全部书单数据还在就直接显示；没有（或上次失败）才补拉
      this.ensureAll()
      return
    }
    // 记录搜索历史 / 刷新排序位置（同一关键词也会重新排到最前）
    this.addSearchHistory(keyword)
    // 关键词没变、结果还在：切回缓存即可
    if (this.activeQuery === keyword && this.searchLoadedOnce) {
      this.pageMode = BookListPageMode.Search
      this.searchWord = keyword
      return
    }
    // 换关键词：旧结果与分页一起作废
    this.activeQuery = keyword
    this.searchWord = keyword
    this.pageMode = BookListPageMode.Search
    this.searchReadlists = []
    this.searchNextPage = 0
    this.searchLoadedOnce = false
    this.loadSearch(keyword, BookListVM.PAGE_FIRST)
  }

  /** 退出搜索回到全部书单（不触发请求）。 */
  exitSearch(): void {
    this.pageMode = BookListPageMode.All
    this.searchWord = ""
  }

  /** 搜索结果触底加载下一页。 */
  loadMoreSearch(): void {
    if (this.searchLoading || this.searchNextPage <= 0) {
      return
    }
    const keyword = this.activeQuery
    if (keyword.length === 0) {
      return
    }
    this.loadSearch(keyword, this.searchNextPage, true)
  }

  /** 拉搜索页；`append` 为 true 时追加到已有结果后面。 */
  private loadSearch(keyword: string, page: number, append: boolean = false): void {
    const seq = ++this.searchRequestId
    this.searchLoading = true
    this.searchFailed = false
    // 只有翻页（追加）才提示；换关键词的首屏加载不弹
    if (append) {
      XContext.toast(XContext.getStringFromResource($r('app.string.common_loading_page'), page))
    }
    zlibVM.client.getBookList(this.paramOf(keyword, page), (result: BooklistPageArk) => {
      // 过期响应（用户已经换了关键词）直接丢弃
      if (seq !== this.searchRequestId) {
        return
      }
      this.searchLoading = false
      this.searchLoadedOnce = true
      this.searchReadlists = append ? this.searchReadlists.concat(result.readlists) :
        result.readlists
      this.searchNextPage = result.nextPage
      this.cachePreviews(result)
    }, (message: string) => {
      if (seq !== this.searchRequestId) {
        return
      }
      this.searchLoading = false
      this.searchLoadedOnce = true
      this.searchFailed = true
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

  // ---------- 内部 ----------

  /** 构造请求参数。 */
  private paramOf(query: string, page: number): BookListParam {
    const param = new BookListParam()
    param.page = page
    param.order = this.order
    param.searchQuery = query
    return param
  }

  /** 把一页结果里每个书单的预览书目抓出来缓存。 */
  private cachePreviews(page: BooklistPageArk): void {
    // 书单 id 不变，已有预览直接复用，避免翻页时重复取图
    const next = new Map<number, ReadlistPreviewBookArk[]>()
    this.previews.forEach((books: ReadlistPreviewBookArk[], id: number) => {
      next.set(id, books)
    })
    const lists = page.readlists
    for (let i = 0; i < lists.length; i++) {
      const id = lists[i].id
      if (!next.has(id)) {
        next.set(id, page.previewBoks(id))
      }
    }
    this.previews = next
  }
}

export const bookListVM = new BookListVM()
