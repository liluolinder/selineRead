/**
 * Created on 2026/12/11
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop.*
import ohos.ark_interop_macro.*
import std.collection.*
import zlibraryAPI4CJ.*

@Interop[ArkTS]
public class BookListParam {
    public var page: Int64 = 1
    //排序：`popular`（最受欢迎）/ `date_created`（新品） / `date_updated`（最新更新）/`bestmatch`（最吻合）
    public var order: String = "popular"
    //搜索关键词；空串表示不按关键词过滤
    public var searchQuery: String = ""

    public init() {}
}

@Interop[ArkTS]
public class BooklistPageArk {
    public var readlists: JSArrayEx<ReadlistArk> = JSArrayEx<ReadlistArk>()

    public var nextPage: Int64 = 0

    public func previewBoks(readlistId: Int64): JSArrayEx<ReadlistPreviewBookArk> {
        let res = if (let Some(books) <- cjValue.previewOf(readlistId)) {
            let v = books
                .toArray()
                .map({v => ReadlistPreviewBookArk.fromCJ(v)})
            JSArrayEx<ReadlistPreviewBookArk>(v)
        } else {
            JSArrayEx<ReadlistPreviewBookArk>([])
        }
        res
    }

    var cjValue: BooklistPage = BooklistPage()

    public init() {}

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BooklistPage): BooklistPageArk {
        let r = BooklistPageArk()
        let rlt = cjv
            .readlists
            .toArray()
            .map({v => ReadlistArk.fromCJ(v)})
        r.readlists = JSArrayEx<ReadlistArk>(rlt)
        r.nextPage = cjv.nextPage
        r.cjValue = cjv
        r
    }
}

@Interop[ArkTS]
public class ReadlistArk {
    /** 书单 id。 */
    public var id: Int64 = 0
    /** 创建者用户 id（对应 `BooklistPage.owners` 的 key）。 */
    public var userId: Int64 = 0
    public var title: String = ""
    public var description: String = ""
    /** 语言代码（可能为空）。 */
    public var languages: String = ""
    /** 是否公开。 */
    public var publicReadlist: Bool = true
    /** 是否成人内容。 */
    public var adult: Bool = false
    /** 是否是编辑精选。 */
    public var editorsChoice: Bool = false
    public var viewsCount: Int64 = 0
    public var booksCount: Int64 = 0
    public var favoritesCount: Int64 = 0
    public var commentsCount: Int64 = 0
    /** 书单配色编号（网站前端用）。 */
    public var color: Int64 = 0
    public var date: String = ""
    public var dateUpdated: String = ""
    /** 书单页相对地址（`/booklist/{id}/{hash}/{slug}.html`）。 */
    public var link: String = ""
    /** 书单 hash（从 link 提取，获取书单书籍时必须传给接口）。 */
    public var hash: String = ""

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: Readlist): ReadlistArk {
        let r = ReadlistArk()
        r.id = cjv.id
        r.userId = cjv.userId
        r.title = cjv.title
        r.description = cjv.description
        r.languages = cjv.languages
        r.publicReadlist = cjv.publicReadlist
        r.adult = cjv.adult
        r.editorsChoice = cjv.editorsChoice
        r.viewsCount = cjv.viewsCount
        r.booksCount = cjv.booksCount
        r.favoritesCount = cjv.favoritesCount
        r.commentsCount = cjv.commentsCount
        r.color = cjv.color
        r.date = cjv.date
        r.dateUpdated = cjv.dateUpdated
        r.link = cjv.link
        r.hash = cjv.hash
        r
    }

    public init() {}
}

@Interop[ArkTS]
public class ReadlistPreviewBookArk {
    public var id: Int64 = 0
    public var title: String = ""
    public var author: String = ""
    public var cover: String = ""
    public var coverUrl: String = ""
    public var link: String = ""
    public var language: String = ""
    public var identifier: String = ""

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: ReadlistPreviewBook): ReadlistPreviewBookArk {
        let r = ReadlistPreviewBookArk()
        r.id = cjv.id
        r.title = cjv.title
        r.author = cjv.author
        r.cover = cjv.cover
        r.coverUrl = cjv.coverUrl
        r.link = cjv.link
        r.language = cjv.language
        r.identifier = cjv.identifier
        r
    }

    public init() {}
}
