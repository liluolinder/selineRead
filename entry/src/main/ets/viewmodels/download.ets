import {
  DownloadConfigArk, DownloadProgressArk, DownloadTaskArk
} from "libohos_app_cangjie_entry.download.so"
import { BookInfoArk, BookPageArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import {
  DownloadStatus, toDownloadStatus
} from "../models/DownloadTypes"
import { XContext } from "../tools/XContext"
import { deleteLocalDownload, updateLocalDownloadPath, updateLocalDownloadStatus } from "../utils/database"
import { DownloadBackgroundTask } from "../utils/backgroundTask"
import { AppNotify } from "../utils/notification"
import { LayoutType } from "../models/HomeTypes"
import { configVM } from "./config"
import { zlibVM } from "./zlib"
import { LinderLog } from "libohos_app_cangjie_entry.applog.so"
import { bookShare } from "../utils/bookShare"

@ObservedV2
export class DownloadVM {
  /** 当前页签下标：`0` 本地下载 / `1` 账户下载。 */
  @Trace segIndex: number = 0

  /** 视图模式：列表流 / 瀑布流（启动时从首选项恢复） */
  @Trace layoutType: LayoutType = LayoutType.WaterFlow

  @Monitor("segIndex")
  segIndexChange() {
    if (this.segIndex == 1) {
      this.reloadAccountHistory()
    }
  }

  // ---------- 本地下载 ----------

  /** 本机的下载任务。 */
  @Trace localEntries: BasicDataSource<DownloadModel> = new BasicDataSource<DownloadModel>()

  /**
   * 删除一条本地下载记录。
   *
   * 先停掉任务再摘列表：还在下载的记录如果只从列表里消失，任务会在后台
   * 继续跑，既占流量也留下一个没人能看到的进度。库里那条记录同步删掉。
   */
  removeEntry(model: DownloadModel): void {
    model.cancel()

    const list = this.localEntries
    for (let i = 0; i < list.totalCount(); i++) {
      if (list.getData(i) === model) {
        list.deleteData(i)
        break
      }
    }

    deleteLocalDownload(model.downloadID).catch(() => {
      // 失败已在 deleteLocalDownload 内部记日志，这里只兜住 Promise
    })
  }

  // ---------- 账户下载历史 ----------

  /** 账户下载过的书。 */
  @Trace accountBooks: BasicDataSource<BookInfoArk> = new BasicDataSource<BookInfoArk>()

  /** 账户历史是否正在加载首屏（骨架屏依据）。 */
  @Trace accountLoading: boolean = false

  /** 账户历史是否已经拉过一次。 */
  @Trace accountLoadedOnce: boolean = false

  /** 账户历史是否还有下一页。 */
  @Trace accountHasMore: boolean = true

  /** 账户历史首屏是否加载失败（用于显示失败占位）。 */
  @Trace accountFailed: boolean = false

  /** 账户历史当前已加载到第几页（服务端从 1 开始）。 */
  @Trace accountPage: number = 0

  // ---------- 账户历史：请求 ----------

  /**
   * 进入账户页签时调用。
   *
   * **每次都从第一页重拉**，不做「已拉过就跳过」的缓存：
   * 下载历史会随用户操作变化（别的设备下过、刚下完的刚入库），
   * 每次切进来都拿最新的才对得上。
   */
  reloadAccountHistory(): void {
    // 先置「加载中」再清数据：反过来会有一帧「数据空 + 不在加载」，
    // 视图那一帧会判定成「没有下载历史」而闪一下空态
    this.accountLoading = true
    this.accountBooks.clearData()
    this.accountHasMore = true
    this.accountLoadedOnce = false
    this.accountPage = 0
    this.loadAccountHistory(1, true)
  }

  /** 触底加载下一页；正在加载或没有更多时直接返回。 */
  loadMoreAccountHistory(): void {
    if (this.accountLoading || !this.accountHasMore) {
      return
    }
    this.loadAccountHistory(this.accountPage + 1, false)
  }

  /**
   * 拉指定页。
   *
   * @param page 页码，从 1 开始
   * @param replace `true` 时替换列表（首屏/重拉），`false` 时追加（翻页）
   */
  private async loadAccountHistory(page: number, replace: boolean): Promise<void> {
    // 账户下载历史必须登录才能拉，未登录直接拦下并复位加载态
    if (!await zlibVM.requireLogin()) {
      this.accountLoading = false
      this.accountFailed = false
      // 未登录时账户页签没有任何内容可展示，退回「本地下载」，
      // 否则用户会停在一个空页签上，不管在提示框里点哪个按钮
      this.segIndex = 0
      return
    }
    if (this.accountLoading && this.accountPage !== 0) {
      // 已经在翻页途中就不再叠加请求；首屏重拉（accountPage 已归零）允许进来
      return
    }
    this.accountLoading = true
    this.accountFailed = false
    // 只有翻页才提示；首屏加载没有用户主动触发，弹 toast 反而打扰
    if (page >= 2) {
      XContext.toast(XContext.getStringFromResource($r('app.string.common_loading_page'), page))
    }
    zlibVM.client.getAccountDownloadHistory((res: BookPageArk) => {
      this.accountLoading = false
      this.accountLoadedOnce = true
      this.accountPage = page
      if (replace) {
        this.accountBooks.clearData()
      }
      this.accountBooks.pushAllData(res.books)
      this.accountHasMore = res.pagination.hasMore
    }, page, (error: string) => {
      this.accountLoading = false
      this.accountLoadedOnce = true
      // 只有首屏失败才判定整体失败并把列表标为到底；
      // 翻页失败保留 `accountHasMore`，用户再滑到底能重新请求
      if (page <= 1) {
        this.accountFailed = true
        this.accountHasMore = false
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
}

export const downloadVM = new DownloadVM()


@ObservedV2
export class DownloadModel {
  bookInfo: BookInfoArk
  private task: DownloadTaskArk | undefined = undefined
  private readonly log: LinderLog = new LinderLog('Download')

  /** 数据库里那条记录的自增主键；0 表示还没入库（或入库失败）。 */
  @Trace downloadID: number = 0

  /** 下载时间，毫秒时间戳；从库里还原时用库里的值覆盖。 */
  @Trace downloadTime: number = Date.now()

  /** 落盘后的完整路径；书架用它判断文件还在不在。 */
  @Trace filePath: string = ''

  /**
   * 下载时由下载地址接口给出的文件名（`downloadInfo.fileName`，含扩展名）。
   *
   * 下载列表展示与本地历史入库都以它为准：同一本书的不同格式版本
   * 文件名可能和图书详情的标题不一致。
   */
  @Trace fileName: string = ''

  // 百分比，保留两位小数（0..100）。
  @Trace progress: number = 0
  // 格式化速度，如 `1.25 MB/s`。
  @Trace speed: string = ''
  // 格式化已下载量，如 `1.25 MB`。
  @Trace downloadSize: string = ''
  // 格式化总量，如 `1.25 MB`。
  @Trace totalSize: string = ''

  @Trace status: DownloadStatus = DownloadStatus.Checking

  @Trace canDownload:boolean = true

  /** 上一次发通知的进度百分比，用来节流（每 1% 才刷一次通知） */
  private notifiedProgress: number = -1

  /** 本任务是否已计入后台长时任务，避免重复计数 */
  private taskRunning: boolean = false

  /**
   * @param bookInfo 书籍信息
   * @param task 下载任务。从本地历史里还原出来的记录没有任务，只作展示用
   */
  public constructor(bookInfo: BookInfoArk, task?: DownloadTaskArk) {
    this.bookInfo = bookInfo
    this.canDownload = true
    this.task = task
    if (task === undefined) {
      this.canDownload = false
      return
    }
    task.setProgressCallback((progress) => {
      this.progress = progress.progress
      this.speed = progress.formattedSpeed
      this.downloadSize = progress.formattedDownloaded
      this.totalSize = progress.formattedTotal
      this.notifyProgress()
    })
    task.setStatusCallback((status) => {
      this.status = toDownloadStatus(status)
      // 状态变化同步落库，下次启动才能还原到正确的进度阶段
      updateLocalDownloadStatus(this.downloadID, this.status)
    })
    task.setErrorCallback((error) => {
      // 下载通知开关关闭时不再推送通知；之前已发出的顺手收起
      if (configVM.downloadNotify) {
        AppNotify.downloadFailed(this.downloadID, this.bookInfo.title, error)
      } else {
        AppNotify.cancel(this.downloadID)
      }
      this.endBackgroundTask()
      XContext.openTextDialog({
        title: $r('app.string.common_error'),
        message: error,
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {}
        }
      })
    })
    task.setCompleteCallback((path: string) => {
      this.progress = 100
      this.speed = ""
      this.status = DownloadStatus.Completed
      // 完成回调直接给出最终落盘路径（重名改名后也准确）
      this.applySavePath(path)
      updateLocalDownloadStatus(this.downloadID, this.status)
      if (configVM.downloadNotify) {
        AppNotify.downloadFinished(this.downloadID, this.bookInfo.title, this.filePath)
      } else {
        AppNotify.cancel(this.downloadID)
      }
      this.endBackgroundTask()
      // 设置页「下载完成后打开系统分享面板」开启时，下载完成自动拉起普通华为分享分享书籍文件
      if (configVM.shareAfterDownload) {
        this.shareDownloadedBook(path)
      }
    })

  }

  public start() {
    this.beginBackgroundTask()
    if (configVM.downloadNotify) {
      AppNotify.downloadStarted(this.downloadID, this.bookInfo.title)
    }
    this.task?.start()
  }

  public cancel() {
    AppNotify.cancel(this.downloadID)
    this.endBackgroundTask()
    this.task?.cancel()
  }

  /** 有下载开始：拉起后台长时任务，保证退到后台也能继续下 */
  private beginBackgroundTask(): void {
    if (this.taskRunning) {
      return
    }
    this.taskRunning = true
    DownloadBackgroundTask.onTaskStarted()
  }

  /** 本任务结束（完成/失败/取消）：全部结束时长时任务自动停止 */
  private endBackgroundTask(): void {
    if (!this.taskRunning) {
      return
    }
    this.taskRunning = false
    DownloadBackgroundTask.onTaskEnded()
  }

  /** 进度通知节流：每涨 1% 才更新一次系统通知 */
  private notifyProgress(): void {
    if (!configVM.downloadNotify) {
      return
    }
    if (this.progress - this.notifiedProgress < 1) {
      return
    }
    this.notifiedProgress = this.progress
    AppNotify.downloadProgress(this.downloadID, this.bookInfo.title, this.progress, this.speed)
  }

  /** 记录最终落盘路径并写回数据库（重名改名后也要更新） */
  private applySavePath(path: string): void {
    if (path.length > 0 && path !== this.filePath) {
      this.filePath = path
      updateLocalDownloadPath(this.downloadID, path)
    }
  }

  /** 下载完成后拉起系统普通分享面板，分享刚下载到本地的书籍文件。 */
  private async shareDownloadedBook(path: string): Promise<void> {
    const filePath = path.length > 0 ? path : this.filePath
    if (filePath.length === 0) {
      this.log.warn('下载完成但文件路径为空，无法拉起分享面板')
      return
    }
    const cover = this.bookInfo.cover !== undefined && this.bookInfo.cover !== null ? this.bookInfo.cover : ''
    try {
      const shared = await bookShare.shareDownloadedBook(filePath, this.bookInfo.title ?? '',
        this.bookInfo.author ?? '', cover)
      if (!shared) {
        this.log.warn('下载完成后拉起普通分享面板失败')
      }
    } catch (error) {
      this.log.warn(`下载完成后拉起普通分享面板异常: ${error}`)
    }
  }

  /** 下载时间文本：`YYYY-MM-DD HH:mm`。 */
  public timeText(): string {
    const date = new Date(this.downloadTime)
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ` +
      `${pad(date.getHours())}:${pad(date.getMinutes())}`
  }

}
