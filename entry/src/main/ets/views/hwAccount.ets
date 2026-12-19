import { hwAccountVM } from "../viewmodels/hwAccount"
import { loginComponentManager, LoginWithHuaweiIDButton } from "@kit.AccountKit"
import { winVM } from "../viewmodels/window";
import { LinderLog } from "libohos_app_cangjie_entry.applog.so";
import { XContext } from "../tools/XContext";

@Builder
export function HWAccountBuilder(){
  HWAccount()
}

@ComponentV2
export struct HWAccount{

  log = new LinderLog("HWAccount")

  loginController: loginComponentManager.LoginWithHuaweiIDButtonController =
    new loginComponentManager.LoginWithHuaweiIDButtonController()
      .onClickLoginWithHuaweiIDButton((error: BusinessError, response: loginComponentManager.HuaweiIDCredential) => {
        if (error) {
          this.log.error(`华为账户登录失败:${error.message}`)
          XContext.toast(error.message)
          return;
        }
        if (response) {
          // 登录成功后同步状态，用户页的华为账号卡片据此切换为已登录
          hwAccountVM.isLogin = true
          //所有应用共同
          response.unionID
          this.log.info(`unionID:${response.unionID}`)

          this.log.info(`openID:${response.openID}`)
        }
      });

  build() {
    if (hwAccountVM.isLogin){
      Column(){

      }.size({width:'100%', height:"100%"})
    }else {
      Column(){
        LoginWithHuaweiIDButton({
          params:{
            style: loginComponentManager.Style.BUTTON_RED,
            extraStyle: {
              buttonStyle: new loginComponentManager.ButtonStyle().loadingStyle({
                show: true
              })
            },
            supportDarkMode: true
          },
          controller:this.loginController
        }).height(40)
      }.padding({left:16, right:16, bottom:Math.max(16, winVM.bottomRectHeight)})
    }
  }
}
