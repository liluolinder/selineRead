/**
 * Created on 2026/12/19
 */
package ohos_app_cangjie_entry.webdav

import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import selineWebdav.*
import std.collection.ArrayList
import stdx.log.*
import ohos_app_cangjie_entry.applog.core.*
import ohos_app_cangjie_entry.run2JS

@Interop[ArkTS]
public class WebdavServerArk {
    var server: WebDavServer

    public func setOnStartUpCallback(callback: (WebDavStartupResultArk) -> Unit): WebdavServerArk {
        server.onStartup {
            r =>
                let res = r |> WebDavStartupResultArk.fromCJ
                run2JS {
                    res |> callback
                }
        }
        this
    }

    public func setRuntimeErrorCallback(callback: (WebDavRuntimeErrorArk) -> Unit): Unit {
        server.onRuntimeError { errorInfo =>
            let res = errorInfo |> WebDavRuntimeErrorArk.fromCJ
            run2JS {
                res |> callback
            }
        }
    }

    public func start(): Unit {
        spawn {
            try {
                server.start()
            } catch (e: Exception) {
                // 启动失败已由库通过 onStartup 回调上报；这里兜底工作线程异常，避免未捕获异常影响进程。
                WebDavLogger.forModule("server").error("WebDAV start thread caught exception: ${e.message}")
            }
        }
    }

    public func shutdown(): Unit {
        server.shutdown()
    }

    public init(rootPath: String, host: String, port: Int64, users: JSArrayEx<WebDavUserArk>, enableAuth: Bool) {
        // 与下载库同一套接法：落点接到 AppLogStream（hilog），并显式打开级别（WebDAV 库默认 OFF）。
        WebDavLogger.sink = AppLogStream()
        WebDavLogger.defaultLevel = LogLevel.INFO
        let user = ArrayList.of(users
                .toArray()
                .map({v => v.cjValue}))
        let config = WebDavConfig(rootPath, realm: "Seline Read", users: user, enableAuth: enableAuth)
        server = WebDavServer(config, host: host, port: port)
    }
}
