import {
  WebdavServerArk,
  WebDavUserArk,
  WebDavStartupResultArk,
  WebDavRuntimeErrorArk
} from 'libohos_app_cangjie_entry.webdav.so'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from '../tools/XContext'
import { XPreferencesManager } from '../tools/XPreferences'
import { DownloadBackgroundTask } from '../utils/backgroundTask'

/** 等待 WebDAV 启动结果的超时时间；超时后回收半启动状态，避免界面一直停在启动中 */
const WEBDAV_START_TIMEOUT_MS: number = 8000

interface StartupWaiter {
  server: WebdavServerArk
  finish: (result: WebDavStartupResultArk | null) => void
}

/**
 * WebDAV 服务管理器。
 *
 * - 持有 WebDAV 的全部配置项（开关、访问范围、端口、账户密码、匿名访问），
 *   由 initPreference 在软件启动时从首选项加载；访问范围决定监听 127.0.0.1 或 0.0.0.0、
 *   监听端口、账户密码、匿名访问都原样交给仓颉侧 WebDavServer。
 * - WebDAV 开启期间持有后台保活（见 DownloadBackgroundTask），下载全部结束也不会停止长时任务；
 *   关闭后释放保活，若还有下载在跑则等最后一个下载结束再停止长时任务。
 * - 服务启动失败或运行期异常时回滚开关与保活状态，保证界面显示与实际服务一致。
 */
@ObservedV2
export class WebdavService {

  // ---------- WebDAV 配置 ----------

  /** 是否启动 WebDAV。 */
  @Trace webdavEnabled: boolean = false

  /** 访问范围：0 仅本机（127.0.0.1）/ 1 局域网（0.0.0.0）。 */
  @Trace webdavAccessScope: number = 1

  /** 监听端口，范围 1–65535。 */
  @Trace webdavPort: number = 8080

  /** WebDAV 访问账户。 */
  @Trace webdavUsername: string = 'SelineRead'

  /** WebDAV 访问密码。 */
  @Trace webdavPassword: string = 'SelineRead'

  /** 是否允许匿名访问；开启后不需要账户和密码。 */
  @Trace webdavAnonymous: boolean = false

  private readonly log: LinderLog = new LinderLog('WebdavService')
  private server?: WebdavServerArk
  private running: boolean = false
  private waiter?: StartupWaiter

  /** 是否正在启动/关闭；设置页据此禁用开关，避免切换过程中重复操作 */
  @Trace busy: boolean = false

  /** 当前可供客户端访问的完整 URL 列表（已过滤 0.0.0.0 这类通配监听地址；局域网模式额外包含 127.0.0.1） */
  @Trace urls: string[] = []

  /** 保存 WebDAV 启动开关（真实启停由 setEnabled 负责，并同步写回首选项）。 */
  private setWebdavEnabled(enabled: boolean): void {
    this.webdavEnabled = enabled
    XPreferencesManager.putPreferencesValue('SelineRead', 'WebdavEnabled', enabled)
  }

  /** 访问范围变化时写入首选项。 */
  @Monitor('webdavAccessScope')
  webdavAccessScopeChange(): void {
    XPreferencesManager.putPreferencesValue('SelineRead', 'WebdavAccessScope', this.webdavAccessScope)
  }

  /** 保存合法的 WebDAV 监听端口。 */
  setWebdavPort(port: number): void {
    this.webdavPort = port
    XPreferencesManager.putPreferencesValue('SelineRead', 'WebdavPort', port)
  }

  /** 保存 WebDAV 账户名与密码，下次启动服务时生效。 */
  setWebdavCredentials(username: string, password: string): void {
    this.webdavUsername = username
    this.webdavPassword = password
    XPreferencesManager.putPreferencesValue('SelineRead', 'WebdavUsername', username)
    XPreferencesManager.putPreferencesValue('SelineRead', 'WebdavPassword', password)
  }

  /** 保存 WebDAV 匿名访问开关；关闭匿名时继续沿用已保存的账户密码。 */
  setWebdavAnonymous(enabled: boolean): void {
    this.webdavAnonymous = enabled
    XPreferencesManager.putPreferencesValue('SelineRead', 'WebdavAnonymous', enabled)
  }

