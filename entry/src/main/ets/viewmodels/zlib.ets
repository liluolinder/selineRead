import { Zlib } from "libohos_app_cangjie_entry.zlibrary.so";
import { LinderLog } from "libohos_app_cangjie_entry.applog.so";
import { BasicDataSource } from "../models/BasicDataSource";
import {
  addCustomSite as dbAddCustomSite,
  chooseAccount,
  deleteCustomSite as dbDeleteCustomSite,
  deleteAccount,
  listCustomSites as dbListCustomSites,
  readAccount,
  updateCustomSiteAddress as dbUpdateCustomSiteAddress
} from "../utils/database";
import { XContext } from "../tools/XContext";
import { XPreferencesManager } from "../tools/XPreferences";
import { indexVM } from "./index";
import { ZlibAccount } from "./ZlibAccount";
import { ZlibCustomSite } from "./ZlibCustomSite";

@ObservedV2
class ZlibVM {

  @Trace accountList:BasicDataSource<ZlibAccount> = new BasicDataSource<ZlibAccount>()

  /** 当前登录使用的账户；为 undefined 表示未登录。 */
  @Trace currentAccount:ZlibAccount | undefined = undefined

  /** 账户表是否已经从库里读过一次。启动时页面可能抢在读库之前渲染。 */
  @Trace accountLoaded:boolean = false

  @Trace showLoginSheet:boolean = false

  // ---------- Zlib 设置 ----------

  /** 自定义站点列表（持久化在数据库表 ZlibCustomSite） */
  @Trace customSites: ZlibCustomSite[] = []

  /** 当前选中的自定义站地址；空串表示使用默认主站 */
  @Trace selectedSite: string = ''

  /** 种子站地址；空串表示关闭自动换站 */
  @Trace seedUrl: string = 'https://zh.test101.ru/'

  /** 自定义站列表是否正在读取 */
  @Trace sitesLoading: boolean = false

  /** 自定义站列表是否已经成功从数据库读过一次 */
  private sitesLoaded: boolean = false

  /** 在途的读取任务，避免启动读取和自动换站同步并发各读一遍导致旧数据回写 */
  private sitesLoadTask: Promise<void> | undefined = undefined

  /** 把某站点设为当前站：更新内存、首选项，并通知客户端换站。 */
  private setCurrentSite(site: ZlibCustomSite): void {
    this.selectedSite = site.address
    XPreferencesManager.putPreferencesValue('SelineRead', 'ZlibCustomSite', site.address)
    this.client.changeCustomUrl(site.address)
  }

  /** 列表只剩一个站点时，它必须作为当前站点。 */
  private ensureLastSiteCurrent(): void {
    if (this.customSites.length === 1) {
      this.setCurrentSite(this.customSites[0])
    }
  }

  /** 从数据库读取自定义站列表（并发调用复用同一个任务）。 */
  loadCustomSites(): Promise<void> {
    if (this.sitesLoadTask === undefined) {
      this.sitesLoadTask = this.doLoadCustomSites().then(() => {
        this.sitesLoadTask = undefined
      }, () => {
        this.sitesLoadTask = undefined
      })
    }
    return this.sitesLoadTask
  }

  private async doLoadCustomSites(): Promise<void> {
    this.sitesLoading = true
    try {
      this.customSites = await dbListCustomSites()
      this.sitesLoaded = true
      if (this.customSites.length === 1) {
        // 只有默认站 / 仅剩最后一站：直接作为当前站点
        this.ensureLastSiteCurrent()
      } else if (this.customSites.length > 1 &&
        (this.selectedSite.length === 0 || !this.customSites.some((item: ZlibCustomSite) => item.address === this.selectedSite))) {
        // 首选项没有有效选中项（例如老库刚补入默认站）：优先默认主站，否则第一个
        const defaultSite = this.customSites.find((item: ZlibCustomSite) => item.address === 'https://bookroom.lifestyle')
        this.setCurrentSite(defaultSite !== undefined ? defaultSite : this.customSites[0])
      }
    } finally {
      this.sitesLoading = false
    }
  }

