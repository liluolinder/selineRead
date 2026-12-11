/**
 * Created on 2026/12/11
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.*

@Interop[ArkTS]
public class SearchParam {
    public var searchWord: String = ''
    public var yearFrom: Option<Int64> = None
    public var yearTo: Option<Int64> = None
    public var languages: JSArrayEx<String> = JSArrayEx<String>([])
    public var extensions: JSArrayEx<String> = JSArrayEx<String>([])
    public var order: Option<String> = None
    public var page: Int64 = 1
    public var limit: Int64 = 20

    public SearchParam() {}
}

@Interop[ArkTS]
public class BookPageArk {
    /** 本页图书。 */
    public var books: JSArrayEx<BookInfoArk> = JSArrayEx<BookInfoArk>()
    /** 分页信息。 */
    public var pagination: PaginationArk = PaginationArk()

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BookPage): BookPageArk {
        let r = BookPageArk()
        let booksTemp = cjv.books.toArray().map({v=>v |> BookInfoArk.fromCJ})
        r.books = JSArrayEx<BookInfoArk>(booksTemp)
        r.pagination = cjv.pagination |> PaginationArk.fromCJ
        r
    }

    public BookPageArk() {}
}

@Interop[ArkTS]
public class PaginationArk {
    /** 每页条数。 */
    public var limit: Int64 = 0
    /** 当前页码（从 1 开始）。 */
    public var current: Int64 = 0
    /** 总条数。 */
    public var totalItems: Int64 = 0
    /** 总页数。 */
    public var totalPages: Int64 = 0

    public var hasMore: Bool = true

    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: Pagination): PaginationArk {
        let r = PaginationArk()
        r.limit = cjv.limit
        r.current = cjv.current
        r.totalItems = cjv.limit
        r.totalPages = cjv.totalPages
        r.hasMore = cjv.hasMore()
        r
    }

    public PaginationArk() {}
}
