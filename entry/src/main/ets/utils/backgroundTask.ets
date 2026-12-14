import { wantAgent } from '@kit.AbilityKit'
import { backgroundTaskManager } from '@kit.BackgroundTasksKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from '../tools/XContext'

/**
 * 下载用的后台长时任务（DATA_TRANSFER）。
 *
 * 规则：
 * - 第一个下载开始时启动；
 * - 每个下载结束（成功/失败/取消）时减一，减到 0 就停止；
 * - 启动/停止都做了幂等保护，重复调用不会重复申请。
 */
export class DownloadBackgroundTask {
  private static readonly log: LinderLog = new LinderLog('BackgroundTask')
  /** 长时任务是否已启动（已成功 startBackgroundRunning） */
  private static running: boolean = false
  /** 是否正在启动中，防止并发重复申请 */
  private static starting: boolean = false
  /** 当前仍在下载的任务数 */
  private static activeCount: number = 0

  /** 一个下载任务开始 */
  static onTaskStarted(): void {
    DownloadBackgroundTask.activeCount += 1
    DownloadBackgroundTask.ensureRunning()
  }

  /** 一个下载任务结束（完成/失败/取消） */
  static onTaskEnded(): void {
    DownloadBackgroundTask.activeCount = Math.max(0, DownloadBackgroundTask.activeCount - 1)
    if (DownloadBackgroundTask.activeCount === 0) {
      DownloadBackgroundTask.stop()
    }
  }

  /** 当前活跃下载数，调试用 */
  static getActiveCount(): number {
    return DownloadBackgroundTask.activeCount
  }

  private static async ensureRunning(): Promise<void> {
    if (DownloadBackgroundTask.running || DownloadBackgroundTask.starting) {
      return
    }
    DownloadBackgroundTask.starting = true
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
      DownloadBackgroundTask.running = true
      DownloadBackgroundTask.log.info('启动后台长时任务(DATA_TRANSFER)')
    } catch (error) {
      DownloadBackgroundTask.log.error(`启动后台长时任务失败: ${error}`)
    } finally {
      DownloadBackgroundTask.starting = false
    }
  }

  private static async stop(): Promise<void> {
    if (!DownloadBackgroundTask.running) {
      return
    }
    DownloadBackgroundTask.running = false
    try {
      await backgroundTaskManager.stopBackgroundRunning(XContext.getAbilityContext())
      DownloadBackgroundTask.log.info('停止后台长时任务')
    } catch (error) {
      DownloadBackgroundTask.log.error(`停止后台长时任务失败: ${error}`)
    }
  }
}
