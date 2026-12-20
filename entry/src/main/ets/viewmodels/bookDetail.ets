import { BookCommentArk, BookCommentsPageArk, BookFormatArk, BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { indexVM } from "."
import { BasicDataSource } from "../models/BasicDataSource"
import { XContext } from "../tools/XContext"
import { bookShelfVM } from "./bookshelf"
import { homeVM } from "./home"
import { zlibVM } from "./zlib"

/**
 * 图书详情页的状态。
 *
 * 做成 `@ObservedV2` 类而不是散在组件里的 `@Local`，一是方便页面重建时
 * 统一清理，二是分页逻辑（加载中 / 到底 / 序号）与 UI 解耦，组件只负责渲染。
 */
@ObservedV2
export class BookDetailVM {
  /** 详情数据；未取到前是空对象，渲染时用路由带来的简要信息兜底。 */
  @Trace bookInfo: BookInfoArk = new BookInfoArk()

  /** 当前选中的页签：0 基本信息 / 1 简介 / 2 评论 / 3 相关书籍。 */
  @Trace bookInfoIndex: number = 0

  /**
   * 传给 `TabSegmentButtonV2.selectedIndex` 的值。
   *
   * 该属性是双向绑定语义，**必须传变量**，不能传函数调用表达式，
   * 所以这里单独存一份「页签集合内的下标」，由页面按宽窄屏同步。
   */
  @Trace segIndex: number = 0

  /** 评论列表数据源；`pushAllData` 直接吃 `comment.comments`（JSArrayEx 可解包）。 */
  @Trace commendArray: BasicDataSource<BookCommentArk> = new BasicDataSource<BookCommentArk>()

  /** 下一次请求的 offset（服务端忽略 limit，只能靠 offset 递增翻页）。 */
  private commentOffset: number = 0

  /** 是否还有更多评论：上一页返回空即认为到底。 */
  @Trace commentHasMore: boolean = true

  /** 评论是否正在加载中——`onReachEnd` 靠它防重入。 */
  @Trace commentLoading: boolean = false

  /** 该书是否关闭了评论。 */
  @Trace commentsDisabled: boolean = false

  /** 评论是否至少加载过一次（用于区分「还没加载」和「确实没有评论」）。 */
  @Trace commentLoadedOnce: boolean = false

  /** 评论是否加载失败（用于区分「加载失败」和「确实没有评论」）。 */
  @Trace commentFailed: boolean = false

  /** 评论失败原因；只用于日志，不展示在页面上。 */

  /** 详情是否正在加载中——骨架屏据此显示。初值为 true，避免首帧闪空白。 */
  @Trace detailLoading: boolean = true

  /** 详情是否已加载完成（成功或失败都算），用于避免骨架屏一直挂着。 */
  @Trace detailLoadedOnce: boolean = false

  /**
   * 详情是否加载失败。
   *
   * 失败时 `detailLoadedOnce` 也是 `true`（骨架屏要撤掉），但此时 `bookInfo`
   * 里只有一个 id，直接渲染会得到一整屏空字段 —— 视图据此换成失败占位。
   */
  @Trace detailFailed: boolean = false

  /** 详情失败原因；只用于日志，不展示在页面上。 */

  /** 当前这本书是否已收藏（服务端状态，初始值来自详情里的 isUserSavedBook） */
  @Trace saved: boolean = false

  /** 收藏/取消收藏请求是否在途，防止连点重复发请求 */
  private saveBusy: boolean = false

  /** 路由带进来的简要信息；下载格式接口要的是它（`BookInfoBriefArk`）。仅内部使用。 */
  private brief: BookInfoBriefArk = new BookInfoBriefArk()

  /**
   * 直接用已有的完整信息渲染，不发请求。
   *
   * 与 `loadDetail` 的区别只在于数据来源：这里没有「加载中」的阶段，
   * 但 `detailLoading` / `detailLoadedOnce` 必须复位 —— 它们的初值
   * 是 `true` / `false`，而骨架屏条件正是 `detailLoading && !detailLoadedOnce`。
   *
   * @param info 完整图书信息（书单接口等返回的就是它）
   */
  applyDetail(info: BookInfoArk) {
    // 作废任何在途的详情请求，避免旧响应把这份数据覆盖掉
    this.detailRequestId++
    this.brief = this.briefOf(info)
    this.bookInfo = info
    this.saved = info.isUserSavedBook
    this.saveBusy = false
    this.detailLoading = false
    this.detailLoadedOnce = true
    this.detailFailed = false
    // 评论与相关书籍不在这里拉：它们要切到对应页签时才请求，
    // 由 onSegIndexChanged 触发
  }

  /** 从完整信息里抽一份简版信息（下载格式等接口只接受 `BookInfoBriefArk`）。 */
  private briefOf(info: BookInfoArk): BookInfoBriefArk {
    const brief = new BookInfoBriefArk()
    brief.id = info.id
    brief.title = info.title
    brief.author = info.author
    brief.cover = info.cover
    brief.hash = info.hash
    return brief
  }

  /** 其他可用下载格式（不含详情那本本身）。 */
  @Trace downloadFormats: BookFormatArk[] = []

  /** 其他格式是否正在加载。 */
  @Trace formatsLoading: boolean = false

  /** 其他格式是否已经拉过一次（避免重复请求）。 */
  @Trace formatsLoadedOnce: boolean = false

  /** 其他格式是否加载失败。 */
  @Trace formatsFailed: boolean = false

  /** 格式失败原因；只用于日志，不展示在页面上。 */

  /** 相关书籍数据源（`WaterFlowLayout` 直接吃 `IDataSource`）。 */
  @Trace similarArray: BasicDataSource<BookInfoBriefArk> = new BasicDataSource<BookInfoBriefArk>()

  /** 相关书籍是否正在加载。 */
  @Trace similarLoading: boolean = false

  /** 相关书籍是否已经拉过一次（避免重复请求）。 */
  private similarLoadedOnce: boolean = false

  /** 相关书籍是否加载失败（用于区分「加载失败」和「确实没有相关书籍」）。 */
  @Trace similarFailed: boolean = false

  /** 相关书籍失败原因；只用于日志，不展示在页面上。 */

  /** 评论请求序号：丢弃过期回调，避免旧页覆盖新状态。 */
  private commentRequestId: number = 0

  /** 详情请求序号：丢弃过期回调，避免旧结果覆盖新状态。 */
  private detailRequestId: number = 0

  /** 宽屏断点：与页面 `isWide()` 保持一致（封面/简介左右布局、页签少一个）。 */
  @Trace wide: boolean = false

  /** 页签集合里是否包含「简介」——窄屏有，宽屏没有。 */
  private segHasIntro(): boolean {
    return !this.wide
  }

  /** 语义页签 → 页签集合下标。 */
  private segIndexOf(tab: number): number {
    if (this.segHasIntro()) {
      return tab
    }
    // 宽屏：基本信息 0 / 评论 1 / 相关 2；简介并到左侧 → 显示基本信息
    return tab <= 1 ? 0 : tab - 1
  }

  /** 页签集合下标 → 语义页签。 */
  private tabOfSegIndex(index: number): number {
    if (this.segHasIntro()) {
      return index
    }
    return index == 0 ? 0 : index + 1
  }

  /** 布局切换（宽窄屏）时由页面调用，把下标重新对齐到语义页签。 */
  setWide(value: boolean) {
    if (this.wide == value) {
      return
    }
    this.wide = value
    this.segIndex = this.segIndexOf(this.bookInfoIndex)
  }

  /**
   * `selectedIndex` 的双向绑定只会改 `segIndex`，不会改 `bookInfoIndex`；
   * 这里把它反解回语义页签，页签点击才能真正切换内容。
   */
  @Monitor("segIndex")
  onSegIndexChanged() {
    // `tabOfSegIndex` 已经把宽窄屏差异抹平，这里拿到的始终是语义页签
    const tab = this.tabOfSegIndex(this.segIndex)
    if (this.bookInfoIndex == tab) {
      return
    }
    this.bookInfoIndex = tab
    // 评论与相关书籍按需请求：切到对应页签才拉，两个 `ensure` 内部都
    // 有「已加载过就跳过」的判断，来回切页签不会重复打接口
    if (tab == 2) {
      this.ensureCommentsLoaded()
    } else if (tab == 3) {
      this.ensureSimilarBooks()
    }
  }

  /**
   * 载入图书详情。
   *
   * 详情成功后顺带拉第一页评论：评论接口要的是书 id，只有详情回来才准；
   * 失败也触发一次，让「评论」页签至少显示错误态而不是一直空白。
   */
  loadDetail(brief: BookInfoBriefArk) {
    this.detailLoading = true
    // 重试时也必须把「已加载过」复位，否则骨架屏条件不成立，
    // 页面会直接渲染只带 id 的空 bookInfo，看起来就是一整屏空白
    this.detailLoadedOnce = false
    this.detailFailed = false
    this.brief = brief
    const requestId = ++this.detailRequestId
    zlibVM.client.getBookDetailInfo(brief, (info: BookInfoArk) => {
      if (requestId !== this.detailRequestId) {
        return
      }
      this.bookInfo = info
      this.saved = info.isUserSavedBook
      this.saveBusy = false
      this.detailLoading = false
      this.detailLoadedOnce = true
      // 评论与相关书籍不在这里拉：它们要切到对应页签时才请求，
      // 由 onSegIndexChanged 触发
    }, (error: string) => {
      if (requestId !== this.detailRequestId) {
        return
      }
      this.detailLoading = false
      this.detailLoadedOnce = true
      this.detailFailed = true
      this.saveBusy = false
      // 详情失败时退回列表页带过来的 id
      this.bookInfo.id = brief.id
      // 首屏失败：页面同时给占位与重试按钮，这里只弹窗提示原因
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: error,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
  }

  /** 重新加载详情（失败占位上的按钮）。 */
  retryDetail() {
    if (this.brief.id == 0) {
      return
    }
    this.loadDetail(this.brief)
  }

  /**
   * 收藏 / 取消收藏（详情页心形按钮）。
   *
   * 以当前 `saved` 取反决定调用 `saveBook` 还是 `unsaveBook`；
   * 成功才改状态并提示，失败保持原状态。
   */
  async toggleSaved(): Promise<void> {
    if (this.saveBusy || this.bookInfo.id <= 0) {
      return
    }
    if (!await zlibVM.requireLogin()) {
      return
    }
    if (this.saveBusy) {
      return
    }
    const bookId = this.bookInfo.id
    const target = !this.saved
    this.saveBusy = true
    // 立即给反馈：网络请求期间先提示进行中
    XContext.toast(target ? $r('app.string.book_detail_saving') : $r('app.string.book_detail_unsaving'))
    const onSuccess = (): void => {
      this.saveBusy = false
      this.saved = target
      // 同步书架的账户收藏列表：新增/移除本地条目，不再发请求
      if (target) {
        bookShelfVM.addSavedBook(this.bookInfo)
      } else {
        bookShelfVM.removeSavedBook(bookId)
      }
      XContext.toast(target ? $r('app.string.book_detail_save_success') : $r('app.string.book_detail_unsave_success'))
    }
    const onError = (error: string): void => {
      this.saveBusy = false
      XContext.toast($r('app.string.common_failure'))
      console.error(`[BookDetail] ${target ? '收藏' : '取消收藏'}失败: ${error}`)
    }
    if (target) {
      zlibVM.client.saveBook(bookId, onSuccess, onError)
    } else {
      zlibVM.client.unsaveBook(bookId, onSuccess, onError)
    }
  }

  /**
   * 拉可用下载格式。
   *
   * 菜单第一行永远是**详情**里那本（来自 `getBookDetailInfo`），
   * 这里直接放接口返回的全部格式。
   */
  loadDownloadFormats() {
    // 未登录时格式接口必然失败，白打一次还要弹错误框，干脆不请求。
    // 菜单里当前这本书仍然可点，点下去会走 requireLogin 的登录提示。
    if (zlibVM.currentAccount === undefined) {
      return
    }
    if (this.formatsLoading) {
      return
    }
    this.formatsLoading = true
    this.formatsFailed = false
    zlibVM.client.getBookDownloadFormats(this.brief, (list: BookFormatArk[]) => {
      this.formatsLoading = false
      this.formatsLoadedOnce = true
      this.downloadFormats.push(...list)
    }, (error: string) => {
      this.formatsLoading = false
      this.formatsLoadedOnce = true
      this.formatsFailed = true
      this.downloadFormats = []
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: error,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
  }

  /** 打开下载菜单时才拉一次，失败后允许重试（错误态）。 */
  ensureDownloadFormats() {
    // 未登录：清掉可能残留的上一轮数据，否则会拿旧账号的格式去显示
    if (zlibVM.currentAccount === undefined) {
      this.downloadFormats = []
      this.formatsLoadedOnce = false
      this.formatsFailed = false
      this.formatsLoading = false
      return
    }
    if (this.formatsLoadedOnce && !this.formatsFailed) {
      return
    }
    this.loadDownloadFormats()
  }

  /**
   * 拉相关书籍。
   *
   * 接口要的是完整 `BookInfoArk`，所以必须等详情回来、`bookInfo.id/hash` 有值后再调；
   * 详情失败时 `id` 会退回路由带来的值，`hash` 为空仍可能拿不到结果，这是预期内的降级。
   */
  loadSimilarBooks() {
    if (this.similarLoading) {
      return
    }
    this.similarLoading = true
    this.similarFailed = false
    zlibVM.client.getSimilarBook(this.bookInfo, (list: BookInfoBriefArk[]) => {
      this.similarLoading = false
      this.similarLoadedOnce = true
      this.similarArray.pushAllData(list)
    }, (error: string) => {
      this.similarLoading = false
      this.similarLoadedOnce = true
      this.similarFailed = true
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: error,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
  }

  /** 详情就绪后拉一次相关书籍；失败后允许重试。 */
  ensureSimilarBooks() {
    if (this.similarLoadedOnce && !this.similarFailed) {
      return
    }
    this.loadSimilarBooks()
  }

  /**
   * 拉一页评论。
   *
   * 防重入有三层，缺一不可：
   * - 已在加载中直接返回（`onReachEnd` 在滚动到底时会被连续触发）；
   * - 没有更多了直接返回（到底后再滚也不会重复请求）；
   * - 每次请求带序号，页面切走/重新进入后回调里的旧结果不会覆盖新状态。
   */
  loadComments() {
    if (this.commentLoading) {
      return
    }
    if (!this.commentHasMore) {
      return
    }
    this.commentLoading = true
    this.commentFailed = false
    const requestId = ++this.commentRequestId
    const offset = this.commentOffset
    zlibVM.client.getBookComments(this.bookInfo.id, offset, (comment: BookCommentsPageArk) => {
      if (requestId !== this.commentRequestId) {
        return
      }
      this.commentLoading = false
      this.commentLoadedOnce = true
      this.commentsDisabled = comment.commentsDisabled
      this.commendArray.pushAllData(comment.comments)
      this.commentOffset = comment.nextOffset
      // nextOffset 为 0 或本页没拿到任何评论，说明到底了
      this.commentHasMore = comment.nextOffset > 0 && comment.size > 0
    }, (error: string) => {
      if (requestId !== this.commentRequestId) {
        return
      }
      this.commentLoading = false
      this.commentLoadedOnce = true
      this.commentFailed = true
      // 已经拉到评论了：保留「还有更多」，滑到底可以继续拉，
      // 不然一次失败之后这个页签就再也翻不动。
      // 首屏就失败才标成到底，避免空列表反复重试打满请求
      if (this.commendArray.totalCount() == 0) {
        this.commentHasMore = false
      }
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: error,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
  }

  /** 首次切到评论页签时才请求，避免进详情页就多打一个接口。 */
  ensureCommentsLoaded() {
    if (this.commentLoadedOnce || this.commentLoading) {
      return
    }
    this.loadComments()
  }

  /** 重试当前失败的评论请求（不计入「没有更多」的限制）。 */
  retryComments() {
    // 视图那边判断「加载中」只看 `commentLoading`，不依赖 `commentLoadedOnce`，
    // 所以这里只需要把「没有更多」和失败标记复位。
    // `commentLoadedOnce` 保持 true —— 它是给 `ensureCommentsLoaded` 防重入用的
    this.commentFailed = false
    this.commentHasMore = true
    this.loadComments()
  }

  /** 重新加载相关书籍（失败占位上的按钮）。 */
  retrySimilarBooks() {
    this.similarLoadedOnce = false
    this.similarFailed = false
    this.loadSimilarBooks()
  }
}
