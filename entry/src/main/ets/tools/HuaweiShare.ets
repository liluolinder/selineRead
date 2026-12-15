import { harmonyShare, systemShare } from '@kit.ShareKit'
import { uniformTypeDescriptor } from '@kit.ArkData'
import { fileUri } from '@kit.CoreFileKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from './XContext'

/**
 * 华为分享内容。
 *
 * 优先级：filePath（文件）> url（链接）> text（纯文本）。
 * 文件分享自动根据后缀匹配 UTD，也可通过 utd 显式指定。
 */
export interface HuaweiShareContent {
  /** 分享卡片标题；文件不传时默认使用文件名 */
  title?: string
  /** 分享卡片描述 / 摘要 */
  description?: string
  /** 普通分享和碰一碰可识别的链接（http/https 等） */
  url?: string
  /** 纯文本内容 */
  text?: string
  /** 本地沙箱文件路径（必须是有权限读取的真实文件） */
  filePath?: string
  /** 自定义 UTD，不传时按内容类型自动推断 */
  utd?: string
  /** 缩略图 URI（可选） */
  thumbnailUri?: string
  /** 异步缩略图任务（可选）；完成后只更新收到本次事件的同一个 sharableTarget */
  thumbnailReady?: Promise<string>
  /** 标签，单选模式下展示：HYPERLINK / TEXT / FILE 等 */
  label?: string
}

/** 普通分享面板可选配置 */
export interface HuaweiSharePanelOptions {
  /** 预览样式：链接/文本默认 DEFAULT，文件默认 DETAIL */
  previewMode?: systemShare.SharePreviewMode
  /** 面板锚点组件 id */
  anchor?: string
  /** 面板操作区需要隐藏的系统能力 */
  excludedAbilities?: systemShare.ShareAbilityType[]
}

/** 华为分享事件：knockShare = 碰一碰，gesturesShare = 隔空投送（一抓一放） */
export type HuaweiShareChannel = 'knockShare' | 'gesturesShare'

/** 每次系统请求跨设备分享时，调用方同步返回当前页面可分享的内容 */
export type HuaweiShareContentProvider = () => HuaweiShareContent | undefined

export interface HuaweiShareCallbacks {
  /** 系统跨设备分享调用成功 */
  onShared?: (channel: HuaweiShareChannel, content: HuaweiShareContent) => void
  /** 被拒绝或底层分享失败 */
  onFailed?: (channel: HuaweiShareChannel, message: string) => void
}

/**
 * 华为分享统一封装。
 *
 * 普通分享：share / shareLink / shareText / shareFile，唤起系统分享面板。
 * 碰一碰：enableKnockShare(provider, callbacks)，设备轻碰时由系统回调取数据。
 * 隔空投送：enableGesturesShare(provider, callbacks)，一抓一放时由系统回调取数据。
 * 两者的 provider 在每次事件到来时实时调用，页面切换书籍后无需重新注册。
 */
export class HuaweiShare {
  private readonly log: LinderLog = new LinderLog('HuaweiShare')

  private knockProvider?: HuaweiShareContentProvider
  private knockCallbacks?: HuaweiShareCallbacks
  private knockHandler?: (target: harmonyShare.SharableTarget) => void

  private gesturesProvider?: HuaweiShareContentProvider
  private gesturesCallbacks?: HuaweiShareCallbacks
  private gesturesHandler?: (target: harmonyShare.SharableTarget) => void

  /** 当前设备是否具备华为跨设备分享能力。 */
  isTransferShareSupported(): boolean {
    try {
      return canIUse('SystemCapability.Collaboration.HarmonyShare')
    } catch (error) {
      return false
    }
  }

  // ---------------- 普通分享 ----------------