  /** 规范化站点地址：去空白、去末尾所有 /，用于比较。 */
  private normalizeSiteAddress(address: string): string {
    return address.trim().replace(/\/+$/, '')
  }

  /** 自动换站回调可能早于启动读库完成，先确保列表已经加载。 */
  private async ensureSitesLoaded(): Promise<void> {
    if (this.sitesLoadTask !== undefined) {
      await this.sitesLoadTask
    }
    if (!this.sitesLoaded) {
      await this.loadCustomSites()
    }
  }

  /**
   * 自动换站后，如果新地址和当前选中的地址不一致，用新地址覆盖当前选中：
   * 首选项 ZlibCustomSite、内存数组 customSites、数据库表 ZlibCustomSite 三处同步。
   *
   * - 新地址已经是列表里的另一项：删除旧选中行，选中已有项（避免地址重复）；
   * - 否则把当前选中行的地址改成新地址（数据库 UPDATE + 数组元素就地更新 + 首选项写入）；
   * - 极端情况列表里找不到当前选中项：新增一条并设为当前。
   */
  private async syncSelectedSiteAfterAutoSwitch(newAddress: string): Promise<void> {
    const normalizedNew = this.normalizeSiteAddress(newAddress)
    if (normalizedNew.length === 0) {
      return
    }
    await this.ensureSitesLoaded()
    const oldSelected = this.selectedSite
    if (normalizedNew === this.normalizeSiteAddress(oldSelected)) {
      return
    }
    const selectedIndex = this.customSites.findIndex((item: ZlibCustomSite) =>
      this.normalizeSiteAddress(item.address) === this.normalizeSiteAddress(oldSelected))
    const existingIndex = this.customSites.findIndex((item: ZlibCustomSite) =>
      this.normalizeSiteAddress(item.address) === normalizedNew)

    if (existingIndex >= 0 && existingIndex !== selectedIndex) {
      const newSite: ZlibCustomSite = this.customSites[existingIndex]
      if (selectedIndex >= 0) {
        const oldSite: ZlibCustomSite = this.customSites[selectedIndex]
        const deleted = await dbDeleteCustomSite(oldSite.id)
        if (!deleted) {
          return
        }
        this.customSites = this.customSites.filter((item: ZlibCustomSite) => item.id !== oldSite.id)
      }
      this.selectedSite = newSite.address
      XPreferencesManager.putPreferencesValue('SelineRead', 'ZlibCustomSite', newSite.address)
      new LinderLog('ZlibVM').info(`自动换站同步选中站(已有项) old=${oldSelected} new=${newSite.address}`)
      return
    }

    if (selectedIndex >= 0) {
      const selectedItem: ZlibCustomSite = this.customSites[selectedIndex]
      const updated = await dbUpdateCustomSiteAddress(selectedItem.id, normalizedNew)
      if (!updated) {
        new LinderLog('ZlibVM').error(`自动换站同步数据库失败 id=${selectedItem.id} new=${normalizedNew}`)
        return
      }
      selectedItem.address = normalizedNew
      this.selectedSite = normalizedNew
      XPreferencesManager.putPreferencesValue('SelineRead', 'ZlibCustomSite', normalizedNew)
      new LinderLog('ZlibVM').info(`自动换站同步选中站 id=${selectedItem.id} old=${oldSelected} new=${normalizedNew}`)
      return
    }

    const id = await dbAddCustomSite(normalizedNew)
    if (id < 0) {
      return
    }
    this.customSites = this.customSites.concat([new ZlibCustomSite(id, normalizedNew)])
    this.selectedSite = normalizedNew
    XPreferencesManager.putPreferencesValue('SelineRead', 'ZlibCustomSite', normalizedNew)
    new LinderLog('ZlibVM').info(`自动换站新增选中站 id=${id} old=${oldSelected} new=${normalizedNew}`)
  }

  /** 地址是否合法：非空且以 http:// 或 https:// 开头。 */
  private isValidUrl(address: string): boolean {
    return address.startsWith('http://') || address.startsWith('https://')
  }

