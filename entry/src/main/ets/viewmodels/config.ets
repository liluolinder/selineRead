import { ConfigurationConstant } from "@kit.AbilityKit"
import { i18n } from "@kit.LocalizationKit"
import { notificationManager } from "@kit.NotificationKit"
import { LinderLog } from "libohos_app_cangjie_entry.applog.so"
import { IndexTabMode } from "../models/IndexTabMode"
import { XContext } from "../tools/XContext"
import { XPreferencesManager } from "../tools/XPreferences"

@ObservedV2
export class ConfigVM {
  //主页Tab的模式 仅宽屏可用
  @Trace indexTabMode: IndexTabMode = IndexTabMode.SideBar

  // ---------- 显示设置 ----------

  /** 深浅色：0 跟随系统 / 1 深色 / 2 浅色 */
  @Trace colorModeIndex: number = 0

  /** 语言：0 跟随系统 / 1 简体中文 / 2 English */
  @Trace languageIndex: number = 0

  // ---------- 下载设置 ----------

  /** 下载时是否显示通知 */
  @Trace downloadNotify: boolean = true

  /** 下载完成后是否打开系统分享面板（预留） */
  @Trace shareAfterDownload: boolean = false

  // ---------- WebDAV 设置（当前仅保存设置，暂未接入服务） ----------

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

  /** 下载时是否已经向用户询问/引导过系统通知权限（首次弹授权框，之后再需要时打开系统通知设置） */
  notificationAsked: boolean = false
  /** 是否正在等待授权弹窗 / 系统通知设置返回，防止连点重复拉起 */
  private notifyBusy: boolean = false
  /** 本次运行期间是否见过系统通知权限处于开启状态（用于区分首次未授权和授权后被系统关掉） */
  private notifyPermissionObservedEnabled: boolean = false
  /** 已应用的深浅色 / 语言，避免初始化赋值触发 @Monitor 再次执行 */
  appliedColorModeIndex: number = -1
  appliedLanguageIndex: number = -1

  /** 用户切换深浅色 */
  @Monitor('colorModeIndex')
  colorModeChange(): void {
    if (this.colorModeIndex === this.appliedColorModeIndex) {
      return
    }
    this.appliedColorModeIndex = this.colorModeIndex
    this.applyColorMode()
  }

  /** 用户切换语言 */
  @Monitor('languageIndex')
  languageChange(): void {
    if (this.languageIndex === this.appliedLanguageIndex) {
      return
    }
    this.appliedLanguageIndex = this.languageIndex
    this.applyLanguage()
  }

  /** 当前选择对应的系统 ColorMode 值。 */
  colorMode(): ConfigurationConstant.ColorMode {
    switch (this.colorModeIndex) {
      case 1:
        return ConfigurationConstant.ColorMode.COLOR_MODE_DARK
      case 2:
        return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
      default:
        return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET
    }
  }

  /** 把当前深浅色选择写入首选项并立即应用到整个应用。 */
  applyColorMode(): void {
    XPreferencesManager.putPreferencesValue('SelineRead', 'ColorMode', this.colorModeIndex)
    try {
      XContext.getAbilityContext().getApplicationContext().setColorMode(this.colorMode())
    } catch (error) {
      new LinderLog('Config').error(`设置深浅色失败: ${error}`)
    }
  }

  /** 当前语言选择对应的应用偏好语言；default 表示跟随系统。 */
  languageCode(): string {
    switch (this.languageIndex) {
      case 1:
        return 'zh-CN'
      case 2:
        return 'en-US'
      default:
        return 'default'
    }
  }

  /** 写入语言偏好并调用系统接口（应用语言资源在下次冷启动时按新语言加载）。 */
  applyLanguage(): void {
    XPreferencesManager.putPreferencesValue('SelineRead', 'Language', this.languageIndex)
    try {
      i18n.System.setAppPreferredLanguage(this.languageCode())
      XContext.toast($r('app.string.settings_language_restart'))
    } catch (error) {
      new LinderLog('Config').error(`设置语言失败: ${error}`)
      XContext.toast($r('app.string.settings_language_fail'))
    }
  }

  /** 把下载通知开关写入内存与首选项。 */
  private setDownloadNotifyPref(value: boolean): void {
    this.downloadNotify = value
    XPreferencesManager.putPreferencesValue('SelineRead', 'DownloadNotify', value)
  }