  /** 唤起系统分享面板（普通分享）；内容为空或面板启动失败返回 false。 */
  async share(content: HuaweiShareContent, options?: HuaweiSharePanelOptions): Promise<boolean> {
    const data = this.buildSharedData(content)
    if (data === undefined) {
      this.log.warn('普通分享失败：没有任何可分享内容')
      return false
    }
    try {
      const controller = new systemShare.ShareController(data)
      const previewMode = options?.previewMode ??
        (content.filePath !== undefined && content.filePath.length > 0
          ? systemShare.SharePreviewMode.DETAIL : systemShare.SharePreviewMode.DEFAULT)
      const showOptions: systemShare.ShareControllerOptions = {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: previewMode
      }
      if (options?.anchor !== undefined) {
        showOptions.anchor = options.anchor
      }
      if (options?.excludedAbilities !== undefined) {
        showOptions.excludedAbilities = options.excludedAbilities
      }
      await controller.show(XContext.getAbilityContext(), showOptions)
      this.log.info('普通分享面板已唤起')
      return true
    } catch (error) {
      this.log.error(`唤起普通分享面板失败: ${error}`)
      return false
    }
  }

  /** 分享链接（超链接） */
  shareLink(url: string, title?: string, description?: string, thumbnailUri?: string): Promise<boolean> {
    const content: HuaweiShareContent = { url: url, label: 'HYPERLINK' }
    if (title !== undefined) content.title = title
    if (description !== undefined) content.description = description
    if (thumbnailUri !== undefined) content.thumbnailUri = thumbnailUri
    return this.share(content)
  }

  /** 分享纯文本 */
  shareText(text: string, title?: string, description?: string): Promise<boolean> {
    const content: HuaweiShareContent = { text: text, label: 'TEXT' }
    if (title !== undefined) content.title = title
    if (description !== undefined) content.description = description
    return this.share(content)
  }

  /** 分享本地文件（PDF / EPUB / AZW3 / TXT 等电子书会按后缀匹配类型，其余按通用电子书处理） */
  shareFile(filePath: string, title?: string, description?: string, thumbnailUri?: string): Promise<boolean> {
    const content: HuaweiShareContent = { filePath: filePath, label: 'FILE' }
    if (title !== undefined) content.title = title
    if (description !== undefined) content.description = description
    if (thumbnailUri !== undefined) content.thumbnailUri = thumbnailUri
    return this.share(content)
  }

  // ---------------- 碰一碰 ----------------

  /** 开启碰一碰分享监听。重复调用会用新的 provider / callbacks 覆盖，不会重复注册系统监听。 */
  enableKnockShare(provider: HuaweiShareContentProvider, callbacks?: HuaweiShareCallbacks): void {
    this.knockProvider = provider
    this.knockCallbacks = callbacks
    if (this.knockHandler !== undefined) {
      return
    }
    if (!this.isTransferShareSupported()) {
      this.log.warn('当前设备不支持碰一碰分享')
      return
    }
    const handler = (target: harmonyShare.SharableTarget): void => {
      this.handleTransferTarget('knockShare', target, this.knockProvider, this.knockCallbacks)
    }
    try {
      harmonyShare.on('knockShare', handler)
      this.knockHandler = handler
      this.log.info('已开启碰一碰分享监听')
    } catch (error) {
      this.log.error(`开启碰一碰分享监听失败: ${error}`)
    }
  }

  /** 关闭碰一碰分享监听并清空内容提供者。 */
  disableKnockShare(): void {
    this.knockProvider = undefined
    this.knockCallbacks = undefined
    if (this.knockHandler === undefined) {
      return
    }
    try {
      harmonyShare.off('knockShare', this.knockHandler)
      this.log.info('已关闭碰一碰分享监听')
    } catch (error) {
      this.log.error(`关闭碰一碰分享监听失败: ${error}`)
    }
    this.knockHandler = undefined
  }

  // ---------------- 隔空投送（一抓一放） ----------------

