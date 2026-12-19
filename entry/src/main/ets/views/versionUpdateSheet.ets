import { versionInfoVM } from '../viewmodels/versionInfo'

@Builder
export function VersionUpdateSheetBuilder() {
  VersionUpdateSheet()
}

/**
 * 版本更新半模态内容：仿系统更新页的渐变版本横幅 + 版本详情 + 亮点功能分组列表。
 * 数据来自 versionInfoVM.updateInfo（即从 VersionInfo 迁移出的 UpdateInfo）。
 */
@ComponentV2
export struct VersionUpdateSheet {
  private displayVersion(): string {
    return versionInfoVM.currentVersion.length > 0 ? versionInfoVM.currentVersion :
      versionInfoVM.readCurrentVersion()
  }

  private detailDescription(): string {
    const info = versionInfoVM.updateInfo
    if (info !== undefined && info.description !== undefined && info.description.length > 0) {
      return info.description
    }
    return '本次更新带来以下新增功能、体验优化与问题修复，推荐升级体验。'
  }

  private addFeatures(): string[] {
    const info = versionInfoVM.updateInfo
    return info !== undefined && info.addNewFunArray !== undefined ? info.addNewFunArray : []
  }

  private optimizations(): string[] {
    const info = versionInfoVM.updateInfo
    return info !== undefined && info.optimizeArray !== undefined ? info.optimizeArray : []
  }

  private fixes(): string[] {
    const info = versionInfoVM.updateInfo
    return info !== undefined && info.fixBugsArray !== undefined ? info.fixBugsArray : []
  }

  private updateDate(): string {
    const info = versionInfoVM.updateInfo
    return info !== undefined ? info.date : ''
  }

  @Builder
  bannerBlock() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(190)
        .height(190)
        .borderRadius(95)
        .backgroundColor($r('app.color.version_banner_blob_primary'))
        .opacity(0.45)
        .offset({ x: 112, y: -78 })

      Row()
        .width(150)
        .height(150)
        .borderRadius(75)
        .backgroundColor($r('app.color.version_banner_blob_secondary'))
        .opacity(0.35)
        .offset({ x: -132, y: 88 })

      Column({ space: 10 }) {
        Image($r('app.media.zlib'))
          .width(56)
          .height(56)
          .borderRadius(16)
          .objectFit(ImageFit.Cover)
          .clip(true)
          .margin({ bottom: 2 })

        Text($r('app.string.EntryAbility_label'))
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.version_banner_title'))

        Text(`版本 ${this.displayVersion()}`)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.version_banner_subtitle'))

        if (this.updateDate().length > 0) {
          Text(this.updateDate())
            .fontSize(11)
            .fontColor($r('app.color.version_banner_date'))
        }
      }
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height(180)
    .borderRadius(28)
    .clip(true)
    .linearGradient({
      angle: 140,
      colors: [
        [$r('app.color.version_banner_start'), 0.0],
        [$r('app.color.version_banner_middle'), 0.55],
        [$r('app.color.version_banner_end'), 1.0]
      ]
    })
  }

  @Builder
  featureSection(title: string, items: string[], symbol: Resource, iconColor: ResourceColor) {
    if (items.length > 0) {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Row() {
            SymbolGlyph(symbol)
              .fontSize(18)
              .fontColor([Color.White])
          }
          .width(32)
          .height(32)
          .borderRadius(10)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(iconColor)

          Text(title)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font'))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Column({ space: 12 }) {
          ForEach(items, (text: string, index: number) => {
            Row({ space: 8 }) {
              Text(`${index + 1}.`)
                .fontSize(15)
                .lineHeight(25)
                .fontColor($r('sys.color.font_secondary'))

              Text(text)
                .fontSize(15)
                .lineHeight(25)
                .fontColor($r('sys.color.font'))
                .opacity(0.86)
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }, (text: string, index: number) => `${index}_${text}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  detailCard() {
    Column({ space: 18 }) {
      Text('版本详情')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font'))
        .width('100%')

      Text(this.detailDescription())
        .fontSize(15)
        .lineHeight(25)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')

      this.featureSection('新增功能', this.addFeatures(), $r('sys.symbol.doc_text'), '#3B82F6')
      this.featureSection('体验优化', this.optimizations(), $r('sys.symbol.hand_thumbsup'), '#F59E0B')
      this.featureSection('问题修复', this.fixes(), $r('sys.symbol.exclamationmark_circle'), '#10B981')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 22, bottom: 24 })
    .borderRadius(28)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        this.bannerBlock()
        this.detailCard()

        Button('我知道了', { type: ButtonType.Capsule })
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_on_primary'))
          .backgroundColor($r('sys.color.brand'))
          .onClick(() => {
            versionInfoVM.confirmUpdate()
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 24 })
      .alignItems(HorizontalAlign.Center)
    }
    .align(Alignment.Top)
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor($r('sys.color.comp_background_gray'))
  }
}
