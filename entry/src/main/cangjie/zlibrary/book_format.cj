/**
 * Created on 2026/12/10
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.*

@Interop[ArkTS]
public class BookFormatArk {
    /** 该格式版本的图书 id。 */
    public var id: Int64 = 0
    /** 该格式版本的 hash。 */
    public var hash: String = ""
    /** 扩展名（`pdf` / `epub` / `azw3` …，不含点）。 */
    public var extension: String = ""
    /** 文件大小（字节）。 */
    public var filesize: Int64 = 0
    /** 文件大小文本（如 `5.04 MB`）。 */
    public var filesizeString: String = ""
    /** 大小文本：优先用服务端 `filesizeString`，否则按字节格式化。 */
    public var sizeText: String = ""

    public BookFormatArk() {}

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BookFormat): BookFormatArk {
        var r = BookFormatArk()
        r.id = cjv.id
        r.hash = cjv.hash
        r.extension = cjv.extension
        r.filesizeString = cjv.filesizeString
        r.sizeText = cjv.sizeText()
        r
    }
}