  /** 开启隔空投送 / 隔空手势分享监听（gesturesShare）。重复调用只更新 provider / callbacks。 */
  enableGesturesShare(provider: HuaweiShareContentProvider, callbacks?: HuaweiShareCallbacks): void {
    this.gesturesProvider = provider
    this.gesturesCallbacks = callbacks
    if (this.gesturesHandler !== undefined) {
      return
    }
    if (!this.isTransferShareSupported()) {
      this.log.warn('当前设备不支持隔空投送分享')
      return
    }
    const handler = (target: harmonyShare.SharableTarget): void => {
      this.handleTransferTarget('gesturesShare', target, this.gesturesProvider, this.gesturesCallbacks)
    }
    try {
      harmonyShare.on('gesturesShare', handler)
      this.gesturesHandler = handler
      this.log.info('已开启隔空投送分享监听')
    } catch (error) {
      this.log.error(`开启隔空投送分享监听失败: ${error}`)
    }
  }

  /** 关闭隔空投送分享监听并清空内容提供者。 */
  disableGesturesShare(): void {
    this.gesturesProvider = undefined
    this.gesturesCallbacks = undefined
    if (this.gesturesHandler === undefined) {
      return
    }
    try {
      harmonyShare.off('gesturesShare', this.gesturesHandler)
      this.log.info('已关闭隔空投送分享监听')
    } catch (error) {
      this.log.error(`关闭隔空投送分享监听失败: ${error}`)
    }
    this.gesturesHandler = undefined
  }

  /** 同时开启碰一碰与隔空投送监听（共用同一份页面内容提供者）。 */
  enableAllTransferShare(provider: HuaweiShareContentProvider, callbacks?: HuaweiShareCallbacks): void {
    this.enableKnockShare(provider, callbacks)
    this.enableGesturesShare(provider, callbacks)
  }

  /** 同时关闭碰一碰与隔空投送监听。 */
  disableAllTransferShare(): void {
    this.disableKnockShare()
    this.disableGesturesShare()
  }

  // ---------------- 内部实现 ----------------

  private handleTransferTarget(channel: HuaweiShareChannel, target: harmonyShare.SharableTarget,
    provider?: HuaweiShareContentProvider, callbacks?: HuaweiShareCallbacks): void {
    let content: HuaweiShareContent | undefined = undefined
    try {
      content = provider?.()
    } catch (error) {
      this.log.error(`${channel} 获取分享内容异常: ${error}`)
    }
    const data = content !== undefined ? this.buildSharedData(content) : undefined
    if (content === undefined || data === undefined) {
      this.log.warn(`${channel} 当前没有可分享内容`)
      this.rejectTarget(channel, target)
      callbacks?.onFailed?.(channel, 'NO_CONTENT_ERROR')
      return
    }
    const sharedContent: HuaweiShareContent = content
    // 按官方调用方式：直接对本次回调的 sharableTarget 调用 updateShareData，不经过全局缓存/Map
    if (sharedContent.thumbnailUri !== undefined && sharedContent.thumbnailUri.length > 0) {
      this.updateTargetThumbnail(channel, target, sharedContent.thumbnailUri, '分享前')
    } else if (sharedContent.thumbnailReady !== undefined) {
      // 封面还在下载：把更新闭包直接绑定到本次回调的 target，缓存完成时只更新这一个目标
      sharedContent.thumbnailReady.then((thumbnailUri: string) => {
        if (thumbnailUri.length > 0) {
          this.updateTargetThumbnail(channel, target, thumbnailUri, '封面缓存完成')
        }
      }).catch((error: Error) => {
        this.log.warn(`${channel} 获取分享预览图失败: ${error.message}`)
      })
    }
    try {
      target.share(data).then(() => {
        this.log.info(`${channel} 分享已发起`)
        callbacks?.onShared?.(channel, sharedContent)
      }).catch((error: Error) => {
        this.log.error(`${channel} 分享失败: ${error.message}`)
        callbacks?.onFailed?.(channel, error.message)
      })
    } catch (error) {
      this.log.error(`${channel} 分享调用异常: ${error}`)
      callbacks?.onFailed?.(channel, `${error}`)
    }
  }

