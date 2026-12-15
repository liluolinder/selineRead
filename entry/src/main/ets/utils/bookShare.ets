import { url, util } from '@kit.ArkTS'
import { zlib } from '@kit.BasicServicesKit'
import { http } from '@kit.NetworkKit'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from '../tools/XContext'
import {
  huaweiShare,
  HuaweiShareCallbacks,
  HuaweiShareContent,
  HuaweiSharePanelOptions
} from '../tools/HuaweiShare'

/** 分享链接类型：书籍详情 / 书单详情 */
export type BookShareType = 'book' | 'booklist'

/** 书籍分享信息：链接只携带 type + id + hash，接收端用 id/hash 拉取完整详情 */
export interface BookShareInfo {
  id: number
  hash: string
  /** 仅用于本机分享卡片展示，不写入链接 */
  title?: string
  /** 仅用于本机分享卡片展示，不写入链接 */
  author?: string
  /** 仅用于本机分享卡片预览图（书籍封面 URL），不写入链接 */
  cover?: string
  /** 异步封面缓存任务；完成后直接更新触发本次分享的 sharableTarget，不写入链接 */
  coverReady?: Promise<string>
}

/** 书单分享信息：服务端没有按 id 拉取书单详情的接口，链接需携带标题和简介 */
export interface BookListShareInfo {
  id: number
  title: string
  description: string
  /** 书单 hash（从书单 link 提取），获取书单书籍的新接口必须携带 */
  hash?: string
  /** 书单书籍数量，用于目标端首屏信息栏展示（获取不到时可回退已加载条数） */
  booksCount?: number
  /** 仅用于本机分享卡片预览图（书单首本书封面 URL），不写入链接 */
  cover?: string
}

/** 解析 deep link 得到的结果 */
export interface ParsedBookShareLink {
  type: BookShareType
  id: number
  hash?: string
  title?: string
  description?: string
  booksCount?: number
}

/**
 * SelineRead 专属分享二次封装。
 *
 * 底层普通分享 / 碰一碰 / 隔空投送能力在 tools/HuaweiShare.ets（通用，可给其它项目复用）；
 * 这里只放本项目的书籍 / 书单 deep link 规则、分享内容组装和入口。
 *
 * 链接规则：
 * - 书籍：linder://seline.book.read?type=book&id=...&hash=...
 * - 书单：linder://seline.book.read?type=booklist&id=...&title=...&description=<压缩编码>
 * - 兼容旧版无 type 的链接，按书籍处理。
 */
export class BookShare {
  private readonly log: LinderLog = new LinderLog('BookShare')
  /** 与旧版共用的 deep link */
  private static readonly DEEP_LINK_BASE: string = 'linder://seline.book.read'
  /** 压缩简介的编码前缀：z1.<原始 UTF-8 字节数>.<Base64URL(zlib 压缩数据)> */
  private static readonly DESCRIPTION_PREFIX: string = 'z1.'
  /** 当前跨设备分享监听属于哪个页面实例，避免旧页面退出时误关新页面 */
  private activeOwner?: object
  /** 正在进行中的封面下载任务，同一 URL 复用，避免重复请求 */
  private coverTasks: Map<string, Promise<string>> = new Map<string, Promise<string>>()

  // ---------------- 书籍 ----------------

  /** 生成书籍 deep link：只携带 type=book、id、hash。 */
  buildBookDeepLink(book: BookShareInfo): string {
    const link: url.URL = url.URL.parseURL(BookShare.DEEP_LINK_BASE)
    link.params.append('type', 'book')
    link.params.append('id', `${book.id}`)
    link.params.append('hash', book.hash)
    return link.toString()
  }

  /** 组装书籍分享内容：卡片展示标题/作者，链接只含 type + id + hash。 */
  buildBookContent(book: BookShareInfo): HuaweiShareContent {
    const content: HuaweiShareContent = {
      url: this.buildBookDeepLink(book),
      label: 'HYPERLINK'
    }
    if (book.title !== undefined && book.title.length > 0) {
      content.title = book.title
    }
    if (book.author !== undefined && book.author.length > 0) {
      content.description = book.author
    }
    if (book.cover !== undefined && book.cover.length > 0) {
      // 碰一碰 / 隔空投送通过 thumbnailUri 显示书籍封面预览图
      content.thumbnailUri = book.cover
    }
    if (book.coverReady !== undefined) {
      content.thumbnailReady = book.coverReady
    }
    return content
  }

