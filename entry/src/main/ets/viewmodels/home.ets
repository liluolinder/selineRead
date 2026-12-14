import { LinderLog } from "libohos_app_cangjie_entry.applog.so"
import { BookInfoArk, BookInfoBriefArk, SearchParam } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { HomeLayoutType, HomePageMode } from "../models/HomeTypes"
import { XContext } from "../tools/XContext"
import { readAccount } from "../utils/database"
import { ZlibAccount } from "./ZlibAccount"
import { zlibVM } from "./zlib"

@ObservedV2
class HomeVM{
  @Trace searchWord:string = ""
  @Trace searchIsInForce:boolean = false
  @Trace pageMode:HomePageMode = HomePageMode.Recommend
  @Trace layoutType:HomeLayoutType = HomeLayoutType.WaterFlow

  @Trace rcmdBookArray: BasicDataSource<BookInfoBriefArk> =
    new BasicDataSource<BookInfoBriefArk>()

  @Trace searchBookArray: BasicDataSource<BookInfoArk> =
    new BasicDataSource<BookInfoArk>()

  /** 搜索结果是否正在加载（首屏用骨架屏）。 */
  @Trace searchLoading: boolean = false

  /** 搜索首屏是否加载失败。 */
  @Trace searchFailed: boolean = false

  /** 搜索结果是否还有下一页。 */
  private searchHasMore: boolean = true

  /** 推荐流是否正在加载（首屏骨架屏依据）。 */
  @Trace rcmdLoading: boolean = false

  /** 推荐流首屏是否加载失败。 */
  @Trace rcmdFailed: boolean = false

  private logger: LinderLog = new LinderLog("HomeVM")

  /** 推荐流是否已经拉过一次（切页签回来不重复请求）。 */
  private rcmdLoadedOnce: boolean = false

  /** 已经加载到的页码（服务端从 1 开始）。 */
  private searchPage: number = 0

  /**
   * 搜索请求序号。
   *
   * 竞争的核心：用户搜 A 后没等结果回来又搜 B，
   * A 的回调晚到时会发现序号已经变了，直接丢弃，不会覆盖 B 的结果。
   */
  private searchRequestId: number = 0

  /** 每次搜索的固定条数。 */
  private readonly searchLimit: number = 20

  searchBook(value:string){
    this.pageMode = HomePageMode.Search
  }

  /**
   * 加载推荐流第一页。
   *
   * 有当前登录账户时先拉一次账户资料：拉得到才是「你的推荐」，
   * 拉不到（凭证过期等）就退回热门，保证首屏不空。
   * 没有登录账户直接走热门。
   */
  async loadRecommend() {
    if (this.rcmdLoading) {
      return
    }
    this.rcmdLoading = true
    this.rcmdFailed = false

    const account = await this.resolveCurrentAccount()
    if (account === undefined) {
      this.fetchPopularBooks()
      return
    }
    account.getProfile(false, () => {
      this.fetchUserRecommendBooks()
    }, () => {
      this.fetchPopularBooks()
    }, true)
  }

  /** 取当前登录账户；账户表还没读过就先读一遍，避免启动时抢在写库之前判断。 */
  private async resolveCurrentAccount(): Promise<ZlibAccount | undefined> {
    if (!zlibVM.accountLoaded) {
      await readAccount()
    }
    return zlibVM.currentAccount
  }

  /** 已登录且资料可用：个性化推荐。 */
  private fetchUserRecommendBooks() {
    zlibVM.client.getUserRecommendBook((res: BookInfoBriefArk[]) => {
      this.applyRecommend(res)
    }, (message: string) => {
      this.onRecommendError(message)
    })
  }

  /** 未登录 / 资料拉取失败：热门推荐。 */
  private fetchPopularBooks() {
    zlibVM.client.getPopularBooks((res: BookInfoBriefArk[]) => {
      this.applyRecommend(res)
    }, (message: string) => {
      this.onRecommendError(message)
    })
  }

  private applyRecommend(res: BookInfoBriefArk[]) {
    this.rcmdLoading = false
    this.rcmdLoadedOnce = true
    // 先清空再填：重试或换了数据源时不会把两批结果叠在一起
    this.rcmdBookArray.clearData()
    this.rcmdBookArray.pushAllData(res)
  }

