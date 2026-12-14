import { notificationManager } from '@kit.NotificationKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from '../tools/XContext'

/** 通知内容选项 */
export interface NotifyOptions {
  /** 标题 */
  title: string
  /** 正文 */
  text: string
  /** 附加说明（小字） */
  additionalText?: string
  /** 通知槽位，默认 CONTENT_INFORMATION（普通内容通知） */
  slotType?: notificationManager.SlotType
  /** 常驻通知（用户不能左右滑掉），默认 false */
  ongoing?: boolean
  /** 桌面图标角标数字，<=0 不显示 */
  badgeNumber?: number
  /** 通知分组，同组便于批量管理，默认 seline.notify */
  groupName?: string
  /** 系统预置模板（如下载进度 downloadTemplate），不传则用普通文本样式 */
  template?: notificationManager.NotificationTemplate
}

/**
 * 系统通知封装：发布 / 更新 / 删除。
 *
 * 用法：
 * ```ts
 * const id = await SRNotification.publish({ title: '下载完成', text: '三体.epub' })
 * await SRNotification.update(id, { title: '下载完成', text: '已完成 100%' })
 * await SRNotification.cancel(id)     // 不传 id 则清除全部
 * ```
 *
 * 更新走「同 id 重新发布」并带 updateOnly，系统会原地替换通知内容。
 */
export class SRNotification {
  private static readonly log: LinderLog = new LinderLog('Notification')
  private static readonly DEFAULT_GROUP: string = 'seline.notify'
  /** 未显式指定 id 时使用自增 id */
  private static autoId: number = 1000

  /** 确保通知权限已开启；未开启会拉起系统授权弹窗 */
  static async ensureEnabled(): Promise<boolean> {
    try {
      if (await notificationManager.isNotificationEnabled()) {
        return true
      }
      await notificationManager.requestEnableNotification(XContext.getAbilityContext())
      return await notificationManager.isNotificationEnabled()
    } catch (error) {
      SRNotification.log.error(`申请通知权限失败: ${error}`)
      return false
    }
  }

  /** 通知是否已开启（不弹窗） */
  static isEnabled(): boolean {
    try {
      return notificationManager.isNotificationEnabledSync()
    } catch (error) {
      SRNotification.log.error(`读取通知开关失败: ${error}`)
      return false
    }
  }

  /** 发布通知，返回通知 id；未开启或失败返回 -1 */
  static async publish(options: NotifyOptions, id?: number): Promise<number> {
    if (!await SRNotification.ensureEnabled()) {
      SRNotification.log.warn('通知未开启，发布失败')
      return -1
    }
    const notifyId: number = id === undefined ? SRNotification.nextId() : id
    try {
      await notificationManager.publish(SRNotification.buildRequest(notifyId, options, false))
      SRNotification.log.info(`发布通知成功 id=${notifyId}`)
      return notifyId
    } catch (error) {
      SRNotification.log.error(`发布通知失败 id=${notifyId}: ${error}`)
      return -1
    }
  }

  /** 更新通知（同 id 原地替换）；返回是否成功 */
  static async update(id: number, options: NotifyOptions): Promise<boolean> {
    try {
      // 用户可能已在系统设置里关掉通知权限，更新前同样以系统真实开关为准
      if (!await notificationManager.isNotificationEnabled()) {
        SRNotification.log.warn(`通知未开启，跳过更新 id=${id}`)
        return false
      }
      await notificationManager.publish(SRNotification.buildRequest(id, options, true))
      SRNotification.log.info(`更新通知成功 id=${id}`)
      return true
    } catch (error) {
      SRNotification.log.error(`更新通知失败 id=${id}: ${error}`)
      return false
    }
  }

  /** 删除指定通知；不传 id 则删除本应用全部通知 */
  static async cancel(id?: number): Promise<boolean> {
    try {
      if (id === undefined) {
        await notificationManager.cancelAll()
        SRNotification.log.info('已清除全部通知')
      } else {
        await notificationManager.cancel(id)
        SRNotification.log.info(`已删除通知 id=${id}`)
      }
      return true
    } catch (error) {
      SRNotification.log.error(`删除通知失败: ${error}`)
      return false
    }
  }

  private static nextId(): number {
    SRNotification.autoId += 1
    return SRNotification.autoId
  }

  private static buildRequest(id: number, options: NotifyOptions,
    updateOnly: boolean): notificationManager.NotificationRequest {
    const normal: notificationManager.NotificationBasicContent = {
      title: options.title,
      text: options.text
    }
    // additionalText 不能显式传 undefined，系统会报参数类型错误，只有真正有值时再赋
    if (options.additionalText !== undefined) {
      normal.additionalText = options.additionalText
    }
    const content: notificationManager.NotificationContent = {
      notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
      normal: normal
    }
    const request: notificationManager.NotificationRequest = {
      id: id,
      content: content,
      notificationSlotType: options.slotType ?? notificationManager.SlotType.CONTENT_INFORMATION,
      groupName: options.groupName ?? SRNotification.DEFAULT_GROUP,
      isOngoing: options.ongoing ?? false,
      badgeNumber: options.badgeNumber ?? 0
    }
    request.updateOnly = updateOnly
    if (options.template !== undefined) {
      request.template = options.template
    }
    return request
  }
}
