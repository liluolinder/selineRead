import { Want } from "@kit.AbilityKit"
import { uiMaterial } from "@kit.ArkUI"
import { productViewManager } from "@kit.StoreKit"
import { Acknowledgment, AcknowledgmentGroup, AcknowledgmentRow } from "../models/Acknowledgment"
import { XAnimation } from "../tools/AnimationManager"
import { XContext } from "../tools/XContext"
import { winVM } from "../viewmodels/window"

@Builder
export function AcknowledgmentsBuilder() {
  Acknowledgments()
}

@ComponentV2
export struct Acknowledgments {

  @Local groups: AcknowledgmentGroup[] = [
    {
      name: '主要开发人员',
      list: [
        {
          name: '逝水秋生白',
          info: '技术',
          avatar: 'https://cdn-img.gitcode.com/ef/ea/e8f2031e20af14b49d3af2f95fbab0ab9d3174554926d8c067e9d0d603f9adcf.png',
          bilibili: '476197206',
          appInfo: 'Lookless',
          appBundle: 'ai.Lookless.Liquid',
          gitcodeHome: 'cenber',
        },
        {
          name: '鱼-salmon',
          info: '前端开发',
          avatar: 'https://cdn-img.gitcode.com/be/ff/b7e437ff32527e7b59cab8cefeef325d65a0863cda31456df5bb77f8764e2634.png',
          bilibili: '299579466',
          appInfo: '溏心音乐',
          appBundle: 'com.salmon.sweetmusic',
          gitcodeHome: 'lqsxy'
        },
        {
          name: '乂心',
          info: '全栈开发',
          avatar: 'https://cdn-img.gitcode.com/ed/be/e79dbe092b5f4902febb52b28a29508acbec52df640aeebfaee8ba42a80c7829.png',
          bilibili: '441929890',
          appInfo: '像素匠',
          appBundle: 'com.soulharbor.pixelartisan',
          gitcodeHome: 'xheart1'
        },
        {
          name: '琉离铟落linder',
          info: '后端开发',
          avatar: 'https://cdn-img.gitcode.com/ea/fa/ea0f2458a55fb2a36d3b99819c3d9c46a89b6a6b97ff6c86f2935b6b6e17a98a.png',
          bilibili: '473413928',
          gitcodeHome: 'liluolinder'
        },
      ]
    },
    {
      name: '贡献者',
      list: [
        {
          name: '楠柒',
          info: '提供应用图标',
          avatar: $r('app.media.nanqi'),
          barrier: 'ICON绘制'
        },
        {
          name: '千里怀天',
          info: 'QQ群机器人',
          avatar: 'https://avatars.githubusercontent.com/u/185685455?v=4',
          githubHome: 'Dominic485649'
        },
        {
          name: '未定义',
          info: '格物阅读开发者',
          avatar: $r('app.media.avatar_weidingyi'),
          appInfo: '格物阅读',
          appBundle: 'com.hm.ultimate.reader'
        },
        {
          name: '超爱mika',
          info: 'Bug测试',
          avatar: 'https://cdn-img.gitcode.com/aa/bd/2aa79bd82b63c6146cd8bfbb8ce4edbbd189b2888a9b776ae1c172d186980e05.png',
          barrier: '吉祥物'
        },
      ]
    }
  ]

  /** 展平成一行一行的列表：分组标题和人物共用一套渲染与错峰动画。 */
  @Local rows: AcknowledgmentRow[] = []

  aboutToAppear(): void {
    const rows: AcknowledgmentRow[] = []
    for (const group of this.groups) {
      const header: AcknowledgmentRow = { isHeader: true, title: group.name }
      rows.push(header)
      for (const person of group.list) {
        const row: AcknowledgmentRow = { isHeader: false, title: '', item: person }
        rows.push(row)
      }
    }
    this.rows = rows
  }

