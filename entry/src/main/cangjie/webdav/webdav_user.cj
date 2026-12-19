/**
 * Created on 2026/12/19
 */
package ohos_app_cangjie_entry.webdav

import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import selineWebdav.*

@Interop[ArkTS]
public class WebDavUserArk {
    public let username: String
    public let password: String

    var cjValue: WebDavUser

    public init(username: String, password: String) {
        this.username = username
        this.password = password
        cjValue = WebDavUser(username, password)
    }
}
