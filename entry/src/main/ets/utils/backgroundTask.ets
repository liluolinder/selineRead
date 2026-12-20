import { wantAgent } from '@kit.AbilityKit'
import { backgroundTaskManager } from '@kit.BackgroundTasksKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from '../tools/XContext'

/**
 * 下载与 WebDAV 共用的后台长时任务（DATA_TRANSFER）。
 *
 * 规则：
 * - 有下载在进行，或 WebDAV 已开启（需要保活）时，长时任务就应处于运行状态；
 * - 每个下载结束（成功/失败/取消）时减一；只有活跃下载数为 0 且 WebDAV 未开启时才停止；
 * - 启动/停止通过串行队列收敛到「期望状态」，等待系统接口返回期间到来的新请求
 *   会在当前操作结束后重新判断，避免启动中被要求停止却残留任务，或停止中来了新下载却不再启动。
 */
export class DownloadBackgroundTask {
  private static readonly log: LinderLog = new LinderLog('BackgroundTask')
  /** 长时任务是否已启动（已成功 startBackgroundRunning） */
  private static running: boolean = false
  /** 是否正在执行启动/停止操作（同一时间只允许一个系统调用在途） */
  private static busy: boolean = false
  /** 操作在途期间是否又来了新的状态变化，需要再对一次账 */
  private static pending: boolean = false
  /** 当前仍在下载的任务数 */
  private static activeCount: number = 0
  /** 设置页里的 WebDAV 是否处于开启状态（开启即持有保活） */
  private static webdavHold: boolean = false

  /** 一个下载任务开始 */
  static onTaskStarted(): void {
    DownloadBackgroundTask.activeCount += 1
    DownloadBackgroundTask.log.info(
      `下载任务开始，活跃下载数=${DownloadBackgroundTask.activeCount}，WebDAV保活=${DownloadBackgroundTask.webdavHold}`)
    void DownloadBackgroundTask.reconcile()
  }

  /** 一个下载任务结束（完成/失败/取消） */
  static onTaskEnded(): void {
    DownloadBackgroundTask.activeCount = Math.max(0, DownloadBackgroundTask.activeCount - 1)
    DownloadBackgroundTask.log.info(
      `下载任务结束，活跃下载数=${DownloadBackgroundTask.activeCount}，WebDAV保活=${DownloadBackgroundTask.webdavHold}`)
    void DownloadBackgroundTask.reconcile()
  }

  /** WebDAV 开启：持有后台保活，最后一个下载结束也不能停止长时任务 */
  static onWebdavStarted(): void {
    DownloadBackgroundTask.webdavHold = true
    DownloadBackgroundTask.log.info('WebDAV 已开启，申请后台保活')
    void DownloadBackgroundTask.reconcile()
  }

  /** WebDAV 关闭：释放保活；若已没有下载则按原规则停止长时任务 */
  static onWebdavStopped(): void {
    DownloadBackgroundTask.webdavHold = false
    DownloadBackgroundTask.log.info('WebDAV 已关闭，释放后台保活')
    void DownloadBackgroundTask.reconcile()
  }

  /** 当前活跃下载数，调试用 */
  static getActiveCount(): number {
    return DownloadBackgroundTask.activeCount
  }

  /** 当前是否因 WebDAV 开启而持有保活，调试用 */
  static isWebdavHeld(): boolean {
    return DownloadBackgroundTask.webdavHold
  }

  /** 是否仍需要长时任务：有下载，或 WebDAV 开启 */
  private static shouldKeepRunning(): boolean {
    return DownloadBackgroundTask.activeCount > 0 || DownloadBackgroundTask.webdavHold
  }

  /**
   * 将系统里的长时任务状态收敛到期望状态。
   * 重复调用只会合并成一次排队；await 期间到来的新状态不会丢失。
   */
  private static async reconcile(): Promise<void> {
    DownloadBackgroundTask.pending = true
    if (DownloadBackgroundTask.busy) {
      return
    }
    DownloadBackgroundTask.busy = true
    try {
      while (DownloadBackgroundTask.pending) {
        DownloadBackgroundTask.pending = false
        const want: boolean = DownloadBackgroundTask.shouldKeepRunning()
        if (want && !DownloadBackgroundTask.running) {
          // 启动失败时保持 running=false，等下一次状态变化再重试，不在循环里空转
          DownloadBackgroundTask.running = await DownloadBackgroundTask.startLongRunning()
        } else if (!want && DownloadBackgroundTask.running) {
          await DownloadBackgroundTask.stopLongRunning()
          DownloadBackgroundTask.running = false
        }
      }
    } catch (error) {
      DownloadBackgroundTask.log.error(`同步后台长时任务状态失败: ${error}`)
    } finally {
      DownloadBackgroundTask.busy = false
    }
  }

  /** 调用系统接口启动长时任务；成功返回 true，失败记录日志并返回 false */
  private static async startLongRunning(): Promise<boolean> {
    try {
      const context = XContext.getAbilityContext()
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: context.abilityInfo.bundleName,
          abilityName: context.abilityInfo.name
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      }
      const agent = await wantAgent.getWantAgent(info)
      await backgroundTaskManager.startBackgroundRunning(context,
        backgroundTaskManager.BackgroundMode.DATA_TRANSFER, agent)
      DownloadBackgroundTask.log.info(
        `启动后台长时任务(DATA_TRANSFER)，活跃下载数=${DownloadBackgroundTask.activeCount}，WebDAV保活=${DownloadBackgroundTask.webdavHold}`)
      return true
    } catch (error) {
      DownloadBackgroundTask.log.error(`启动后台长时任务失败: ${error}`)
      return false
    }
  }

  /** 调用系统接口停止长时任务；即使失败也按原逻辑复位运行标记，后续状态变化可重新申请 */
  private static async stopLongRunning(): Promise<void> {
    try {
      await backgroundTaskManager.stopBackgroundRunning(XContext.getAbilityContext())
      DownloadBackgroundTask.log.info(
        `停止后台长时任务，活跃下载数=${DownloadBackgroundTask.activeCount}，WebDAV保活=${DownloadBackgroundTask.webdavHold}`)
    } catch (error) {
      DownloadBackgroundTask.log.error(`停止后台长时任务失败: ${error}`)
    }
  }
}
