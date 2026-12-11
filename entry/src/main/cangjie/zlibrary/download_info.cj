/**
 * Created on 2026/12/11
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import std.collection.*
import zlibraryAPI4CJ.*

@Interop[ArkTS]
public class DownloadInfoArk {

    /** 签名过的下载链接。 */
    public var downloadLink: String = ""
    /** 文件描述，通常就是书名（也用作文件名主体）。 */
    public var description: Option<String> = None
    /** 作者（拼进文件名）。 */
    public var author: Option<String> = None
    /** 文件扩展名（`pdf` / `epub` …，不含点）。 */
    public var extension: String = ""
    /** 是否允许下载；老接口会显式给，缺省视为允许。 */
    public var allowDownload: Bool = true

    var cjValue: DownloadInfo = DownloadInfo()

    public prop available: Bool {
        get() {
            cjValue.available()
        }
    }

    public prop fileName: String {
        get() {
            cjValue.fileName()
        }
    }

    public DownloadInfoArk() {}

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: DownloadInfo): DownloadInfoArk {
        let r = DownloadInfoArk()
        r.downloadLink = cjv.downloadLink
        r.description = cjv.description
        r.author = cjv.author
        r.extension = cjv.extension
        r.allowDownload = cjv.allowDownload
        r.cjValue = cjv
        r
    }
}
