import { SegmentButtonV2Items, TabSegmentButtonV2, uiMaterial } from "@kit.ArkUI"
import { CustomSiteItem } from "../components/CustomSiteItem"
import { XAnimation } from "../tools/AnimationManager"
import { configVM } from "../viewmodels/config"
import { winVM } from "../viewmodels/window"
import { ZlibCustomSite } from "../viewmodels/zlibCustomSite"
import { zlibVM } from "../viewmodels/zlib"

@Builder
export function SettingsBuilder() {
  Settings()
}

/**
 * 设置页：显示 / Zlib / 下载 / WebDAV。
 * 所有设置项状态放在 configVM（显示、下载）与 zlibVM（自定义站、种子站）里。
 */
@ComponentV2
export struct Settings {
  /** 深色模式：跟随系统 / 开启 / 关闭 */
  darkModeItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.settings_follow_system') },
    { text: $r('app.string.settings_dark_on') },
    { text: $r('app.string.settings_dark_off') },
  ])

  /** 语言：跟随系统 / 简体中文 / English */
  languageItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.settings_follow_system') },
    { text: $r('app.string.settings_lang_zh') },
    { text: $r('app.string.settings_lang_en') },
  ])

  /** 自定义站列表是否展开 */
  @Local sitesExpanded: boolean = true

  /** 新增自定义站的输入内容 */
  @Local newSiteUrl: string = ''

  /** 种子站输入框内容 */
  @Local seedInput: string = ''

  aboutToAppear(): void {
    this.seedInput = zlibVM.seedUrl
  }

  /** 添加自定义站，成功后清空输入框 */
  private addSite(): void {
    zlibVM.addCustomSite(this.newSiteUrl).then((ok: boolean) => {
      if (ok) {
        this.newSiteUrl = ''
      }
    })
  }

  @Builder
  sectionTitle(text: ResourceStr) {
    Text(text)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .opacity(0.55)
      .width('100%')
      .padding({ left: 8, top: 6 })
  }

  /** 显示设置 */
  @Builder
  displayCard() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        Text($r('app.string.settings_dark_mode'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .width('100%')

        Row() {
          TabSegmentButtonV2({
            items: this.darkModeItems,
            selectedIndex: configVM.colorModeIndex!!,
            enableStateAnimation: true
          })
            .width('100%')
        }
        .width('100%')
      }
      .width('100%')

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))

      Column({ space: 10 }) {
        Text($r('app.string.settings_language'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .width('100%')

        Row() {
          TabSegmentButtonV2({
            items: this.languageItems,
            selectedIndex: configVM.languageIndex!!,
            enableStateAnimation: true
          })
            .width('100%')
        }
        .width('100%')
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  /** 自定义站列表 + 新增输入框（可展开 / 收起） */
  @Builder
  customSitesCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text($r('app.string.settings_custom_sites'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .width('100%')

          Text(`${zlibVM.customSites.length}`)
            .fontSize(11)
            .opacity(0.5)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.sitesExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(18)
            .fontColor([$r('sys.color.font_secondary')])
        }
        .size({ width: 32, height: 32 })
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .accessibilityText(this.sitesExpanded ? $r('app.string.settings_collapse') : $r('app.string.settings_expand'))
        .onClick(() => {
          // 展开 / 收起走统一的弹性动画
          XAnimation.runWithAnimation(() => {
            this.sitesExpanded = !this.sitesExpanded
          })
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.sitesExpanded) {
        if (zlibVM.sitesLoading) {
          Row() {
            LoadingProgress()
              .width(20)
              .height(20)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 8, bottom: 8 })
        } else if (zlibVM.customSites.length === 0) {
          Text($r('app.string.settings_sites_empty'))
            .fontSize(13)
            .opacity(0.5)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 8, bottom: 8 })
        } else {
          Column({ space: 8 }) {
            ForEach(zlibVM.customSites, (site: ZlibCustomSite) => {
              CustomSiteItem({
                site: site,
                selected: zlibVM.selectedSite === site.address,
                isLast: zlibVM.customSites.length === 1,
                onSelect: () => {
                  zlibVM.selectSite(site)
                },
                onDelete: () => {
                  zlibVM.deleteSite(site)
                }
              })
            }, (site: ZlibCustomSite) => `${site.id}`)
          }
          .width('100%')
        }

        Divider()
          .strokeWidth(0.5)
          .color($r('sys.color.comp_divider'))

        Row({ space: 8 }) {
          TextInput({ text: this.newSiteUrl, placeholder: $r('app.string.settings_add_site_placeholder') })
            .fontSize(13)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.newSiteUrl = value
            })

          Button($r('app.string.settings_add'), { type: ButtonType.Capsule })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_emphasize'))
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .height(36)
            .padding({ left: 18, right: 18 })
            .onClick(() => {
              this.addSite()
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  /** 种子站（单输入框） */
  @Builder
  seedCard() {
    Column({ space: 10 }) {
      Text($r('app.string.settings_seed_site'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .width('100%')

      Row({ space: 8 }) {
        TextInput({ text: this.seedInput, placeholder: $r('app.string.settings_seed_placeholder') })
          .fontSize(13)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.seedInput = value
          })

        Button($r('app.string.settings_save'), { type: ButtonType.Capsule })
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_emphasize'))
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .height(36)
          .padding({ left: 18, right: 18 })
          .onClick(() => {
            zlibVM.saveSeedUrl(this.seedInput)
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  /** 下载设置 */
  @Builder
  downloadCard() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Text($r('app.string.settings_download_notify'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: configVM.downloadNotify })
          .onChange((isOn: boolean) => {
            configVM.setDownloadNotify(isOn)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text($r('app.string.settings_share_after_download'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .width('100%')

          Text($r('app.string.settings_share_reserved'))
            .fontSize(11)
            .opacity(0.5)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: configVM.shareAfterDownload })
          .onChange((isOn: boolean) => {
            configVM.setShareAfterDownload(isOn)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  /** WebDAV 设置（暂时留空） */
  @Builder
  webdavCard() {
    Column() {
      Text($r('app.string.settings_webdav_empty'))
        .fontSize(13)
        .opacity(0.5)
    }
    .width('100%')
    .padding({ top: 20, bottom: 20 })
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  build() {
    NavDestination() {
      if (winVM.isWide()) {
        // 宽屏：左右两列独立滚动，避免卡片被拉成整条横向长条
        Row({ space: 12 }) {
          Scroll() {
            Column({ space: 10 }) {
              this.sectionTitle($r('app.string.settings_display_section'))
              this.displayCard()

              this.sectionTitle($r('app.string.settings_download_section'))
              this.downloadCard()

              this.sectionTitle($r('app.string.settings_webdav_section'))
              this.webdavCard()
            }
            .width('100%')
            .padding({
              left: 16,
              right: 6,
              top: 8,
              bottom: Math.max(16, winVM.bottomRectHeight) + 16
            })
          }
          .layoutWeight(1)
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Top)

          Scroll() {
            Column({ space: 10 }) {
              this.sectionTitle($r('app.string.settings_zlib_section'))
              this.customSitesCard()
              this.seedCard()
            }
            .width('100%')
            .padding({
              left: 6,
              right: 16,
              top: 8,
              bottom: Math.max(16, winVM.bottomRectHeight) + 16
            })
          }
          .layoutWeight(1)
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Top)
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
      } else {
        Scroll() {
          Column({ space: 10 }) {
            this.sectionTitle($r('app.string.settings_display_section'))
            this.displayCard()

            this.sectionTitle($r('app.string.settings_zlib_section'))
            this.customSitesCard()
            this.seedCard()

            this.sectionTitle($r('app.string.settings_download_section'))
            this.downloadCard()

            this.sectionTitle($r('app.string.settings_webdav_section'))
            this.webdavCard()
          }
          .width('100%')
          .padding({
            left: 16,
            right: 16,
            top: 8,
            bottom: Math.max(16, winVM.bottomRectHeight) + 16
          })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
      }
    }
    .title($r('app.string.settings_title'), {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .backgroundColor($r('sys.color.comp_background_gray'))
  }
}
