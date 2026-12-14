import { BookInfoArk, BookPageArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { LayoutType } from "../models/HomeTypes"
import { XContext } from "../tools/XContext"
import { zlibVM } from "./zlib"

/**
 * 书架「账户收藏」的数据与分页状态。
 *
 * 本地书走文件扫描（视图里做），这里只管服务端收藏：
 * 首屏用骨架屏，触底继续拉，失败给重试入口。
 */
@ObservedV2
export class BookShelfVM {
  /** 当前页签：`0` 本地 / `1` 账户收藏 */
  @Trace segIndex: number = 0

  /** 视图模式：列表流 / 瀑布流（启动时从首选项恢复） */
  @Trace layoutType: LayoutType = LayoutType.WaterFlow

  /** 账户收藏的书 */
  @Trace savedBooks: BasicDataSource<BookInfoArk> = new BasicDataSource<BookInfoArk>()

  /** 首屏加载中（骨架屏依据） */
  @Trace savedLoading: boolean = false

  /** 首屏是否已经拉过一次（区分「还没拉」和「拉空了」） */
  @Trace savedLoadedOnce: boolean = false

  /** 首屏加载失败（整页重试块） */
  @Trace savedFailed: boolean = false

  /** 还有下一页 */
  @Trace savedHasMore: boolean = true

  /** 当前已加载到第几页（服务端从 1 开始） */
  @Trace savedPage: number = 0

  /** 翻页失败（列表底部显示重试） */
  @Trace savedLoadMoreFailed: boolean = false

  /** 「没有更多了」只提示一次，避免触底反复弹 toast */
  private noMoreNotified: boolean = false

  /**
   * 切到账户收藏页签就重拉第一页。
   *
   * 不能只拉一次：账号可能被切换（甚至在账户页里换过号），
   * 复用上一次的结果会把上一个账号的收藏带出来；上一个账号恰好为空时，
   * `savedLoadedOnce` 已经是 true，新账号就再也拉不到了。
   */
  @Monitor("segIndex")
  segIndexChange() {
    if (this.segIndex == 1) {
      this.reloadSaved()
    }
  }

  /** 重新拉第一页（首屏 / 重试） */
  reloadSaved(): void {
    this.savedLoading = true
    this.savedFailed = false
    this.savedLoadMoreFailed = false
    this.savedBooks.clearData()
    this.savedHasMore = true
    this.savedLoadedOnce = false
    this.savedPage = 0
    this.noMoreNotified = false
    this.loadSaved(1, true)
  }

  /**
   * 本地新增一本收藏（详情页收藏成功后调用，不再请求接口）。
   * 已存在同 id 的条目时跳过，避免重复。
   */
  addSavedBook(book: BookInfoArk): void {
    for (let i = 0; i < this.savedBooks.totalCount(); i++) {
      if (this.savedBooks.getData(i).id === book.id) {
        return
      }
    }
    // 新收藏的排在最前面；同时把列表状态修正为「有数据」
    this.savedFailed = false
    this.savedLoadedOnce = true
    this.savedBooks.pushUnshiftData(book)
  }

  /** 本地移除一本收藏（详情页取消收藏成功后调用，不再请求接口） */
  removeSavedBook(bookId: number): void {
    for (let i = 0; i < this.savedBooks.totalCount(); i++) {
      if (this.savedBooks.getData(i).id === bookId) {
        this.savedBooks.deleteData(i)
        return
      }
    }
  }

  /** 触底加载下一页；正在加载或没有更多时直接返回 */
  loadMoreSaved(): void {
    if (this.savedLoading) {
      return
    }
    if (!this.savedHasMore) {
      // 到底了：只提示一次，不再触发请求
      if (!this.noMoreNotified) {
        this.noMoreNotified = true
        XContext.toast($r('app.string.bookshelf_no_more'))
      }
      return
    }
    this.loadSaved(this.savedPage + 1, false)
  }

  /** 失败重试：首屏失败重拉第一页，翻页失败重试下一页 */
  retrySaved(): void {
    if (this.savedPage == 0) {
      this.reloadSaved()
      return
    }
    this.savedLoadMoreFailed = false
    this.loadSaved(this.savedPage + 1, false)
  }

  /**
   * 拉指定页。
   *
   * @param page 页码，从 1 开始
   * @param replace `true` 替换列表（首屏），`false` 追加（翻页）
   */
  private async loadSaved(page: number, replace: boolean): Promise<void> {
    // 账户收藏必须登录才能拉；未登录退回本地页签
    if (!await zlibVM.requireLogin()) {
      this.savedLoading = false
      this.segIndex = 0
      return
    }
    this.savedLoading = true
    this.savedFailed = false
    this.savedLoadMoreFailed = false
    zlibVM.client.getUserSaved(page, (res: BookPageArk) => {
      this.savedLoading = false
      this.savedLoadedOnce = true
      this.savedPage = page
      if (replace) {
        this.savedBooks.clearData()
      }
      this.savedBooks.pushAllData(res.books)
      this.savedHasMore = res.pagination.hasMore
    }, (error: string) => {
      this.savedLoading = false
      this.savedLoadedOnce = true
      if (page <= 1) {
        // 首屏失败：整页失败块 + 重试
        this.savedFailed = true
        this.savedHasMore = false
      } else {
        // 翻页失败：保留 hasMore，底部给重试
        this.savedLoadMoreFailed = true
      }
      XContext.toast(XContext.getStringFromResource($r('app.string.bookshelf_saved_load_failed'), error))
    })
  }
}

export const bookShelfVM = new BookShelfVM()