  private onRecommendError(message: string) {
    this.rcmdLoading = false
    this.rcmdLoadedOnce = true
    this.rcmdFailed = true
    XContext.openTextDialog({
      title: "错误",
      message: message,
      primaryButton: {
        value: "知道了",
        action: () => {}
      }
    })
  }

  /** 只在首次进入时拉推荐流；失败后允许重试。 */
  ensureRecommend() {
    if (this.rcmdLoadedOnce) {
      return
    }
    this.loadRecommend()
  }

  /** 失败占位上的「重新加载」：按当前模式重拉第一页。 */
  retryFirstPage() {
    if (this.pageMode == HomePageMode.Search) {
      this.retrySearch()
    } else {
      this.rcmdLoadedOnce = false
      this.loadRecommend()
    }
  }

  /**
   * 发起一次新的搜索（第 1 页）。
   *
   * 会清空上一次的结果并递增序号，使所有在途请求作废。
   */
  startSearch(word: string) {
    const keyword = word.trim()
    if (keyword.length == 0) {
      return
    }
    this.searchWord = keyword
    this.pageMode = HomePageMode.Search
    this.searchBookArray.clearData()
    this.searchHasMore = true
    this.searchPage = 0
    this.loadSearchPage(keyword, 1)
  }

  /** 滑动到底时加载下一页；正在加载或没有更多时直接返回，避免重复请求。 */
  loadMoreSearch() {
    if (this.searchLoading || !this.searchHasMore) {
      return
    }
    const keyword = this.searchWord
    if (keyword.length == 0) {
      return
    }
    this.loadSearchPage(keyword, this.searchPage + 1)
  }

  /** 搜索结果为空且不在加载中时，给列表一个重试入口。 */
  retrySearch() {
    if (this.searchWord.length == 0) {
      return
    }
    this.searchHasMore = true
    this.loadSearchPage(this.searchWord, 1)
  }

  /**
   * 拉取指定页。
   *
   * @param word 关键词（以调用时的快照为准）
   * @param page 页码，从 1 开始
   */
  private async loadSearchPage(word: string, page: number) {
    // 先置加载中：`requireLogin` 是异步的（可能要先读账户表），
    // 这段时间不置的话，页面会先闪一下「没有找到相关书籍」再弹登录提示
    this.searchLoading = true
    this.searchFailed = false
    // 搜索要带账号身份，未登录直接拦下
    if (!await zlibVM.requireLogin()) {
      // `startSearch` 在调这里之前已经把模式切到搜索、清空了结果，
      // 不退回推荐的话，用户会停在一个没有结果的搜索页上
      if (page == 1) {
        this.searchLoading = false
        this.searchFailed = false
        this.searchHasMore = false
        // 搜索被拦下，输入框里的关键词也一起清掉：
        // 留着它会让用户以为「搜过了但没结果」
        this.searchWord = ''
        this.pageMode = HomePageMode.Recommend
      } else {
        // 翻页被拦：保持当前搜索结果，别让「加载中」一直挂着
        this.searchLoading = false
      }
      return
    }
    // 只有翻页才提示；首屏加载没有用户主动触发，弹 toast 反而打扰
    if (page > 1) {
      XContext.toast(`正在获取page=${page}`)
    }
    const requestId = ++this.searchRequestId
    const param = new SearchParam()
    param.searchWord = word
    param.page = page
    param.limit = this.searchLimit
    zlibVM.client.searchBook(param, (res) => {
      // 期间又发起了新搜索：这份结果已经过期，丢弃
      if (requestId !== this.searchRequestId) {
        return
      }
      this.searchLoading = false
      this.searchPage = page
      this.searchBookArray.pushAllData(res.books)
      this.searchHasMore = res.pagination.hasMore
      // 服务端说还有更多，但这一页实际没返回内容，也不能一直转圈
      if (res.books.length == 0) {
        this.searchHasMore = false
      }
    }, (error: string) => {
      if (requestId !== this.searchRequestId) {
        return
      }
      this.searchLoading = false
      // 只有首屏失败才判定成「搜索失败」并把列表标为到底；
      // 翻页失败保留 `searchHasMore`，用户再滑到底就能重试，
      // 否则一次网络抖动之后这个关键词就再也翻不动了
      if (page <= 1) {
        this.searchFailed = true
        this.searchHasMore = false
      }
      XContext.openTextDialog({
        title: "错误",
        message: error,
        primaryButton: {
          value: "知道了",
          action: () => {}
        }
      })
    })
  }
}

export const homeVM = new HomeVM()