  /** 非阻塞更新指定 sharableTarget 的预览图；可同步调用，也可在 Promise 回调中对捕获的同一个 target 调用。 */
  private updateTargetThumbnail(channel: HuaweiShareChannel, target: harmonyShare.SharableTarget,
    thumbnailUri: string, stage: string): void {
    try {
      target.updateShareData({ thumbnailUri: thumbnailUri }).then(() => {
        this.log.info(`${channel} ${stage}，预览图已更新`)
      }).catch((error: Error) => {
        this.log.warn(`${channel} ${stage}，更新预览图失败: ${error.message}`)
      })
    } catch (error) {
      this.log.warn(`${channel} ${stage}，更新预览图异常: ${error}`)
    }
  }

  private rejectTarget(channel: HuaweiShareChannel, target: harmonyShare.SharableTarget): void {
    try {
      target.reject(harmonyShare.SharableErrorCode.NO_CONTENT_ERROR).catch((error: Error) => {
        this.log.warn(`${channel} 拒绝分享失败: ${error.message}`)
      })
    } catch (error) {
      this.log.warn(`${channel} 拒绝分享异常: ${error}`)
    }
  }

  private buildSharedData(content: HuaweiShareContent): systemShare.SharedData | undefined {
    const record = this.buildRecord(content)
    if (record === undefined) {
      return undefined
    }
    try {
      return new systemShare.SharedData(record)
    } catch (error) {
      this.log.error(`组装分享数据失败: ${error}`)
      return undefined
    }
  }

  private buildRecord(content: HuaweiShareContent): systemShare.SharedRecord | undefined {
    let record: systemShare.SharedRecord
    if (content.filePath !== undefined && content.filePath.trim().length > 0) {
      const uri = new fileUri.FileUri(content.filePath)
      record = {
        utd: content.utd ?? HuaweiShare.resolveFileUtd(content.filePath),
        uri: uri.toString(),
        title: content.title ?? uri.name
      }
    } else if (content.url !== undefined && content.url.trim().length > 0) {
      record = {
        utd: content.utd ?? uniformTypeDescriptor.UniformDataType.HYPERLINK,
        content: content.url,
        title: content.title ?? content.url
      }
    } else if (content.text !== undefined && content.text.length > 0) {
      record = {
        utd: content.utd ?? uniformTypeDescriptor.UniformDataType.TEXT,
        content: content.text
      }
      if (content.title !== undefined) {
        record.title = content.title
      }
    } else {
      return undefined
    }
    if (content.description !== undefined) {
      record.description = content.description
    }
    if (content.thumbnailUri !== undefined) {
      record.thumbnailUri = content.thumbnailUri
    }
    if (content.label !== undefined) {
      record.label = content.label
    }
    return record
  }

  /** 按电子书后缀匹配 UTD；其他文件可按需在 HuaweiShareContent.utd 显式传入。 */
  private static resolveFileUtd(filePath: string): string {
    const dot = filePath.lastIndexOf('.')
    const suffix = dot >= 0 ? filePath.substring(dot + 1).toLowerCase() : ''
    switch (suffix) {
      case 'pdf':
        return uniformTypeDescriptor.UniformDataType.PDF
      case 'epub':
        return uniformTypeDescriptor.UniformDataType.EPUB
      case 'azw3':
        return uniformTypeDescriptor.UniformDataType.AZW3
      case 'mobi':
        return uniformTypeDescriptor.UniformDataType.MOBI
      case 'txt':
        return uniformTypeDescriptor.UniformDataType.TEXT
      case 'jpg':
      case 'jpeg':
        return uniformTypeDescriptor.UniformDataType.JPEG
      case 'png':
        return uniformTypeDescriptor.UniformDataType.PNG
      default:
        return uniformTypeDescriptor.UniformDataType.EBOOK
    }
  }
}

export const huaweiShare: HuaweiShare = new HuaweiShare()
