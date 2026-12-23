import { uiMaterial } from "@kit.ArkUI"
import { ZlibUserArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { LoginState } from "../models/LoginState"
import { XContext } from "../tools/XContext"
import { hasAccount, saveAccount } from "../utils/database"
import { zlibVM } from "../viewmodels/zlib"
import { ZlibAccount } from "../viewmodels/zlibAccount"

@Builder
export function LoginSheetBuilder(){
  LoginSheet()
}

@ComponentV2
export struct LoginSheet{
  @Local email: string = ''
  @Local password: string = ''
  @Local loginErrorInfo?: ResourceStr = ''
  @Local localLoginState: LoginState = LoginState.Idle

  /** 登录流程：查重 -> 请求 -> 写库 -> 关闭弹窗。 */
  private async doLogin(): Promise<void> {
    if (this.localLoginState == LoginState.Loading) {
      return
    }
    this.loginErrorInfo = ''
    if (this.email == '' || this.password == '') {
      this.loginErrorInfo = $r('app.string.login_error_empty')
      return
    }

    // 同一个邮箱只允许存在一个账户
    if (await hasAccount(this.email)) {
      XContext.openTextDialog({
        title: $r('app.string.common_tip'),
        message: $r('app.string.login_account_exists'),
        primaryButton: {
          value: $r('app.string.common_ok'),
          action: () => {
          }
        }
      })
      return
    }

    this.localLoginState = LoginState.Loading
    zlibVM.client.login(this.email, this.password, (userInfo: ZlibUserArk) => {
      // 登录成功：写入内存列表、落库，并切为当前账户
      const account: ZlibAccount = ZlibAccount.fromUserInfo(userInfo)
      zlibVM.upsertAccount(account)
      saveAccount(account, true)
      this.localLoginState = LoginState.Complete
      zlibVM.showLoginSheet = false
    },
      (error: string) => {
        this.loginErrorInfo = error
        this.localLoginState = LoginState.Error
      })
  }

  build() {
    Row() {
      RelativeContainer() {
        Row({ space: 10 }) {
          Image($r('app.media.zlib'))
            .size({ width: 60, height: 60 })
          Text('Z-library')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
        }
        .alignRules({
          top: { anchor: "__container__", align: VerticalAlign.Top },
          end: { anchor: "__container__", align: HorizontalAlign.End }
        })
        .id('logoWithName')

        Row({ space: 10 }) {
          Text($r('app.string.login_welcome'))
            .fontSize(28)
            .fontWeight(FontWeight.Normal)
        }
        .alignRules({
          top: { anchor: "logoWithName", align: VerticalAlign.Bottom },
          start: { anchor: "__container__", align: HorizontalAlign.Start },
        })
        .id('welcome')

        Column({ space: 10 }) {
          TextInput({ placeholder: $r('app.string.login_email_placeholder'), text: this.email!! })
            .height(48)
            .type(InputType.Email)
            .systemMaterial(new uiMaterial.ImmersiveMaterial({
              style: uiMaterial.ImmersiveStyle.REGULAR,
              interactive:true,
              lightEffect: { color: undefined },
            }))

          TextInput({ placeholder: $r('app.string.login_password_placeholder'), text: this.password!! })
            .height(48)
            .type(InputType.Password)
            .systemMaterial(new uiMaterial.ImmersiveMaterial({
              style: uiMaterial.ImmersiveStyle.THIN,
              interactive:true,
              lightEffect: { color: undefined },
            }))

        }
        .margin({ top: 10 })
        .alignRules({
          top: { anchor: "welcome", align: VerticalAlign.Bottom },
          start: { anchor: "__container__", align: HorizontalAlign.Start },
        })
        .id('input')

        Row() {
          Button($r('app.string.login_register'))
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .fontColor($r('sys.color.font'))
            .systemMaterial(new uiMaterial.ImmersiveMaterial({
              style: uiMaterial.ImmersiveStyle.THIN,
              interactive:true,
              lightEffect: { color: undefined },
            }))
            .onClick(()=>{
              XContext.toast('暂未接入，请到web注册')
            })
        }
        .justifyContent(FlexAlign.SpaceBetween)
        .alignRules({
          top: { anchor: "input", align: VerticalAlign.Bottom },
          start: { anchor: "__container__", align: HorizontalAlign.Start },
        })
        .id('accountButton')
        .width('100%')
        .margin({ top: 10 })

        Row() {
          Text(this.loginErrorInfo)
            .fontColor($r('sys.color.warning'))
        }
        .alignRules({
          top: { anchor: "accountButton", align: VerticalAlign.Bottom },
          start: { anchor: "__container__", align: HorizontalAlign.Start },
        })
        .width('100%')
        .margin({ top: 10 })

        Button({ type: ButtonType.ROUNDED_RECTANGLE }) {
          if (this.localLoginState == LoginState.Loading) {
            LoadingProgress()
              .size({ width: 60, height: 60 })
          } else {
            SymbolGlyph($r('sys.symbol.arrow_right'))
          }
        }.size({ width: 80, height: 80 })
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          interactive:true,
          lightEffect: { color: undefined },
        }))
        .onClick(() => {
          this.doLogin()
        })
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .alignRules({
          bottom: { anchor: "__container__", align: VerticalAlign.Bottom },
          end: { anchor: "__container__", align: HorizontalAlign.End },
        })
      }.backgroundColor($r('sys.color.comp_background_list_card'))
      .padding(16)
      .layoutWeight(1)
      .borderRadius(20)

    }
    .size({ width: '100%', height: '100%' })
    .padding(16)
  }
}
