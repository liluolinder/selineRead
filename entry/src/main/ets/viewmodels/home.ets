import { BookInfoArk, BookInfoBriefArk, SearchParam } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { HomeLayoutType, HomePageMode } from "../models/HomeTypes"
import { zlibVM } from "./zlib"

@ObservedV2
export class HomeVM{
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

  /** 搜索结果是否还有下一页。 */
  private searchHasMore: boolean = true

  /** 搜索结果加载失败的错误文案。 */
  @Trace searchError: string = ""

  /** 推荐流是否正在加载（首屏骨架屏依据）。 */
  @Trace rcmdLoading: boolean = false

  /** 推荐流加载失败的错误文案。 */
  @Trace rcmdError: string = ""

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
   * 已经在加载中直接返回，避免进页面时重复打接口；
   * `loadedOnce` 由调用方用 `ensureRecommend` 控制，切页签回来不会重拉。
   */
  loadRecommend() {
    if (this.rcmdLoading) {
      return
    }
    this.rcmdLoading = true
    this.rcmdError = ""
    zlibVM.client.getPopularBooks((res: BookInfoBriefArk[]) => {
      this.rcmdLoading = false
      this.rcmdLoadedOnce = true
      this.rcmdBookArray.pushAllData(res)
    }, (message: string) => {
      this.rcmdLoading = false
      this.rcmdLoadedOnce = true
      this.rcmdError = message
      console.error(`meow:获取推荐图书失败: ${message}`)
    })
  }

  /** 只在首次进入时拉推荐流；失败后允许重试。 */
  ensureRecommend() {
    if (this.rcmdLoadedOnce && this.rcmdError.length == 0) {
      return
    }
    this.loadRecommend()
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
    this.searchError = ""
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
  private loadSearchPage(word: string, page: number) {
    this.searchLoading = true
    this.searchError = ""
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
      }    }, (error: string) => {
      if (requestId !== this.searchRequestId) {
        return
      }
      this.searchLoading = false
      this.searchError = error
      // 失败时不再继续翻页，避免在错误状态下反复打接口
      this.searchHasMore = false
      console.error(`meow:搜索失败: ${error}`)
    })
  }
}

export const homeVM = new HomeVM()
