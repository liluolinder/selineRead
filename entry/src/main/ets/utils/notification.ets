import { notificationManager } from '@kit.NotificationKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { SRNotification } from '../tools/SRNotification'
import { XContext } from '../tools/XContext'
import { configVM } from '../viewmodels/config'

/**
 * 业务层通知：把「下载」这类具体场景封装成固定文案和流程。
 * 通用能力（发布/更新/删除、权限申请）见 tools/SRNotification.ets。
 *
 * 下载使用系统预置的 downloadTemplate 模板（带进度环），
 * 模板数据固定为 title / fileName / progressValue 三个字段。
 */
export class AppNotify {
  /** 系统下载进度模板名 */
  private static readonly DOWNLOAD_TEMPLATE: string = 'downloadTemplate'
  /** 业务 key（如 downloadID）→ 通知 id，保证同一任务复用同一条通知 */
  private static readonly ids: Map<number, number> = new Map<number, number>()
  private static readonly log: LinderLog = new LinderLog('AppNotify')

  /** 读取系统通知开关的真实状态（不弹窗）。 */
  private static async isSystemNotifyEnabled(): Promise<boolean> {
    try {
      return await notificationManager.isNotificationEnabled()
    } catch (error) {
      AppNotify.log.warn(`检查下载通知权限失败: ${error}`)
      return false
    }
  }

  /**
   * 开始下载、准备发第一条通知时的实时授权流程。
   *
   * 应用内开关默认打开；设置页手动打开时会先校验系统权限；真正发通知前这里再实时检查一次：
   * - 应用内开关关闭：不发；
   * - 系统权限已开启：直接发；
   * - 从未询问过且系统未授权：调用 requestEnableNotification 弹系统授权框；
   * - 之前已经询问/引导过一次、现在系统权限仍关闭（期间用户去系统设置关了，或上次拒绝）：
   *   按文档不能再弹授权框，改为 openNotificationSettingsWithResult 打开系统通知设置半模态并等待返回结果；
   * - 流程结束仍未获得授权：同步关闭应用内开关并写回首选项，不再继续尝试发通知。
   */
  private static async prepareDownloadNotify(): Promise<boolean> {
    if (!configVM.downloadNotify) {
      return false
    }
    if (await AppNotify.isSystemNotifyEnabled()) {
      return true
    }
    let resultEnabled: boolean | undefined = undefined
    try {
      const context = XContext.getAbilityContext()
      if (!configVM.notificationAsked) {
        configVM.markNotificationAsked()
        try {
          await notificationManager.requestEnableNotification(context)
        } catch (error) {
          AppNotify.log.warn(`requestEnableNotification 未完成: ${error}`)
        }
      } else {
        try {
          const setting = await notificationManager.openNotificationSettingsWithResult(context)
          resultEnabled = setting.notificationEnabled
        } catch (error) {
          AppNotify.log.warn(`openNotificationSettingsWithResult 未完成: ${error}`)
        }
      }
    } catch (error) {
      AppNotify.log.warn(`申请下载通知权限异常: ${error}`)
    }
    const enabled: boolean = resultEnabled !== undefined ? resultEnabled : await AppNotify.isSystemNotifyEnabled()
    if (enabled) {
      return true
    }
    AppNotify.log.warn('下载通知未获系统授权，同步关闭应用内通知开关')
    configVM.disableDownloadNotifyAfterDenied()
    return false
  }

  /**
   * 下载进行中 / 结束前的实时检查：不弹窗，只以系统真实开关为准。
   * 如果用户中途在系统设置里关掉通知：停止更新/收起已有通知，并同步关闭应用内开关。
   */
  private static async isDownloadNotifyStillAllowed(): Promise<boolean> {
    if (!configVM.downloadNotify) {
      return false
    }
    if (await AppNotify.isSystemNotifyEnabled()) {
      return true
    }
    AppNotify.log.warn('系统通知权限已关闭，停止发送下载通知并同步关闭应用内开关')
    configVM.disableDownloadNotifyAfterDenied()
    return false
  }

  /** 开始下载：常驻进度通知（进度 0），返回通知 id（失败为 -1） */
  static async downloadStarted(key: number, fileName: string): Promise<number> {
    if (!await AppNotify.prepareDownloadNotify()) {
      return -1
    }
    const title = XContext.getStringFromResource($r('app.string.notification_downloading'))
    const id = await SRNotification.publish({
      title: title,
      text: fileName,
      ongoing: true,
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      template: AppNotify.template(title, fileName, 0)
    })
    if (id > 0) {
      AppNotify.ids.set(key, id)
    }
    return id
  }

  /** 更新下载进度（同一通知原地刷新，模板会画进度环） */
  static async downloadProgress(key: number, fileName: string, percent: number, speed: string): Promise<void> {
    const id = AppNotify.ids.get(key)
    if (id === undefined) {
      return
    }
    if (!await AppNotify.isDownloadNotifyStillAllowed()) {
      AppNotify.ids.delete(key)
      await SRNotification.cancel(id)
      return
    }
    const title = XContext.getStringFromResource($r('app.string.notification_downloading'))
    await SRNotification.update(id, {
      title: title,
      text: `${fileName}  ${percent.toFixed(1)}%`,
      additionalText: speed,
      ongoing: true,
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      template: AppNotify.template(title, fileName, percent)
    })
  }

  /** 下载完成：进度置 100（进度环消失），通知可滑走 */
  static async downloadFinished(key: number, fileName: string, path: string): Promise<void> {
    const id = AppNotify.ids.get(key)
    if (id === undefined) {
      return
    }
    const allowed: boolean = await AppNotify.isDownloadNotifyStillAllowed()
    AppNotify.ids.delete(key)
    if (!allowed) {
      await SRNotification.cancel(id)
      return
    }
    const title = XContext.getStringFromResource($r('app.string.notification_download_finished'))
    await SRNotification.update(id, {
      title: title,
      text: fileName,
      additionalText: path,
      ongoing: false,
      template: AppNotify.template(title, fileName, 100)
    })
  }

  /**
   * 下载失败：模板只适合展示进度，先删掉再发一条普通文本通知，
   * 这样失败原因能完整显示。
   */
  static async downloadFailed(key: number, fileName: string, reason: string): Promise<void> {
    const id = AppNotify.ids.get(key)
    if (id === undefined) {
      return
    }
    const allowed: boolean = await AppNotify.isDownloadNotifyStillAllowed()
    AppNotify.ids.delete(key)
    if (!allowed) {
      await SRNotification.cancel(id)
      return
    }
    await SRNotification.cancel(id)
    await SRNotification.publish({
      title: XContext.getStringFromResource($r('app.string.notification_download_failed')),
      text: fileName,
      additionalText: reason,
      ongoing: false,
      slotType: notificationManager.SlotType.SERVICE_INFORMATION
    })
  }

  /** 任务被删除/取消时收起对应通知 */
  static async cancel(key: number): Promise<void> {
    const id = AppNotify.ids.get(key)
    if (id === undefined) {
      return
    }
    AppNotify.ids.delete(key)
    await SRNotification.cancel(id)
  }

  private static template(title: string, fileName: string,
    progressValue: number): notificationManager.NotificationTemplate {
    return {
      name: AppNotify.DOWNLOAD_TEMPLATE,
      data: {
        title: title,
        fileName: fileName,
        progressValue: progressValue
      }
    }
  }
}
