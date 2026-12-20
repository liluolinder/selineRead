import { SymbolGlyphModifier, uiMaterial } from "@kit.ArkUI"
import { AccountCard } from "../components/AccountCard"
import { ZlibAccount } from "../viewmodels/zlibAccount"
import { zlibVM } from "../viewmodels/zlib"
import { winVM } from "../viewmodels/window"
import { LoginSheetBuilder } from "./loginSheet"
import { SwipeDeleteAction } from "../components/SwipeDeleteAction"

@Builder
function AccountBuilder() {
  Account()
}

@ComponentV2
export struct Account {
  /**
   * 账户卡的列数。
   *
   * 窄屏一列；宽屏按可用宽度分列——单列会把卡片拉成一整条，
   * 右边空一大片，账户多起来还得一直往下滚。
   */
  @Local layoutLanes: number = 1

  /** 每列的最小宽度，低于它就加一列而不是继续压窄。 */
  private static readonly CARD_MIN_WIDTH: number = 340

  /** 左滑露出的删除圆按钮：与长按菜单删除一致，直接移除该账户。 */
  @Builder
  accountSwipeDelete(account: ZlibAccount) {
    SwipeDeleteAction({
      onDelete: () => {
        zlibVM.removeAccount(account)
      }
    })
  }

  aboutToAppear(): void {

  }

  @Builder
  emptyBlock() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
        .fontSize(32)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)

      Text($r('app.string.account_empty'))
        .fontSize(14)
        .opacity(0.5)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  accountList() {
    List({ space: 10 }) {
      LazyForEach(zlibVM.accountList, (account: ZlibAccount) => {
        ListItem() {
          AccountCard({
            account: account,
            onSelect: () => {
              zlibVM.switchAccount(account)
            }
          })
        }
        .swipeAction({
          end: {
            builder: () => {
              this.accountSwipeDelete(account)
            },
            // 0 表示不启用长距离自动删除区，删除只由用户点击圆按钮触发
            actionAreaDistance: 0
          }
        })
      }, (account: ZlibAccount) => `${account.userID}${account.userKey}`)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    // 宽屏分多列：单列会把每张卡拉到整屏宽
    .lanes(this.layoutLanes, 10)
    .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
    .edgeEffect(EdgeEffect.Spring)
    .onAreaChange((_, newSize) => {
      // 扣掉左右 padding 后再算能放几列
      const usable = new Number(newSize.width).valueOf() - 32
      const lanes = Math.max(Math.floor(usable / Account.CARD_MIN_WIDTH), 1)
      if (lanes !== this.layoutLanes) {
        this.layoutLanes = lanes
      }
    })
  }

  build() {
    NavDestination() {
      Column() {
        if (zlibVM.accountList.totalCount() === 0) {
          this.emptyBlock()
        } else {
          this.accountList()
        }
      }
      .width('100%')
      .height('100%')
      .bindSheet(zlibVM.showLoginSheet!!, LoginSheetBuilder(), {
        preferType: SheetType.CENTER,
        height: SheetSize.LARGE,
        showClose: false
      })
    }
    .title($r('app.string.user_zlib_account'), {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .backgroundColor($r("sys.color.comp_background_gray"))
    .menus([{
      value: "addNewAccount",
      symbolIcon: new SymbolGlyphModifier($r('sys.symbol.plus')),
      action: () => {
        zlibVM.showLoginSheet = true
      }
    }])
  }
}
