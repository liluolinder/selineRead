import { Want } from "@kit.AbilityKit"
import { uiMaterial } from "@kit.ArkUI"
import { OpenSourceProject } from "../models/OpenSourceProject"
import { XAnimation } from "../tools/AnimationManager"
import { XContext } from "../tools/XContext"
import { winVM } from "../viewmodels/window"

@Builder
export function OpenSourceBuilder() {
  OpenSource()
}

@ComponentV2
export struct OpenSource {

  @Local projects: OpenSourceProject[] = [
    {
      projectName: 'LinderHttp',
      url: 'https://gitcode.com/LiquidStudio/LinderHttp',
      license: 'MulanPSL2'
    },
    {
      projectName: 'zlibraryAPI4CJ',
      url: 'https://gitcode.com/LiquidStudio/zlibraryAPI4CJ',
      license: 'MulanPSL2'
    },
    {
      projectName: 'selineDownload',
      url: 'https://gitcode.com/LiquidStudio/selineDownload',
      license: 'MulanPSL2'
    },
    {
      projectName: 'selineWebdav',
      url: 'https://gitcode.com/LiquidStudio/selineWebdav',
      license: 'MulanPSL2'
    },
    {
      projectName: 'ignite',
      url: 'https://gitcode.com/cinyu/ignite-cangjie',
      license: 'Apache-2.0'
    },
    {
      projectName: 'CJson',
      url: 'https://gitcode.com/Cangjie-TPC/CJson',
      license: 'Apache-2.0'
    },
    {
      projectName: 'gjson',
      url: 'https://atomgit.com/ystyle/gjson-cj',
      license: 'MulanPSL2'
    },
    {
      projectName: 'html4cj',
      url: 'https://atomgit.com/Cangjie-TPC/html4cj',
      license: 'MIT'
    },
  ]

  /** 取地址里的域名，作为条目的次要信息展示。 */
  private hostOf(url: string): string {
    const start = url.indexOf('://')
    if (start < 0) {
      return url
    }
    const rest = url.substring(start + 3)
    const end = rest.indexOf('/')
    return end < 0 ? rest : rest.substring(0, end)
  }

  /** 用系统浏览器打开仓库地址。 */
  private openUrl(url: string): void {
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    }
    XContext.getAbilityContext().startAbility(want).catch(() => {
      XContext.toast($r('app.string.common_open_link_failed'))
    })
  }

  /** 页头说明：这是谁用了什么。 */
  @Builder
  headerBlock() {
    Text($r('app.string.open_source_intro'))
      .fontSize(13)
      .opacity(0.6)
      .width('100%')
      .padding({ left: 4, right: 4 })
  }

  /** 一个项目卡片：项目名 + 协议 + 仓库域名，点击打开。 */
  @Builder
  projectCard(item: OpenSourceProject) {
    Row({ space: 12 }) {
      Column({ space: 8 }) {
        Text(item.projectName)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 8 }) {
          Text(item.license)
            .fontSize(11)
            .fontColor($r('sys.color.font_emphasize'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(8)
            .backgroundColor($r('sys.color.comp_background_tertiary'))

          Text(this.hostOf(item.url))
            .fontSize(11)
            .opacity(0.45)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.arrow_up_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.6)
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .onClick(() => {
      this.openUrl(item.url)
    })
  }

  /**
   * 宽屏时左右留白，让内容大约 720 宽居中；窄屏仍是 16。
   *
   * 不给 List 设 `constraintSize`：列表会被收窄，两侧空白处就滑不动了。
   */
  private horizontalPadding(): number {
    const side = (winVM.windowWidth - 720) / 2
    return side > 16 ? side : 16
  }

  build() {
    NavDestination() {
      List({ space: 10 }) {
        ListItem() {
          this.headerBlock()
        }

        ForEach(this.projects, (item: OpenSourceProject, index: number) => {
          ListItem() {
            this.projectCard(item)
          }
          .transition(XAnimation.getAnimation('bottom', (index + 1) * 50))
        }, (item: OpenSourceProject) => item.url)

        // 开源项目列表底部的仓颉表情包
        ListItem() {
          Row() {
            Image($r('app.media.cangjie_meme'))
              .width('100%')
              .aspectRatio(461 / 325)
              .objectFit(ImageFit.Cover)
              .borderRadius(20)
              .clip(true)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ top: 4, bottom: 12 })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
      .edgeEffect(EdgeEffect.Spring)
      .scrollBar(BarState.Off)
    }
    .title($r('app.string.user_oss'), {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .size({ width: '100%', height: '100%' })
    .backgroundColor($r('sys.color.comp_background_gray'))
  }
}
