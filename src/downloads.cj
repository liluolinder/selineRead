/*
 * 下载管理器（基于 selineDownload 库）。
 *
 * 用 selineDownload 2.0 引擎：先探测服务器是否支持 Range，支持就多线程分片、
 * 不支持就退化成单线程；断点续传把半成品放在 `<文件名>.tmp/`，停止后重试会接着下。
 *
 * 线程模型与图片一致：下载线程只做阻塞 IO，进度/状态通过 `AppState.postToUi`
 * 投回 UI 线程再写 State，避免跨线程碰 UI。
 */
package seline_read

import std.collection.ArrayList
import selineDownload.*

/** 下载任务在界面上的状态文案。 */
let DL_PENDING: String = "等待中"
let DL_RUNNING: String = "下载中"
let DL_COMPLETED: String = "已完成"
let DL_STOPPED: String = "已停止"
let DL_FAILED: String = "失败"

/** 下载列表里的一项（可变对象：进度回调原地更新，避免每 100ms 重建整个列表）。 */
public class DownloadItem <: ToString {
    public let taskId: String
    public let title: String
    /** 封面 URL：下载页左侧缩略图用；空串时画默认封面。 */
    public let cover: String
    /** 下载时用的书 id / hash：重新下载要用它们（持久化后也能重下）。 */
    public let bookId: Int64
    public let hash: String
    /** 实际落盘路径（算出来之后填；持久化后打开文件要用）。 */
    public var savePath: String
    public var fileName: String
    public var totalBytes: Int64
    public var downloadedBytes: Int64
    public var speedText: String
    /** 瞬时速度（字节/秒）；0 = 未知。用来估算剩余时间。 */
    public var speedBytes: Int64
    public var status: String
    public var error: String

    public init(taskId: String, title: String, cover!: String = "",
        bookId!: Int64 = 0, hash!: String = "") {
        this.taskId = taskId
        this.title = title
        this.cover = cover
        this.bookId = bookId
        this.hash = hash
        this.savePath = ""
        this.fileName = ""
        this.totalBytes = 0
        this.downloadedBytes = 0
        this.speedText = ""
        this.speedBytes = 0
        this.status = DL_PENDING
        this.error = ""
    }

    /** 是否还在进行中（决定要不要显示「停止」）。 */
    public func active(): Bool {
        status == DL_PENDING || status == DL_RUNNING
    }

    /** 0..100 的百分比。 */
    public func percent(): Float32 {
        if (totalBytes <= 0) {
            return 0.0
        }
        let value = Float32(downloadedBytes) / Float32(totalBytes) * 100.0
        if (value < 0.0) {
            0.0
        } else if (value > 100.0) {
            100.0
        } else {
            value
        }
    }

    /** 百分比文案（`45%`）；总量未知时返回空串。窄行里用它代替整段进度文字。 */
    public func percentText(): String {
        if (totalBytes <= 0) {
            return ""
        }
        let value = Int64(percent())
        "${value}%"
    }

    /** 进度文案：`1.2 MB / 2.8 MB · 512 KB/s`。 */
    public func progressText(): String {
        if (totalBytes <= 0) {
            return formatBytes(downloadedBytes)
        }
        let base = "${formatBytes(downloadedBytes)} / ${formatBytes(totalBytes)}"
        if (!speedText.isEmpty() && active()) {
            // 速度后面再带"剩余多久"：只有总大小和速度都已知时才算得出来
            let eta = downloadEtaText(totalBytes - downloadedBytes, speedBytes)
            if (eta.isEmpty()) {
                "${base} · ${speedText}"
            } else {
                "${base} · ${speedText} · ${eta}"
            }
        } else {
            base
        }
    }

    public func toString(): String {
        "${title} [${status}] ${progressText()}"
    }
}

/**
 * 剩余时间文案（纯函数，便于单测）。
 *
 * 只在"剩余字节 > 0 且速度 > 0"时给文案；其余返回空串，调用方就不显示这一段。
 * 用粗略单位（秒 / 分 / 小时）而不是 `12:34`：下载速度抖动很大，精确到秒反而骗人。
 */
func downloadEtaText(remainingBytes: Int64, speedBytesPerSec: Int64): String {
    if (remainingBytes <= 0 || speedBytesPerSec <= 0) {
        return ""
    }
    let seconds = (remainingBytes + speedBytesPerSec - 1) / speedBytesPerSec
    if (seconds < 5) {
        return "剩余不到 5 秒"
    }
    if (seconds < 60) {
        return "剩余 ${seconds} 秒"
    }
    let minutes = (seconds + 59) / 60
    if (minutes < 60) {
        return "剩余 ${minutes} 分"
    }
    let hours = (minutes + 59) / 60
    "剩余 ${hours} 小时"
}

