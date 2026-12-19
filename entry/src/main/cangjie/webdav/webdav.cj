/**
 * Created on 2026/12/19
 */
package ohos_app_cangjie_entry.webdav

import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import selineWebdav.*
import std.collection.ArrayList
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

    public func setRuntimeErrorCallback(callback: (WebDavRuntimeErrorArk) -> Unit):Unit{
        server.onRuntimeError { errorInfo =>
            let res = errorInfo |> WebDavRuntimeErrorArk.fromCJ
            run2JS{
                res |> callback
            }
        }
    }

    public func start():Unit{
        spawn {
            server.start()
        }
    }

     public func shutdown():Unit{
        server.shutdown()
    }

    public init(rootPath: String, users: JSArrayEx<WebDavUserArk>, enableAuth:Bool) {
        let user = ArrayList.of(users
                .toArray()
                .map({v => v.cjValue}))
        let config = WebDavConfig(rootPath, realm: "Seline Read", users: user, enableAuth:enableAuth)
        server = WebDavServer(config, host: "0.0.0.0", port: 8080)
    }


}