  /** 用系统浏览器打开链接。 */
  private openUrl(url: string): void {
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    }
    XContext.getAbilityContext().startAbility(want).catch(() => {
      XContext.toast('无法打开链接')
    })
  }

  /** 跳应用市场里的详情页。 */
  private openApp(bundleName: string): void {
    try {
      const want: Want = {
        parameters: { bundleName: bundleName }
      }
      productViewManager.loadProduct(XContext.getAbilityContext(), want)
    } catch (error) {
      XContext.toast('无法打开应用市场')
    }
  }

  /** 头像；没有图就用名字首字占位，不依赖具体素材。 */
  @Builder
  avatarBlock(item: Acknowledgment) {
    if (item.avatar != undefined) {
      Image(item.avatar)
        .width(48)
        .height(48)
        .borderRadius(24)
        .objectFit(ImageFit.Cover)
        .draggable(false)
        .clip(true)
    } else {
      Stack() {
        Text(item.name.substring(0, 1))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width(48)
      .height(48)
      .borderRadius(24)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
    }
  }

  /** 可点击的入口标签，颜色区分来源。 */
  @Builder
  actionChip(text: string, url: string, color: ResourceColor) {
    Text(text)
      .fontSize(11)
      .fontColor(color)
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(10)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .margin({ right: 8, bottom: 6 })
      .onClick(() => {
        this.openUrl(url)
      })
  }

  /** 应用市场入口。 */
  @Builder
  appChip(text: string, bundleName: string) {
    Text(text)
      .fontSize(11)
      .fontColor($r('app.color.linder_blue'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(10)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .margin({ right: 8, bottom: 6 })
      .onClick(() => {
        this.openApp(bundleName)
      })
  }

  /** 纯展示的小标签。 */
  @Builder
  hintChip(text: string) {
    Text(text)
      .fontSize(11)
      .fontColor($r('sys.color.font_secondary'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(10)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .margin({ right: 8, bottom: 6 })
      .onClick(() => {
        XContext.toast('怎么点都不会有更多的，哼')
      })
  }

  /** 一位致谢对象：上半部分头像+昵称，下半部分入口标签。 */
  @Builder
  personCard(item: Acknowledgment) {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        this.avatarBlock(item)

        Column({ space: 2 }) {
          Text(item.name)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(item.info)
            .fontSize(12)
            .opacity(0.55)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Flex({ wrap: FlexWrap.Wrap }) {
        if (item.appInfo != undefined && item.appBundle != undefined) {
          this.appChip(item.appInfo, item.appBundle)
        }
        if (item.gitcodeHome != undefined) {
          this.actionChip('GitCode', 'https://gitcode.com/' + item.gitcodeHome,
            $r('app.color.pixelartisan_blue'))
        }
        if (item.githubHome != undefined) {
          this.actionChip('GitHub', 'https://github.com/' + item.githubHome,
            $r('app.color.pixelartisan_blue'))
        }
        if (item.bilibili != undefined) {
          this.actionChip('BiliBili', 'https://space.bilibili.com/' + item.bilibili,
            $r('app.color.bilibili_pink'))
        }
        if (item.barrier != undefined) {
          this.hintChip(item.barrier)
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  @Builder
  groupHeader(title: string) {
    Text(title)
      .fontSize(14)
      .fontWeight(FontWeight.Bold)
      .opacity(0.7)
      .width('100%')
      .padding({ left: 4, top: 6 })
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
        ForEach(this.rows, (row: AcknowledgmentRow, index: number) => {
          ListItem() {
            if (row.isHeader) {
              this.groupHeader(row.title)
            } else {
              this.personCard(row.item!!)
            }
          }
          // 整页按行序统一错峰：标题行和人物行用同一条动画曲线
          .transition(XAnimation.getAnimation('bottom', (index + 1) * 50))
        }, (row: AcknowledgmentRow, index: number) => `${index}_${row.title}`)
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
      .edgeEffect(EdgeEffect.Spring)
      .scrollBar(BarState.Off)
    }
    .title($r('app.string.user_thanks'), {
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