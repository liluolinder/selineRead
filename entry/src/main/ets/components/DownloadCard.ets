import { DownloadModel, downloadVM } from "../viewmodels/download"
import { DownloadStatus } from "../models/DownloadTypes"

/**
 * 本地下载记录卡片。
 *
 * 数据来自 `downloadVM.localEntries`：既可能是正在下载的任务，
 * 也可能是从库里还原出来的历史记录（`canDownload` 为 false，
 * 没有任务，只展示不给操作按钮）。
 */
@ComponentV2
export struct DownloadCard {
  @Param @Require model: DownloadModel

  /** 是否允许长按删除。 */
  @Param deletable: boolean = true

  private statusText(status: DownloadStatus): Resource {
    switch (status) {
      case DownloadStatus.Pending:
        return $r('app.string.download_status_pending')
      case DownloadStatus.Checking:
        return $r('app.string.download_status_checking')
      case DownloadStatus.Downloading:
        return $r('app.string.download_status_downloading')
      case DownloadStatus.Merging:
        return $r('app.string.download_status_merging')
      case DownloadStatus.Paused:
        return $r('app.string.download_status_paused')
      case DownloadStatus.Completed:
        return $r('app.string.download_status_completed')
      case DownloadStatus.Failed:
        return $r('app.string.download_status_failed')
      case DownloadStatus.Cancelled:
        return $r('app.string.download_status_cancelled')
      default:
        return $r('app.string.download_status_pending')
    }
  }

  private canCancel(status: DownloadStatus): boolean {
    return status !== DownloadStatus.Completed && status !== DownloadStatus.Cancelled &&
      status !== DownloadStatus.Failed
  }

  private barValue(): number {
    if (this.model.status === DownloadStatus.Completed || this.model.status === DownloadStatus.Cancelled) {
      return 100
    }
    return this.model.progress
  }

  private barColor(status: DownloadStatus): ResourceColor {
    if (status === DownloadStatus.Completed) {
      return Color.Green
    }
    if (status === DownloadStatus.Cancelled) {
      return Color.Yellow
    }
    if (status === DownloadStatus.Failed) {
      return Color.Red
    }
    return $r('sys.color.font_emphasize')
  }

  /** 长按菜单：目前只有删除。 */
  @Builder
  deleteMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.delete') })
        .contentFontColor($r('sys.color.warning'))
        .onClick(() => {
          downloadVM.removeEntry(this.model)
        })
    }
  }

  @Builder
  cardBox() {
    Row({ space: 12 }) {
      // 封面
      Image(this.model.bookInfo.cover)
        .alt($r('app.media.default_cover'))
        .width(48)
        .aspectRatio(2 / 3)
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .borderRadius(8)
        .clip(true)

      Column({ space: 6 }) {
        // 书名
        Text(this.model.fileName.length > 0 ? this.model.fileName : this.model.bookInfo.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (this.model.canDownload) {
          // 进度条：取消与完成都是终态，统一补满并换色
          Progress({
            value: this.barValue(),
            total: 100,
            type: ProgressType.Linear
          })
            .width('100%')
            .height(4)
            .color(this.barColor(this.model.status))
        }

        // 已下载 / 总量 + 状态
        Row({ space: 8 }) {
          // 下载中显示进度用量，完成 / 库里还原的显示下载时间——
          // 两者互斥占一行，卡片高度才不会一张高一张低
          Text(this.model.canDownload && this.model.status !== DownloadStatus.Completed
            ? `${this.model.downloadSize} / ${this.model.totalSize}` : this.model.timeText())
            .fontSize(11)
            .opacity(0.5)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (this.model.canDownload) {
            Text(this.statusText(this.model.status))
              .fontSize(11)
              .opacity(0.5)
              .textAlign(TextAlign.End)
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      // 取消：仅对未结束的下载显示；库里还原的记录没有任务，不给按钮
      if (this.model.canDownload && this.canCancel(this.model.status)) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([$r('sys.color.font_secondary')])
        }
        .size({ width: 32, height: 32 })
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .onClick(() => {
          this.model.cancel()
        })
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      if (this.deletable) {
        Column() {
          this.cardBox()
        }
        .width('100%')
        .bindContextMenu(this.deleteMenu(), ResponseType.LongPress)
      } else {
        Column() {
          this.cardBox()
        }
        .width('100%')
      }
    }
    .width('100%')
  }
}
