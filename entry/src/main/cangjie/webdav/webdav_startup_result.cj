/**
 * Created on 2026/12/19
 */
package ohos_app_cangjie_entry.webdav

import selineWebdav.WebDavStartupResult
import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import selineWebdav.*

@Interop[ArkTS]
public class WebDavStartupResultArk {
    public let success: Bool
    public let phase: String
    public let scheme: String
    public let host: String
    public let port: UInt16
    public let message: String
    public let failureStage: String
    public let failureCode: String
    public let igniteErrorCode: String
    public let hint: String
    /** 可访问的 ip:port 列表；绑定 0.0.0.0 时首项为监听地址，其后为本机实际网卡地址。 */
    public var addresses: JSArrayEx<String> = JSArrayEx<String>([])
    /** 与 addresses 对应的完整 URL 列表。 */
    public var urls: JSArrayEx<String> = JSArrayEx<String>([])

    public init(
        success: Bool,
        phase: String,
        scheme: String,
        host: String,
        port: UInt16,
        message: String,
        failureStage: String,
        failureCode: String,
        igniteErrorCode: String,
        hint: String
    ) {
        this.success = success
        this.phase = phase
        this.scheme = scheme
        this.host = host
        this.port = port
        this.message = message
        this.failureStage = failureStage
        this.failureCode = failureCode
        this.igniteErrorCode = igniteErrorCode
        this.hint = hint
    }

    // 实际监听的 ip:端口。
    public prop address: String {
        get() {
            "${host}:${port}"
        }
    }

    // 可直接访问的 URL。
    public prop url: String {
        get() {
            "${scheme}://${host}:${port}"
        }
    }

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: WebDavStartupResult): WebDavStartupResultArk {
        let r = WebDavStartupResultArk(
            cjv.success,
            cjv.phase,
            cjv.scheme,
            cjv.host,
            cjv.port,
            cjv.message,
            cjv.failureStage,
            cjv.failureCode,
            cjv.igniteErrorCode,
            cjv.hint
        )
        r.addresses = JSArrayEx<String>(cjv.addresses)
        r.urls = JSArrayEx<String>(cjv.urls)
        return r
    }
}
