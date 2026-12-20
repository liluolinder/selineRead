/**
 * Created on 2026/12/10
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop.*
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
import zlibraryAPI4CJ.user.UserApi

@Interop[ArkTS]
public class Zlib {
    var client: ZlibClient

    public init(baseUrl: String, seedUrl: String) {
        let config = ZlibClientConfig()
        config.trustAllCertificates = true
        config.maxAttempts = 3
        client = ZlibClient.create(baseUrl: baseUrl, seed: seedUrl, config: config)
        ZlibLogger.sink = AppLogStream()
        ZlibLogger.defaultLevel = LogLevel.INFO
        //ZlibLogger.configure(time: false, library: true, module: true, level: false)
    }

    public func addListen(returnFunc: (String, String) -> Unit): Unit {
        let _ = client
            .sites
            .addSiteChangeListener({ old, now =>
                // 自动换站发生在后台请求线程，必须经 run2JS 投递回 JS 线程再回调
                run2JS {
                    returnFunc(old, now)
                }
            })
    }

    public func login(email: String, password: String, returnFunc: (ZlibUserArk) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let account = LoginApi.login(client, email, password)
                client = client.withCredential(account.credential)
                let res = account.user |> ZlibUserArk.fromCJ
                AppLog.info("meow:登录成功 ${account.credential}")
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

    public func changeAccount(account: ZlibCredentialArk): Unit {
        client = client.withCredential(account.cjValue)
    }

    public func clearAccount(): Unit {
        client = client.withCredential(ZlibCredential.anonymous())
    }

    public func changeCustomUrl(newUrl: String): Unit {
        client.setCustomSite(newUrl)
    }

    public func changeSeedUrl(newUrl: String): Unit {
        client.setSeedUrl(newUrl)
    }

    public func getProfile(returnFunc: (ZlibUserArk) -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = UserApi.profile(client) |> ZlibUserArk.fromCJ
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

    public func getUserSaved(page: Int64, returnFunc: (BookPageArk) -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = UserApi.saved(client, page: page,) |> BookPageArk.fromCJ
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

    public func saveBook(bookId: Int64, returnFunc: () -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                BookApi.save(client, bookId)
                run2JS {
                    returnFunc()
                }
            } catch (e: ZlibError) {
                run2JS {
                    e.message |> errFunc
                }
            }
        }
    }

    public func unsaveBook(bookId: Int64, returnFunc: () -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                BookApi.unsave(client, bookId)
                run2JS {
                    returnFunc()
                }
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

    public func getUserRecommendBook(returnFunc: (JSArrayEx<BookInfoBriefArk>) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let v = UserApi
                    .recommended(client)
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
                book.toCJ()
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

        public func getDownloadUrlByID(id: Int64, hash: String, returnFunc: (DownloadInfoArk) -> Unit,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = BookApi.file(client, id, hash)  |> DownloadInfoArk.fromCJ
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
                let res = BooklistApi
                    .list(client, page: param.page, order: param.order, searchQuery: param.searchQuery) |>
                    BooklistPageArk.fromCJ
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

    public func getBookListBooks(readlistId: Int64, hash: String, page: Int64,
        returnFunc: (JSArrayEx<BookInfoArk>) -> Unit, errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let v = BooklistApi
                    .books(client, readlistId, hash: hash, page: page)
                    .books
                    .toArray()
                    .map({book => BookInfoArk.fromCJ(book)})
                let res = JSArrayEx<BookInfoArk>(v)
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

    public func getAccountDownloadHistory(returnFunc: (BookPageArk) -> Unit, page: Int64,
        errFunc: (String) -> Unit): Unit {
        spawn {
            try {
                let res = UserApi.downloaded(client, page: page, order: "date") |> BookPageArk.fromCJ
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