  /**
   * 设置页「下载时打开通知」开关。
   *
   * 默认值是打开，启动时不会主动询问权限；但用户在设置页手动打开开关时，
   * 会立即检查系统通知权限并走授权流程：
   * - 系统权限已开：保存为打开并提示已开启；
   * - 未授权且从未询问过：调用 requestEnableNotification 弹系统授权框；
   * - 之前已询问过仍关闭：按文档改调 openNotificationSettings 打开系统通知设置半模态；
   * 流程结束后以系统真实权限写入应用内开关。关闭开关则只保存为关闭，不弹任何权限界面。
   */
  async setDownloadNotify(enabled: boolean): Promise<void> {
    if (this.notifyBusy) {
      return
    }
    if (!enabled) {
      this.setDownloadNotifyPref(false)
      return
    }
    this.notifyBusy = true
    // 先乐观置为打开，这样用户拒绝授权/从设置页退出时再由 true 变回 false，
    // Toggle 绑定的是 @Trace 值，只有真正发生变化才会把开关视觉状态收回来。
    this.setDownloadNotifyPref(true)
    try {
      const context = XContext.getAbilityContext()
      if (await notificationManager.isNotificationEnabled()) {
        this.notifyPermissionObservedEnabled = true
        XContext.toast($r('app.string.settings_notify_enabled'))
        return
      }
      if (!this.notificationAsked) {
        this.markNotificationAsked()
        try {
          await notificationManager.requestEnableNotification(context)
        } catch (error) {
          new LinderLog('Config').warn(`requestEnableNotification 未完成: ${error}`)
        }
      } else {
        try {
          const setting = await notificationManager.openNotificationSettingsWithResult(context)
          if (setting.notificationEnabled !== undefined) {
            this.notifyPermissionObservedEnabled = setting.notificationEnabled
            this.setDownloadNotifyPref(setting.notificationEnabled)
            XContext.toast(setting.notificationEnabled ? $r('app.string.settings_notify_enabled')
              : $r('app.string.settings_notify_denied'))
            return
          }
        } catch (error) {
          new LinderLog('Config').warn(`openNotificationSettingsWithResult 未完成: ${error}`)
        }
      }
      const allowed: boolean = await notificationManager.isNotificationEnabled()
      if (allowed) {
        this.notifyPermissionObservedEnabled = true
      }
      this.setDownloadNotifyPref(allowed)
      XContext.toast(allowed ? $r('app.string.settings_notify_enabled') : $r('app.string.settings_notify_denied'))
    } catch (error) {
      new LinderLog('Config').error(`检查通知权限失败: ${error}`)
      this.setDownloadNotifyPref(false)
      XContext.toast($r('app.string.settings_notify_denied'))
    } finally {
      this.notifyBusy = false
    }
  }

  /**
   * 应用回到前台时校准系统通知权限：用户在系统设置里把本应用通知关掉后，
   * 同步关闭应用内「下载时打开通知」并写回首选项。
   *
   * 首次安装默认打开、但系统权限还没申请过（notificationAsked=false 且从未见过权限开启）时
   * 不在这里关闭，保留默认打开，等用户真正下载或手动打开开关时再申请授权。
   */
  async syncDownloadNotifyWithSystem(): Promise<void> {
    if (!this.downloadNotify || this.notifyBusy) {
      return
    }
    try {
      const enabled: boolean = await notificationManager.isNotificationEnabled()
      if (enabled) {
        this.notifyPermissionObservedEnabled = true
        return
      }
      if (this.notificationAsked || this.notifyPermissionObservedEnabled) {
        new LinderLog('Config').warn('检测到系统通知权限已关闭，同步关闭下载通知开关')
        this.setDownloadNotifyPref(false)
      }
    } catch (error) {
      new LinderLog('Config').warn(`校准系统通知权限失败: ${error}`)
    }
  }

  /** 下载时首次向用户申请系统通知权限前调用，记下「已经询问过」。 */
  markNotificationAsked(): void {
    this.notificationAsked = true
    XPreferencesManager.putPreferencesValue('SelineRead', 'NotificationAsked', true)
  }

  /**
   * 下载时发现系统通知权限仍未授权（用户拒绝，或之后在系统设置里关掉）：
   * 同步关闭应用内「下载时打开通知」开关并写入首选项，避免界面仍显示已勾选但通知发不出去。
   */
  disableDownloadNotifyAfterDenied(): void {
    new LinderLog('Config').warn('系统通知权限已关闭，同步关闭下载通知开关')
    this.setDownloadNotifyPref(false)
  }

  /** 下载完成后打开系统分享面板开关（预留，仅保存设置）。 */
  setShareAfterDownload(enabled: boolean): void {
    this.shareAfterDownload = enabled
    XPreferencesManager.putPreferencesValue('SelineRead', 'ShareAfterDownload', enabled)
  }

  // ---------- WebDAV 设置 ----------

  /** 保存 WebDAV 启动开关；暂未真正启动或停止服务。 */
  setWebdavEnabled(enabled: boolean): void {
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

  /** 保存 WebDAV 账户名与密码；暂未真正应用到服务。 */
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
}

export const configVM = new ConfigVM()
