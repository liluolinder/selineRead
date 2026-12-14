/**
 * Created on 2026/12/12
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.*

@Interop[ArkTS]
public class ZlibUserArk {
    /** 用户 id。 */
    public var id: Int64 = 0
    /** 注册邮箱。 */
    public var email: String = ""
    /** 昵称。 */
    public var name: String = ""
    /** Kindle 推送邮箱。 */
    public var kindleEmail: Option<String> = None
    /** 账号密钥（敏感）。 */
    public var remixUserKey: String = ""
    /** 今日已下载数。 */
    public var downloadsToday: Int64 = 0
    /** 每日下载上限。 */
    public var downloadsLimit: Int64 = 0
    /** 邮箱是否已确认。 */
    public var confirmed: Bool = false
    /** 是否付费会员。 */
    public var isPremium: Bool = false

    public prop downloadsLeft: Int64 {
        get() {
            cjValue.downloadsLeft()
        }
    }

    var cjValue: ZlibUser = ZlibUser()

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: ZlibUser): ZlibUserArk {
        let r = ZlibUserArk()
        r.id = cjv.id
        r.email = cjv.email
        r.name = cjv.name
        r.kindleEmail = cjv.kindleEmail
        r.remixUserKey = cjv.remixUserKey
        r.downloadsToday = cjv.downloadsToday
        r.downloadsLimit = cjv.downloadsLimit
        r.confirmed = cjv.confirmed
        r.isPremium = cjv.isPremium
        r.cjValue = cjv
        r
    }

    public init() {}
}

@Interop[ArkTS]
public class ZlibCredentialArk {
    /** 账号 id（`remix_userid`）。用字符串保存，避免服务端偶发返回字符串时丢信息。 */
    public let userId: String
    /** 账号密钥（`remix_userkey`）。视为密码，不要打日志。 */
    public let userKey: String

    @Interop[ArkTS, Invisible]
    public var cjValue: ZlibCredential

    public init(userId: String, userKey: String) {
        this.userId = userId
        this.userKey = userKey
        cjValue = ZlibCredential(userId: userId, userKey: userKey)
    }

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: ZlibCredential): ZlibCredentialArk {
        let r = ZlibCredentialArk(cjv.userId, cjv.userKey)
        r
    }
}
