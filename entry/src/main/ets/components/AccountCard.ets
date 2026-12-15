import { hdsEffect } from "@kit.UIDesignKit"
import { ZlibAccount } from "../viewmodels/zlibAccount"
import { zlibVM } from "../viewmodels/zlib"

/**
 * 账户卡片。
 *
 * 当前登录的那个账户会额外挂一圈边缘流动光（双光源绕边框循环），
 * 所以流光控制器也放在组件内部——每张卡各自持有，不共享。
 */
@ComponentV2
export struct AccountCard {
  @Param @Require account: ZlibAccount

  /**
   * 是否给当前账户挂流转光。
   *
   * 账户页需要它来标出「正在用的是哪个」，用户页顶栏只是展示信息，
   * 一直在动的光会把旁边的入口压掉，所以那里关掉。
   */
  @Param showFlowLight: boolean = true

  /** 点击卡片。切换账户由页面决定，组件只负责把事件抛出去。 */
  @Event onSelect: () => void = () => {}

  /**
   * 是否允许长按删除。
   *
   * 账户页需要这个入口；用户页顶栏那张卡只是展示当前账号，
   * 在那儿能删自己使用的账号并不合理，所以关掉。
   */
  @Param deletable: boolean = true

  /** 流转光动画控制器。 */
  private flowLightController: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController()

  /** 今日用量占限额的百分比，限额为 0 时按 0 处理，避免除零。 */
  private quotaRatio(): number {
    if (this.account.downloadsLimit <= 0) {
      return 0
    }
    return Math.min(this.account.downloadsToday / this.account.downloadsLimit * 100, 100)
  }

  /** 是否为当前登录账户。按 userID 比，避免对象引用变化导致标记丢失。 */
  private isCurrentAccount(): boolean {
    const current = zlibVM.currentAccount
    return current !== undefined && current.userID === this.account.userID
  }

  /** 是否绘制流转光：用户页那种纯展示的场景不需要。 */
  private isCurrent(): boolean {
    return this.showFlowLight && this.isCurrentAccount()
  }

  /** 当前账户卡片：边缘流动光（双光源绕边框循环）。 */
  private flowLightEffect(): VisualEffect {
    return new hdsEffect.HdsEffectBuilder()
      .shaderEffect({
        effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
        animation: {
          duration: 4000,
          iterations: -1,
          autoPlay: true,
          onFinish: () => {
            console.info('Succeeded in finishing');
          }
        },
        controller: this.flowLightController,
        params: {
          firstEdgeFlowLight: {
            startPos: 0,
            endPos: 1.0,
            color: '#1AD0F1',
          },
          secondEdgeFlowLight: {
            startPos: 0.5,
            endPos: 1.5,
            color: '#FFA4E5',
          }
        }
      })
      .buildEffect()
  }

  /**
   * 卡片内容：昵称、账号与下载配额。
   *
   * 只放内容，背景、圆角这些「壳」的属性留给 cardBody 那层——
   * 流光必须和卡片背景画在同一个节点上，拆开就会被背景盖住。
   */
  @Builder
  cardContent() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 6 }) {
          Text(this.account.userName)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(this.account.userAccount)
            .fontSize(13)
            .opacity(0.6)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        // 只有当前登录的账号才给刷新入口
        if (this.isCurrentAccount()) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .fontColor([$r('sys.color.font_secondary')])
          }
          .size({ width: 32, height: 32 })
          .backgroundColor($r('sys.color.button_background_color_transparent'))
          .onClick(() => {
            this.account.getProfile()
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 下载限额：只有拿到过用户数据（hasGetData）才有配额可显示
      if (this.account.hasGetData) {
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_down_circle'))
              .fontSize(15)
              .fontColor([$r('sys.color.font_secondary')])

            Text($r('app.string.user_download_quota'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .opacity(0.7)
              .layoutWeight(1)

            Text(`${this.account.downloadsToday}/${this.account.downloadsLimit}`)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .opacity(0.5)
          }
          .width('100%')

          Progress({ value: this.quotaRatio(), total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(6)
            .color($r('sys.color.font_emphasize'))
            .backgroundColor($r('sys.color.comp_background_tertiary'))
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 长按菜单：目前只有删除。 */
  @Builder
  deleteMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.delete') })
        .contentFontColor($r('sys.color.warning'))
        .onChange(() => {
          zlibVM.removeAccount(this.account)
        })
    }
  }

  /**
   * 卡片本体。
   *
   * 当前账户的流光是这个节点的视效，而视效绘制在节点内容的下层，
   * 所以背景必须和 visualEffect 挂在同一个节点上：如果外面再套一层透明容器、
   * 由内层卡片铺背景，光会被整块不透明背景挡掉，看起来就像流光没了。
   */
  @Builder
  cardBody() {
    if (this.isCurrent()) {
      Column() {
        this.cardContent()
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .visualEffect(this.flowLightEffect())
    } else {
      Column() {
        this.cardContent()
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('sys.color.comp_background_list_card'))
    }
  }

  build() {
    Column() {
      if (this.deletable) {
        Column() {
          this.cardBody()
        }
        .width('100%')
        .bindContextMenu(this.deleteMenu(), ResponseType.LongPress)
      } else {
        Column() {
          this.cardBody()
        }
        .width('100%')
      }
    }
    .width('100%')
    .onClick(() => {
      this.onSelect()
    })
  }
}
