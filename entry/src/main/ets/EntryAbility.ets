import { AbilityConstant, UIAbility, Want, wantConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { LinderLog, setLogCallback } from 'libohos_app_cangjie_entry.applog.so';
import { initDownloadLog } from 'libohos_app_cangjie_entry.download.so';
import { BookInfoBriefArk, ReadlistArk } from 'libohos_app_cangjie_entry.zlibrary.so';
import WindowsUtil from './tools/WindowsUtil';
import { XContext } from './tools/XContext';
import { XPreferencesManager } from './tools/XPreferences';
import { continuation } from './tools/Continuation';
import { bookShare, ParsedBookShareLink } from './utils/bookShare';
import { bookContinuation, BookContinuationPayload } from './utils/bookContinuation';
import { initDatabase, readAccount, readLocalDownloadHistory } from './utils/database';
import { initPreference } from './utils/initPreference';
import { BookInfoParam } from './models/BookInfoParam';
import { LogInfo, logVM } from './viewmodels/logInfo';
import { configVM } from './viewmodels/config';
import { indexVM } from './viewmodels';
import { zlibVM } from './viewmodels/zlib';

export default class EntryAbility extends UIAbility {
  /** 冷启动时尚未准备好页面栈，先暂存 deep link，账户与站点加载完成后再跳转 */
  private pendingDeepLink: string = ''
  /** 接续目标端暂存的业务数据，等窗口和页面初始化完成后手动恢复详情页 */
  private pendingContinuation?: BookContinuationPayload
  private windowStageInitialized: boolean = false
  private appInitialized: boolean = false

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    XPreferencesManager.localPreferences(this.context, 'SelineRead');
    XContext.initAbilityContext(this.context)
    initPreference()
    // 默认关闭接续：只有书籍 / 书单详情页加载成功后才注册开启
    continuation.disable()
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION) {
      const log = new LinderLog('Continuation')
      const payload = bookContinuation.extractFromWant(want)
      if (payload !== undefined) {
        this.pendingContinuation = payload
        log.info(`接续冷启动 type=${payload.type} id=${payload.id}`)
      } else {
        log.warn('接续冷启动但未解析到可用业务数据')
      }
    }
    if (want.uri !== undefined && want.uri.length > 0) {
      this.pendingDeepLink = want.uri
    }
  }

  /** 应用已在运行时通过碰一碰 / 隔空投送 / 外链再次拉起，或作为接续目标端热启动。 */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION) {
      const log = new LinderLog('Continuation')
      const payload = bookContinuation.extractFromWant(want)
      if (payload !== undefined) {
        this.pendingContinuation = payload
        // 目标端先把旧页面的注册关掉，等新详情页加载成功后再由页面重新注册
        continuation.disable()
        log.info(`接续热启动 type=${payload.type} id=${payload.id}`)
        if (this.appInitialized) {
          this.openPendingTargets()
        }
      } else {
        log.warn('接续热启动但未解析到可用业务数据')
      }
      return
    }
    if (want.uri === undefined || want.uri.length === 0) {
      return
    }
    if (zlibVM.accountLoaded) {
      this.handleDeepLink(want.uri)
    } else {
      this.pendingDeepLink = want.uri
    }
  }

  /**
   * 源端：系统发起应用接续时回调，把当前页面注册的 provider 数据写入迁移参数。
   * 只有已完成加载并注册的书籍 / 书单详情页才会返回数据，其它状态一律拒绝。
   */
  onContinue(wantParam: Record<string, Object>): AbilityConstant.OnContinueResult {
    const log = new LinderLog('Continuation')
    try {
      // 本项目使用 Navigation，系统不支持自动恢复页面栈，由目标端手动跳转
      wantParam[wantConstant.Params.SUPPORT_CONTINUE_PAGE_STACK_KEY] = false
      if (!continuation.writeTo(wantParam)) {
        log.warn('拒绝接续：当前页面没有可迁移数据')
        return AbilityConstant.OnContinueResult.REJECT
      }
      log.info('已提供应用接续数据')
      return AbilityConstant.OnContinueResult.AGREE
    } catch (error) {
      log.error(`onContinue 异常: ${error}`)
      return AbilityConstant.OnContinueResult.REJECT
    }
  }

  /** 回到前台时校准系统通知权限：用户在系统设置里关闭通知后，同步关闭应用内下载通知开关。 */
  onForeground(): void {
    configVM.syncDownloadNotifyWithSystem()
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.initWindowStage(windowStage)
  }

  /**
   * 接续目标端启动时系统调用此函数而不是 onWindowStageCreate。
   * Navigation 不自动恢复页面栈：冷启动时按正常流程加载根页面，再手动打开接续详情；
   * 热启动时界面仍在，直接消费暂存的接续数据。
   */
  onWindowStageRestore(windowStage: window.WindowStage): void {
    if (this.appInitialized) {
      this.openPendingTargets()
      return
    }
    if (!this.windowStageInitialized) {
      this.initWindowStage(windowStage)
    }
  }

  private initWindowStage(windowStage: window.WindowStage): void {
    this.windowStageInitialized = true
    windowStage.loadContent('Index', (err) => {
      WindowsUtil.initWindow(this.context, windowStage)
      XContext.init(windowStage.getMainWindowSync().getUIContext())
      setLogCallback((level, message) => {
        logVM.logs.pushData(new LogInfo(level, message))
      })
      initDownloadLog()
      initDatabase().then(async () => {
        readLocalDownloadHistory()
        await Promise.all([zlibVM.loadCustomSites(), readAccount()])
        this.appInitialized = true
        await this.openPendingTargets()
      })
    });
    try {
      this.context.getApplicationContext().setColorMode(configVM.colorMode());
    } catch (err) {
    }
  }

  /** 冷启动 / 热启动完成后消费暂存的接续或 deep link 目标。 */
  private async openPendingTargets(): Promise<void> {
    if (this.pendingContinuation !== undefined) {
      const payload = this.pendingContinuation
      this.pendingContinuation = undefined
      bookContinuation.restore(payload)
    }
    await this.openPendingDeepLink()
  }

  private async openPendingDeepLink(): Promise<void> {
    const uri = this.pendingDeepLink
    if (uri.length === 0) {
      return
    }
    this.pendingDeepLink = ''
    await this.handleDeepLink(uri)
  }

  private async handleDeepLink(uri: string): Promise<void> {
    const shared: ParsedBookShareLink | undefined = await bookShare.parseDeepLink(uri)
    if (shared === undefined) {
      new LinderLog('DeepLink').warn(`忽略无法识别的 deep link: ${uri}`)
      return
    }
    const log = new LinderLog('DeepLink')
    if (shared.type === 'booklist') {
      const readlist = new ReadlistArk()
      readlist.id = shared.id
      readlist.hash = shared.hash ?? ''
      readlist.booksCount = shared.booksCount ?? 0
      readlist.title = shared.title ?? ''
      readlist.description = shared.description ?? ''
      log.info(`deep link 打开书单 id=${shared.id} 简介长度=${readlist.description.length}`)
      indexVM.pathStack.pushPathByName('BookListDetail', readlist)
      return
    }
    const brief = new BookInfoBriefArk()
    brief.id = shared.id
    brief.hash = shared.hash ?? ''
    const param: BookInfoParam = { type: 'brief', data: brief }
    log.info(`deep link 打开书籍 id=${shared.id}`)
    indexVM.pathStack.pushPathByName('BookDetail', param)
  }

}
