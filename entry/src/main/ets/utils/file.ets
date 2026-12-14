import { LFileKit } from "../tools/LFileKit"
import { XContext } from "../tools/XContext"

/**
 * 运行日志导出。
 *
 * 直接把内存里的日志文本交给系统保存面板写入用户选择的位置，
 * 不再先落到 temp 目录（面板写入失败时也不留临时垃圾）。
 */
export class SRFile {
  /** 导出文件名前缀 */
  private static readonly FILE_PREFIX: string = 'SelineRead-logs'

  private static pad(value: number): string {
    return value < 10 ? `0${value}` : `${value}`
  }

  /** 本地时间：2026-12-14 22:30:00 */
  private static formatTime(date: Date): string {
    return `${date.getFullYear()}-${SRFile.pad(date.getMonth() + 1)}-${SRFile.pad(date.getDate())} ` +
      `${SRFile.pad(date.getHours())}:${SRFile.pad(date.getMinutes())}:${SRFile.pad(date.getSeconds())}`
  }

  /** 文件名安全的时间戳：20261214-223000（不用 toISOString，避免冒号） */
  private static formatStamp(date: Date): string {
    return `${date.getFullYear()}${SRFile.pad(date.getMonth() + 1)}${SRFile.pad(date.getDate())}-` +
      `${SRFile.pad(date.getHours())}${SRFile.pad(date.getMinutes())}${SRFile.pad(date.getSeconds())}`
  }

  /** 组文件内容：头部信息 + 正文，行尾统一为 \n */
  private static buildText(lines: string[], date: Date): string {
    const header: string[] = [
      XContext.getStringFromResource($r('app.string.logs_export_header_title')),
      XContext.getStringFromResource($r('app.string.logs_export_time'), SRFile.formatTime(date)),
      XContext.getStringFromResource($r('app.string.logs_export_count'), lines.length),
      ''
    ]
    return header.concat(lines).join('\n') + '\n'
  }

  /**
   * 导出日志：直接写用户选择的位置，有 toast 反馈。
   * @returns 是否真正保存成功（用户取消返回 false）
   */
  static async exportLog(lines: string[]): Promise<boolean> {
    if (lines.length === 0) {
      XContext.toast($r('app.string.logs_export_no_data'))
      return false
    }

    const now = new Date()
    const fileName = `${SRFile.FILE_PREFIX}-${SRFile.formatStamp(now)}.log`
    const uri = await LFileKit.saveTextFile(SRFile.buildText(lines, now), fileName)
    if (uri === undefined) {
      XContext.toast($r('app.string.logs_export_cancelled'))
      return false
    }
    XContext.toast($r('app.string.logs_export_success'))
    return true
  }
}
