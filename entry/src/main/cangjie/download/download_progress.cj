/**
 * Created on 2026/12/12
 */
package ohos_app_cangjie_entry.download

import selineDownload.*
import ohos.ark_interop_macro.*
import ohos.ark_interop_advance.*
import ohos_app_cangjie_entry.*

@Interop[ArkTS]
public class DownloadProgressArk {
    /** 已下载字节数（含断点续存已完成的字节）。 */
    public var downloadedBytes: Int64 = 0

    /** 总字节数；0 表示服务器没有给出长度（此时 [progress] 为 0）。 */
    public var totalBytes: Int64 = 0

    /** 瞬时速度（字节/秒，EMA 平滑）。 */
    public var speed: Int64 = 0

    /** 当前实际使用的分片线程数（单连接时为 1）。 */
    public var threads: Int64 = 1

    /** 百分比，保留两位小数（0..100）。 */
    public prop progress: Float64 {
        get() {
            cjValue.progress
        }
    }

    /** 格式化速度，如 `1.25 MB/s`。 */
    public prop formattedSpeed: String {
        get() {
            cjValue.formattedSpeed
        }
    }

    /** 格式化已下载量，如 `1.25 MB`。 */
    public prop formattedDownloaded: String {
        get() {
            cjValue.formattedDownloaded
        }
    }

    /** 格式化总量，如 `8.00 MB`；未知时返回 `?`。 */
    public prop formattedTotal: String {
        get() {
            cjValue.formattedTotal
        }
    }

    /**
     * 估算剩余秒数（按当前速度）；无法估算时返回 -1。
     *
     * 速度样本太短（为 0）或总大小未知时不猜测 —— 返回 0 会被界面当成「马上完成」。
     */
    public func etaSeconds(): Int64 {
        cjValue.etaSeconds()
    }

    public func toString(): String {
        cjValue.toString()
    }

    @Interop[ArkTS, Invisible]
    public var cjValue: DownloadProgress = DownloadProgress()

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: DownloadProgress): DownloadProgressArk {
        let t = DownloadProgressArk()
        t.downloadedBytes = cjv.downloadedBytes
        t.totalBytes = cjv.totalBytes
        t.speed = cjv.speed
        t.threads = cjv.threads
        t.cjValue = cjv
        t
    }

    public init() {
    }
}
