/**
 * Created on 2026/12/12
 */
package ohos_app_cangjie_entry.download

import selineDownload.*
import ohos.ark_interop_macro.*
import ohos.ark_interop.*
import ohos_app_cangjie_entry.*

@Interop[ArkTS]
public class DownloadTaskArk {
    @Interop[ArkTS, Invisible]
    public var cjValue: DownloadTask

    public init(config: DownloadConfigArk) {
        cjValue = DownloadTask(config.cjValue)
    }

    // ---------- 回调 ----------

    public func setProgressCallback(callback: (DownloadProgressArk) -> Unit): DownloadTaskArk {
        cjValue.setProgressCallback {
            v =>
                let res = DownloadProgressArk.fromCJ(v)
                run2JS {
                    res |> callback
                }
        }
        this
    }

    public func setErrorCallback(callback: (String) -> Unit): DownloadTaskArk {
        cjValue.setErrorCallback {
            v => run2JS {
                v.message |> callback
            }
        }
        this
    }

    public func setStartCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setStartCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    public func setPauseCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setPauseCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    public func setResumeCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setResumeCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    public func setCancelCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setCancelCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    public func setRetryCallback(callback: (Int64, Int64) -> Unit): DownloadTaskArk {
        cjValue.setRetryCallback {
            now, max => run2JS {
                callback(now, max)
            }
        }
        this
    }

    /**
     * 下载完成回调。
     *
     * 回调带最终保存路径：底层在完成前可能因重名改过文件名，
     * 构造时传的 savePath 不一定等于实际落盘路径。
     */
    public func setCompleteCallback(callback: (String) -> Unit): DownloadTaskArk {
        cjValue.setCompleteCallback {
            savePath => run2JS {
                savePath |> callback
            }
        }
        this
    }

    public func setStatusCallback(callback: (String) -> Unit): DownloadTaskArk {
        cjValue.setStatusCallback {
            v =>
                run2JS {
                    v.toString() |> callback
                }
        }
        this
    }

    public func setPendingCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setPendingCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    public func setCheckingCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setCheckingCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    public func setMergingCallback(callback: () -> Unit): DownloadTaskArk {
        cjValue.setMergingCallback {
            run2JS {
                callback()
            }
        }
        this
    }

    // ---------- 状态与查询 ----------

    /**
     * 当前状态，取值为 `DownloadStatus.toString()`：
     * `Pending` / `Checking` / `Downloading` / `Merging` / `Paused` /
     * `Completed` / `Failed` / `Cancelled`。
     *
     * 返回字符串而不是导出的枚举：`DownloadStatus` 在底层库里有 8 个取值，
     * 为它单独写一套 `@Interop` 枚举只是把同一份信息抄两遍，直接用它的
     * `toString()` 更简单，ArkTS 侧按常量比对即可。
     */
    public func getStatus(): String {
        cjValue.getStatus().toString()
    }

    public func getDownloadedBytes(): Int64 {
        cjValue.getDownloadedBytes()
    }

    public func getFailureReason(): String {
        cjValue.getFailureReason()
    }

    /** 最终保存路径（Rename 策略下可能与构造时不同）。 */
    public func getSavePath(): String {
        cjValue.getSavePath()
    }

    /** 当前实际使用的分片线程数；未开始时为 1。 */
    public func getThreadCount(): Int64 {
        cjValue.getThreadCount()
    }

    /** 探测到的远端文件大小；未知时为 0。 */
    public func getRemoteSize(): Int64 {
        cjValue.getRemoteSize()
    }

    /** 服务器是否支持 Range。 */
    public func isRangeSupported(): Bool {
        cjValue.isRangeSupported()
    }

    /** 当前进度快照。 */
    public func getProgress(): DownloadProgressArk {
        cjValue.getProgress() |> DownloadProgressArk.fromCJ
    }

    // ---------- 控制 ----------

    /**
     * 开始下载。
     *
     * 已完成的任务不会重下；失败/取消/暂停过的任务再次 start() 会复用临时目录里的续存记录。
     */
    public func start(): Unit {
        cjValue.start()
    }

    /**
     * 暂停。
     *
     * 只立标志并打断正在阻塞的读；**不等待**协调线程退出（等它会和「在进度回调里暂停」
     * 形成自锁）。要等它真正停下来请调用 [await]。
     */
    public func pause(): Unit {
        cjValue.pause()
    }

    /** 从暂停处继续（复用临时目录里的续存记录）。 */
    public func resume(): Unit {
        cjValue.resume()
    }

    /** 取消。幂等；中间数据保留，之后再次 start() 仍可续存。 */
    public func cancel(): Unit {
        cjValue.cancel()
    }

    /**
     * 等待下载（含最终 rename）结束。
     *
     * 可能在 Paused 状态下返回（暂停是「这一轮结束」，不是失败）；恢复后可以再次 await。
     */
    public func await():Unit{
        cjValue.await()
    }
}
