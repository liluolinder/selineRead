/**
 * Created on 2026/12/12
 */
package ohos_app_cangjie_entry.download

import selineDownload.DownloadLogger
import ohos_app_cangjie_entry.applog.core.*
import stdx.log.*
import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
/**
 * 接上 selineDownload 的日志。
 *
 * 与 `zlibrary` 的 `ZlibLogger` 是同一套接法：每个底层库有自己的日志通道，
 * 落点各自指向 `AppLogStream`（hilog），互不影响。
 *
 * **两件事都要给**：
 * - `sink` 决定往哪写；库的默认落点是空流（丢弃）；
 * - `defaultLevel` 决定啰不啰嗦；库的默认级别是 `OFF`。
 *
 * 只设 sink 不设级别，日志会被全部过滤掉，`hdc hilog` 里什么都看不到。
 *
 * 下载库的日志按模块分段输出，形如：
 *
 * ```text
 * [2026-12-12 23:29:43.120][selineDownload][task][INFO] 创建下载任务 url="..." savePath="..."
 * [2026-12-12 23:29:43.341][selineDownload][http][INFO] [请求] GET https://example.com/file
 * [2026-12-12 23:29:44.005][selineDownload][resume][WARN] 保存续存记录失败: ...
 * ```
 *
 * 模块目前有 `task`（任务生命周期）、`http`（连接与重定向）、`resume`（断点续存）。
 *
 * 重复调用是安全的：只是把落点和级别重新赋一遍。
 */
@Interop[ArkTS]
public func initDownloadLog(): Unit {
    DownloadLogger.sink = AppLogStream()
    DownloadLogger.defaultLevel = LogLevel.INFO
    DownloadLogger.configure(time: false, library: true, module: true, level: false)
}
