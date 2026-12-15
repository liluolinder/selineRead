import { uiMaterial } from "@kit.ArkUI"
import { ButtonWithArrow } from "../components/ButtonWithArrow"
import { UpdateInfo } from "../models/UpdateInfo"
import { XAnimation } from "../tools/AnimationManager"
import { winVM } from "../viewmodels/window"
import { versionInfoVM } from "../viewmodels/versionInfo"

@Builder
export function VersionInfoBuilder() {
  VersionInfo()
}

@ComponentV2
export struct VersionInfo {

  /** 当前展开的条目下标，-1 表示全部收起。 */
  @Local currentIndex: number = -1

  /** 顶部图标是否切换成「又改崩了」表情包 */
  @Local showSticker: boolean = false

  /** 从包信息里读出来的版本号；读不到留空。 */
  @Local versionName: string = ''

  aboutToAppear(): void {
    this.versionName = versionInfoVM.readCurrentVersion()
  }

  /** 展开的条目箭头朝上，收起朝下。 */
  private arrowIcon(index: number): Resource {
    return index == this.currentIndex ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down')
  }

  /** 点同一条收起，点别的展开。 */
  private toggle(index: number): void {
    XAnimation.runWithAnimation(() => {
      this.currentIndex = this.currentIndex == index ? -1 : index
    })
  }

  /** 页头：图标 + 名称 + 版本 + 一句话介绍。 */
  @Builder
  headerBlock() {
    Column({ space: 14 }) {
      Image(this.showSticker ? $r('app.media.version_broken_sticker') : $r('app.media.zlib'))
        .width(this.showSticker ? 144 : 72)
        .height(this.showSticker ? 139 : 72)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .clip(true)
        .onClick(() => {
          XAnimation.runWithAnimation(() => {
            this.showSticker = !this.showSticker
          })
        })

      Column({ space: 4 }) {
        Text($r('app.string.EntryAbility_label'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)

        Text(this.versionName.length > 0 ? `版本 ${this.versionName}` : '版本未知')
          .fontSize(12)
          .opacity(0.5)
      }
      .alignItems(HorizontalAlign.Center)

      Text('基于 Z-Library 的书籍检索与下载工具，支持多账号、书单与本地书架。')
        .fontSize(13)
        .lineHeight(20)
        .opacity(0.6)
        .textAlign(TextAlign.Center)
        .padding({ left: 8, right: 8 })

    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
  }

  /** 一个版本卡片：版本号 + 日期，展开后接明细。 */
  @Builder
  versionCard(item: UpdateInfo, index: number) {
    Column() {
      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(item.version)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)

            if (index == 0) {
              Text('最新')
                .fontSize(10)
                .fontColor($r('sys.color.font_emphasize'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
            }
          }

          Text(item.date)
            .fontSize(12)
            .opacity(0.55)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph(this.arrowIcon(index))
          .fontSize(16)
          .fontColor([$r('sys.color.font_secondary')])
          .opacity(0.6)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .alignItems(VerticalAlign.Center)

      if (index == this.currentIndex) {
        Column({ space: 14 }) {
          if (item.description != undefined) {
            Text(item.description)
              .fontSize(13)
              .lineHeight(19)
              .fontColor($r('sys.color.font_emphasize'))
              .width('100%')
          }

          if (item.addNewFunArray != undefined) {
            this.sectionBlock('新增功能', item.addNewFunArray, $r('sys.color.font_emphasize'))
          }

          if (item.fixBugsArray != undefined) {
            this.sectionBlock('BUG 修复', item.fixBugsArray, $r('sys.color.warning'))
          }

          if (item.optimizeArray != undefined) {
            this.sectionBlock('优化更新', item.optimizeArray, $r('sys.color.font_secondary'))
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, bottom: 16 })
      }
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .clip(true)
    .onClick(() => {
      this.toggle(index)
    })
  }

  /** 一个分类：彩色圆点小标题 + 条目列表。 */
  @Builder
  sectionBlock(title: string, items: string[], color: ResourceColor) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Row()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor(color)

        Text(title)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(color)
          .opacity(0.9)
      }
      .alignItems(VerticalAlign.Center)

      Column({ space: 6 }) {
        ForEach(items, (text: string, i: number) => {
          Row({ space: 8 }) {
            Row()
              .width(4)
              .height(4)
              .borderRadius(2)
              .margin({ top: 8 })
              .backgroundColor($r('sys.color.font_secondary'))
              .opacity(0.5)

            Text(text)
              .fontSize(14)
              .lineHeight(21)
              .opacity(0.85)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (text: string, i: number) => `${i}_${text}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 宽屏时左右留白，让内容大约 720 宽居中；窄屏仍是 16。
   *
   * 不用 `constraintSize` 把 List 收窄：那样列表的触摸区域也跟着变窄，
   * 两侧空白处滑动不会触发滚动。这里改成给整屏宽的列表加内边距。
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

        ForEach(versionInfoVM.historyArray, (item: UpdateInfo, index: number) => {
          ListItem() {
            this.versionCard(item, index)
          }
          .transition(XAnimation.getAnimation('bottom', (index + 1) * 50))
        }, (item: UpdateInfo, index: number) => item.version)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')
      .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
    }
    .title($r('app.string.user_version'), {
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
