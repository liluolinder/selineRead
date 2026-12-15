/**
 * Created on 2026/12/10
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.BookInfoBrief

@Interop[ArkTS]
public class BookInfoBriefArk {
    /** 图书 id。 */
    public var id: Int64 = 0
    /** ISBN（部分书为空）。 */
    public var isbn: String = ""
    /** 图书页相对地址（如 `/book/xxx/yyy/title.html`）。 */
    public var url: String = ""
    /** 书名。 */
    public var title: String = ""
    /** 作者。 */
    public var author: String = ""
    /** 封面图 URL。 */
    public var cover: String = ""
    /** 封面懒加载用的 data 属性原文（服务端原样返回，一般用不到）。 */
    public var coverData: String = ""
    /** 图书 hash。 */
    public var hash: String = ""

    var cjValue: BookInfoBrief = BookInfoBrief()

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BookInfoBrief): BookInfoBriefArk {
        let r = BookInfoBriefArk()
        r.id = cjv.id
        r.isbn = cjv.isbn
        r.url = cjv.url
        r.title = cjv.title
        r.author = cjv.author
        r.cover = cjv.cover
        r.coverData = cjv.coverData
        r.hash = cjv.hash
        r.cjValue = cjv
        r
    }

    public func toCJ():Unit{
        this.cjValue.id = id
        this.cjValue.hash = hash
    }

    public init() {}
}
