/**
 * Created on 2026/12/10
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.*

@Interop[ArkTS]
public class BookInfoArk {
    /** 图书 id。 */
    public var id: Int64 = 0
    /** 内容类型（`book` / `article` …）。 */
    public var contentType: String = ""
    /** 书名。 */
    public var title: String = ""
    /** 作者；部分书没有作者信息，缺失时为空串。 */
    public var author: String = ""
    /** 卷号。 */
    public var volume: String = ""
    /** 出版年份。 */
    public var year: Int64 = 0
    /** 版本。 */
    public var edition: String = ""
    /** 出版社。 */
    public var publisher: String = ""
    /** 标识符（ISBN 等）。 */
    public var identifier: String = ""
    /** 语言。 */
    public var language: String = ""
    /** 页数。 */
    public var pages: Int64 = 0
    /** 系列名。 */
    public var series: String = ""
    /** 封面图 URL。 */
    public var cover: String = ""
    /** 术语哈希（服务端内部用）。 */
    public var termsHash: String = ""
    /** 是否激活（1/0）。 */
    public var active: Int64 = 0
    /** 是否删除（1/0）。 */
    public var deleted: Int64 = 0
    /** 文件大小（字节）。 */
    public var filesize: Int64 = 0
    /** 文件大小的可读文本（如 `12.3 MB`）。 */
    public var filesizeString: String = ""
    /** 文件扩展名（`pdf` / `epub` / `mobi` …）。 */
    public var extension: String = ""
    /** MD5。 */
    public var md5: String = ""
    /** SHA256。 */
    public var sha256: String = ""
    /** 图书页相对地址（`/book/{id}/{hash}/{slug}`）。 */
    public var href: String = ""
    /** 图书 hash（下载/详情接口都要用它）。 */
    public var hash: String = ""
    /** 是否可发送到 Kindle。 */
    public var kindleAvailable: Bool = false
    /** 是否可发送到邮箱。 */
    public var sendToEmailAvailable: Bool = false
    /** 兴趣评分（字符串，服务端原样返回）。 */
    public var interestScore: String = ""
    /** 质量评分（字符串，服务端原样返回）。 */
    public var qualityScore: String = ""
    /** 简介。 */
    public var description: String = ""
    /** 下载路径（可能为空：只有在线阅读的书没有该字段）。 */
    public var dl: String = ""
    /** 在线阅读 URL；不支持在线阅读时为空串。 */
    public var readOnlineUrl: String = ""
    /** 当前用户是否已收藏（仅登录态请求会有值）。 */
    public var isUserSavedBook: Bool = false
    /** 收藏日期；未收藏时为空串。 */
    public var dateSaved: String = ""
    /** 是否可在线阅读。 */
    public var readOnlineAvailable: Bool = false

    /** 对应的仓颉原始对象，供仓颉侧后续接口复用。 */
    var cjValue: BookInfo = BookInfo()

    /** 从仓颉 `BookInfo` 构造 ArkTS 对象。仅仓颉侧使用，不暴露给 ArkTS。 */
    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BookInfo): BookInfoArk {
        let r = BookInfoArk()
        r.id = cjv.id
        r.contentType = cjv.contentType
        r.title = cjv.title
        r.author = cjv.authorText()
        r.volume = cjv.volume
        r.year = cjv.year
        r.edition = cjv.edition ?? ""
        r.publisher = cjv.publisher ?? ""
        r.identifier = cjv.identifier ?? ""
        r.language = cjv.language
        r.pages = cjv.pages
        r.series = cjv.series
        r.cover = cjv.cover
        r.termsHash = cjv.termsHash
        r.active = cjv.active
        r.deleted = cjv.deleted
        r.filesize = cjv.filesize
        r.filesizeString = cjv.filesizeString
        r.extension = cjv.extension
        r.md5 = cjv.md5
        r.sha256 = cjv.sha256
        r.href = cjv.href
        r.hash = cjv.hash
        r.kindleAvailable = cjv.kindleAvailable
        r.sendToEmailAvailable = cjv.sendToEmailAvailable
        r.interestScore = cjv.interestScore
        r.qualityScore = cjv.qualityScore
        r.description = cjv.description
        r.dl = cjv.dl
        r.readOnlineUrl = cjv.readOnlineUrl ?? ""
        r.isUserSavedBook = cjv.saved()
        r.dateSaved = cjv.dateSaved ?? ""
        r.readOnlineAvailable = cjv.readOnlineAvailable
        r.cjValue = cjv
        r
    }

    public BookInfoArk() {}

    /** 文件大小文本：优先用服务端的 `filesizeString`，否则按字节数格式化。 */
    public func sizeText(): String {
        cjValue.sizeText()
    }

    /** 是否有可用的下载路径（真正的下载链接还要再调 `BookApi.file`）。 */
    public func downloadable(): Bool {
        cjValue.downloadable()
    }

    /** 图书网页地址；`baseUrl` 为当前站点地址。 */
    public func webpage(baseUrl: String): String {
        cjValue.webpage(baseUrl: baseUrl)
    }

    /**
     * 去掉 HTML 标签后的纯文本简介。
     *
     * 服务端 `description` 是 HTML 片段（实测以 `<p>` 分段），直接丢给 ArkTS 的
     * `Text` 会把标签原样显示出来。转换逻辑在 `zlibraryAPI4CJ` 的 `plainText`，
     * 各行按 `\n` 分隔，配合 `Text` 的默认换行即可还原分段。
     */
    public func plainDescription(): String {
        plainText(cjValue.description)
    }
}
