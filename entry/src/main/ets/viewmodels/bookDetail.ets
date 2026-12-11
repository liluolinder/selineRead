import { BookCommentArk, BookCommentsPageArk, BookFormatArk, BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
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

  /** 评论请求失败的错误文案。 */
  @Trace commentError: string = ""

  /** 详情请求的错误文案。 */
  private detailError: string = ""

  /** 详情是否正在加载中——骨架屏据此显示。初值为 true，避免首帧闪空白。 */
  @Trace detailLoading: boolean = true

  /** 详情是否已加载完成（成功或失败都算），用于避免骨架屏一直挂着。 */
  @Trace detailLoadedOnce: boolean = false

  /** 路由带进来的简要信息；下载格式接口要的是它（`BookInfoBriefArk`）。仅内部使用。 */
  private brief: BookInfoBriefArk = new BookInfoBriefArk()

  /** 其他可用下载格式（不含详情那本本身）。 */
  @Trace downloadFormats: BookFormatArk[] = []

  /** 其他格式是否正在加载。 */
  private formatsLoading: boolean = false

  /** 其他格式是否已经拉过一次（避免重复请求）。 */
  private formatsLoadedOnce: boolean = false

  /** 其他格式加载失败的错误文案。 */
  private formatsError: string = ""

  /** 相关书籍数据源（`WaterFlowLayout` 直接吃 `IDataSource`）。 */
  @Trace similarArray: BasicDataSource<BookInfoBriefArk> = new BasicDataSource<BookInfoBriefArk>()

  /** 相关书籍是否正在加载。 */
  @Trace similarLoading: boolean = false

  /** 相关书籍是否已经拉过一次（避免重复请求）。 */
  private similarLoadedOnce: boolean = false

  /** 相关书籍加载失败的错误文案。 */
  @Trace similarError: string = ""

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
    const tab = this.tabOfSegIndex(this.segIndex)
    if (this.bookInfoIndex != tab) {
      this.bookInfoIndex = tab
      if (tab == 2) {
        this.ensureCommentsLoaded()
      }
    }
  }

  /**
   * 载入图书详情。
   *
   * 详情成功后顺带拉第一页评论：评论接口要的是书 id，只有详情回来才准；
   * 失败也触发一次，让「评论」页签至少显示错误态而不是一直空白。
   */
  loadDetail(brief: BookInfoBriefArk) {
    this.detailError = ""
    this.detailLoading = true
    this.brief = brief
    const requestId = ++this.detailRequestId
    zlibVM.client.getBookDetailInfo(brief, (info: BookInfoArk) => {
      if (requestId !== this.detailRequestId) {
        return
      }
      this.bookInfo = info
      this.detailLoading = false
      this.detailLoadedOnce = true
      this.ensureCommentsLoaded()
      this.ensureSimilarBooks()
    }, (error: string) => {
      if (requestId !== this.detailRequestId) {
        return
      }
      this.detailError = error
      this.detailLoading = false
      this.detailLoadedOnce = true
      // 详情失败时退回列表页带过来的 id，评论仍可单独尝试
      this.bookInfo.id = brief.id
      this.ensureCommentsLoaded()
    })
  }

  /**
   * 拉可用下载格式。
   *
   * 菜单第一行永远是**详情**里那本（来自 `getBookDetailInfo`），
   * 这里直接放接口返回的全部格式。
   */
  loadDownloadFormats() {
    if (this.formatsLoading) {
      return
    }
    this.formatsLoading = true
    this.formatsError = ""
    zlibVM.client.getBookDownloadFormats(this.brief, (list: BookFormatArk[]) => {
      this.formatsLoading = false
      this.formatsLoadedOnce = true
      this.downloadFormats.push(...list)
      console.log(`meow:${this.downloadFormats.length}`)
    }, (error: string) => {
      this.formatsLoading = false
      this.formatsLoadedOnce = true
      this.formatsError = error
      this.downloadFormats = []
      console.error(`meow:${error}`)
    })
  }

  /** 打开下载菜单时才拉一次，失败后允许重试（错误态）。 */
  ensureDownloadFormats() {
    if (this.formatsLoadedOnce && this.formatsError.length == 0) {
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
    this.similarError = ""
    zlibVM.client.getSimilarBook(this.bookInfo, (list: BookInfoBriefArk[]) => {
      this.similarLoading = false
      this.similarLoadedOnce = true
      this.similarArray.pushAllData(list)
    }, (error: string) => {
      this.similarLoading = false
      this.similarLoadedOnce = true
      this.similarError = error
      console.error(`meow:${error}`)
    })
  }

  /** 详情就绪后拉一次相关书籍；失败后允许重试。 */
  ensureSimilarBooks() {
    if (this.similarLoadedOnce && this.similarError.length == 0) {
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
    this.commentError = ""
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
      this.commentError = error
      // 失败时保留已有评论；标记没有更多，避免反复重试打满请求
      this.commentHasMore = false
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
    this.commentHasMore = true
    this.loadComments()
  }
}
