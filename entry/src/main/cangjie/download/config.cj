/**
 * Created on 2026/12/12
 */
package ohos_app_cangjie_entry.download

import selineDownload.DownloadConfig
import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*

@Interop[ArkTS]
public class DownloadConfigArk {
    @Interop[ArkTS, Invisible]
    var cjValue: DownloadConfig

    public DownloadConfigArk() {
        cjValue = DownloadConfig()
    }
    /** 设置下载地址。 */
    public func setUrl(url: String): DownloadConfigArk {
        cjValue.setUrl(url)
        this
    }

    /** 设置保存路径。 */
    public func setSavePath(path: String): DownloadConfigArk {
        cjValue.setSavePath(path)
        this
    }

    /** 设置线程数（0 表示自动）。 */
    public func setThreadCount(count: Int64): DownloadConfigArk {
        cjValue.setThreadCount(count)
        this
    }

    /** 设置读取超时。 */
    public func setReadTimeoutS(timeout: Int64): DownloadConfigArk {
        cjValue.setReadTimeout(Duration.second * timeout)
        this
    }

    public func setReadTimeoutM(timeout: Int64): DownloadConfigArk {
        cjValue.setReadTimeout(Duration.minute * timeout)
        this
    }

    public func setReadTimeoutH(timeout: Int64): DownloadConfigArk {
        cjValue.setReadTimeout(Duration.hour * timeout)
        this
    }

    /** 设置写入超时。 */
    public func setWriteTimeoutS(timeout: Int64): DownloadConfigArk {
        cjValue.setWriteTimeout(Duration.second * timeout)
        this
    }

    public func setWriteTimeoutM(timeout: Int64): DownloadConfigArk {
        cjValue.setWriteTimeout(Duration.minute * timeout)
        this
    }

    public func setWriteTimeoutH(timeout: Int64): DownloadConfigArk {
        cjValue.setWriteTimeout(Duration.hour * timeout)
        this
    }

    /** 设置缓冲区大小（会夹到 4KB..4MB）。 */
    public func setBufferSize(size: Int64): DownloadConfigArk {
        cjValue.setBufferSize(size)
        this
    }

    /** 设置最大重试次数。 */
    public func setMaxRetries(retries: Int64): DownloadConfigArk {
        cjValue.setMaxRetries(retries)
        this
    }

    /** 添加一个请求头。 */
    public func addHeader(key: String, value: String): DownloadConfigArk {
        cjValue.addHeader(key, value)
        this
    }

    /** 批量设置请求头（替换原有集合）。 */
    public func setHeaders(headers: JSHashMapEx<String, String>): DownloadConfigArk {
        cjValue.setHeaders(headers.toHashMap())
        this
    }

    //        /** 设置重复文件名策略。 */
    //        public func setFileExistsAction(action: FileExistsAction): DownloadConfigArk {
    //            this.fileExistsAction = action
    //            this
    //        }

    /** 设置是否启用分片/断点续存。 */
    public func setEnableRange(enable: Bool): DownloadConfigArk {
        cjValue.setEnableRange(enable)
        this
    }

    /** 设置是否在下载前探测。 */
    public func setProbeBeforeDownload(enabled: Bool): DownloadConfigArk {
        cjValue.setProbeBeforeDownload(enabled)
        this
    }

    /** 设置自动线程数上限。 */
    public func setMaxThreads(count: Int64): DownloadConfigArk {
        cjValue.setMaxThreads(count)
        this
    }

    /** 设置最小分片大小（会夹到 64KB..64MB）。 */
    public func setMinSegmentSize(size: Int64): DownloadConfigArk {
        cjValue.setMinSegmentSize(size)
        this
    }

    /** 设置是否跟随重定向。 */
    public func setFollowRedirects(enabled: Bool): DownloadConfigArk {
        cjValue.setFollowRedirects(enabled)
        this
    }

    /** 设置 User-Agent；空串表示使用默认值。 */
    public func setUserAgent(value: String): DownloadConfigArk {
        cjValue.setUserAgent(value)
        this
    }
}