  /** 软件启动时调用：首选项里 WebdavEnabled 为 true 才实际启动服务并开启后台长时任务 */
  async startIfEnabled(): Promise<void> {
    if (!this.webdavEnabled) {
      this.log.info('WebdavEnabled=false，不启动 WebDAV 服务')
      return
    }
    this.log.info('检测到 WebdavEnabled=true，按已保存的配置启动 WebDAV 服务')
    await this.start()
  }

  /**
   * 设置页开关：enabled=true 用当前配置启动服务；false 停止服务并释放 WebDAV 保活。
   * 返回值表示是否已处于期望状态，失败时界面据此提示用户。
   */
  async setEnabled(enabled: boolean): Promise<boolean> {
    if (this.busy) {
      this.log.warn(`WebDAV 正在切换状态，忽略重复操作 enabled=${enabled}`)
      return this.webdavEnabled === enabled
    }
    return enabled ? this.start() : this.stop()
  }

  private async start(): Promise<boolean> {
    if (this.running) {
      return true
    }
    if (this.busy) {
      return false
    }
    this.busy = true
    // 先落开关：启动过程中设置项即置灰，避免用户修改正在使用的监听/认证配置
    this.setWebdavEnabled(true)
    let holdAcquired: boolean = false
    try {
      // 下载目录由系统预授权的应用下载目录直接给出，无需用户交互
      const rootPath: string = await XContext.getDownloadFolderPath()
      const host: string = this.webdavAccessScope === 1 ? '0.0.0.0' : '127.0.0.1'
      const port: number = this.webdavPort
      const anonymous: boolean = this.webdavAnonymous
      const users: WebDavUserArk[] = anonymous
        ? []
        : [new WebDavUserArk(this.webdavUsername, this.webdavPassword)]
      // 匿名访问必须显式关闭认证；非匿名时带上首选项里的账户与密码
      const enableAuth: boolean = !anonymous

      // 先持有保活：启动中及运行期间，即使最后一个下载结束也不会停止长时任务
      DownloadBackgroundTask.onWebdavStarted()
      holdAcquired = true

      const server: WebdavServerArk = new WebdavServerArk(rootPath, host, port, users, enableAuth)
      this.server = server
      server.setOnStartUpCallback((result: WebDavStartupResultArk) => {
        this.handleStartup(server, result)
      })
      server.setRuntimeErrorCallback((error: WebDavRuntimeErrorArk) => {
        this.handleRuntimeError(server, error)
      })
      this.log.info(`启动 WebDAV：root=${rootPath} host=${host} port=${port} auth=${enableAuth} users=${users.length}`)

      const result: WebDavStartupResultArk | null = await this.waitForStartup(server)
      if (result === null) {
        throw new Error('等待 WebDAV 启动结果超时')
      }
      if (!result.success) {
        const detail: string = result.message.length > 0 ? result.message : `${result.failureCode} ${result.hint}`
        throw new Error(detail)
      }

      this.running = true
      this.urls = WebdavService.pickAccessibleUrls(result.urls, this.webdavAccessScope === 1, result.scheme,
        result.port)
      this.log.info(
        `WebDAV 已就绪：${result.url}，可访问地址=${this.urls.join(', ')} phase=${result.phase}`)
      return true
    } catch (error) {
      const message: string = error instanceof Error ? error.message : `${error}`
      this.log.error(`WebDAV 启动失败: ${message}`)
      this.waiter = undefined
      this.running = false
      this.urls = []
      const failed: WebdavServerArk | undefined = this.server
      this.server = undefined
      this.setWebdavEnabled(false)
      if (holdAcquired) {
        DownloadBackgroundTask.onWebdavStopped()
      }
      if (failed !== undefined) {
        try {
          failed.shutdown()
        } catch (cleanupError) {
          this.log.warn(`清理启动失败的 WebDAV 服务时出错: ${cleanupError}`)
        }
      }
      return false
    } finally {
      this.busy = false
    }
  }

