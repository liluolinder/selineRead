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
        return r
    }
}