  /** 普通分享面板分享书籍 deep link。 */
  shareBook(book: BookShareInfo, options?: HuaweiSharePanelOptions): Promise<boolean> {
    return huaweiShare.share(this.buildBookContent(book), options)
  }

  // ---------------- 书单 ----------------

  /** 生成书单 deep link：携带 type=booklist、id、title、压缩后的 description。 */
  async buildBookListDeepLink(readlist: BookListShareInfo): Promise<string> {
    const link: url.URL = url.URL.parseURL(BookShare.DEEP_LINK_BASE)
    link.params.append('type', 'booklist')
    link.params.append('id', `${readlist.id}`)
    if (readlist.hash !== undefined && readlist.hash.length > 0) {
      link.params.append('hash', readlist.hash)
    }
    if (readlist.booksCount !== undefined && readlist.booksCount > 0) {
      link.params.append('booksCount', `${readlist.booksCount}`)
    }
    if (readlist.title.length > 0) {
      link.params.append('title', readlist.title)
    }
    const encoded = await this.compressDescription(readlist.description)
    if (encoded.length > 0) {
      link.params.append('description', encoded)
    }
    return link.toString()
  }

  /** 组装书单分享内容（简介经 zlib + Base64URL 压缩编码后再放入链接）。 */
  async buildBookListContent(readlist: BookListShareInfo): Promise<HuaweiShareContent> {
    const content: HuaweiShareContent = {
      url: await this.buildBookListDeepLink(readlist),
      title: readlist.title,
      label: 'HYPERLINK'
    }
    if (readlist.cover !== undefined && readlist.cover.length > 0) {
      // 书单没有独立封面，使用首本书封面作为分享预览图
      content.thumbnailUri = readlist.cover
    }
    return content
  }

  /** 普通分享面板分享书单 deep link。 */
  async shareBookList(readlist: BookListShareInfo, options?: HuaweiSharePanelOptions): Promise<boolean> {
    const content = await this.buildBookListContent(readlist)
    return huaweiShare.share(content, options)
  }

  /**
   * 下载完成后拉起普通华为分享面板，分享已下载到本地的书籍文件。
   * 封面会先尝试落到沙箱作为预览图；封面失败不影响文件分享。
   */
  async shareDownloadedBook(filePath: string, title?: string, author?: string,
    coverUrl?: string): Promise<boolean> {
    const path = filePath.trim()
    if (path.length === 0) {
      this.log.warn('分享已下载书籍失败：文件路径为空')
      return false
    }
    let localCover = ''
    if (coverUrl !== undefined && coverUrl.trim().length > 0) {
      localCover = await this.cacheCover(coverUrl)
    }
    return huaweiShare.shareFile(path, title, author, localCover.length > 0 ? localCover : undefined)
  }

  // ---------------- deep link 解析 ----------------

  /**
   * 解析本应用 deep link（兼容旧版 type 缺失的书籍链接）。
   * 书单简介为 z1 前缀时会先解压；解析失败返回 undefined。
   */
  async parseDeepLink(uri: string): Promise<ParsedBookShareLink | undefined> {
    try {
      const link: url.URL = url.URL.parseURL(uri)
      if (!link.protocol.toLowerCase().startsWith('linder') || link.host !== 'seline.book.read') {
        return undefined
      }
      const idText = link.params.get('id')
      if (idText === null) {
        return undefined
      }
      const id = Number(idText)
      if (!Number.isFinite(id) || id <= 0) {
        return undefined
      }
      const typeParam = link.params.get('type')
      if (typeParam === 'booklist') {
        const title = link.params.get('title') ?? ''
        const hash = link.params.get('hash') ?? ''
        const rawCount = link.params.get('booksCount') ?? ''
        const parsedCount = Number(rawCount)
        const booksCount = Number.isFinite(parsedCount) && parsedCount > 0 ? Math.floor(parsedCount) : 0
        const rawDescription = link.params.get('description') ?? ''
        const description = await this.decompressDescription(rawDescription)
        return {
          type: 'booklist', id: id, hash: hash, title: title, description: description,
          booksCount: booksCount
        }
      }
      // type=book 或旧版没有 type：按书籍处理
      const hash = link.params.get('hash')
      if (hash === null || hash.length === 0) {
        return undefined
      }
      return { type: 'book', id: id, hash: hash }
    } catch (error) {
      this.log.warn(`解析 deep link 失败: ${error}`)
      return undefined
    }
  }

  // ---------------- 碰一碰 / 隔空投送 ----------------

