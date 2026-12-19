/**
 * Created on 2026/12/19
 */
package ohos_app_cangjie_entry.webdav

import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import selineWebdav.*

@Interop[ArkTS]
public class WebDavRuntimeErrorArk {
    public let message: String
    public let phase: String
    public let host: String
    public let port: UInt16
    public let failureStage: String
    public let failureCode: String
    public let igniteErrorCode: String
    public let hint: String

    public init(
        message: String,
        phase: String,
        host: String,
        port: UInt16,
        failureStage: String,
        failureCode: String,
        igniteErrorCode: String,
        hint: String
    ) {
        this.message = message
        this.phase = phase
        this.host = host
        this.port = port
        this.failureStage = failureStage
        this.failureCode = failureCode
        this.igniteErrorCode = igniteErrorCode
        this.hint = hint
    }

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: WebDavRuntimeError): WebDavRuntimeErrorArk {
        WebDavRuntimeErrorArk(
            cjv.message,
            cjv.phase,
            cjv.host,
            cjv.port,
            cjv.failureStage,
            cjv.failureCode,
            cjv.igniteErrorCode,
            cjv.hint
        )
    }
}
