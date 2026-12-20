import { pasteboard } from "@kit.BasicServicesKit"
import { ButtonWithArrow } from "../components/ButtonWithArrow"
import { AccountCard } from "../components/AccountCard"
import { LiqD } from "../components/LiqD"
import { XContext } from "../tools/XContext"
import { indexVM } from "../viewmodels"
import { zlibVM } from "../viewmodels/zlib"
import { winVM } from "../viewmodels/window"

@ComponentV2
export struct User {
  /** 赞助半模态是否打开。 */
  @Local showDonate: boolean = false

  qqGroup ="1051307756"

  @Builder
  currentAccountInfo() {
    if (zlibVM.currentAccount !== undefined) {
      AccountCard({
        account: zlibVM.currentAccount,
        showFlowLight: false,
        deletable: false
      })
    } else {
      Column({ space: 6 }) {
        Text($r('app.string.user_not_logged_in'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)

        Text($r('app.string.user_guest'))
          .fontSize(13)
          .opacity(0.6)
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('sys.color.comp_background_list_card'))
    }
  }

  @Builder
  accountGroup() {
    List() {
      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_zlib_account'), symbol: $r('sys.symbol.person_badge_gearshape') })
          .onClick(()=>{
            indexVM.pathStack.pushPathByName("Account",'')
          })
      }

      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_settings'), symbol: $r('sys.symbol.gearshape') })
          .onClick(() => {
            indexVM.pathStack.pushPathByName('Settings', '')
          })
      }

      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_logs'), symbol: $r('sys.symbol.doc_text') })
          .onClick(() => {
            indexVM.pathStack.pushPathByName('Logs', '')
          })
      }

    }
    .width('100%')
    .height('auto')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  @Builder
  aboutGroup() {
    List() {
      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_repo'), symbol: $r('sys.symbol.arrow_up_right') })
          .onClick(() => {
            XContext.getAbilityContext().startAbility({
              action: 'ohos.want.action.viewData',
              entities: ['entity.system.browsable'],
              uri: 'https://gitcode.com/LiquidStudio/SelineRead'
            }).catch(() => {
              XContext.toast($r('app.string.common_open_link_failed'))
            })
          })
      }

      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_version'), symbol: $r('sys.symbol.label') })
          .onClick(() => {
            indexVM.pathStack.pushPathByName("VersionInfo", '')
          })
      }

      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_oss'), symbol: $r('sys.symbol.link') })
          .onClick(() => {
            indexVM.pathStack.pushPathByName("OpenSource", '')
          })
      }

      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_thanks'), symbol: $r('sys.symbol.hand_thumbsup') })
          .onClick(() => {
            indexVM.pathStack.pushPathByName("Acknowledgments", '')
          })
      }

    }
    .width('100%')
    .height('auto')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  @Builder
  supportGroup() {
    List() {
      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_donate'), symbol: $r('sys.symbol.heart') })
          .onClick(() => {
            this.showDonate = true
          })
      }

      ListItem() {
        ButtonWithArrow({ message: $r('app.string.user_meow'), symbol: $r('sys.symbol.text_bubble_left_2') })
          .onClick(() => {
            // MeoW 官方提供的应用跳转链接，没装 App 时由系统兜底
            XContext.getAbilityContext().startAbility({
              uri: 'https://www.chuckfang.com/MeoW/appLinking?channelId=c2ba80556f0c469faa03b98c7a44f933'
            }).catch(() => {
              XContext.toast($r('app.string.user_open_meow_failed'))
            })
          })
      }

      ListItem() {
        ButtonWithArrow({
          message: $r('app.string.user_qq'),
          subMessage: this.qqGroup,
          symbol: $r('sys.symbol.group')
        })
          .onClick(() => {
            // 群号没有可靠的直达链接，复制到剪贴板让用户自己去加
            const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.qqGroup)
            pasteboard.getSystemPasteboard().setData(data)
            XContext.toast($r('app.string.user_qq_copied'))
          })
      }

    }
    .width('100%')
    .height('auto')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))

  }

  /** 三组菜单，宽窄屏共用同一份内容。 */
  @Builder
  menuGroups() {
    ListItem() {
      this.accountGroup()
    }

    ListItem() {
      this.aboutGroup()
    }

    ListItem() {
      this.supportGroup()
    }
  }

  @Builder
  settingAndDebug() {

  }

  /** 赞助面板：半模态展示收款二维码。 */
  @Builder
  donateSheet() {
    Column({ space: 16 }) {
      Text($r('app.string.user_donate_notice'))
        .fontSize(13)
        .lineHeight(19)
        .opacity(0.7)
        .width('100%')

      Image($r('app.media.zfm'))
        .width(260)
        .objectFit(ImageFit.Contain)
        .borderRadius(12)

      Text($r('app.string.user_donate_scan_hint'))
        .fontSize(12)
        .opacity(0.45)
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 8, bottom: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Column() {
      if (winVM.isWide()) {
        // 宽屏：左侧账户卡片 + LiqD 固定一栏，右侧菜单独立滚动，
        // 避免卡片被拉成一整条、右边留一大片空白。
        Row({ space: 12 }) {

          List({ space: 10 }) {
            ListItem() {
              this.currentAccountInfo()
            }

            ListItem() {
              LiqD()
            }
          }
          .scrollBar(BarState.Off)
          .width("40%")
          .height('100%')
          .contentStartOffset(Math.max(winVM.topRectHeight, 16))
          .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)

          List({ space: 10 }) {
            this.menuGroups()
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .height('100%')
          .contentStartOffset(Math.max(winVM.topRectHeight, 16))
          .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 16 })

      } else {
        List({ space: 10 }) {
          ListItem() {
            this.currentAccountInfo()
          }

          this.menuGroups()

          ListItem() {
            LiqD()
          }

        }
        .scrollBar(BarState.Off)
        .height('100%')
        .width('100%')
        .padding({ left: 16, right: 16 })
        .contentStartOffset(Math.max(winVM.topRectHeight, 16))
        .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)
      }
    }.width('100%')
    .height('100%')
    .bindSheet(this.showDonate!!, this.donateSheet(), {
      preferType: SheetType.CENTER,
      height: SheetSize.MEDIUM,
      title: {
        title: $r('app.string.user_donate_sheet_title'),
        subtitle: $r('app.string.user_donate_sheet_subtitle')
      }
    })
    .backgroundColor($r('sys.color.comp_background_gray'))
  }
}