/** 下载行「重试」按钮的文字：已停止 = 继续下载（有续存点），失败 = 重试，已完成 = 重新下载。 */
func downloadRetryLabel(status: String): String {
    if (status == DL_STOPPED) {
        return "继续下载"
    }
    if (status == DL_COMPLETED) {
        return "重新下载"
    }
    "重试"
}

/** 字节数转人类可读文本（整数除法，避免浮点格式化依赖）。 */
public func formatBytes(bytes: Int64): String {
    if (bytes < 1024) {
        return "${bytes} B"
    }
    if (bytes < 1024 * 1024) {
        return "${bytes / 1024} KB"
    }
    if (bytes < 1024 * 1024 * 1024) {
        return "${twoDecimals(bytes, 1024 * 1024)} MB"
    }
    "${twoDecimals(bytes, 1024 * 1024 * 1024)} GB"
}

/**
 * `bytes / unit` 保留两位小数，**小数部分补零**。
 *
 * 之前直接拼 `${hundredths % 100}`：1.05 MB 会显示成 "1.5 MB"、1.00 MB 显示成 "1.0 MB"
 * （小数部分没补零会把 05 变成 5），写单测时才发现。
 */
private func twoDecimals(bytes: Int64, unit: Int64): String {
    let hundredths = bytes * 100 / unit
    let whole = hundredths / 100
    let frac = hundredths % 100
    if (frac < 10) {
        return "${whole}.0${frac}"
    }
    "${whole}.${frac}"
}

/**
 * 把下载列表裁剪到上限：**进行中的一条都不丢**，只丢最旧的已结束记录。
 *
 * 落盘（downloads.json）本来就有 200 条上限，但内存里的 `downloadItems` 没有：
 * 一次会话里连下几百本，列表会一直涨，下载页每帧也要多画一堆行。
 * 列表是插入顺序（旧的在前），所以从尾部往前挑保留即可。
 */
func trimDownloadItems(items: ArrayList<DownloadItem>,
    cap!: Int64 = DOWNLOAD_HISTORY_CAP): ArrayList<DownloadItem> {
    if (Int64(items.size) <= cap) {
        return items
    }
    var activeCount: Int64 = 0
    for (item in items) {
        if (item.active()) {
            activeCount += 1
        }
    }
    // 已结束的记录还能留这么多；进行中的无论多少都保留
    var budget = cap - activeCount
    if (budget < 0) {
        budget = 0
    }
    let kept = ArrayList<DownloadItem>()
    var index = Int64(items.size) - 1
    while (index >= 0) {
        let item = items[index]
        if (item.active()) {
            kept.add(item)
        } else if (budget > 0) {
            kept.add(item)
            budget -= 1
        }
        index -= 1
    }
    // 反向收集过：倒回来保持"旧的在前"的展示顺序
    let ordered = ArrayList<DownloadItem>()
    var i = Int64(kept.size) - 1
    while (i >= 0) {
        ordered.add(kept[i])
        i -= 1
    }
    ordered
}

/** 正在下载的条目数（等待中 + 下载中）。 */
func activeDownloadCount(items: ArrayList<DownloadItem>): Int64 {
    var count: Int64 = 0
    for (item in items) {
        if (item.status == DL_RUNNING || item.status == DL_PENDING) {
            count += 1
        }
    }
    count
}

/**
 * 全局下载提示文案：`""` = 没有在下载；否则 `"下载中 2 · 45%"`。
 *
 * 百分比按"已下载字节 / 总字节"汇总算；总字节还未知（刚入队）时只显示数量。
 */
func activeDownloadSummary(items: ArrayList<DownloadItem>): String {
    var count: Int64 = 0
    var done: Int64 = 0
    var total: Int64 = 0
    for (item in items) {
        if (item.status != DL_RUNNING && item.status != DL_PENDING) {
            continue
        }
        count += 1
        done += max(0, item.downloadedBytes)
        total += max(0, item.totalBytes)
    }
    if (count == 0) {
        return ""
    }
    if (total <= 0) {
        return "下载中 ${count}"
    }
    var percent: Int64 = (done * 100) / total
    if (percent < 0) {
        percent = 0
    } else if (percent > 100) {
        percent = 100
    }
    "下载中 ${count} · ${percent}%"
}