  /**
   * 新增一个自定义站（写入 ZlibCustomSite 表）。
   * @returns 是否添加成功
   */
  async addCustomSite(address: string): Promise<boolean> {
    // 去掉首尾空白和末尾所有 /，再统一校验、查重、入库
    const url = address.trim().replace(/\/+$/, '')
    if (!this.isValidUrl(url)) {
      XContext.toast($r('app.string.settings_invalid_url'))
      return false
    }
    for (const site of this.customSites) {
      if (site.address.trim().replace(/\/+$/, '') === url) {
        XContext.toast($r('app.string.settings_site_exists'))
        return false
      }
    }
    const id = await dbAddCustomSite(url)
    if (id < 0) {
      XContext.toast($r('app.string.settings_site_add_failed'))
      return false
    }
    this.customSites = this.customSites.concat([new ZlibCustomSite(id, url)])
    XContext.toast($r('app.string.settings_site_added'))
    return true
  }

  /** 选中一个自定义站：写首选项并切换客户端当前站点。 */
  selectSite(site: ZlibCustomSite): void {
    if (this.selectedSite === site.address) {
      // 已经选中时也确保客户端指向该站点，避免状态不同步
      this.client.changeCustomUrl(site.address)
      return
    }
    this.setCurrentSite(site)
    XContext.toast($r('app.string.settings_site_selected'))
  }

  /** 删除一个自定义站；正在使用或列表最后一个站点不允许删除。 */
  async deleteSite(site: ZlibCustomSite): Promise<void> {
    if (this.selectedSite === site.address) {
      XContext.toast($r('app.string.settings_site_in_use'))
      return
    }
    if (this.customSites.length <= 1) {
      // 最后一个站点不能删，并且要设为当前站点
      this.ensureLastSiteCurrent()
      XContext.toast($r('app.string.settings_site_last'))
      return
    }
    const ok = await dbDeleteCustomSite(site.id)
    if (!ok) {
      return
    }
    this.customSites = this.customSites.filter((item: ZlibCustomSite) => item.id !== site.id)
    // 删除后只剩一个站点时，把它设为当前站点
    if (this.customSites.length === 1) {
      this.ensureLastSiteCurrent()
    }
    XContext.toast($r('app.string.settings_site_deleted'))
  }

  /** 保存种子站（单输入框）：写首选项并更新客户端种子站。空串表示关闭自动换站。 */
  saveSeedUrl(address: string): boolean {
    const url = address.trim()
    if (url.length > 0 && !this.isValidUrl(url)) {
      XContext.toast($r('app.string.settings_invalid_url'))
      return false
    }
    this.seedUrl = url
    XPreferencesManager.putPreferencesValue('SelineRead', 'ZlibSeedUrl', url)
    this.client.changeSeedUrl(url)
    XContext.toast($r('app.string.settings_saved'))
    return true
  }

  /**
   * 切换当前登录账户。
   *
   * 除了记下当前账户，还要把凭证交给底层客户端——后续所有请求都按
   * 新的凭证走，只改 UI 状态的话数据还是旧账号的。
   * 同时把选中关系写回库里，保证下次启动读到的还是这个账户。
   */
  switchAccount(account: ZlibAccount): void {
    if (this.currentAccount !== undefined && this.currentAccount.userID === account.userID) {
      return
    }
    this.currentAccount = account
    account.changeClient()
    chooseAccount(account)
  }

  /**
   * 删除账户：内存列表、数据库各删一份。
   *
   * 删的正好是当前账户时，除了清空 currentAccount，还要通知底层客户端
   * 清掉凭证——否则后续请求还会带着已删除账号的身份发出去。
   */
  removeAccount(account: ZlibAccount): void {
    const list = this.accountList
    for (let i = 0; i < list.totalCount(); i++) {
      if (list.getData(i).userAccount === account.userAccount) {
        list.deleteData(i)
        break
      }
    }

    const isCurrent: boolean =
      this.currentAccount !== undefined && this.currentAccount.userAccount === account.userAccount
    if (isCurrent) {
      this.currentAccount = undefined
      this.client.clearAccount()
    }

    deleteAccount(account).catch(() => {
      // 失败已在 deleteAccount 内部记日志，这里只兜住 Promise
    })
  }

