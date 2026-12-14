import { Zlib } from "libohos_app_cangjie_entry.zlibrary.so";
import { BasicDataSource } from "../models/BasicDataSource";
import { chooseAccount, deleteAccount, readAccount } from "../utils/database";
import { XContext } from "../tools/XContext";
import { indexVM } from "./index";
import { ZlibAccount } from "./ZlibAccount";

@ObservedV2
class ZlibVM {

  @Trace accountList:BasicDataSource<ZlibAccount> = new BasicDataSource<ZlibAccount>()

  /** 当前登录使用的账户；为 undefined 表示未登录。 */
  @Trace currentAccount:ZlibAccount | undefined = undefined

  /** 账户表是否已经从库里读过一次。启动时页面可能抢在读库之前渲染。 */
  @Trace accountLoaded:boolean = false

  @Trace showLoginSheet:boolean = false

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
        title: '需要登录',
        message: '该操作需要登录 Z-Library 账户后才能继续。',
        // 必须点按钮关掉：点外部空白就消失的话，用户容易以为「点了没反应」
        autoCancel: false,
        primaryButton: {
          value: '取消',
          action: () => {
            this.loginDialogShowing = false
          }
        },
        secondaryButton: {
          value: '去登录',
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
      this.instance = new Zlib("https://bookroom.lifestyle", "https://zh.test101.ru/")
      this.instance.addListen((old, now)=>{
      })
    }
    return this.instance
  }

}

export const zlibVM = new ZlibVM()
