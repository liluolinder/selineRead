import { pasteboard } from "@kit.BasicServicesKit"
import { uiMaterial } from "@kit.ArkUI"
import { XContext } from "../tools/XContext"
import { LogInfo, logVM } from "../viewmodels/logInfo"
import { winVM } from "../viewmodels/window"
import { SRFile } from "../utils/file"

@Builder
export function LogsBuilder() {
  Logs()
}


@ComponentV2
export struct Logs {
  /** 当前级别过滤；`ALL` 表示不过滤。 */
  @Local filter: string = 'ALL'

  private scroller: Scroller = new Scroller()

  private match(log: LogInfo): boolean {
    if (this.filter === 'ALL') {
      return true
    }
    if (this.filter === 'ERROR') {
      return log.level === 'ERROR' || log.level === 'FATAL'
    }
    return log.level === this.filter
  }

  private levelColor(level: string): ResourceColor {
    if (level === 'ERROR' || level === 'FATAL') {
      return $r('app.color.bilibili_pink')
    }
    if (level === 'WARN') {
      return $r('app.color.log_warn')
    }
    if (level === 'DEBUG' || level === 'TRACE') {
      return $r('sys.color.font_tertiary')
    }
    return $r('sys.color.font_secondary')
  }

  private copyText(lines: string[], tip: ResourceStr): void {
    if (lines.length === 0) {
      XContext.toast($r('app.string.logs_no_copy'))
      return
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, lines.join('\n'))
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      XContext.toast(tip)
    }).catch(() => {
      XContext.toast($r('app.string.logs_copy_failed'))
    })
  }

  private copyAll(): void {
    const lines = this.collectLines()
    this.copyText(lines, XContext.getStringFromResource($r('app.string.logs_copied_count'), lines.length))
  }

  private async exportLog(): Promise<void> {
    await SRFile.exportLog(this.collectLines())
  }

  private collectLines(): string[] {
    const lines: string[] = []
    const total = logVM.logs.totalCount()
    for (let i = 0; i < total; i++) {
      const log = logVM.logs.getData(i)
      if (this.match(log)) {
        lines.push(log.message)
      }
    }
    return lines
  }

  private clearAll(): void {
    logVM.logs.clearData()
    XContext.toast($r('app.string.logs_cleared'))
  }

  private scrollToBottom(): void {
    this.scroller.scrollEdge(Edge.Bottom)
  }

  @Builder
  filterChip(label: ResourceStr, value: string) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.filter === value ? $r('sys.color.font') : $r('sys.color.font_secondary'))
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(this.filter === value ? $r('sys.color.comp_background_tertiary') : Color.Transparent)
      .onClick(() => {
        this.filter = value
      })
  }

  @Builder
  filterRow() {
    Row({ space: 8 }) {
      this.filterChip($r('app.string.logs_filter_all'), 'ALL')
      this.filterChip('INFO', 'INFO')
      this.filterChip('WARN', 'WARN')
      this.filterChip('ERROR', 'ERROR')

      Blank()

      Text(XContext.getStringFromResource($r('app.string.logs_count'), logVM.logs.totalCount()))
        .fontSize(12)
        .opacity(0.5)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  /** 代码块标题条：三个圆点 + Cangjie + 复制。 */
  @Builder
  codeHeader() {
    Row({ space: 0 }) {
      this.headerDot('#FF5F57', $r('app.string.logs_action_clear'), () => {
        this.clearAll()
      })

      this.headerDot('#FEBC2E', $r('app.string.logs_action_copy'), () => {
        this.copyAll()
      })

      this.headerDot('#28C840', $r('app.string.logs_action_export'), () => {
       this.exportLog()
      })

      Blank()

      Text('Cangjie With ArkTS')
        .fontSize(12)
        .opacity(0.45)
    }
    .width('100%')
    .height(44)
    .padding({ left: 10, right: 16 })
  }

  @Builder
  headerDot(color: string, label: Resource, action: () => void) {
    Row() {
      Circle({ width: 14, height: 14 })
        .fill(color)
    }
    .width(28)
    .height(28)
    .justifyContent(FlexAlign.Center)
    .accessibilityText(label)
      .onClick(() => {
        action()
      })
  }

  @Builder
  logRow(log: LogInfo) {
    Row({ space: 8 }) {
      Text(log.level)
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontFamily('monospace')
        .fontColor(this.levelColor(log.level))
        .width(42)
        .textAlign(TextAlign.Start)

      Text(log.message)
        .fontSize(12)
        .fontFamily('monospace')
        .lineHeight(18)
        .fontColor($r('sys.color.font'))
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 16, top: 5, bottom: 5 })
    .onClick(() => {
      this.copyText([log.message], $r('app.string.logs_copied_one'))
    })
  }

  @Builder
  emptyBlock() {
    Column({ space: 8 }) {
      Text($r('app.string.logs_empty'))
        .fontSize(12)
        .fontFamily('monospace')
        .opacity(0.4)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  codeBody() {
    List({ space: 0, scroller: this.scroller }) {
      LazyForEach(logVM.logs, (log: LogInfo, index: number) => {
        ListItem() {
          if (this.match(log)) {
            this.logRow(log)
          }
        }
      }, (log: LogInfo, index: number) => `${index}_${log.level}`)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .padding({ top: 4, bottom: 8 })
    .onAppear(() => {
      this.scrollToBottom()
    })
  }

  @Builder
  codeCard() {
    Column() {
      this.codeHeader()

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))

      if (logVM.logs.totalCount() === 0) {
        this.emptyBlock()
      } else {
        this.codeBody()
      }
    }
    .width('100%')
    .layoutWeight(1)
    .borderRadius(20)
    .clip(true)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  build() {
    NavDestination() {
      Column() {
        this.filterRow()

        Column() {
          this.codeCard()
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: 16 })
      }
      .width('100%')
      .height('100%')
    }
    .title($r('app.string.logs_title'), {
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
