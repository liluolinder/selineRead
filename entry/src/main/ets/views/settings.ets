import { SegmentButtonV2Items, TabSegmentButtonV2, uiMaterial } from "@kit.ArkUI"
import { pasteboard } from "@kit.BasicServicesKit"
import { CustomSiteItem } from "../components/CustomSiteItem"
import { XAnimation } from "../tools/AnimationManager"
import { configVM } from "../viewmodels/config"
import { winVM } from "../viewmodels/window"
import { ZlibCustomSite } from "../viewmodels/zlibCustomSite"
import { zlibVM } from "../viewmodels/zlib"
import { XContext } from "../tools/XContext"
import { webdavService } from "../viewmodels/webdavService"

@Builder
export function SettingsBuilder() {
  Settings()
}

/**
 * 设置页：显示 / Zlib / 下载 / WebDAV。
 * 所有设置项状态放在 configVM（显示、下载、WebDAV）与 zlibVM（自定义站、种子站）里。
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

  /** WebDAV 访问范围：仅本机（127.0.0.1）/ 局域网（0.0.0.0） */
  webdavAccessItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.settings_webdav_scope_local') },
    { text: $r('app.string.settings_webdav_scope_lan') },
  ])

  /** 自定义站列表是否展开 */
  @Local sitesExpanded: boolean = true

  /** 新增自定义站的输入内容 */
  @Local newSiteUrl: string = ''

  /** 种子站输入框内容 */
  @Local seedInput: string = ''

  /** WebDAV 端口输入框的编辑草稿；失焦或提交时才校验并保存 */
  @Local webdavPortInput: string = '8080'

  /** WebDAV 账户名输入草稿；失焦或提交时才校验并保存 */
  @Local webdavUsernameInput: string = 'SelineRead'

  /** WebDAV 密码输入草稿；失焦或提交时才校验并保存 */
  @Local webdavPasswordInput: string = 'SelineRead'

  aboutToAppear(): void {
    this.seedInput = zlibVM.seedUrl
    this.webdavPortInput = `${webdavService.webdavPort}`
    this.webdavUsernameInput = webdavService.webdavUsername
    this.webdavPasswordInput = webdavService.webdavPassword
  }

  /** 将对应的 WebDAV 访问地址写入系统剪贴板。 */
  private copyWebdavUrl(url: string): void {
    if (url.length === 0) {
      return
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url)
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        XContext.toast($r('app.string.settings_webdav_url_copied'))
      }).catch(() => {
        XContext.toast($r('app.string.settings_webdav_copy_failed'))
      })
    } catch (error) {
      XContext.toast($r('app.string.settings_webdav_copy_failed'))
    }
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

  /** 只保留端口输入里的数字，最多 5 位。 */
  private sanitizePortInput(raw: string): string {
    return raw.replace(/[^0-9]/g, '').substring(0, 5)
  }

  /** 校验端口草稿；合法则保存，否则恢复为已保存端口并提示。 */
  private commitWebdavPort(): void {
    if (webdavService.webdavEnabled) {
      return
    }
    const port = Number(this.webdavPortInput)
    if (Number.isInteger(port) && port >= 1 && port <= 65535) {
      webdavService.setWebdavPort(port)
      this.webdavPortInput = `${port}`
      return
    }
    this.webdavPortInput = `${webdavService.webdavPort}`
    XContext.toast($r('app.string.settings_webdav_port_invalid'))
  }

  /** 校验并保存 WebDAV 账户密码；账户和密码都为空时恢复已保存值并提示。 */
  private commitWebdavCredentials(): void {
    if (webdavService.webdavEnabled) {
      return
    }
    const username = this.webdavUsernameInput.trim()
    const password = this.webdavPasswordInput
    if (username.length === 0 || password.length === 0) {
      this.webdavUsernameInput = webdavService.webdavUsername
      this.webdavPasswordInput = webdavService.webdavPassword
      XContext.toast($r('app.string.settings_webdav_credentials_invalid'))
      return
    }
    webdavService.setWebdavCredentials(username, password)
    this.webdavUsernameInput = username
  }

  /**
   * WebDAV 设置。
   *
   * 开关会通过 webdavService 实际启停 WebDAV 服务并同步后台长时任务；
   * 开启后上述配置置灰，避免运行中修改监听或认证配置。
   */
  @Builder
  webdavCard() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Text($r('app.string.settings_webdav_enabled'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: webdavService.webdavEnabled })
          .enabled(!webdavService.busy)
          .onChange((isOn: boolean) => {
            if (isOn) {
              // 打开前先落盘端口，避免输入框还没失焦导致合法端口没保存
              this.commitWebdavPort()
              if (!webdavService.webdavAnonymous) {
                // 账户或密码为空时会恢复为已保存的有效值，再启用服务
                this.commitWebdavCredentials()
              }
            }
            webdavService.setEnabled(isOn).then((ok: boolean) => {
              if (!ok) {
                XContext.toast(isOn ? $r('app.string.settings_webdav_start_failed')
                  : $r('app.string.settings_webdav_stop_failed'))
              }
            })
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))

      Column({ space: 8 }) {
        Text($r('app.string.settings_webdav_access_scope'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .width('100%')
          .opacity(webdavService.webdavEnabled ? 0.4 : 1)

        Row() {
          TabSegmentButtonV2({
            items: this.webdavAccessItems,
            selectedIndex: webdavService.webdavAccessScope!!,
            enableStateAnimation: true
          })
            .width('100%')
        }
        .width('100%')
        .enabled(!webdavService.webdavEnabled)
        .opacity(webdavService.webdavEnabled ? 0.4 : 1)

        Text(webdavService.webdavAccessScope === 1
          ? $r('app.string.settings_webdav_scope_lan_hint')
          : $r('app.string.settings_webdav_scope_local_hint'))
          .fontSize(11)
          .opacity(0.5)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))

      Column({ space: 8 }) {
        Text($r('app.string.settings_webdav_port'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .width('100%')
          .opacity(webdavService.webdavEnabled ? 0.4 : 1)

        TextInput({
          text: this.webdavPortInput,
          placeholder: $r('app.string.settings_webdav_port_placeholder')
        })
          .fontSize(13)
          .type(InputType.Number)
          .maxLength(5)
          .enabled(!webdavService.webdavEnabled)
          .opacity(webdavService.webdavEnabled ? 0.4 : 1)
          .onChange((value: string) => {
            this.webdavPortInput = this.sanitizePortInput(value)
          })
          .onSubmit(() => {
            this.commitWebdavPort()
          })
          .onBlur(() => {
            this.commitWebdavPort()
          })

        Text($r('app.string.settings_webdav_port_hint'))
          .fontSize(11)
          .opacity(0.5)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))

      Column({ space: 6 }) {
        Row({ space: 12 }) {
          Text($r('app.string.settings_webdav_anonymous'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: webdavService.webdavAnonymous })
            .enabled(!webdavService.webdavEnabled)
            .onChange((isOn: boolean) => {
              webdavService.setWebdavAnonymous(isOn)
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .opacity(webdavService.webdavEnabled ? 0.4 : 1)

        Text($r('app.string.settings_webdav_anonymous_hint'))
          .fontSize(11)
          .opacity(0.5)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (!webdavService.webdavAnonymous) {
        Divider()
          .strokeWidth(0.5)
          .color($r('sys.color.comp_divider'))

        Column({ space: 8 }) {
          Text($r('app.string.settings_webdav_username'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .width('100%')
            .opacity(webdavService.webdavEnabled ? 0.4 : 1)

          TextInput({
            text: this.webdavUsernameInput,
            placeholder: $r('app.string.settings_webdav_username_placeholder')
          })
            .fontSize(13)
            .maxLength(64)
            .enabled(!webdavService.webdavEnabled)
            .opacity(webdavService.webdavEnabled ? 0.4 : 1)
            .onChange((value: string) => {
              this.webdavUsernameInput = value
            })
            .onSubmit(() => {
              this.commitWebdavCredentials()
            })
            .onBlur(() => {
              this.commitWebdavCredentials()
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          Text($r('app.string.settings_webdav_password'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .width('100%')
            .opacity(webdavService.webdavEnabled ? 0.4 : 1)

          TextInput({
            text: this.webdavPasswordInput,
            placeholder: $r('app.string.settings_webdav_password_placeholder')
          })
            .fontSize(13)
            .type(InputType.Password)
            .maxLength(128)
            .enabled(!webdavService.webdavEnabled)
            .opacity(webdavService.webdavEnabled ? 0.4 : 1)
            .onChange((value: string) => {
              this.webdavPasswordInput = value
            })
            .onSubmit(() => {
              this.commitWebdavCredentials()
            })
            .onBlur(() => {
              this.commitWebdavCredentials()
            })

          Text($r('app.string.settings_webdav_credentials_hint'))
            .fontSize(11)
            .opacity(0.5)
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      if (webdavService.webdavEnabled) {
        Column({ space: 4 }) {
          Text($r('app.string.settings_webdav_running'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .width('100%')
          ForEach(webdavService.urls, (url: string) => {
            Row({ space: 8 }) {
              Text(url)
                .fontSize(12)
                .copyOption(CopyOptions.LocalDevice)
                .layoutWeight(1)

              Button($r('app.string.settings_webdav_copy'), { type: ButtonType.Capsule })
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_emphasize'))
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .height(28)
                .padding({ left: 14, right: 14 })
                .accessibilityText($r('app.string.settings_webdav_copy'))
                .onClick(() => {
                  this.copyWebdavUrl(url)
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
          }, (url: string) => url)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      Text($r('app.string.settings_webdav_hint'))
        .fontSize(11)
        .opacity(0.5)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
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
