/**
 * Created on 2026/12/10
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.*
import zlibraryAPI4CJ.book.BookApi
import zlibraryAPI4CJ.search.SearchApi
import kit.UIKit.AppLog
import ohos_app_cangjie_entry.run2JS
import ohos_app_cangjie_entry.applog.core.*
import zlibraryAPI4CJ.comment.CommentApi
import zlibraryAPI4CJ.booklist.BooklistApi
import zlibraryAPI4CJ.login.LoginApi
import stdx.log.*
import zlibraryAPI4CJ.core.*

@Interop[ArkTS]
public class Zlib {
    var client: ZlibClient

    public Zlib(baseUrl: String, seedUrl: String) {
        let config = ZlibClientConfig()
        config.trustAllCertificates = true
        config.maxAttempts = 3
        // zlib 属于底层库，用自己的 ZlibLogger（独立通道）：
        // 落点接到 AppLog，级别必须显式打开——库的默认值是 OFF（「默认不记」），
        // 只设 sink 不设级别的话日志会被全部过滤掉，什么都看不到
        ZlibLogger.sink = AppLogStream()
        ZlibLogger.defaultLevel = LogLevel.INFO
        client = ZlibClient.create(baseUrl: baseUrl, seed: seedUrl, config: config)
    }

    public func addListen(returnFunc: (String, String) -> Unit): Unit {
        client
            .sites
            .addSiteChangeListener(returnFunc)
    }

    public func login(email: String, password: String, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = LoginApi.login(client, email, password)
                client = client.withCredential(res.credential)
                AppLog.info("meow:登录成功 ${res.credential}")
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getPopularBooks(returnFunc: (JSArrayEx<BookInfoBriefArk>) -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let v = SearchApi
                    .mostPopular(client)
                    .toArray()
                    .map({bookInfo => BookInfoBriefArk.fromCJ(bookInfo)})
                let res = JSArrayEx<BookInfoBriefArk>(v)
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func searchBook(param: SearchParam, returnFunc: (BookPageArk) -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = SearchApi
                    .search(client, param.searchWord, yearFrom: param.yearFrom, yearTo: param.yearTo, languages: param
                            .languages
                            .toArray(), extensions: param
                            .extensions
                            .toArray(), order: param.order, page: param.page, limit: param.limit) |> BookPageArk.fromCJ
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getBookDetailInfo(book: BookInfoBriefArk, returnFunc: (BookInfoArk) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let v = BookApi.infoOf(client, book.cjValue)
                let res = BookInfoArk.fromCJ(v)
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getBookComments(bookId: Int64, offset: Int64, returnFunc: (BookCommentsPageArk) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let page = CommentApi.book(client, bookId, offset: offset)
                let res = BookCommentsPageArk.fromCJ(page, offset)
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getBookDownloadFormats(book: BookInfoBriefArk, returnFunc: (JSArrayEx<BookFormatArk>) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let v = BookApi
                    .formats(client, book.id, book.hash)
                    .toArray()
                    .map({v => BookFormatArk.fromCJ(v)})
                let res = JSArrayEx<BookFormatArk>(v)
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getSimilarBook(book: BookInfoArk, returnFunc: (JSArrayEx<BookInfoBriefArk>) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let v = BookApi
                    .similarOf(client, book.cjValue)
                    .toArray()
                    .map({v => BookInfoBriefArk.fromCJ(v)})
                let res = JSArrayEx<BookInfoBriefArk>(v)
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getDownloadUrlByBook(book: BookInfoArk, returnFunc: (DownloadInfoArk) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = BookApi.fileOf(client, book.cjValue) |> DownloadInfoArk.fromCJ
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func getBookList(param: BookListParam, returnFunc: (BooklistPageArk) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = BooklistApi.list(client, page: param.page, order: param.order) |> BooklistPageArk.fromCJ
                run2JS {
                    res |> returnFunc
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }
}