  /** 当前展示书籍的碰一碰 + 隔空投送快捷入口；内部自动转成 deep link 内容。 */
  enableTransferShare(provider: () => BookShareInfo | undefined, callbacks?: HuaweiShareCallbacks,
    owner?: object): void {
    this.activeOwner = owner ?? provider
    huaweiShare.enableAllTransferShare((): HuaweiShareContent | undefined => {
      const book = provider()
      return book === undefined ? undefined : this.buildBookContent(book)
    }, callbacks)
  }

  /**
   * 书单等需要异步预组装内容的页面使用：调用方先 buildBookListContent 得到 content，
   * 注册时同步返回该 content；provider 返回 undefined 时系统会按无内容处理。
   */
  enablePreparedTransferShare(provider: () => HuaweiShareContent | undefined, callbacks?: HuaweiShareCallbacks,
    owner?: object): void {
    this.activeOwner = owner ?? provider
    huaweiShare.enableAllTransferShare(provider, callbacks)
  }

  /** 关闭本项目的碰一碰 / 隔空投送监听；传 owner 时只关闭自己注册的监听。 */
  disableTransferShare(owner?: object): void {
    if (owner !== undefined && this.activeOwner !== owner) {
      return
    }
    this.activeOwner = undefined
    huaweiShare.disableAllTransferShare()
  }

  // ---------------- 封面预览图缓存 ----------------

  /**
   * 把远程书籍封面下载到应用沙箱临时目录，返回可供分享预览使用的沙箱文件 URI。
   * 碰一碰 / 隔空投送的 thumbnailUri 只能读取沙箱文件，不能直接使用远程图片 URL。
   * 下载失败或非 http(s) 地址返回空串，不影响分享链接本身。
   */
  cacheCover(url: string): Promise<string> {
    const remote = url.trim()
    if (remote.length === 0) {
      return Promise.resolve('')
    }
    if (remote.startsWith('file://')) {
      return Promise.resolve(remote)
    }
    if (!remote.startsWith('http://') && !remote.startsWith('https://')) {
      return Promise.resolve('')
    }
    const cached = this.cachedCover(remote)
    if (cached.length > 0) {
      return Promise.resolve(cached)
    }
    const running = this.coverTasks.get(remote)
    if (running !== undefined) {
      return running
    }
    const task = this.downloadCover(remote)
    this.coverTasks.set(remote, task)
    task.then(() => {
      this.coverTasks.delete(remote)
    }, () => {
      this.coverTasks.delete(remote)
    })
    return task
  }

  /** 同步检查封面是否已经在沙箱中；有则返回本地 URI，没有返回空串。 */
  cachedCover(url: string): string {
    const remote = url.trim()
    if (remote.length === 0) {
      return ''
    }
    if (remote.startsWith('file://')) {
      return remote
    }
    if (!remote.startsWith('http://') && !remote.startsWith('https://')) {
      return ''
    }
    try {
      const path = `${XContext.getTempDir()}/share_covers/${this.coverHash(remote)}.${this.coverExtension(remote)}`
      return fileIo.accessSync(path) ? fileUri.getUriFromPath(path) : ''
    } catch (error) {
      return ''
    }
  }