  /**
   * 需要登录的操作先过这一关。
   *
   * 返回 false 时已经弹了对话框，调用方直接 return，别再发请求——
   * 未登录时发出去只会拿到 401，错误提示比「需要登录」难懂得多。
   *
   * 同一个操作可能被多处触发（比如空列表触底会顺带翻页），
   * 所以对话框展示期间不再重复弹。
   */
  private loginDialogShowing: boolean = false

  async requireLogin(): Promise<boolean> {
    // 冷启动时账户表可能还没读完，先等一次：
    // 否则已登录的用户会被判成未登录，弹一个不该弹的提示
    if (!this.accountLoaded) {
      await readAccount()
    }
    if (this.currentAccount !== undefined) {
      return true
    }
    if (this.loginDialogShowing) {
      return false
    }
    this.loginDialogShowing = true
    try {
      XContext.openTextDialog({
        title: $r('app.string.dialog_need_login'),
        message: $r('app.string.dialog_need_login_message'),
        // 必须点按钮关掉：点外部空白就消失的话，用户容易以为「点了没反应」
        autoCancel: false,
        primaryButton: {
          value: $r('app.string.common_cancel'),
          action: () => {
            this.loginDialogShowing = false
          }
        },
        secondaryButton: {
          value: $r('app.string.login_button'),
          fontColor: $r('sys.color.font_emphasize'),
          action: () => {
            this.loginDialogShowing = false
            // 跳到账号页，由用户在那里选账户或添加
            indexVM.pathStack.pushPathByName("Account", '')
          }
        },
        cancel: () => {
          this.loginDialogShowing = false
        }
      })
    } catch (error) {
      // 弹不出来就复位，否则这个标志会一直卡住，之后再也弹不了提示
      this.loginDialogShowing = false
    }
    return false
  }

  /**
   * 登录成功 / 刷新资料后写入账户。
   *
   * 同一个账户重复登录时不能直接追加，否则列表会多出一张重复的卡；
   * 这里按 userID 就地覆盖已有项，没有才追加，最后切为当前账户。
   */
  upsertAccount(account: ZlibAccount): void {
    const list = this.accountList
    for (let i = 0; i < list.totalCount(); i++) {
      const exists: ZlibAccount = list.getData(i)
      if (exists.userID === account.userID) {
        exists.userName = account.userName
        exists.userAccount = account.userAccount
        exists.downloadsToday = account.downloadsToday
        exists.downloadsLimit = account.downloadsLimit
        exists.hasGetData = account.hasGetData
        exists.userKey = account.userKey
        exists.userCredential = account.userCredential
        this.switchAccount(exists)
        return
      }
    }

    list.pushData(account)
    this.switchAccount(account)
  }

  private instance: Zlib | undefined = undefined

  /**
   * 懒创建客户端：第一次用到才构造，模块加载时不会带着客户端的初始化逻辑。
   */
  get client(): Zlib {
    if (this.instance === undefined) {
      // 用首选项里保存的自定义站 / 种子站构造，避免启动后第一次请求走错站点
      this.instance = new Zlib(
        this.selectedSite.length > 0 ? this.selectedSite : 'https://bookroom.lifestyle',
        this.seedUrl
      )
      this.instance.addListen((old, now)=>{
        new LinderLog('ZlibVM').info(`站点切换 old=${old} now=${now}`)
        // 底层已换到新站：若与 App 当前选中的不一致，同步覆盖首选项、数组、数据库
        this.syncSelectedSiteAfterAutoSwitch(now).catch(() => {
          new LinderLog('ZlibVM').error('自动换站同步选中站失败')
        })
      })
    }
    return this.instance
  }

}

export const zlibVM = new ZlibVM()