  private async stop(): Promise<boolean> {
    if (!this.running && this.server === undefined) {
      // 本来就没有运行：仍把开关与保活对齐到关闭状态
      this.setWebdavEnabled(false)
      DownloadBackgroundTask.onWebdavStopped()
      return true
    }
    this.busy = true
    try {
      const server: WebdavServerArk | undefined = this.server
      this.log.info('正在关闭 WebDAV 服务')
      if (server !== undefined) {
        server.shutdown()
      }
      // 关闭期间若还有启动结果/运行期异常回调，因 server 已不匹配而被忽略
      this.waiter = undefined
      this.server = undefined
      this.running = false
      this.urls = []
      this.setWebdavEnabled(false)
      // 释放 WebDAV 保活；若仍有下载在跑，长时任务会继续保持到最后一个下载结束
      DownloadBackgroundTask.onWebdavStopped()
      this.log.info('WebDAV 服务已关闭')
      return true
    } catch (error) {
      this.log.error(`关闭 WebDAV 服务失败: ${error}`)
      return false
    } finally {
      this.busy = false
    }
  }

  /** 启动服务并等待首条启动结果；超时或 start 同步抛错都返回 null */
  private waitForStartup(server: WebdavServerArk): Promise<WebDavStartupResultArk | null> {
    return new Promise<WebDavStartupResultArk | null>((resolve) => {
      let settled: boolean = false
      let timer: number = -1
      const finish = (result: WebDavStartupResultArk | null): void => {
        if (settled) {
          return
        }
        settled = true
        clearTimeout(timer)
        if (this.waiter !== undefined && this.waiter.server === server) {
          this.waiter = undefined
        }
        resolve(result)
      }
      timer = setTimeout(() => {
        this.log.error(`等待 WebDAV 启动结果超过 ${WEBDAV_START_TIMEOUT_MS}ms`)
        finish(null)
      }, WEBDAV_START_TIMEOUT_MS)
      this.waiter = { server: server, finish: finish }
      try {
        server.start()
      } catch (error) {
        this.log.error(`调用 WebDAV start 失败: ${error}`)
        finish(null)
      }
    })
  }

  private handleStartup(server: WebdavServerArk, result: WebDavStartupResultArk): void {
    this.log.info(
      `WebDAV 启动回调：success=${result.success} phase=${result.phase} address=${result.address} message=${result.message}`)
    if (this.waiter !== undefined && this.waiter.server === server) {
      this.waiter.finish(result)
    }
  }

  private handleRuntimeError(server: WebdavServerArk, error: WebDavRuntimeErrorArk): void {
    if (this.server !== server) {
      return
    }
    this.log.error(
      `WebDAV 运行期异常：${error.message} phase=${error.phase} address=${error.host}:${error.port} stage=${error.failureStage} code=${error.failureCode}`)
    if (this.waiter !== undefined && this.waiter.server === server) {
      // 启动阶段失败，交给 start() 的 catch 统一回收
      this.waiter.finish(null)
      return
    }
    // 服务已意外停止：回滚开关与保活，避免界面仍显示开启但实际不再监听
    this.server = undefined
    this.running = false
    this.urls = []
    this.setWebdavEnabled(false)
    DownloadBackgroundTask.onWebdavStopped()
    XContext.toast(`WebDAV 服务异常停止：${error.message}`)
  }

  /**
   * 去掉 0.0.0.0 / [::] 这类不能直接填进客户端地址栏的通配监听地址。
   * 局域网模式监听的是 0.0.0.0，本机回环 127.0.0.1 同样可以连接，因此补上回环地址。
   */
  private static pickAccessibleUrls(urls: string[], includeLoopback: boolean, scheme: string,
    port: number): string[] {
    const result: string[] = []
    if (urls !== undefined) {
      for (const url of urls) {
        if (url.includes('://0.0.0.0') || url.includes('://[::]')) {
          continue
        }
        result.push(url)
      }
    }
    if (includeLoopback) {
      const loopback: string = `${scheme.length > 0 ? scheme : 'http'}://127.0.0.1:${port}`
      if (!result.includes(loopback)) {
        result.push(loopback)
      }
    }
    return result
  }
}

export const webdavService = new WebdavService()