  private async downloadCover(url: string): Promise<string> {
    const request = http.createHttp()
    let tempPath = ''
    try {
  // 预览图放在临时目录，随应用进程生命周期清理
  const dir = `${XContext.getTempDir()}/share_covers`
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true)
      }
      const ext = this.coverExtension(url)
      const path = `${dir}/${this.coverHash(url)}.${ext}`
      if (fileIo.accessSync(path)) {
        return fileUri.getUriFromPath(path)
      }
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 10000,
        readTimeout: 15000,
        usingCache: true
      }
      const response = await request.request(url, options)
      if (response.responseCode !== 200) {
        this.log.warn(`下载封面失败 http=${response.responseCode}`)
        return ''
      }
      const content = response.result
      if (!(content instanceof ArrayBuffer) || content.byteLength === 0) {
        this.log.warn('下载封面失败：返回内容为空或不是二进制数据')
        return ''
      }
      tempPath = `${path}.${Date.now()}.tmp`
      const file = fileIo.openSync(tempPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE |
        fileIo.OpenMode.TRUNC)
      try {
        fileIo.writeSync(file.fd, content)
      } finally {
        fileIo.closeSync(file)
      }
      fileIo.renameSync(tempPath, path)
      tempPath = ''
      this.log.info(`书籍封面已缓存到沙箱 字节=${content.byteLength}`)
      return fileUri.getUriFromPath(path)
    } catch (error) {
      this.log.warn(`下载封面异常: ${error}`)
      if (tempPath.length > 0) {
        try {
          if (fileIo.accessSync(tempPath)) {
            fileIo.unlinkSync(tempPath)
          }
        } catch (cleanupError) {
          this.log.warn(`清理封面临时文件失败: ${cleanupError}`)
        }
      }
      return ''
    } finally {
      request.destroy()
    }
  }

  private coverExtension(url: string): string {
    const clean = url.split('?')[0].split('#')[0]
    const slash = clean.lastIndexOf('/')
    const dot = clean.lastIndexOf('.')
    if (dot > slash) {
      const ext = clean.substring(dot + 1).toLowerCase()
      if (ext === 'jpg' || ext === 'jpeg' || ext === 'png' || ext === 'webp' ||
        ext === 'gif' || ext === 'bmp') {
        return ext
      }
    }
    return 'jpg'
  }

  private coverHash(text: string): string {
    let hash = 0
    for (let i = 0; i < text.length; i++) {
      hash = (hash * 31 + text.charCodeAt(i)) % 2147483647
    }
    return `${hash}_${text.length}`
  }

  // ---------------- 简介压缩编码 ----------------

  /**
   * 书单简介通常很长，直接放进 URL 会被百分号编码成非常长的字符串。
   * 这里先 UTF-8 → zlib 压缩 → Base64URL（去掉 = 填充），并带上原始字节数用于解压。
   * 任一步骤失败时回退为原文，保证内容不丢。
   */
  private async compressDescription(text: string): Promise<string> {
    if (text.length === 0) {
      return ''
    }
    try {
      const encoder: util.TextEncoder = util.TextEncoder.create('utf-8')
      const sourceBytes: Uint8Array = encoder.encodeInto(text)
      const source: ArrayBuffer = sourceBytes.buffer.slice(sourceBytes.byteOffset,
        sourceBytes.byteOffset + sourceBytes.byteLength) as ArrayBuffer
      const zip = zlib.createZipSync()
      const bound: number = await zip.compressBound(sourceBytes.byteLength)
      const dest = new ArrayBuffer(bound)
      const result = await zip.compress(dest, source)
      if (result.status !== zlib.ReturnStatus.OK || result.destLen <= 0) {
        this.log.warn(`书单简介压缩失败 status=${result.status}，回退为原文`)
        return text
      }
      const compressed = new Uint8Array(dest, 0, result.destLen)
      const base64 = new util.Base64Helper()
        .encodeToStringSync(compressed, util.Type.BASIC_URL_SAFE)
        .replace(/=+$/, '')
      const encoded = `${BookShare.DESCRIPTION_PREFIX}${sourceBytes.byteLength}.${base64}`
      this.log.info(`书单简介编码完成 原文=${text.length} 字符 原始字节=${sourceBytes.byteLength} 编码后=${encoded.length}`)
      return encoded
    } catch (error) {
      this.log.warn(`书单简介压缩异常，回退为原文: ${error}`)
      return text
    }
  }

  /** 解压 z1 前缀的简介；非该格式直接按原文返回。 */
  private async decompressDescription(value: string): Promise<string> {
    if (!value.startsWith(BookShare.DESCRIPTION_PREFIX)) {
      return value
    }
    try {
      const body = value.substring(BookShare.DESCRIPTION_PREFIX.length)
      const dot = body.indexOf('.')
      if (dot <= 0) {
        return value
      }
      const originalLength = Number(body.substring(0, dot))
      let base64 = body.substring(dot + 1)
      if (!Number.isFinite(originalLength) || originalLength <= 0 || base64.length === 0) {
        return value
      }
      while (base64.length % 4 !== 0) {
        base64 += '='
      }
      const decoder = new util.Base64Helper()
      const bytes: Uint8Array = decoder.decodeSync(base64, util.Type.BASIC_URL_SAFE)
      const source: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset,
        bytes.byteOffset + bytes.byteLength) as ArrayBuffer
      const zip = zlib.createZipSync()
      const dest = new ArrayBuffer(originalLength)
      const result = await zip.uncompress(dest, source)
      if (result.status !== zlib.ReturnStatus.OK || result.destLen <= 0) {
        this.log.warn(`书单简介解压失败 status=${result.status}`)
        return value
      }
      const textDecoder: util.TextDecoder = util.TextDecoder.create('utf-8')
      return textDecoder.decodeWithStream(new Uint8Array(dest, 0, result.destLen))
    } catch (error) {
      this.log.warn(`书单简介解压异常: ${error}`)
      return value
    }
  }
}

export const bookShare: BookShare = new BookShare()
