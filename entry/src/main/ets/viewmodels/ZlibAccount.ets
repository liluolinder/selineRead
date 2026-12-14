import { ZlibCredentialArk, ZlibUserArk } from "libohos_app_cangjie_entry.zlibrary.so";
import { XContext } from "../tools/XContext";
import { zlibVM } from "./zlib";

@ObservedV2
export class ZlibAccount {
  @Trace userName: string = ''
  @Trace userAccount: string = ''

  @Trace downloadsToday: number = 0
  @Trace downloadsLimit: number = 20

  @Trace hasGetData: boolean = false

  userID: number = 0
  userKey: string = ""

  userCredential: ZlibCredentialArk | undefined

  static fromIDAndKey(userID: number, userKey: string): ZlibAccount {
    let account = new ZlibAccount()
    account.userID = userID
    account.userKey = userKey
    account.userCredential = new ZlibCredentialArk(userID.toString(), userKey)
    account.hasGetData = false
    return account
  }

  static fromUserInfo(info: ZlibUserArk): ZlibAccount {
    let account = new ZlibAccount()
    account.userName = info.name
    account.userAccount = info.email
    account.userID = info.id
    account.userKey = info.remixUserKey
    account.downloadsToday = info.downloadsToday
    account.downloadsLimit = info.downloadsLimit
    account.userCredential = new ZlibCredentialArk(info.id.toString(), info.remixUserKey)
    account.hasGetData = true
    return account
  }

  /**
   * 拉取账户资料并写回自身。
   *
   * @param needGettingToast 是否提示「正在获取中」
   * @param onSuccess 成功回调
   * @param onFailure 失败回调
   * @param silentFailure 失败时不弹错误框（首页自动取资料这类后台流程用）
   */
  getProfile(needGettingToast: boolean = true, onSuccess?: () => void, onFailure?: () => void,
    silentFailure: boolean = false) {
    this.changeClient()
    if (needGettingToast) {
      XContext.toast($r('app.string.common_loading'))
    }
    zlibVM.client.getProfile((info) => {
      this.userName = info.name
      this.userAccount = info.email
      this.userID = info.id
      this.userKey = info.remixUserKey
      this.downloadsToday = info.downloadsToday
      this.downloadsLimit = info.downloadsLimit
      this.userCredential = new ZlibCredentialArk(info.id.toString(), info.remixUserKey)
      this.hasGetData = true
      if (onSuccess !== undefined) {
        onSuccess()
      }
    }, (error) => {
      this.hasGetData = false
      if (!silentFailure) {
        XContext.openTextDialog({
          title: $r('app.string.common_error'),
          message: error,
          primaryButton: {
            value: $r('app.string.common_ok'),
            action: () => {
            }
          }
        })
      }
      if (onFailure !== undefined) {
        onFailure()
      }
    })
  }

  changeClient() {
    if (this.userCredential) {
      zlibVM.client.changeAccount(this.userCredential)
    }
  }
}
