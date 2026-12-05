/*
 * 应用状态（MVVM 的 ViewModel/Model 层）。
 *
 * 约定与 `seline_bili` 一致：
 *   - 全应用的可变 UI 状态都在 `AppState` 里，由 `State<T>` 持有；
 *   - **只有 UI 线程写 State**：后台任务（网络/解码）把结果通过
 *     `DesktopApp.postToUi` 投回来，再在本类的方法里写入；
 *   - 页面函数（View）只读 State 并声明控件，构建闭包里不发请求。
 *
 * 依赖方向不反转：AppState → zlibraryAPI4CJ / seline_ui / chui。
 */
package seline_read

import std.collection.{ArrayList, HashMap, HashSet}
import std.convert.*
import std.env.getVariable
import std.sync.*
import std.time.*
import std.fs.{Directory, File, OpenMode, Path, exists, remove}
import std.sort.sort
import chui.*
import seline_ui.*
import zlibraryAPI4CJ.*
import zlibraryAPI4CJ.search.*
import zlibraryAPI4CJ.book.*
import linderHttp.http.*
import zlibraryAPI4CJ.login.*
import zlibraryAPI4CJ.user.*
import zlibraryAPI4CJ.booklist.*
import zlibraryAPI4CJ.comment.*
import zlibraryAPI4CJ.core.*
import stdx.log.LogLevel

import selineDownload.*

/* ---------------------------------------------------------------- 路由名 */

/*
 * 页面路由名：一级页签 + 二级页。
 *
 * `SelineNavigator` 只认字符串名，应用侧用这些常量比较，避免各处手写字符串
 * 拼错（拼错会静默落到首页，很难查）。
 */
let ROUTE_HOME = "home"
let ROUTE_FAVORITES = "favorites"
let ROUTE_BOOKLISTS = "booklists"
let ROUTE_DOWNLOADS = "downloads"
let ROUTE_SETTINGS = "settings"
let ROUTE_ACCOUNT = "account"
let ROUTE_DETAIL = "detail"
let ROUTE_BOOKLIST_DETAIL = "booklistDetail"


/** toast 语义：决定图标与颜色。 */
public enum ToastKind {
    | Info
    | Success
    | Error
}

/**
 * 网格里的一本书（列表项的 ViewModel）。
 *
 * 热门/搜索返回的是两套结构（`BookInfoBrief` / `BookInfo`），但列表只需要
 * 这几个字段，所以进网格前统一成这个类型，页面不必按来源分支。
 */
public class BookCell {
    public let id: Int64
    public let hash: String
    public let title: String
    public let author: String
    public let cover: String
    public let meta: String
    /**
     * 列表接口顺带返回的完整书籍信息（搜索/收藏的接口本身就给全量字段）。
     *
     * 有它时详情页可以直接渲染，不必再请求一次 `/book/{id}/{hash}`；
     * 热门/相似这类「精简列表」没有该值，走网络补详情。
     */
    public let info: ?BookInfo
    /** 卡片文字首绘的缓存键（预计算：绘制期每帧都要用，别每帧拼字符串）。 */
    public let warmKey: String

    public init(id: Int64, hash: String, title: String, author: String, cover: String,
        meta: String, info!: ?BookInfo = None) {
        this.id = id
        this.hash = hash
        this.title = title
        this.author = author
        this.cover = cover
        this.meta = meta
        this.info = info
        this.warmKey = "bk|${id}"
    }
}

/** 本地下载列表的一项（本会话记录）。 */
public class DownloadEntry {
    public let name: String
    public let size: Int64

    public init(name: String, size: Int64) {
        this.name = name
        this.size = size
    }

    /** 人类可读大小。 */
    public func sizeText(): String {
        if (size >= 1024 * 1024) {
            "${size / (1024 * 1024)} MB"
        } else if (size >= 1024) {
            "${size / 1024} KB"
        } else {
            "${size} B"
        }
    }
}

/** 书单卡片（ViewModel）：书单元信息 + 预览封面。 */
/**
 * 一段待预热的文字。
 *
 * 首次绘制某段文字时 SDL_ttf 要做整形 + 字形栅格化（实测单段 1~5ms，一屏几十段
 * 就是 100~450ms）。数据刚到就绘制会卡在"内容出现那一刻"；侧栏展开/收起时若又
 * 赶上新卡片进入视口，同样会一卡一卡。这里把卡片文字排进队列，用**屏外绘制**在
 * 空闲帧里逐段把字形灌进缓存，等到真正上屏时已经没有栅格化成本。
 */
public class WarmTextRequest {
    public let text: String
    public let size: Float32
    public let bold: Bool
    public let family: String

    public init(text: String, size: Float32, bold: Bool, family: String) {
        this.text = text
        this.size = size
        this.bold = bold
        this.family = family
    }
}

public class BooklistCell {
    public let id: Int64
    public let title: String
    public let author: String
    public let description: String
    public let booksCount: Int64
    public let viewsCount: Int64
    public let favoritesCount: Int64
    public let covers: ArrayList<String>
    /** 书单网页版的相对地址（`/booklist/{id}/{hash}/{slug}.html`），用于「在网页打开」。 */
    public let link: String

    public init(id: Int64, title: String, author: String, description: String,
        booksCount: Int64, viewsCount: Int64, favoritesCount: Int64,
        covers: ArrayList<String>, link!: String = "") {
        this.id = id
        this.title = title
        this.author = author
        this.description = description
        this.booksCount = booksCount
        this.viewsCount = viewsCount
        this.favoritesCount = favoritesCount
        this.covers = covers
        this.link = link
    }
}

/** 把 papi 书单页归一化成卡片；封面优先用 `coverUrl`，否则补站点前缀。 */
func booklistCells(page: BooklistPage, siteUrl: String): ArrayList<BooklistCell> {
    let cells = ArrayList<BooklistCell>()
    for (readlist in page.readlists) {
        let covers = ArrayList<String>()
        match (page.previewOf(readlist.id)) {
            case Some(previews) =>
                for (preview in previews) {
                    let url = if (!preview.coverUrl.isEmpty()) {
                        preview.coverUrl
                    } else {
                        normalizeCoverUrl(preview.cover, siteUrl)
                    }
                    if (!url.isEmpty()) {
                        covers.add(url)
                    }
                }
            case None => ()
        }
        cells.add(BooklistCell(readlist.id, readlist.title, readlist.ownerName(page),
            readlist.description, readlist.booksCount, readlist.viewsCount,
            readlist.favoritesCount, covers, link: readlist.link))
    }
    cells
}

/** 排队等精确测量的文字（`fittedText` 的分帧测量队列用）。 */
class PendingTextMeasure {
    let key: String
    let text: String
    let maxWidth: Float32
    let pointSize: Float32
    let bold: Bool
    let family: String

    init(key: String, text: String, maxWidth: Float32, pointSize: Float32, bold: Bool,
        family: String) {
        this.key = key
        this.text = text
        this.maxWidth = maxWidth
        this.pointSize = pointSize
        this.bold = bold
        this.family = family
    }
}

/** 书单列表后台结果。 */class BooklistsPayload {
    let page: ?BooklistPage
    let error: String

    init(page: ?BooklistPage, error: String) {
        this.page = page
        this.error = error
    }

    static func load(client: ZlibClient, page: Int64, searchQuery: String,
        order: String): BooklistsPayload {
        try {
            BooklistsPayload(Some(BooklistApi.list(client, page: page, order: order,
                searchQuery: searchQuery)), "")
        } catch (failure: ZlibError) {
            BooklistsPayload(Option<BooklistPage>.None, friendlyErrorMessage(failure))
        }
    }
}

/** 书单内的书后台结果。 */
class BooklistBooksPayload {
    let cells: ArrayList<BookCell>
    let totalPages: Int64
    let totalItems: Int64
    let error: String

    init(cells: ArrayList<BookCell>, totalPages: Int64, totalItems: Int64, error: String) {
        this.cells = cells
        this.totalPages = totalPages
        this.totalItems = totalItems
        this.error = error
    }

    static func load(client: ZlibClient, readlistId: Int64, page: Int64,
        siteUrl: String): BooklistBooksPayload {
        try {
            let result = BooklistApi.books(client, readlistId, page: page)
            BooklistBooksPayload(cellsFromBooks(result.books, siteUrl),
                result.totalPages, result.totalItems, "")
        } catch (failure: ZlibError) {
            BooklistBooksPayload(ArrayList<BookCell>(), 0, 0, friendlyErrorMessage(failure))
        }
    }
}

/** 详情页的一条评论（ViewModel）。 */
public class CommentCell {
    public let id: Int64
    public let parentId: Int64
    public let author: String
    public let dateRelative: String
    public let text: String
    public let likes: Int64
    public let liked: Bool
    public let isReply: Bool
    /** 被回复那条评论的作者 / 正文（父评论不在已加载范围时为空）。 */
    public var parentAuthor: String
    public var parentText: String

    public init(id: Int64, parentId: Int64, author: String, dateRelative: String,
        text: String, likes: Int64, liked: Bool, isReply: Bool,
        parentAuthor!: String = "", parentText!: String = "") {
        this.id = id
        this.parentId = parentId
        this.author = author
        this.dateRelative = dateRelative
        this.text = text
        this.likes = likes
        this.liked = liked
        this.isReply = isReply
        this.parentAuthor = parentAuthor
        this.parentText = parentText
    }
}

/** 评论后台结果。 */
class CommentsPayload {
    let cells: ArrayList<CommentCell>
    let disabled: Bool
    let nextOffset: Int64
    let error: String

    init(cells: ArrayList<CommentCell>, disabled: Bool, nextOffset: Int64, error: String) {
        this.cells = cells
        this.disabled = disabled
        this.nextOffset = nextOffset
        this.error = error
    }

    static func load(client: ZlibClient, bookId: Int64, offset: Int64): CommentsPayload {
        try {
            let page = CommentApi.book(client, bookId, offset: offset)
            let cells = ArrayList<CommentCell>()
            // 先建立 id -> (作者, 正文) 索引，好让「回复」能显示被回复的原评论
            let index = HashMap<Int64, (String, String)>()
            for (comment in page.comments) {
                let author = if (comment.user.name.isEmpty()) { "读者" } else {
                    comment.user.name
                }
                index[comment.id] = (author, comment.text)
            }
            for (comment in page.comments) {
                let author = if (comment.user.name.isEmpty()) { "读者" } else {
                    comment.user.name
                }
                var parentAuthor = ""
                var parentText = ""
                if (comment.parentId != 0) {
                    match (index.get(comment.parentId)) {
                        case Some(value) =>
                            parentAuthor = value[0]
                            parentText = value[1]
                        case None => ()
                    }
                }
                cells.add(CommentCell(comment.id, comment.parentId, author,
                    comment.dateRelative, comment.text, comment.likes, comment.liked,
                    comment.parentId != 0, parentAuthor: parentAuthor,
                    parentText: parentText))
            }
            // 本页满 100 条才可能还有下一段；服务端忽略 limit、固定最多 100
            let next = if (page.comments.size >= 100) {
                page.nextOffset(offset)
            } else {
                0
            }
            writeDebugLog("comments loaded: offset=${offset} count=${cells.size} disabled=${page.commentsDisabled}")
            CommentsPayload(cells, page.commentsDisabled, next, "")
        } catch (failure: ZlibError) {
            writeDebugLog("comments failed: ${failure.detail}")
            CommentsPayload(ArrayList<CommentCell>(), false, 0, friendlyErrorMessage(failure))
        }
    }
}

/** 下载按钮的位置（菜单弹出锚点）。普通可变对象：每帧由按钮 layout 写入，不需要触发重建。 */
public class DownloadMenuAnchor {
    public var x: Float32 = 0.0
    public var y: Float32 = 0.0
    public var w: Float32 = 0.0
    public var h: Float32 = 0.0

    public init() {}
}

/** 详情页快照：从详情页再进一本书时压栈，返回时恢复。 */
class DetailSnapshot {
    let id: Int64
    let hash: String
    let title: String
    let author: String
    let meta: String
    let cover: String
    let description: String
    let formats: ArrayList<BookFormat>
    let section: Int64
    let year: String
    let publisher: String
    let identifier: String
    let language: String
    let pages: String
    let edition: String
    let series: String
    let extension: String
    let filesize: String
    let scroll: Float32
    /** 相关书籍：返回时直接复用，不再重新请求。 */
    let related: ArrayList<BookCell>
    let relatedLoaded: Bool
    /** 评论：同样复用，保留已展开的条数与分页偏移。 */
    let comments: ArrayList<CommentCell>
    let commentsLoaded: Bool
    let commentsDisabled: Bool
    let commentsNextOffset: Int64
    let commentsVisible: Int64
    /** 当时选中的下载版本。 */
    let formatIndex: Int64
    /** 当时是否已收藏。 */
    let saved: Bool

    init(state: AppState) {
        this.id = state.detailId.value
        this.hash = state.detailHash.value
        this.title = state.detailTitle.value
        this.author = state.detailAuthor.value
        this.meta = state.detailMeta.value
        this.cover = state.detailCover.value
        this.description = state.detailDescription.value
        this.formats = state.detailFormats.value
        this.section = state.detailSection.value
        this.year = state.detailYear.value
        this.publisher = state.detailPublisher.value
        this.identifier = state.detailIdentifier.value
        this.language = state.detailLanguage.value
        this.pages = state.detailPages.value
        this.edition = state.detailEdition.value
        this.series = state.detailSeries.value
        this.extension = state.detailExtension.value
        this.filesize = state.detailFilesize.value
        this.scroll = state.detailScroll.value
        this.related = state.detailRelated.value
        this.relatedLoaded = state.detailRelatedLoaded
        this.comments = state.comments.value
        this.commentsLoaded = state.commentsLoaded
        this.commentsDisabled = state.commentsDisabled.value
        this.commentsNextOffset = state.commentsNextOffset.value
        this.commentsVisible = state.commentsVisible.value
        this.formatIndex = state.detailFormatIndex.value
        this.saved = state.detailSaved.value
    }
}

/** 图片后台任务：下载+解码，或只解码本地缓存。 */
enum ImageJobKind {
    | FetchAndDecode
    | DecodeCached
}

/** 一条图片后台任务（worker 池消费，避免每张图 spawn 一个线程）。 */
class ImageJob {
    let kind: ImageJobKind
    let url: String
    let path: String
    let imageKind: SelineImageKind

    init(kind: ImageJobKind, url: String, path: String, imageKind: SelineImageKind) {
        this.kind = kind
        this.url = url
        this.path = path
        this.imageKind = imageKind
    }
}

/** 图片 worker 数量与同时下载上限。 */
let IMAGE_WORKERS: Int64 = 3

/** 关闭时等图片 worker 是否已经超过截止时间（纯函数，便于单测）。 */
func imageWorkerWaitTimedOut(waitedMs: Int64, deadlineMs: Int64): Bool {
    waitedMs >= deadlineMs
}
let IMAGE_FETCH_LIMIT: Int64 = 4

/** 封面纹理缓存上限（张）。按 0.3~0.5MB/张算，160 张约 50~80MB。 */
let COVER_TEXTURE_CAP: Int64 = 160

/** 简介折行缓存上限（key 里带整段简介正文，条目不少见；超了整表清）。 */
let WRAPPED_DESCRIPTION_CAP: Int64 = 256

/** 文本精确测量排队上限：滚太快时队列会积压，超了丢最旧的一半（需要时会重新排队）。 */
let PENDING_TEXT_MEASURE_CAP: Int64 = 256

/** 后台解码好、还没被画到屏幕的图片上限（张，每张几百 KB）。 */
let DECODED_IMAGE_CAP: Int64 = 32

/** 图片任务队列上限：超出就丢掉最旧的（并清掉它的 pending 标记，之后可见时能重新请求）。 */
let IMAGE_QUEUE_CAP: Int64 = 64

/** 超过 CAP 时，淘汰"连续这么多帧没画过"的纹理（约 10 秒 @60fps）。 */
let COVER_TEXTURE_IDLE_FRAMES: Int64 = 600

/** 淘汰判定阈值：最后使用帧早于这个值的才算"闲置"。 */
func coverTextureEvictionCutoff(nowFrame: Int64, idleFrames!: Int64 = COVER_TEXTURE_IDLE_FRAMES): Int64 {
    nowFrame - idleFrames
}

/** 简介折行缓存是否超上限（纯函数，便于单测）。 */
func descriptionCacheOverCap(count: Int64, cap!: Int64 = WRAPPED_DESCRIPTION_CAP): Bool {
    count > cap
}

/** 文本精确测量队列是否超上限（纯函数，便于单测）。 */
func pendingTextMeasureOverCap(count: Int64, cap!: Int64 = PENDING_TEXT_MEASURE_CAP): Bool {
    count > cap
}

/** 解码结果缓存是否超过上限（纯函数，便于单测）。 */
func decodedImagesOverCap(count: Int64, cap!: Int64 = DECODED_IMAGE_CAP): Bool {
    count > cap
}

/** 某张纹理是否该被 LRU 淘汰（纯函数，便于单测）。 */
func shouldEvictCoverTexture(lastUsed: Int64, cutoff: Int64): Bool {
    lastUsed < cutoff
}

/** 把 `ZlibClient` 装进不可变对象，方便后台闭包安全捕获。 */
class ClientBox {
    let value: ZlibClient

    init(value: ZlibClient) {
        this.value = value
    }
}

/** 详情页后台结果（不可变，方便回投闭包捕获）。 */
class DetailPayload {
    let info: ?BookInfo
    let formats: ArrayList<BookFormat>
    let error: String
    /** 服务端返回 HTML/挑战页（BadResponse/Forbidden）：官方地址被风控时要换站。 */
    let challenged: Bool

    init(info: ?BookInfo, formats: ArrayList<BookFormat>, error: String,
        challenged!: Bool = false) {
        this.info = info
        this.formats = formats
        this.error = error
        this.challenged = challenged
    }

    /** 拉详情 + 可选格式；两部分失败互不影响。 */
    static func load(client: ZlibClient, id: Int64, hash: String): DetailPayload {
        var info: ?BookInfo = None
        var error = ""
        var challenged = false
        try {
            info = Some(BookApi.info(client, id, hash))
        } catch (failure: ZlibError) {
            error = friendlyErrorMessage(failure)
            challenged = failure.kind == ZlibErrorKind.BadResponse ||
                failure.kind == ZlibErrorKind.Forbidden
        }
        var formats = ArrayList<BookFormat>()
        try {
            formats = BookApi.formats(client, id, hash)
        } catch (_: ZlibError) {
            // 没有可选格式不影响详情页
            ()
        }
        DetailPayload(info, formats, error, challenged: challenged)
    }
}

/** 封面 URL 归一化：相对路径补站点前缀；占位图直接当没有封面。 */
func normalizeCoverUrl(raw: String, siteUrl: String): String {
    if (raw.isEmpty() || raw.contains("cover-not-exists")) {
        return ""
    }
    var url = raw
    // 「网站下载记录」接口的封面路径少了一段 collection 名：
    //   /covers299/collections//<hash>.jpg
    // 这个空段会让 CDN 直接 404。真实封面（首页/搜索/详情）的格式是
    //   /covers299/collections/genesis/<hash>.jpg
    // 所以把空段补成 genesis —— 不用逐本再请求详情，24 张封面立刻能显示。
    if (url.contains("/collections//")) {
        url = url.replace("/collections//", "/collections/genesis/")
    }
    if (url.startsWith("//")) {
        return "https:" + url
    }
    if (url.startsWith("/")) {
        return siteUrl + url
    }
    url
}

/** 把 `BookInfoBrief` 列表归一化成网格项。 */
func cellsFromBriefs(briefs: ArrayList<BookInfoBrief>, siteUrl: String): ArrayList<BookCell> {
    let cells = ArrayList<BookCell>()
    for (brief in briefs) {
        cells.add(BookCell(brief.id, brief.hash, brief.title, brief.author,
            normalizeCoverUrl(brief.cover, siteUrl), ""))
    }
    cells
}

/**
 * 首页书墙数据源：登录用「个性化推荐」，未登录或推荐失败回退「热门」。
 *
 * 该函数不读 UI State，后台线程可直接调用（启动期首屏走的就是这条）。
 */
func landingBriefsFor(client: ZlibClient,
    loggedIn: Bool): (ArrayList<BookInfoBrief>, String) {
    if (loggedIn) {
        try {
            return (UserApi.recommended(client), "个性化推荐")
        } catch (_: ZlibError) {
            () // 未登录态/接口受限：静默回退热门
        }
    }
    (SearchApi.mostPopular(client), "热门")
}

/**
 * 列表首屏"超时看门狗"是否该触发（纯函数，便于单测）。
 *
 * 只在**还是同一次请求**（generation 没变，说明没被新请求/换号顶掉）且**仍在 loading** 时触发；
 * 已经加载完或已被新请求取代都不要误报超时。
 */
func shouldFireListTimeout(requestGeneration: Int64, currentGeneration: Int64,
    stillLoading: Bool): Bool {
    requestGeneration == currentGeneration && stillLoading
}

/** 能否发送到 Kindle：必须登录且绑定过 Kindle 推送邮箱（纯函数，便于单测）。 */
func canSendToKindleFor(loggedIn: Bool, kindleEmail: String): Bool {
    loggedIn && !kindleEmail.trimAscii().isEmpty()
}

/**
 * 账号状态徽标文案（纯函数）。
 *
 * Premium 是我们唯一能拿到的"会员/付费"信息；`confirmed=false` 时提示验证邮箱，
 * 因为未验证账号在网站上很多操作会受限。
 */
func accountStatusBadgeFor(premium: Bool, confirmed: Bool): String {
    if (premium) {
        if (confirmed) {
            return "Premium · 已验证"
        }
        return "Premium · 未验证邮箱"
    }
    if (!confirmed) {
        return "未验证邮箱"
    }
    ""
}

/**
 * 数字千分位（`12345` → `"12,345"`）。
 *
 * 搜索结果总数动辄上万，直接显示不好读；负数/0 原样返回 "0"。
 */
func formatCount(value: Int64): String {
    if (value <= 0) {
        return "0"
    }
    let digits = "${value}"
    let chars = digits.toRuneArray()
    let out = StringBuilder()
    for (i in 0..chars.size) {
        if (i > 0 && (chars.size - i) % 3 == 0) {
            out.append(",")
        }
        out.append(chars[i])
    }
    out.toString()
}

/** 首屏数据（后台线程构造好再回投 UI，闭包只捕获不可变值）。 */
class LandingResult {
    let briefs: ArrayList<BookInfoBrief>
    let label: String
    let error: String

    init(briefs: ArrayList<BookInfoBrief>, label: String, error: String) {
        this.briefs = briefs
        this.label = label
        this.error = error
    }

    static func load(client: ZlibClient, loggedIn: Bool): LandingResult {
        try {
            let (briefs, label) = landingBriefsFor(client, loggedIn)
            LandingResult(briefs, label, "")
        } catch (failure: ZlibError) {
            LandingResult(ArrayList<BookInfoBrief>(), "", friendlyErrorMessage(failure))
        }
    }
}

/** 登录后台结果（不可变，方便回投闭包捕获）。 */
class LoginOutcome {
    let ok: Bool
    let message: String
    let client: ?ZlibClient
    let credential: ?ZlibCredential
    let name: String
    let uid: String

    init(ok: Bool, message: String, client: ?ZlibClient, credential: ?ZlibCredential,
        name: String, uid: String) {
        this.ok = ok
        this.message = message
        this.client = client
        this.credential = credential
        this.name = name
        this.uid = uid
    }

    static func load(client: ZlibClient, email: String, password: String): LoginOutcome {
        try {
            let result = LoginApi.login(client, email, password)
            let name = if (result.user.name.isEmpty()) { email } else { result.user.name }
            LoginOutcome(true, "", Some(result.withClient(client)), Some(result.credential),
                name, "${result.user.id}")
        } catch (failure: ZlibError) {
            LoginOutcome(false, friendlyErrorMessage(failure), Option<ZlibClient>.None, Option<ZlibCredential>.None, "", "")
        }
    }
}

/** 用户资料刷新结果。 */
class ProfileOutcome {
    let ok: Bool
    let name: String
    let uid: String
    let quota: String
    let today: Int64
    let limit: Int64
    let error: String
    /** Kindle 推送邮箱（没设置就是空串；账号资料编辑要预填它）。 */
    let kindleEmail: String
    /** 是否 Premium（网站会员）。 */
    let premium: Bool
    /** 邮箱是否已验证。 */
    let confirmed: Bool

    init(ok: Bool, name: String, uid: String, quota: String, today: Int64, limit: Int64,
        error: String, kindleEmail: String, premium: Bool, confirmed: Bool) {
        this.ok = ok
        this.name = name
        this.uid = uid
        this.quota = quota
        this.today = today
        this.limit = limit
        this.error = error
        this.kindleEmail = kindleEmail
        this.premium = premium
        this.confirmed = confirmed
    }

    static func load(client: ZlibClient): ProfileOutcome {
        try {
            let user = UserApi.profile(client)
            let kindle = match (user.kindleEmail) {
                case Some(value) => value
                case None => ""
            }
            ProfileOutcome(true, user.name, "${user.id}",
                "今日 ${user.downloadsToday}/${user.downloadsLimit}",
                user.downloadsToday, user.downloadsLimit, "", kindle,
                user.isPremium, user.confirmed)
        } catch (failure: ZlibError) {
            ProfileOutcome(false, "", "", "", 0, 0, failure.detail, "", false, false)
        }
    }
}

/** 下载目标（原书 或 某个格式版本）。 */
class DownloadTarget {
    let id: Int64
    let hash: String

    init(id: Int64, hash: String) {
        this.id = id
        this.hash = hash
    }
}

/** 下载后台结果。 */
class DownloadOutcome {
    let ok: Bool
    let message: String
    let fileName: String
    let bytes: Int64

    init(ok: Bool, message: String, fileName: String, bytes: Int64) {
        this.ok = ok
        this.message = message
        this.fileName = fileName
        this.bytes = bytes
    }

    static func load(client: ZlibClient, target: DownloadTarget, dir: Path): DownloadOutcome {
        try {
            let info = BookApi.file(client, target.id, target.hash)
            if (!info.available()) {
                return DownloadOutcome(false, "服务端没有提供可下载链接（可能没有权限）", "", 0)
            }
            let written = BookApi.download(client, info, dir)
            DownloadOutcome(true, "", info.fileName(), written)
        } catch (failure: ZlibError) {
            DownloadOutcome(false, failure.detail, "", 0)
        }
    }
}

/**
 * 用户主目录（`%USERPROFILE%`，没有就用 `$HOME`）。
 */
func homeDir(): String {
    if (let Some(value) <- getVariable("USERPROFILE")) {
        value
    } else if (let Some(value) <- getVariable("HOME")) {
        value
    } else {
        "."
    }
}

/**
 * 应用数据目录：`~/.seline-app/SelineRead`。
 *
 * 设置、账号这类**需要长期保留**的东西放这里；图片缓存仍然放临时目录（可丢）。

 */
func appDataDir(): Path {
    Path(homeDir()).join(".seline-app").join("SelineRead")
}

/** 用户配置（JSON）：`~/.seline-app/SelineRead/config.json`。 */
private func configJsonPath(): String {
    appDataDir().join("config.json").toString()
}

/** 多账号存储（JSON）：`~/.seline-app/SelineRead/accounts.json`。 */
private func accountsJsonPath(): String {
    appDataDir().join("accounts.json").toString()
}


/** 确保数据目录存在（`~/.seline-app/SelineRead`）。 */
func ensureAppDataDir(): Unit {
    let dir = appDataDir()
    if (!exists(dir)) {
        try {
            Directory.create(dir, recursive: true)
        } catch (_: Exception) {
            ()
        }
    }
}
/* -------------------------------------------------- 下载日志 */

/**
 * 下载日志：`~/.seline-app/SelineRead/download-log.log`。
 *
 * 用户要求"每次下载在配置目录写一份 download-log.log"。这里记两层：
 *   1. **应用层**：每次下载的开始/进度里程碑/完成/失败，带耗时、平均速度、错误原文；
 *   2. **库层**：把 `selineDownload` 自己的 logger 接到同一个文件（分片、重试、
 *      断点续传探测都在里面）—— 排查"下载到一半失败"缺的正是这一层。
 */
func downloadLogPath(): String {
    appDataDir().join("download-log.log").toString()
}

private var downloadLogReady = false

/** 下载日志超过这个体积就在下次打开时清空（避免几年攒成几十 MB）。 */
let DOWNLOAD_LOG_MAX_BYTES: Int64 = 512 * 1024

/** 下载日志是否该轮转（纯函数，便于单测）。 */
func shouldRotateDownloadLog(sizeBytes: Int64): Bool {
    sizeBytes > DOWNLOAD_LOG_MAX_BYTES
}

/** 文件大小；不存在/读失败按 0（日志轮转只是尽力而为，不因读不到就报错）。 */
func fileSizeOrZero(path: String): Int64 {
    try {
        Int64(File.readFrom(Path(path)).size)
    } catch (_: Exception) {
        0
    }
}

/**
 * 打开下载日志（设置 → 下载说明）。
 *
 * 之前设置页只写了"失败原因会写进 download-log.log"，却没有入口 ——
 * 用户排障还得自己去 .seline-app\SelineRead 里翻。
 * 先 ensure 一次，保证文件存在（否则系统"打开"会弹找不到文件）。
 */
func openDownloadLogForUi(): Unit {
    ensureDownloadLog()
    selineOpenFile(downloadLogPath())
}



/** 打开下载日志（幂等）。顺便把 HTTP 超时调大：默认 60 秒对几十 MB 的书太短。 */
public func ensureDownloadLog(): Unit {
    if (downloadLogReady) {
        return
    }
    downloadLogReady = true
    try {
        ensureAppDataDir()
        // 超过上限先清空（日志里最有用的是最近几次下载的排查信息）
        if (shouldRotateDownloadLog(fileSizeOrZero(downloadLogPath()))) {
            File.writeTo(Path(downloadLogPath()), Array<Byte>())
        }
        let file = File(Path(downloadLogPath()), OpenMode.Append)
        DownloadLogger.sink = file
        DownloadLogger.level = LogLevel.INFO
        // 超时由每个 DownloadTask 的 config 带过去（读 10 分钟 / 写 2 分钟，见 startDownload），
        // 库会在该进程第一个下载任务启动时应用到共享客户端。
        downloadLogAppend("===== session start (download readTimeout=10m writeTimeout=2m) =====")
        let _ = httpReadTimeout()
    } catch (failure: Exception) {
        downloadLogReady = false
        writeDebugLog("download log open failed: ${failure.message}")
    }
}

/** 往下载日志追加一行（带时间戳）。 */
public func downloadLogAppend(text: String): Unit {
    try {
        ensureAppDataDir()
        let stamp = DateTime.now().toString()
        File.appendTo(Path(downloadLogPath()), ("[${stamp}] ${text}\n").toArray())
    } catch (_: Exception) {
        ()
    }
}

/** 从 URL 取主机名（日志里不记录带签名的完整链接）。 */
func urlHost(url: String): String {
    let marker = "://"
    match (url.indexOf(marker)) {
        case Some(at) =>
            let rest = url[(at + marker.size)..]
            match (rest.indexOf("/")) {
                case Some(slash) => rest[..slash]
                case None => rest
            }
        case None => "?"
    }
}

/** 字节数转可读文本（日志用）。 */
func logBytes(value: Int64): String {
    if (value >= 1024 * 1024) {
        "${value / (1024 * 1024)}.${(value % (1024 * 1024)) * 10 / (1024 * 1024)}MB"
    } else if (value >= 1024) {
        "${value / 1024}KB"
    } else {
        "${value}B"
    }
}

/** 读回上次保存的凭证；没有/损坏时返回游客凭证。 */
/**
 * 一个已保存的账号。
 *
 * 行格式：`email|name|userId|userKey|language|default(1/0)`
 */
public class AccountEntry <: ToString {
    public var email: String
    public var name: String
    public var userId: String
    public var userKey: String
    public var language: String
    public var isDefault: Bool
    /** 备注（自定义标签，不参与登录）。 */
    public var note: String

    public init(email: String, name: String, userId: String, userKey: String,
        language: String, isDefault: Bool, note!: String = "") {
        this.email = email
        this.name = name
        this.userId = userId
        this.userKey = userKey
        this.language = language
        this.isDefault = isDefault
        this.note = note
    }

    /** 展示名：昵称 > 邮箱 > uid。 */
    public func label(): String {
        if (!name.isEmpty()) {
            return name
        }
        if (!email.isEmpty()) {
            return email
        }
        userId
    }

    /** 转成 zlib 凭证。 */
    public func credential(): ZlibCredential {
        let lang = if (language.isEmpty()) {
            ZlibCredential.anonymous().language
        } else {
            language
        }
        ZlibCredential(userId: userId, userKey: userKey, siteLanguage: lang)
    }

    public func toString(): String {
        "${label()} (${userId})${if (isDefault) { " [默认]" } else { "" }}" +
            (if (note.isEmpty()) { "" } else { " <${note}>" })
    }
}

/** 把 `BookInfo` 列表（搜索结果）归一化成网格项。 */
func cellsFromBooks(books: ArrayList<BookInfo>, siteUrl: String): ArrayList<BookCell> {
    let cells = ArrayList<BookCell>()
    for (book in books) {
        var author = ""
        if (let Some(value) <- book.author) {
            author = value
        }
        let meta = if (book.extension.isEmpty()) {
            ""
        } else {
            "${book.extension} · ${book.filesizeString}"
        }
        cells.add(BookCell(book.id, book.hash, book.title, author,
            normalizeCoverUrl(book.cover, siteUrl), meta, info: Some(book)))
    }
    cells
}

/**
 * 应用状态。
 *
 * `window` 用 `?DesktopApp` 保存：它在建窗口之后才有值，而 State 在之前就构造了。
 */
/**
 * 把 `ZlibError` 翻成一句用户能看懂的话（不暴露 URL / attempts 等内部诊断）。
 *
 * 内部诊断仍然写 debug 日志；页面上只显示这一句。
 */
func friendlyErrorMessage(failure: ZlibError): String {
    match (failure.kind) {
        case ZlibErrorKind.BadResponse =>
            "服务器返回了无法识别的内容（可能被 DiamWall/Cloudflare 风控或站点维护，请切换自定义站点）"
        case ZlibErrorKind.ApiFailure =>
            if (failure.serverMessage.isEmpty()) {
                "接口返回失败"
            } else {
                "接口返回失败：${failure.serverMessage}"
            }
        case ZlibErrorKind.NotLoggedIn => "需要登录后才能访问"
        case ZlibErrorKind.NotFound => "内容不存在或已被删除"
        case ZlibErrorKind.Forbidden => "访问被拒绝（可能是站点风控）"
        // 用户视角：站点连接被换掉了（换站/登出/重连），重试一次就好
        case ZlibErrorKind.Closed => "连接已重置，请重试一次"
        case ZlibErrorKind.Cangjie => "网络链接失败"
    }
}
/**
 * 把下载失败原因压成一行短提示（toast 用）。
 *
 * 引擎的错误消息长这样：`下载失败: HTTP 522（不可重试）：<html>...`，
 * 直接塞进 toast 会撑成好几行。这里去掉重复前缀、只取第一行、最多 40 个字符。
 */
func shortDownloadError(message: String): String {
    var text = message.trimAscii()
    for (prefix in ["下载失败: ", "下载失败：", "下载失败:"]) {
        if (text.startsWith(prefix)) {
            text = text[prefix.size..].trimAscii()
        }
    }
    match (text.indexOf("\n")) {
        case Some(at) => text = text[..at].trimAscii()
        case None => ()
    }
    // 引擎的失败消息里常带服务端返回的 HTML（"HTTP 522（不可重试）：<!DOCTYPE html>…"）：
    // 从第一个 '<' 起全裁掉，否则下载行里会出现半截 HTML 标签
    match (text.indexOf("<")) {
        case Some(at) => text = text[..at].trimAscii()
        case None => ()
    }
    // 裁完可能剩下"HTTP 522（不可重试）："这种挂个冒号结尾的半句
    for (suffix in ["：", ":", "（不可重试）", "（不可重试）："]) {
        if (text.endsWith(suffix)) {
            text = text[..(text.size - suffix.size)].trimAscii()
        }
    }
    if (text.isEmpty()) {
        // 全是 HTML/换行：给一句能看懂的兜底，别把行留空
        return "服务器返回了错误页面（详见下载日志）"
    }
    let runes = text.toRuneArray()
    if (Int64(runes.size) <= 40) {
        return text
    }
    let builder = StringBuilder()
    var index: Int64 = 0
    for (rune in runes) {
        if (index >= 40) {
            break
        }
        builder.append(rune)
        index += 1
    }
    builder.toString() + "…"
}

/**
 * 冒烟巡检的步骤计数。
 *
 * 用类持有可变计数而不是 `var`：仓颉的逃逸闭包不能捕获 `var` 局部变量
 *（会报 "lambda capturing mutable variables needs to be called directly"）。
 */
private class SmokeTourProgress {
    var step: Int64 = 0
}

/** 记一步巡检（跑在后台线程，直接写日志文件即可）。 */
@When[debug]
private func logSmokeStep(progress: SmokeTourProgress, title: String): Unit {
    progress.step += 1
    writeDebugLog("smoke: step ${progress.step} ${title}")
}

/** 把 `"9000,15000"` 这种滚动脚本解析成步骤列表（探针一次只能设一个滚动值时用它连续滚）。 */
func parseScrollSteps(text: String): ArrayList<Float32> {
    let steps = ArrayList<Float32>()
    for (part in text.split(",")) {
        let trimmed = part.trimAscii()
        if (trimmed.isEmpty()) {
            continue
        }
        match (Float32.tryParse(trimmed)) {
            case Some(value) => steps.add(value)
            case None => ()
        }
    }
    steps
}

/**
 * 启动时是否该自动扫一次下载目录（纯函数，便于单测）。
 *
 * 场景：`downloads.json` 被删/损坏、或用户在旧版本里下过书 —— 下载页空着，
 * 但文件其实都在目录里。历史为空且设了下载目录就自动登记一次，省得用户自己点。
 */
/** 进入下载设置时是否该后台扫一次未完成下载（纯函数，便于单测）。 */
func shouldScanPartialDownloads(scanned: Bool, busy: Bool): Bool {
    !scanned && !busy
}

func shouldAutoScanDownloads(historyCount: Int64, downloadDir: String,
    alreadyScanned: Bool): Bool {
    !alreadyScanned && historyCount <= 0 && !downloadDir.isEmpty()
}

/**
 * 「重新拉取站点」的前置检查（纯函数，便于单测）：返回不能执行的原因，`None` 表示可以执行。
 */
func siteRefreshBlockReason(official: Bool, seedConfigured: Bool, busy: Bool): ?String {
    if (busy) {
        return Some("正在刷新站点，请稍候")
    }
    if (official) {
        return Some("官方地址不支持自动换站：请改选其它官方地址，或使用「自定义站 + 种子站」")
    }
    if (!seedConfigured) {
        return Some("没有配置种子站，无法自动换站")
    }
    None
}

/** 剪贴板写入重试次数（Windows 上剪贴板常被别的程序短暂占用，实测会失败）。 */
let CLIPBOARD_RETRY_ATTEMPTS: Int64 = 5

/** 第 n 次重试前的等待毫秒（remaining 越大等得越久：100/200/300…，总约 1.5s）。 */
func clipboardRetryDelayMs(remaining: Int64): Int64 {
    (CLIPBOARD_RETRY_ATTEMPTS - remaining + 1) * 100
}

/** 是不是"连不上站点"这类可自愈的错误（客户端就绪后应自动重试，而不是让用户手点）。 */
func isTransientOfflineError(text: String): Bool {
    !text.isEmpty() && text.contains("站点未连接")
}

/** 换站/登出时旧客户端的默认延迟关闭时长（毫秒）。 */
let CLIENT_RETIRE_DELAY_MS: Int64 = 120_000

/** 封面缓存目录统计的临时容器（闭包不能捕获 `var`，只能捕获不可变引用 + 可变字段）。 */
private class CoverCacheScanResult {
    var files: Int64 = 0
    var bytes: Int64 = 0
}

/** 评论折行缓存的 key（纯函数，便于单测；宽度按 8px 分桶，缩放变化会自然换桶）。 */
func commentWrapCacheKey(commentId: Int64, tag: String, width: Float32,
    pointSize: Float32): String {
    let bucket = Int64(width / 8.0) * 8
    "${commentId}|${tag}|${bucket}|${Int64(pointSize)}"
}

/** 目录选择器的一行：显示名 + 绝对路径。 */
public class FolderEntry {
    public let name: String
    public let path: String

    init(name: String, path: String) {
        this.name = name
        this.path = path
    }
}

public class AppState {
    /**
     * 是否允许写用户数据（config.json / downloads.json）。
     *
     * 单测要用 `AppState(persist: false)`：测试会点"搜索历史""删除下载"这些**生产路径**，
     * 不关掉的话每跑一次 `cjpm test` 都会改写用户真实的
     * `~/.seline-app/SelineRead/config.json`（踩过：一次测试把下载目录和站点设置清空了）。
     */
    private let persistenceEnabled: Bool

    public init(persist!: Bool = true) {
        this.persistenceEnabled = persist
    }

    /** 当前一级页签：0 热门 / 1 搜索 / 2 下载 / 3 设置。 */
    /**
     * 页面导航（`seline_ui` 的通用路由栈）。
     *
     * 一级页签 = 栈底，详情/书单详情 = 压栈的二级页；`pageFor` 只按
     * `nav.current()` 分派。旧的 `detailOpen` / `booklistOpen` 保留为**镜像**：
     * 给"手机上要不要显示底部胶囊"这类非导航判断用（见 `setRootTab`）。
     */
    public let nav = SelineNavigator(ROUTE_HOME)
    public let tab = State<Int64>(0)
    /** 标题栏搜索框内容。 */
    public let searchText = State<String>("")
    /** 侧栏是否展开（宽版带文字 / 窄版只有图标）。 */
    public let railExpanded = State<Bool>(false)
    /** 「分区」折叠组是否展开。 */
    public let railZonesOpen = State<Bool>(false)
    /** 侧栏动画**是否已经走完**（0 = 收起，1 = 展开）。 */
    public let railProgress = State<Float32>(0.0)
    /** 状态栏文案。 */
    public let status = State<String>("正在连接 Z-Library…")
    /** 最近一次错误（非空时页面顶部显示红色提示条）。 */
    public let error = State<String>("")
    /** 是否正在加载首页数据。 */
    public let loading = State<Bool>(false)
    /**
     * 后台初始化「卡住」：20 秒还没建好客户端就置真。
     *
     * 没有它的话，站点连不上时首页/书单页会**永远停在骨架**（实测断网时就是），
     * 用户既看不到原因也没有重试入口。
     */
    public let clientStalled = State<Bool>(false)
    /** 验收用：强制显示骨架（截图/回归用）。 */
    public let forceSkeleton = State<Bool>(false)
    /** 设置页左侧竖直页签：0 显示设置 / 1 下载设置 / 2 网络设置。 */
    public let settingsTab = State<Int64>(0)
    /** 显示设置：深浅色（与 darkMode 同步）。 */
    public let downloadPathInput = State<String>("")
    /** 网络设置：3 个官方站（占位，留空但不可删）+ 自定义站 + 种子站 + 当前选中站。 */
    public let officialSites = State<ArrayList<String>>(ArrayList<String>())
    public let customSites = State<ArrayList<String>>(ArrayList<String>())
    /** 种子站：单个「引导站」，只用来问出新域名（它的响应头会带 Location 重定向）。 */
    public let seedSite = State<String>("")
    public let activeSite = State<String>("")
    /** 新站输入框内容（自定义站 / 种子站）。 */
    public let siteInput = State<String>("")
    public let seedInput = State<String>("")
    public let networkMessage = State<String>("")
    /** 下载管理器（selineDownload）：任务列表 + 进度刷新计数。 */
    public let downloadItems = State<ArrayList<DownloadItem>>(ArrayList<DownloadItem>())
    public let downloadsTick = State<Int64>(0)
    /** 下载页分段：0 = 本地下载记录，1 = 网站下载记录（服务端，含其它设备）。 */
    public let downloadsSource = State<Int64>(0)

    /** 切换下载页分段；切回顶部，避免两个列表滚动位置互相干扰。 */
    public func setDownloadsSource(index: Int64): Unit {
        let value = if (index == 1) { 1 } else { 0 }
        if (downloadsSource.value == value) {
            return
        }
        downloadsSource.value = value
        downloadsScroll.value = 0.0
    }
    /** 搜索历史（最近在前，最多 SEARCH_HISTORY_CAP 条），随 config.json 持久化。 */
    public let searchHistory = State<ArrayList<String>>(ArrayList<String>())
    /** 搜索历史面板是否展开（点搜索框弹出）。 */
    public let searchHistoryOpen = State<Bool>(false)
    /**
     * 会被写入的用户数据文件清单（诊断 / 测试用）。
     *
     * 「unit 测试不许写用户数据」这条规矩需要一个可检查的边界：测试拿这份清单在前后各算一次
     * 内容哈希，就能发现某个写盘函数漏了 `persist: false` 守卫（第 46 轮 accounts.json 被覆盖
     * 就是这么发现的）。
     */
    public func userDataFiles(): Array<String> {
        [configFilePath(), accountsJsonPath(), downloadsJsonPath()]
    }

    /* -------------------------------------------------- 网站下载记录 */

    /** 账号页在等客户端就绪（避免重复排队，也避免启动期就被钉成错误态）。 */
    private var serverDownloadsWaitingClient = false

    /** 进入账号页时懒加载一次（失败不清空已有列表）。 */
    public func ensureServerDownloadsLoaded(): Unit {
        if (probePinnedForTest) {
            return
        }
        if (serverDownloadsLoaded || serverDownloadsLoading.value ||
            !serverDownloadsError.value.isEmpty() || !loggedIn.value) {
            return
        }
        // 启动期客户端还在后台创建：排队等就绪再拉。
        // 以前这里直接 loadServerDownloads() → 写「站点未连接」错误 → ensure 的
        // "有错误就不再自动拉" 让整块永久停在错误态（实测启动即停在账号页时必现）。
        if (client.isNone()) {
            if (!serverDownloadsWaitingClient) {
                serverDownloadsWaitingClient = true
                whenClientReady({=>
                    serverDownloadsWaitingClient = false
                    serverDownloadsLoaded = false
                    serverDownloadsError.value = ""
                    ensureServerDownloadsLoaded()
                })
            }
            return
        }
        loadServerDownloads()
    }

    /** 拉服务端下载记录（reset=false 表示"加载更多"）。 */
    public func loadServerDownloads(reset!: Bool = true): Unit {
        if (!loggedIn.value) {
            serverDownloadsError.value = "登录后查看网站下载记录"
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                // 别静默 return：否则账号页会显示"没有下载记录"，和真实原因（没连上）不符
                serverDownloadsError.value = "站点未连接，请检查网络后重试"
                return
        }
        let target = if (reset) { 1 } else { serverDownloadsNextPage.value }
        if (target <= 0) {
            return
        }
        serverDownloadsGeneration += 1
        let generation = serverDownloadsGeneration
        serverDownloadsLoading.value = true
        startSectionWatchdog("serverDownloads", generation)
        if (reset) {
            serverDownloadsError.value = ""
        }
        let _ = spawn {=>
            try {
                let page = UserApi.downloaded(clientBox.value, page: target, limit: 24)
                let cells = cellsFromBooks(page.books, clientBox.value.currentSiteUrl())
                let hasMore = page.pagination.hasMore()
                let total = page.pagination.totalItems
                postToUi({=>
                    if (generation != serverDownloadsGeneration) {
                        writeDebugLog("drop stale server downloads: gen=${generation}")
                        return
                    }
                    if (reset) {
                        serverDownloads.value = cells
                    } else {
                        serverDownloads.value = mergeBookCells(serverDownloads.value, cells)
                    }
                    serverDownloadsNextPage.value = if (hasMore) { target + 1 } else { 0 }
                    serverDownloadsLoaded = true
                    serverDownloadsLoading.value = false
                    serverDownloadsError.value = ""
                    // 该接口不带封面时画的是占位图：记一下空封面数量，排查"为什么全是默认图"
                    var emptyCovers: Int64 = 0
                    for (cell in cells) {
                        if (cell.cover.isEmpty()) {
                            emptyCovers += 1
                        }
                    }
                    let sampleCover = if (cells.isEmpty()) { "" } else { cells[0].cover }
                    writeDebugLog("server downloads: page=${target} count=${cells.size} " +
                        "total=${total} next=${serverDownloadsNextPage.value} " +
                        "emptyCovers=${emptyCovers} sampleCover='${sampleCover}'")
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    if (generation != serverDownloadsGeneration) {
                        return
                    }
                    serverDownloadsLoading.value = false
                    serverDownloadsError.value = "加载网站下载记录失败：${friendlyErrorMessage(failure)}"
                    writeDebugLog("server downloads failed: ${failure.detail}")
                })
            }
        }
    }

    /** 加载更多（页底 LoadMoreNotice 触发）。 */
    public func showMoreServerDownloads(): Unit {
        if (serverDownloadsNextPage.value > 0 && !serverDownloadsLoading.value) {
            loadServerDownloads(reset: false)
        }
    }

    /**
     * 仅标记"网站下载记录"过期（保留当前列表，下次进账号页静默重拉）。
     *
     * 下载完成时调用：服务端记录多了一条，但用户可能正在看这个列表，
     * 直接清空会闪一下空态。
     */
    private func markServerDownloadsStale(): Unit {
        serverDownloadsLoaded = false
    }

    /** 换号/登出：清掉账号维度的记录。 */
    private func invalidateServerDownloads(): Unit {
        serverDownloadsGeneration += 1
        serverDownloadsLoaded = false
        serverDownloadsNextPage.value = 0
        serverDownloadsError.value = ""
        serverDownloads.value = ArrayList<BookCell>()
        serverDownloadsLoading.value = false
    }

    /* -------------------------------------------------- 账号备注 */
    /* -------------------------------------------------- 账号备注 */

    /** 打开某账号的备注编辑框（预填已有备注）。 */
    public func openAccountNoteDialog(userId: String): Unit {
        for (entry in accounts.value) {
            if (entry.userId == userId) {
                accountNoteUserId.value = userId
                accountNoteText.value = entry.note
                accountNoteOpen.value = true
                writeDebugLog("account note dialog: userId=${userId} note='${entry.note}'")
                return
            }
        }
        showToastNow("找不到这个账号")
    }

    public func closeAccountNoteDialog(): Unit {
        accountNoteOpen.value = false
        accountNoteUserId.value = ""
        accountNoteText.value = ""
    }

    /** 保存备注并落盘（空串 = 清掉备注）。 */
    public func saveAccountNote(): Unit {
        let userId = accountNoteUserId.value
        if (userId.isEmpty()) {
            return
        }
        let text = accountNoteText.value.trimAscii()
        var saved = false
        for (entry in accounts.value) {
            if (entry.userId == userId) {
                entry.note = text
                saved = true
                break
            }
        }
        if (!saved) {
            showToastNow("找不到这个账号")
            closeAccountNoteDialog()
            return
        }
        saveAccounts()
        closeAccountNoteDialog()
        showToastNow(if (text.isEmpty()) { "已清除备注" } else { "备注已保存：${text}" },
            kind: ToastKind.Success)
        writeDebugLog("account note saved: userId=${userId} note='${text}'")
    }

    /* -------------------------------------------------- 回到顶部 */

    /** 当前页面（含二级页）的滚动量，"回到顶部"按钮靠它决定显隐。 */
    public func activeScrollOffset(): Float32 {
        if (detailOpen.value) {
            return detailScroll.value
        }
        if (booklistOpen.value) {
            return booklistDetailScroll.value
        }
        match (tab.value) {
            case 0 => if (lastKeyword.value.isEmpty()) { homeScroll.value } else { searchScroll.value }
            case 1 => favoritesScroll.value
            case 2 => booklistsScroll.value
            case 3 => downloadsScroll.value
            case 4 => settingsScroll.value
            case _ => accountScroll.value
        }
    }

    /** 侧栏区域滚轮：把滚轮位移转给当前页面（侧栏打开时用户常把鼠标停在左侧）。 */
    public func nudgeActivePageScroll(delta: Float32): Unit {
        let next = max(0.0, activeScrollOffset() + delta)
        if (detailOpen.value) {
            detailScroll.value = next
        } else if (booklistOpen.value) {
            booklistDetailScroll.value = next
        } else {
            match (tab.value) {
                case 0 =>
                    if (lastKeyword.value.isEmpty()) {
                        homeScroll.value = next
                    } else {
                        searchScroll.value = next
                    }
                case 1 => favoritesScroll.value = next
                case 2 => booklistsScroll.value = next
                case 3 => downloadsScroll.value = next
                case 4 => settingsScroll.value = next
                case _ => accountScroll.value = next
            }
        }
    }

    /** 把当前页面滚回顶部（二级页优先）。 */
    public func scrollActivePageToTop(): Unit {
        if (detailOpen.value) {
            detailScroll.value = 0.0
        } else if (booklistOpen.value) {
            booklistDetailScroll.value = 0.0
        } else {
            match (tab.value) {
                case 0 =>
                    if (lastKeyword.value.isEmpty()) {
                        homeScroll.value = 0.0
                    } else {
                        searchScroll.value = 0.0
                    }
                case 1 => favoritesScroll.value = 0.0
                case 2 => booklistsScroll.value = 0.0
                case 3 => downloadsScroll.value = 0.0
                case 4 => settingsScroll.value = 0.0
                case _ => accountScroll.value = 0.0
            }
        }
        writeDebugLog("scroll to top: tab=${tab.value} detail=${detailOpen.value} " +
            "booklist=${booklistOpen.value}")
    }

    /* -------------------------------------------------- 界面缩放 */

    /** 可选缩放档位。 */
    private let UI_SCALE_STEPS: Array<Float64> = [1.0, 1.25, 1.5]

    public func uiScaleIndex(): Int64 {
        var index: Int64 = 0
        for (step in UI_SCALE_STEPS) {
            if ((step - uiScale.value) < 0.0001 && (uiScale.value - step) < 0.0001) {
                return index
            }
            index += 1
        }
        0
    }

    /**
     * 设置界面缩放：立即调 `setWindowScaling`（不用重启），并落盘。
     *
     * 注意会改变窗口的**逻辑像素**尺寸：1100 逻辑宽的窗口在 1.25 下只剩 880，
     * 手机布局断点（860）可能因此被跨过，这是预期行为。
     */
    public func setUiScaleIndex(index: Int64): Unit {
        let clamped = if (index < 0) {
            0
        } else if (index >= Int64(UI_SCALE_STEPS.size)) {
            Int64(UI_SCALE_STEPS.size) - 1
        } else {
            index
        }
        let value = UI_SCALE_STEPS[clamped]
        if (value == uiScale.value) {
            return
        }
        uiScale.value = value
        match (app) {
            case Some(appRef) =>
                appRef.setScaling(
                    WindowScaleSettings(followSystem: true, zoom: Float32(value)))
            case None => ()
        }
        saveUserConfig()
        showToastNow("界面缩放 ${Int64(value * 100.0)}%（已立即生效）", kind: ToastKind.Info)
        writeDebugLog("ui scale -> ${value}")
    }

    /** Ctrl+= / Ctrl+小键盘+：放大界面（到最大档就停在 150%） */
    public func zoomInUi(): Unit {
        setUiScaleIndex(uiScaleIndex() + 1)
    }

    /** Ctrl+- / Ctrl+小键盘-：缩小界面（到最小档就停在 100%） */
    public func zoomOutUi(): Unit {
        setUiScaleIndex(uiScaleIndex() - 1)
    }

    /** Ctrl+0：界面缩放恢复 100% */
    public func resetUiZoom(): Unit {
        setUiScaleIndex(0)
    }
    /* -------------------------------------------------- 收藏批量取消 */

    /** 进入多选模式（清掉上次残留的选中）。 */
    public func enterFavoritesSelectMode(): Unit {
        favoritesSelection.clear()
        favoritesSelectMode.value = true
    }

    /** 退出多选模式（同时清空选中）。 */
    public func exitFavoritesSelectMode(): Unit {
        favoritesSelection.clear()
        favoritesSelectMode.value = false
    }

    public func isFavoriteSelected(id: Int64): Bool {
        favoritesSelection.contains(id)
    }

    /** 点卡片：在多选模式下切换选中。 */
    public func toggleFavoriteSelected(id: Int64): Unit {
        if (favoritesSelection.contains(id)) {
            favoritesSelection.remove(id)
        } else {
            favoritesSelection.add(id)
        }
    }

    public func selectedFavoritesCount(): Int64 {
        Int64(favoritesSelection.size)
    }

    /** 全选"当前可见的"收藏（筛选后只剩几本时不该选到看不见的）。 */
    public func selectAllVisibleFavorites(): Unit {
        for (cell in visibleFavorites()) {
            favoritesSelection.add(cell.id)
        }
    }

    public func clearFavoritesSelection(): Unit {
        favoritesSelection.clear()
    }

    /**
     * 批量取消收藏（多选模式下的确认动作）。
     *
     * 逐条调用 `BookApi.unsave`：出错不中断，最后汇总成功/失败数，
     * 成功的就地从事列表里删除，避免整页重拉。
     */
    public func cancelSelectedFavorites(): Unit {
        let ids = ArrayList<Int64>()
        for (id in favoritesSelection) {
            ids.add(id)
        }
        if (ids.isEmpty()) {
            showToastNow("先选中要取消收藏的书", kind: ToastKind.Info)
            return
        }
        if (!loggedIn.value) {
            showToastNow("取消收藏需要登录", kind: ToastKind.Info)
            return
        }
        if (favoriteBusy.value) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
                return
        }
        favoriteBusy.value = true
        let _ = spawn {=>
            let counts = BatchUnfavoriteCounts()
            for (id in ids) {
                try {
                    BookApi.unsave(clientBox.value, id)
                    counts.done += 1
                } catch (_: Exception) {
                    counts.failed += 1
                }
            }
            let doneIds = ArrayList<Int64>()
            for (id in ids) {
                doneIds.add(id)
            }
            let done = counts.done
            let failed = counts.failed
            postToUi({=>
                favoriteBusy.value = false
                // 只有成功的那些从列表里删掉；失败的下次重试还在
                //（失败和成功的 id 无法一一对应时，保守地按"失败数从尾部保留"处理没有意义，
                //  这里改为：失败时整批不删，避免删掉其实没取消成功的）
                if (failed == 0) {
                    let kept = ArrayList<BookCell>()
                    let removeSet = HashSet<Int64>()
                    for (id in doneIds) {
                        removeSet.add(id)
                    }
                    for (fav in favorites.value) {
                        if (!removeSet.contains(fav.id)) {
                            kept.add(fav)
                        }
                    }
                    favorites.value = kept
                    favoritesSelection.clear()
                    rebuildFavoritesSorted()
                    if (favorites.value.isEmpty()) {
                        favoritesSelectMode.value = false
                    }
                    showToastNow("已取消收藏 ${done} 本", kind: ToastKind.Success)
                } else {
                    showToastNow("已取消 ${done} 本，${failed} 本失败（可再试一次）",
                        kind: ToastKind.Error)
                }
                writeDebugLog("favorites batch unfavorite: done=${done} failed=${failed}")
            })
        }
    }

    /* -------------------------------------------------- 下载并发 */

    /** 并发档位：小 → 大。0 不在档位里，读不到配置时归到默认档（16）。 */
    private let DOWNLOAD_CONCURRENCY_STEPS: Array<Int64> = [2, 4, 8, 16]

    /** 当前并发档位的下标（给「点一下换一档」用）。 */
    public func downloadConcurrencyIndex(): Int64 {
        let current = downloadConcurrency.value
        var index: Int64 = 0
        for (step in DOWNLOAD_CONCURRENCY_STEPS) {
            if (step == current) {
                return index
            }
            index += 1
        }
        // 0（未设置）按库默认 16 处理
        Int64(DOWNLOAD_CONCURRENCY_STEPS.size) - 1
    }

    public func downloadConcurrencyLabel(): String {
        let value = downloadConcurrency.value
        if (value <= 0) {
            "默认（16）"
        } else {
            "${value} 个"
        }
    }

    /** 点一下换一档（2 → 4 → 8 → 16 → 2）。 */
    public func cycleDownloadConcurrency(): Unit {
        let index = downloadConcurrencyIndex()
        let next = downloadConcurrencyIndexAfter(index + 1)
        setDownloadConcurrency(DOWNLOAD_CONCURRENCY_STEPS[next])
    }

    /** 指定档位的下一个（越界回到 0）。 */
    private func downloadConcurrencyIndexAfter(index: Int64): Int64 {
        if (index < 0 || index >= Int64(DOWNLOAD_CONCURRENCY_STEPS.size)) {
            0
        } else {
            index
        }
    }

    /** 设置并发并立即生效（连接池已建好也会一起放大/收窄到新值）。 */
    public func setDownloadConcurrency(value: Int64): Unit {
        let clamped = if (value < 1) {
            1
        } else if (value > 16) {
            16
        } else {
            value
        }
        downloadConcurrency.value = clamped
        // 库的 setMaxConnectionsPerHost 是"只增不减"的语义，缩小需重建池；
        // 这里只保证设置生效，缩小的极端场景留给下次启动。
        setMaxConnectionsPerHost(clamped)
        saveUserConfig()
        writeDebugLog("download concurrency -> ${clamped}")
    }

    /** 启动时把配置里的并发生效（在第一次下载之前调用）。 */
    private func applySavedDownloadConcurrency(): Unit {
        let saved = downloadConcurrency.value
        if (saved > 0) {
            setMaxConnectionsPerHost(saved)
            writeDebugLog("download concurrency (saved) -> ${saved}")
        }
    }

    /* -------------------------------------------------- 连接测试 */

    /**
     * 测一下当前站点通不通（网络设置里的「测试」按钮）。
     *
     * 用 `probeSite`（HEAD + 5s 超时，不跟随跳转）：失败时能告诉用户是"完全无响应"
     * 还是"有响应但状态异常"，比只显示"网络链接失败"具体。
     */
    public func testSiteConnection(): Unit {
        if (connectionTestBusy.value) {
            return
        }
        let site = if (activeSite.value.isEmpty()) { OFFICIAL_SITES[0] } else { activeSite.value }
        connectionTestBusy.value = true
        connectionTestResult.value = "正在测试 ${displaySiteUrl(site)} …"
        writeDebugLog("conn test: begin site=${site}")
        let _ = spawn {=>
            let probe = probeSite(site, timeoutSeconds: 5)
            postToUi({=>
                connectionTestBusy.value = false
                connectionTestResult.value = connectionTestSummary(probe, site)
                writeDebugLog("conn test: site=${site} status=${probe.status} " +
                    "reachable=${probe.reachable}")
            })
        }
    }

    /* -------------------------------------------------- 复制书名 / 链接 */

    /**
     * 某本书网页版的完整 URL。
     *
     * 抽成纯函数：详情页「复制链接」和卡片右键菜单都要用，也方便单测（不碰剪贴板）。
     */
    public func bookWebUrl(cell: BookCell): String {
        if (cell.id <= 0 || cell.hash.isEmpty()) {
            return ""
        }
        "${currentSite()}/book/${cell.id}/${cell.hash}"
    }

    /** 复制书名到剪贴板（卡片右键菜单）。 */
    public func copyBookTitle(cell: BookCell): Unit {
        if (cell.title.isEmpty()) {
            showToastNow("书名还没加载出来")
            return
        }
        copyTextToClipboard(cell.title, "已复制书名：${cell.title}")
    }

    /** 复制书籍网页链接到剪贴板（卡片右键菜单）。 */
    public func copyBookLink(cell: BookCell): Unit {
        let url = bookWebUrl(cell)
        if (url.isEmpty()) {
            showToastNow("正在获取中，请稍后")
            return
        }
        copyTextToClipboard(url, "已复制链接")
    }

    /** 复制详情页当前书名的链接（详情页菜单用）。 */
    public func copyDetailLink(): Unit {
        if (detailId.value <= 0 || detailHash.value.isEmpty()) {
            showToastNow("正在获取中，请稍后")
            return
        }
        copyTextToClipboard("${currentSite()}/book/${detailId.value}/${detailHash.value}",
            "已复制链接")
    }

    /** 写剪贴板 + 提示（失败给错误 toast，不影响主流程）。 */
    private func copyTextToClipboard(text: String, successMessage: String,
        fallbackFile!: String = ""): Unit {
        attemptClipboardWrite(text, successMessage, CLIPBOARD_RETRY_ATTEMPTS, fallbackFile)
    }

    /** 复制下载日志路径（路径太长，方便贴给人 / 粘到资源管理器）。 */
    public func copyDownloadLogPath(): Unit {
        copyTextToClipboard(downloadLogPath(), "已复制下载日志路径")
    }

    /** 诊断信息的兜底文件：剪贴板被占用时写这里，别让用户白复制一次。 */
    public func diagnosticsFallbackPath(): String {
        Path(getVariable("TEMP") ?? ".").join("seline_read_diagnostics.txt").toString()
    }

    /**
     * 真正写剪贴板；Windows 剪贴板是**独占资源**（别的程序刚打开时会失败），
     * 所以失败后按 100/200/300… ms 退避在 UI 线程重试（总共约 1.5s）。
     *
     * 不能直接在后台线程调 `Clipboard.setText`：SDL 剪贴板 API 要求主线程。
     * 最后仍失败且给了 `fallbackFile` 就写入文件并告诉用户路径（诊断为典型场景）。
     */
    private func attemptClipboardWrite(text: String, successMessage: String,
        remaining: Int64, fallbackFile: String): Unit {
        try {
            Clipboard.setText(text)
            showToastNow(successMessage, kind: ToastKind.Success)
            writeDebugLog("clipboard: ${text}")
        } catch (failure: Exception) {
            if (remaining > 0) {
                let delay = clipboardRetryDelayMs(remaining)
                let _ = spawn {=>
                    sleep(delay * Duration.millisecond)
                    postToUi({=> attemptClipboardWrite(text, successMessage, remaining - 1,
                        fallbackFile) })
                }
                return
            }
            writeDebugLog("clipboard failed: ${failure.message}")
            if (!fallbackFile.isEmpty()) {
                try {
                    File.writeTo(Path(fallbackFile), text.toArray())
                    showToastNow("剪贴板被占用，已保存到 ${fallbackFile}", kind: ToastKind.Success)
                    writeDebugLog("clipboard fallback file: ${fallbackFile}")
                    return
                } catch (_: Exception) {
                    ()
                }
            }
            showToastNow("复制失败：剪贴板被其它程序占用，请稍后再试", kind: ToastKind.Error)
        }
    }

    /* -------------------------------------------------- 诊断信息 */

    /**
     * 诊断信息文本（设置页「复制」用）。
     *
     * 排障时用户只要贴这一段，就能看到版本/窗口/站点/路径/最近错误 ——
     * 比来回问"你什么系统、装的哪个版本"快得多。
     */
    public func diagnosticsText(): String {
        let lines = ArrayList<String>()
        lines.add("Seline Read ${APP_VERSION}（Cangjie 1.2.0）")
        // 尺寸取整再拼：默认 Float32 插值会变成 1280.000000 这种噪音
        lines.add("窗口：${Int64(SELINE_WINDOW.width)} x ${Int64(SELINE_WINDOW.height)} " +
            "mobile=${isMobileLayout()}")
        lines.add("主题：${if (darkMode.value) { "dark" } else { "light" }}")
        lines.add("客户端就绪：${isClientReady()} 登录：${loggedIn.value} " +
            "卡住：${clientStalled.value}")
        lines.add("站点：${activeSite.value}（种子站 ${seedSite.value}）")
        lines.add("下载目录：${downloadDir.value}")
        lines.add("配置目录：${appDataDir().toString()}")
        // 带上大小：用户反馈"日志打不开/太大"时一眼能看出来
        lines.add("日志：${debugLogPath()}（${formatBytes(fileSizeOrZero(debugLogPath()))}）")
        lines.add("最近错误：${if (error.value.isEmpty()) { "无" } else { error.value }}")
        var text = ""
        for (line in lines) {
            text += line + "\n"
        }
        text.trimAscii()
    }

    /** 把诊断信息复制到剪贴板。 */
    public func copyDiagnostics(): Unit {
        // 走统一的重试 + 兜底：剪贴板被占用时写到文件，用户还能把文件发给别人
        copyTextToClipboard(diagnosticsText(), "诊断信息已复制，可直接贴给别人",
            fallbackFile: diagnosticsFallbackPath())
    }

    /* -------------------------------------------------- 书籍右键菜单 */
    /** 卡片右键菜单是否展开 / 正在收起（动画）。 */
    public let bookMenuOpen = State<Bool>(false)
    public let bookMenuClosing = State<Bool>(false)
    public let bookMenuSpring = Spring(0.0, stiffness: 300.0, damping: 28.0)
    /** 右键菜单的滚动位置（条目多时窗口放不下）。 */
    public let bookMenuScroll = State<Float32>(0.0)
    /** 右键选中的书（菜单项的动作对象）。 */
    private var bookMenuCell: ?BookCell = None
    private var bookMenuAnchorX: Float32 = 0.0
    private var bookMenuAnchorY: Float32 = 0.0

    /** 快捷键帮助面板是否展开（Ctrl+K）。 */
    public let shortcutHelpOpen = State<Bool>(false)
    /** 快捷键帮助面板的滚动位置（条目变多后手机放不下，需要能滚）。 */
    public let shortcutHelpScroll = State<Float32>(0.0)
    /** 下载页排序模式（0 最近添加 / 1 按状态 / 2 按名称，仅界面态不持久化）。 */
    public let downloadSort = State<Int64>(0)
    /** 下载页筛选模式（0 全部 / 1 进行中 / 2 已结束）。 */
    public let downloadFilter = State<Int64>(0)
    /** 本次运行是否已自动扫过下载目录（避免每次 profile 刷新都扫一遍）。 */
    private var autoScanDone = false
    /** 「重新拉取站点」进行中（网络调用在后台线程，按钮显示忙碌态）。 */
    public let siteRefreshBusy = State<Bool>(false)
    /** 「扫描目录」进行中（后台枚举文件，按钮显示忙碌态、防重复点）。 */
    public let downloadScanBusy = State<Bool>(false)
    /** 待确认删除的下载记录 taskId（空串 = 没弹确认框）。 */
    public let pendingDeleteTaskId = State<String>("")
    /** 「清空已结束的记录」确认框是否打开（只清记录，不删文件）。 */
    public let clearRecordsConfirmOpen = State<Bool>(false)
    /** 搜索筛选：排序 / 语言 / 格式（空串 = 不过滤），随 config.json 持久化。 */
    public let searchOrder = State<String>("")
    public let searchLanguage = State<String>("")
    public let searchExtension = State<String>("")
    /** 年份筛选文本（4 位数字；空 = 不过滤），实际取值经 `normalizeSearchYears()` 归一化。 */
    public let searchYearFromText = State<String>("")
    public let searchYearToText = State<String>("")
    /** 搜索结果上方的筛选面板是否展开。 */
    public let searchFilterOpen = State<Bool>(false)
    /** 下载历史是否已经从磁盘载入（每个进程只载一次）。 */
    private var downloadHistoryLoaded = false
    private let downloadTasks = HashMap<String, DownloadTask>()
    private let downloadTaskLock = Mutex()
    private var downloadSeq: Int64 = 0
    /** 各页面的滚动位置（切页/返回后保持原位）。 */
    public let homeScroll = State<Float32>(0.0)
    public let searchScroll = State<Float32>(0.0)
    public let favoritesScroll = State<Float32>(0.0)
    public let booklistsScroll = State<Float32>(0.0)
    public let booklistDetailScroll = State<Float32>(0.0)
    public let detailScroll = State<Float32>(0.0)
    public let settingsScroll = State<Float32>(0.0)
    public let downloadsScroll = State<Float32>(0.0)
    public let accountScroll = State<Float32>(0.0)
    /** 详情页返回栈：从「相关书籍」再点进另一本时，返回能回到上一本。 */
    private let detailHistory = ArrayList<DetailSnapshot>()
    /** 深色模式（false = 浅色）。 */
    public let darkMode = State<Bool>(true)
    /** 正在做主题过渡；过渡期间构建用"目标"主题，点击那一帧仍用旧主题。 */
    private var themeSwitching: Bool = false
    private var themeTargetDark: Bool = true

    /** 热门列表。 */
    public let popular = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    /** 首屏只渲染这么多张卡片，滚到底再追加（避免一次重绘 100 张卡）。 */
    public let popularVisible = State<Int64>(12)
    /** 当前书墙是不是"离线缓存"（站点连不上时顶上的上次数据）。 */
    public let popularFromCache = State<Bool>(false)
    /** 搜索结果。 */
    public let results = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    /** 最近一次搜索关键词；空串表示「没在搜索态」。 */
    public let lastKeyword = State<String>("")
    /** 搜索请求序号：只接受最后一次搜索的返回，A/B 竞态时丢弃过期的 A。 */
    private var searchGeneration: Int64 = 0
    /** 搜索结果已加载到第几页（1 起）。 */
    private var searchPage: Int64 = 1
    /** 搜索结果还有下一页吗（滚到底自动取）。 */
    public let searchHasMore = State<Bool>(false)
    /** 当前关键词的结果总数（分页里的 totalItems；0 = 未知）。 */
    public let searchTotal = State<Int64>(0)
    public let searchLoadingMore = State<Bool>(false)
    /** 详情页代数：每次打开/关闭/回退都 +1，过期的网络结果直接丢弃（修 A→B 串内容）。 */
    private var detailGeneration: Int64 = 0
    /** 书单详情代数（同上）。 */
    private var booklistGeneration: Int64 = 0
    /** 收藏代数（登录/登出/重载时 +1）。 */
    private var favoritesGeneration: Int64 = 0
    /** 账号资料代数（换号/登出时 +1，防止旧账号的 profile 覆盖新账号）。 */
    private var profileGeneration: Int64 = 0
    /** 右下角 toast：当前文案（空 = 不显示）。 */
    public let toastText = State<String>("")
    /** toast 语义：决定图标与颜色（信息/成功/错误）。 */
    public let toastKind = State<ToastKind>(ToastKind.Info)
    /** toast 的弹出弹簧（应用持有，跨帧稳定）。 */
    public let toastSpring = Spring(0.0, stiffness: 260.0, damping: 26.0)
    private var toastSeq: Int64 = 0
    private var lastToastedText: String = ""
    /** 是否停在图书详情页（二级页面）。 */
    public let detailOpen = State<Bool>(false)
    /** 详情页字段。 */
    public let detailTitle = State<String>("")
    public let detailAuthor = State<String>("")
    public let detailMeta = State<String>("")
    public let detailDescription = State<String>("")
    public let detailCover = State<String>("")
    public let detailLoading = State<Bool>(false)
    /** 详情页「收藏」状态（来自详情接口的 _isUserSavedBook）。 */
    public let detailSaved = State<Bool>(false)
    /** 收藏请求进行中（防止连点）。 */
    public let favoriteBusy = State<Bool>(false)
    public let detailError = State<String>("")
    public let detailFormats = State<ArrayList<BookFormat>>(ArrayList<BookFormat>())
    /** 当前详情页的 id / hash（下载要用）。 */
    public let detailId = State<Int64>(0)
    public let detailHash = State<String>("")
    /** 选中的下载版本：0 = 原书，1..N = `detailFormats[index-1]`。 */
    public let detailFormatIndex = State<Int64>(0)
    /** 详情页分段：0 书籍信息 / 1 书籍评论 / 2 相关书籍。 */
    public let detailSection = State<Int64>(0)
    /**
     * 手机详情页分段：0=书籍信息 / 1=简介 / 2=书籍评论 / 3=相关书籍。
     *
     * 桌面上「简介」是右上角独立卡，手机放不下两栏，所以并进分段切换
     *（用户要求）。用独立 state 是为了不改桌面 `detailSection`（0/1/2）的语义 ——
     * 探针 `SELINE_READ_DETAIL_SECTION` 和详情历史快照都依赖它。
     */
    public let detailMobileSection = State<Int64>(0)
    /** 书籍信息（两列展示）。 */
    public let detailYear = State<String>("")
    public let detailPublisher = State<String>("")
    public let detailIdentifier = State<String>("")
    public let detailLanguage = State<String>("")
    public let detailPages = State<String>("")
    public let detailEdition = State<String>("")
    public let detailSeries = State<String>("")
    public let detailExtension = State<String>("")
    public let detailFilesize = State<String>("")
    /** 简介滚动区的偏移（固定高度、自己处理滚轮）。 */
    public let detailDescriptionOffset = State<Float32>(0.0)
    /** 简介按宽度折行的缓存（key = 宽度|文本）。 */
    private let wrappedDescriptionCache = HashMap<String, ArrayList<String>>()
    /** 相关书籍（BookApi.similar）。 */
    public let detailRelated = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    public let detailRelatedLoading = State<Bool>(false)
    public let detailRelatedError = State<String>("")
    /** 相关书籍是否已加载（详情页快照要读，故非 private）。 */
    var detailRelatedLoaded = false

    /* ---- 账号 ---- */
    public let loggedIn = State<Bool>(false)
    public let accountName = State<String>("")
    public let accountId = State<String>("")
    /** 账号的 Kindle 推送邮箱（来自 /user/profile；空串 = 没设置）。 */
    public let accountKindleEmail = State<String>("")
    /** 账号是否 Premium / 邮箱是否已验证（来自 /user/profile）。 */
    public let accountPremium = State<Bool>(false)
    public let accountConfirmed = State<Bool>(false)
    /** 资料是否已成功拉取过（没拉到时不能让 confirmed=false 看起来像"未验证邮箱"）。 */
    public let accountProfileKnown = State<Bool>(false)

    /** 账号资料编辑弹窗（昵称 + Kindle 邮箱）。 */
    public let profileEditOpen = State<Bool>(false)
    public let profileEditName = State<String>("")
    public let profileEditKindle = State<String>("")
    public let profileEditBusy = State<Bool>(false)
    public let profileEditMessage = State<String>("")

    /** 今日已下载 / 每日上限（来自 /user/profile，账号页展示）。 */
    public let quotaToday = State<Int64>(0)
    public let quotaLimit = State<Int64>(0)
    /** 是否已经成功拿到过配额（没拿到时不显示 0/0）。 */
    public let quotaKnown = State<Bool>(false)
    public let quotaLoading = State<Bool>(false)
    /** 收藏页多选模式：开启后点卡片是"选中/取消选中"，不再打开详情。 */
    public let favoritesSelectMode = State<Bool>(false)
    /** 已选中的收藏 id（只在多选模式下有意义）。 */
    private let favoritesSelection = HashSet<Int64>()

    /** 账号备注对话框：打开的 userId（空 = 关闭）+ 输入框内容。 */
    public let accountNoteOpen = State<Bool>(false)
    public let accountNoteUserId = State<String>("")
    public let accountNoteText = State<String>("")

    /** 界面缩放（1.0 = 100%）。 */
    public let uiScale = State<Float64>(1.0)

    /** 已加载收藏的 id 集合（避免卡片绘制时每帧遍历收藏列表）。 */
    private let favoriteIds = HashSet<Int64>()

    /** 下载页书名过滤关键词（本地匹配，空串 = 不过滤）。 */
    public let downloadQuery = State<String>("")

    /** 每站点同时下载数（0 = 库默认 16）。 */
    public let downloadConcurrency = State<Int64>(0)

    /** 连接测试：进行中 / 上次结果文案。 */
    public let connectionTestBusy = State<Bool>(false)
    public let connectionTestResult = State<String>("")
    public let loginEmail = State<String>("")
    public let loginPassword = State<String>("")
    public let loginBusy = State<Bool>(false)
    public let loginMessage = State<String>("")
    /** 已保存的账号（多账号切换）。 */
    public let accounts = State<ArrayList<AccountEntry>>(ArrayList<AccountEntry>())
    /** 登录弹窗是否打开。 */
    public let loginDialogOpen = State<Bool>(false)

    /* ---- 多账号 ---- */

    /** 读 `accounts.json` 到内存（CJson 反序列化，缺字段/坏文件按默认值）。 */
    private func loadAccounts(): Unit {
        accounts.value = ArrayList<AccountEntry>()
        for (item in readAccountsConfig(accountsJsonPath()).accounts) {
            if (item.userId.isEmpty()) {
                continue
            }
            accounts.value.add(AccountEntry(item.email, item.name, item.userId,
                item.userKey, item.language, item.isDefault, note: item.note))
        }
        writeDebugLog("accounts loaded: ${accounts.value.size}")
    }

    /**
     * 把内存里的账号写回 `accounts.json`（CJson 序列化）。
     *
     * 和 `saveUserConfig` 一样尊重 `persist: false`：单测里造账号不能覆盖用户的真实账号文件
     *（第四十六轮就踩了：账号备注的单测把用户 accounts.json 覆盖成了一个假账号）。
     */
    public func saveAccounts(): Unit {
        if (!persistenceEnabled) {
            return
        }
        ensureAppDataDir()
        let file = AccountsConfig()
        for (entry in accounts.value) {
            let item = AccountConfig()
            item.email = entry.email
            item.name = entry.name
            item.userId = entry.userId
            item.userKey = entry.userKey
            item.language = entry.language
            item.isDefault = entry.isDefault
            item.note = entry.note
            file.accounts.add(item)
        }
        writeAccountsConfig(accountsJsonPath(), file)
    }
    /** 默认账号（启动时只自动登录它）。 */
    public func defaultAccount(): ?AccountEntry {
        for (entry in accounts.value) {
            if (entry.isDefault) {
                return Some(entry)
            }
        }
        if (accounts.value.isEmpty()) {
            None
        } else {
            Some(accounts.value[0])
        }
    }

    /** 设为默认账号（单选）。 */
    public func setDefaultAccount(userId: String): Unit {
        for (entry in accounts.value) {
            entry.isDefault = entry.userId == userId
        }
        saveAccounts()
        writeDebugLog("default account -> ${userId}")
    }

    /** 添加/更新一个账号；`makeDefault` 为真时把它设成默认。 */
    public func upsertAccount(credential: ZlibCredential, email: String, name: String,
        makeDefault!: Bool = false): Unit {
        if (!credential.isLoggedIn) {
            return
        }
        var found = false
        for (entry in accounts.value) {
            if (entry.userId == credential.userId) {
                entry.userKey = credential.userKey
                entry.language = credential.language
                if (!email.isEmpty()) {
                    entry.email = email
                }
                if (!name.isEmpty()) {
                    entry.name = name
                }
                found = true
                break
            }
        }
        if (!found) {
            let defaultEntry = defaultAccount()
            let hasDefault = match (defaultEntry) {
                case Some(entry) => entry.isDefault
                case None => false
            }
            accounts.value.add(AccountEntry(email, name, credential.userId,
                credential.userKey, credential.language, makeDefault || !hasDefault))
        }
        if (makeDefault) {
            setDefaultAccount(credential.userId)
        } else {
            saveAccounts()
        }
    }

    /** 用指定账号切换会话（不重新登录：直接用保存的 userId/userKey 建客户端）。 */
    public func switchToAccount(userId: String): Unit {
        var target: ?AccountEntry = None
        for (entry in accounts.value) {
            if (entry.userId == userId) {
                target = Some(entry)
                break
            }
        }
        let entry = match (target) {
            case Some(value) => value
            case None => return
        }
                let baseUrl = if (activeSite.value.isEmpty()) { OFFICIAL_SITES[0] } else { activeSite.value }
        let seed = effectiveSeedSite()
        try {
            let created = ZlibClient.create(baseUrl: baseUrl, credential: entry.credential(),
                seed: seed, config: clientConfigForSite(baseUrl))
            this.client = Some(ClientBox(created))
        } catch (failure: ZlibError) {
            loginMessage.value = "切换账号失败：${friendlyErrorMessage(failure)}"
            return
        }
        // 换号后所有"按账号"的数据都要重来（含网站下载记录、Kindle 邮箱、弹窗）；
        // 必须先清再写，否则会把刚设好的 loggedIn/昵称也清掉
        clearAccountScopedData()
        loggedIn.value = true
        accountId.value = entry.userId
        accountName.value = entry.label()
        favoritesError.value = ""
        detailGeneration += 1
        detailOpen.value = false
        detailHistory.clear()
        nav.resetTo(rootRouteName(tab.value))
        quotaKnown.value = false
        quotaToday.value = 0
        quotaLimit.value = 0
        loginMessage.value = "已切换到 ${entry.label()}"
        writeDebugLog("switched account -> ${entry.userId}")
        refreshProfile()
        // 换号后首页推荐也应跟着账号变
        reloadPopular()
    }

    /** 从列表删除账号；删的是当前账号就退出登录。 */
    /** Pending account id waiting for delete confirmation ("" = nothing). */
    public let pendingRemoveAccountId = State<String>("")

    /** Ask before deleting an account: it removes the locally saved credential. */
    public func askRemoveAccount(userId: String): Unit {
        if (userId.isEmpty()) {
            return
        }
        pendingRemoveAccountId.value = userId
    }

    public func cancelRemoveAccount(): Unit {
        pendingRemoveAccountId.value = ""
    }

    /** Confirmed: actually remove the account (logs out if it is the current one). */
    public func confirmRemoveAccount(): Unit {
        let userId = pendingRemoveAccountId.value
        pendingRemoveAccountId.value = ""
        if (userId.isEmpty()) {
            return
        }
        removeAccount(userId)
    }

    /** Label of the account waiting for delete confirmation ("" if none). */
    public func pendingRemoveAccountLabel(): String {
        for (entry in accounts.value) {
            if (entry.userId == pendingRemoveAccountId.value) {
                return entry.label()
            }
        }
        ""
    }

    public func removeAccount(userId: String): Unit {
        let kept = ArrayList<AccountEntry>()
        var wasDefault = false
        for (entry in accounts.value) {
            if (entry.userId == userId) {
                wasDefault = entry.isDefault
                continue
            }
            kept.add(entry)
        }
        accounts.value = kept
        if (wasDefault && !kept.isEmpty()) {
            kept[0].isDefault = true
        }
        if (accountId.value == userId) {
            logout()
        }
        saveAccounts()
    }

    /** 打开/关闭登录弹窗。 */
    public func openLoginDialog(): Unit {
        loginMessage.value = ""
        loginDialogOpen.value = true
    }

    public func closeLoginDialog(): Unit {
        loginDialogOpen.value = false
        loginPassword.value = ""
    }

    /* ---- 下载 ---- */
    /** 下载目录（`%USERPROFILE%/Downloads/SelineRead`）。 */
    public let downloadDir = State<String>("")
    /** 应用内目录选择器（不依赖系统对话框，避免弹窗跑到屏幕外）。 */
    public let folderPickerOpen = State<Bool>(false)
    public let folderPickerPath = State<String>("")
    public let folderPickerPathInput = State<String>("")
    public let folderPickerDirs = State<ArrayList<FolderEntry>>(ArrayList<FolderEntry>())
    public let folderPickerError = State<String>("")
    /** 设置 → 下载设置：「未完成下载」（`.tmp` 续存点）的统计结果。 */
    public let partialDownloadCount = State<Int64>(0)
    public let partialDownloadBytes = State<Int64>(0)
    public let partialDownloadScanBusy = State<Bool>(false)
    public let partialDownloadScanDone = State<Bool>(false)
    /** 「清理未完成下载」确认框。 */
    public let partialCleanConfirmOpen = State<Bool>(false)
    public let downloads = State<ArrayList<DownloadEntry>>(ArrayList<DownloadEntry>())
    public let downloading = State<Bool>(false)
    /** 下载按钮弹出的「版本选择」菜单是否打开。 */
    public let downloadMenuOpen = State<Bool>(false)
    /** 菜单正在收起（播完反向动画再卸载）。 */
    public let downloadMenuClosing = State<Bool>(false)
    /** 菜单弹出弹簧（由应用持有：overlay 每帧重建，spring 实例不能再放在控件里）。 */
    public let downloadMenuSpring = Spring(0.0, stiffness: 300.0, damping: 18.0)
    /** 下载菜单的滚动位置（格式多时窗口放不下）。 */
    public let downloadMenuScroll = State<Float32>(0.0)
    /** 下载按钮在窗口里的矩形（由按钮每帧 layout 写入）。 */
    public let downloadAnchor = DownloadMenuAnchor()
    /** 打开菜单时锁定的锚点（滚动/布局变化时菜单不跟着动，避免反复缩放）。 */
    private var menuAnchorX: Float32 = 0.0
    private var menuAnchorY: Float32 = 0.0

    /* ---- 书单（papi） ---- */
    /** 书单列表。 */
    public let booklists = State<ArrayList<BooklistCell>>(ArrayList<BooklistCell>())
    public let booklistsLoading = State<Bool>(false)
    public let booklistsError = State<String>("")
    /** 书单搜索关键词（标题栏搜索框在「书单」页签时用它）。 */
    public let booklistQuery = State<String>("")
    /** 下一页页码；0 表示没有更多。 */
    public let booklistsNextPage = State<Int64>(0)
    /** 书单排序：`popular`（热门）/ `newest`（最新）—— papi 支持，原样透传。 */
    public let booklistOrder = State<String>("popular")

    /* -------------------------------------------------- 网站下载记录 */

    /** 服务端下载记录（`/user/book/downloaded`）：账号维度，含其它设备。 */
    public let serverDownloads = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    public let serverDownloadsLoading = State<Bool>(false)
    public let serverDownloadsError = State<String>("")
    /** 下一页页码（0 = 没有更多）。 */
    public let serverDownloadsNextPage = State<Int64>(0)
    private var serverDownloadsLoaded: Bool = false
    private var serverDownloadsGeneration: Int64 = 0

    /** 是否停在书单详情（二级页面）。 */
    public let booklistOpen = State<Bool>(false)
    public let booklistId = State<Int64>(0)
    public let booklistTitle = State<String>("")
    /** 书单网页版相对地址（空串 = 只有 id，用 `/booklist/{id}` 兜底）。 */
    public let booklistLink = State<String>("")
    public let booklistAuthor = State<String>("")
    public let booklistDescription = State<String>("")
    public let booklistBooks = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    public let booklistLoading = State<Bool>(false)
    public let booklistError = State<String>("")
    public let booklistNextPage = State<Int64>(1)
    public let booklistTotal = State<Int64>(0)

    /* ---- 详情页评论 ---- */
    public let comments = State<ArrayList<CommentCell>>(ArrayList<CommentCell>())
    public let commentsLoading = State<Bool>(false)
    public let commentsError = State<String>("")
    public let commentsDisabled = State<Bool>(false)
    /** 下一段评论的 offset；0 表示没有更多。 */
    public let commentsNextOffset = State<Int64>(0)
    /** 评论是否已经发起过加载（懒加载：滚到评论区才请求）。 */
    /** 评论是否已加载（详情页快照要读，故非 private）。 */
    var commentsLoaded: Bool = false
    /** 当前渲染多少条评论，超出时「显示更多」再追加。 */
    public let commentsVisible = State<Int64>(20)
    /** 已加载评论的 id -> 单元格索引（跨页解析「回复」的原评论）。 */
    private let commentIndex = HashMap<Int64, CommentCell>()

    private var client: ?ClientBox = None
    private var app: ?DesktopApp = None
    /* ---- 启动期网络异步：客户端就绪前发生的动作先排队，就绪后补跑 ---- */
    private var clientReadyFired: Bool = false
    /** 书单页在等客户端就绪（避免重复排队）。 */
    private var booklistsWaitingClient: Bool = false
    /** 站点变更代次：手动换站时 +1，用来丢弃在途的旧 bootstrap 结果。 */
    private var siteGeneration: Int64 = 0
    /** 收藏页在等客户端就绪（避免重复排队）。 */
    private var favoritesWaitingClient: Bool = false
    private var clientReadyHooks: ArrayList<() -> Unit> = ArrayList<() -> Unit>()
    private var pendingSearchKeyword: String = ""
    private var pendingBookId: Int64 = 0
    private var pendingBookHash: String = ""
    private var pendingDownloadId: Int64 = 0
    private var pendingDownloadHash: String = ""
    private var pendingLogin: Bool = false
    private var store: ?SelineImageStore = None

    /** URL → 已上传的纹理（UI 线程）。 */
    private let coverTextures = HashMap<String, SelineImageTexture>()
    /**
     * 每张封面纹理"最后一次被画到屏幕上"的帧号（LRU 淘汰依据）。
     *
     * 之前 `coverTextures` **没有上限也没有淘汰**：长会话里翻几百本书，
     * 每张纹理按 RGBA 约 0.5MB 常驻显存 —— 属于慢性泄漏。
     */
    private let coverTextureLastUsed = HashMap<String, Int64>()
    /** 纹理缓存上限；探针 `SELINE_READ_COVER_CAP` 可调小来验证淘汰逻辑。 */
    public var coverTextureCap: Int64 = COVER_TEXTURE_CAP
    /** URL → 后台解好的像素，等 UI 线程上传。 */
    private let decodedImages = HashMap<String, DecodedImage>()
    /**
     * `decodedImages` 的插入顺序（FIFO 淘汰用）。
     *
     * 这些像素只等"被画到屏幕上"就取出即删；但如果用户快速滚走/切页，
     * 解码结果就永远没人取 —— 每张几百 KB，长会话会积成可观的内存。
     */
    private let decodedImageOrder = ArrayList<String>()
    /** URL → 是否已有后台任务在跑（防重复下载）。 */
    private let pendingImages = HashMap<String, Bool>()
    /** 下载/解码失败的 URL：不再重试，避免每帧重复请求（只在重试次数用尽后才写入）。 */
    private let failedCovers = HashMap<String, Bool>()
    /** URL → 已失败次数（有限次退避重试，见 cover_retry.cj）。 */
    private let coverFailureCounts = HashMap<String, Int64>()
    /** URL → 下次允许重试的帧号。 */
    private let coverRetryFrame = HashMap<String, Int64>()
    /** 解码失败后的重试次数（缓存文件损坏时删掉重下一次）。 */
    private let decodeRetries = HashMap<String, Int64>()
    /** 图片后台队列 + 固定 worker（替代「每张图 spawn 一个线程」）。 */
    private let imageQueue = ArrayList<ImageJob>()
    private let imageQueueLock = Mutex()
    private var imageWorkersStarted = false
    /** 图片 worker 的 Future：退出时 join，避免运行时回收线程时踩已释放内存。 */
    private let imageWorkerFutures = ArrayList<Future<Unit>>()
    private var imageWorkersStopped = false
    /** 已经退出的图片 worker 数（shutdown 用它做「有上限的等待」）。 */
    private let imageWorkerExitLock = Mutex()
    private var imageWorkersExited: Int64 = 0
    /** 正在下载的图片数（仅 UI 线程读写）。 */
    private var activeFetches: Int64 = 0
    /** 应用图标资源路径（标题栏与窗口图标用）。 */
    private var iconAsset: String = ""
    /** 默认封面图资源路径（图片占位用）。 */
    private var placeholderAsset: String = ""
    private var placeholderDecoded: ?DecodedImage = None
    private var placeholderTexture: ?SelineImageTexture = None
    /** 验收开关：登录成功后自动下载 `id|hash`。 */
    private var autoDownloadTarget: String = ""
    /** 书单列表是否已成功加载过（构建期懒加载用）。 */
    private var booklistsLoaded: Bool = false
    /** 书单请求序号：书单搜索 A/B 竞态时只接受最后一次。 */
    private var booklistsGeneration: Int64 = 0

    /* ---- 收藏（eapi /user/book/saved） ---- */
    public let favorites = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    /** 收藏排序模式（0 最近收藏 / 1 按书名 / 2 按作者）。 */
    public let favoritesSort = State<Int64>(0)
    /** 排序后的展示列表（只在数据/排序变化时重算，别每帧排几百条）。 */
    private let favoritesSorted = State<ArrayList<BookCell>>(ArrayList<BookCell>())
    /** 收藏页本地筛选关键词（书名/作者，空串 = 不筛）。 */
    public let favoritesFilter = State<String>("")
    public let favoritesLoading = State<Bool>(false)
    public let favoritesError = State<String>("")
    /** 下一页页码；0 表示没有更多（或未登录）。 */
    public let favoritesNextPage = State<Int64>(0)
    /** 服务端返回的收藏总数（0 = 未知）。 */
    public let favoritesTotal = State<Int64>(0)
    private var favoritesLoaded: Bool = false
    /** 验收用：断网时假装客户端已就绪（只由 debug 探针设置，见 markClientReadyForTest）。 */
    private var fakeClientReady: Bool = false
    /** 验收开关：书单第一次加载成功后自动打开第一份。 */
    private var autoOpenFirstBooklist: Bool = false
    /**
     * 验收开关：把种子数据"钉住"，禁止异步加载把它覆盖掉。
     *
     * 为什么需要：种子探针写入的假数据会在启动后被真实网络/账号加载覆盖
     *（detail 详情页曾因失败回调覆盖种子，让帧时间测量偶发失效好几轮；
     * 账号页「网站下载记录」也会被异步刷新从 0 条变成真实的 24 条）。
     * 截图/测量要的是"稳定可复现的画面"，所以种完数据就锁住，不跑真实加载。
     * （网站下载记录现在在下载页，但探针锁定机制不变。）
     */
    private var probePinnedForTest: Bool = false

    /* -------------------------------------------------- 生命周期 */

    /** 初始化图片缓存目录：`%TEMP%/SelineRead`（即 `/temp/SelineRead`）。必须在建窗口之前调用。 */
    public func prepareImageStore(): Unit {
        let temp = getVariable("TEMP") ?? "."
        let root = Path(temp).join("SelineRead").toString()
        store = Some(SelineImageStore(root))
        writeDebugLog("image cache: ${root}")
        let profile = getVariable("USERPROFILE") ?? temp
        let books = Path(profile).join("Downloads").join("SelineRead").toString()
        downloadDir.value = books
        // 随 exe 分发的资源：应用图标 / 默认封面
        iconAsset = findAsset("SR.png")
        placeholderAsset = findAsset("default_cover.png")
        writeDebugLog("assets: icon=${iconAsset} placeholder=${placeholderAsset}")
    }

    /** 应用图标路径（空串表示没有）。 */
    public func iconPath(): String {
        iconAsset
    }

    /** 文本按宽截断缓存：同一文本/字号/宽度只测量一次。 */
    private let fittedTextCache = HashMap<String, String>()

    /** 按可用宽度截断文本（带缓存，避免每帧对每张卡片重复测量）。 */
    /*
     * 文本测量预算。
     *
     * `renderer.textWidth` 要跑完整 shaping（含 CJK 字体回退/字形栅格化），实测
     * 单次 1.4~6ms。一屏 13 张书单卡有 42 段文字要量，同一帧全量测量会卡 260ms
     * （release 实测 400~500ms，就是用户感觉到的"书单页一下就卡住"）。
     *
     * 所以分三步：
     *   1. 用字符估算宽度（上界）：明确放得下就直接用 —— 短标题/作者/统计行
     *      绝大多数走这条，完全不测量；
     *   2. 需要截断的，先用"估算截断"顶上（不测量），并可立即绘制；
     *   3. 每帧最多精确测量 2 段（且本帧测量耗时超过 4ms 就停），排队逐帧纠正。
     * 任何一帧的测量成本都有上界，不再出现半秒级卡顿。
     */
    private var textMeasuresThisFrame: Int64 = 0
    /** key → 暂用的估算截断结果（精确值算好后移除）。 */
    private let pendingFittedText = HashMap<String, String>()
    /** 待精确测量的文字（FIFO）。 */
    private let pendingTextMeasures = ArrayList<PendingTextMeasure>()

    // ---- 文字预热队列（数据加载完成后摊到空闲帧，避免首绘卡顿）--------------
    private let warmTextQueue = ArrayList<WarmTextRequest>()
    private let warmTextSeen = HashSet<String>()

    private func warmText(text: String, size: Float32, bold: Bool, family: String): Unit {
        if (text.isEmpty()) {
            return
        }
        let key = "${size}|${bold}|${text}"
        if (warmTextSeen.contains(key)) {
            return
        }
        if (warmTextSeen.size > 20000) {
            warmTextSeen.clear()
        }
        warmTextSeen.add(key)
        warmTextQueue.add(WarmTextRequest(text, size, bold, family))
    }

    /** 把一批书卡文字排进预热队列（标题/作者/统计）。 */
    public func enqueueBookWarmTexts(cells: ArrayList<BookCell>): Unit {
        let theme = selineTheme()
        for (cell in cells) {
            warmText(cell.title, theme.fontLabel, true, theme.fontFamily)
            warmText(cell.author, theme.fontCaption, false, theme.fontFamily)
            warmText(cell.meta, theme.fontCaption, false, theme.fontFamily)
        }
    }

    /** 把一批书单卡文字排进预热队列（标题/作者/简介/统计）。 */
    public func enqueueBooklistWarmTexts(cells: ArrayList<BooklistCell>): Unit {
        let theme = selineTheme()
        for (cell in cells) {
            warmText(cell.title, theme.fontLabel, true, theme.fontFamily)
            warmText(if (cell.author.isEmpty()) { "匿名书单" } else { cell.author },
                theme.fontCaption, false, theme.fontFamily)
            if (!cell.description.isEmpty()) {
                warmText(cell.description, theme.fontCaption, false, theme.fontFamily)
            }
            warmText("${cell.booksCount} 本 · 浏览 ${cell.viewsCount} · 收藏 ${cell.favoritesCount}",
                theme.fontCaption, false, theme.fontFamily)
        }
    }

    /**
     * 每帧至多预热 `maxCount` 段（在屏幕外绘制：只灌字形缓存，不影响布局/画面）。
     *
     * 侧栏动画期间**暂停**预热：预热本身要跑完整 shaping + 字形栅格化（每段 1~5ms），
     * 和动画抢帧只会让动画变卡；等动画结束再继续，反正用户此刻看的是侧栏。
     */
    public func drainWarmTexts(ctx: UiContext, maxCount: Int64): Unit {
        if (warmTextQueue.isEmpty()) {
            return
        }
        if (railAnimating(this)) {
            ctx.requestFrame()
            return
        }
        var done: Int64 = 0
        while (done < maxCount && !warmTextQueue.isEmpty()) {
            let request = warmTextQueue.remove(at: 0)
            // 用 seline_ui 的 paintText（内部会解析字体）：屏外绘制，只灌字形缓存。
            paintText(ctx.renderer, request.text,
                Rect(-6000.0, -6000.0, 600.0, request.size * 1.6),
                selineTheme().palette.text, request.size,
                style: selineFontStyle(bold: request.bold), family: request.family)
            done += 1
        }
        if (!warmTextQueue.isEmpty()) {
            ctx.requestFrame()
        }
    }

    // ---- 本帧绘制分项耗时（诊断用，毫秒累计）----
    public var diagCoverMs: Float32 = 0.0
    public var diagCardMs: Float32 = 0.0
    public var diagCardCount: Int64 = 0
    /** 诊断：本帧构建/尝试绘制的卡片总数（含被视口裁剪掉的）。 */
    public var diagCardTotal: Int64 = 0
    /** 诊断：本帧卡片 frame.y 的最小/最大值（看坐标系是不是屏幕空间）。 */
    public var diagCardMinY: Float32 = 0.0
    public var diagCardMaxY: Float32 = 0.0
    /** 诊断：本帧视口高度（帧回调里从 ctx 抄一份）。 */
    public var diagViewportH: Float32 = 0.0
    public var diagUploadCount: Int64 = 0

    /** 帧计数器：封面退避重试、滚动检测这类"按帧计"的逻辑用。 */
    private var frameCounter: Int64 = 0
    /**
     * 上一帧的滚动位置快照（判断"这一帧是不是在滚动"）。
     *
     * ⚠ 只用于**详情页评论**这类"一次构造几十个控件"的降级（见 detail.cj
     * `commentsSection`）。卡片/封面/书名**禁止**用它做"滚动时先不画"的判断 ——
     * 用户明确要求滚动中封面和书名必须一直在，不许停下才出现。
     */
    private var lastScrollSnapshot: Float32 = 0.0
    /** 本帧是否在滚动中（仅用于详情页评论构造限流，不用于隐藏卡片内容）。 */
    public var fastScrolling: Bool = false

    /** 本帧是否在滚动（仅详情页评论构造限流用；卡片不得据此跳过绘制）。 */
    public func isFastScrolling(): Bool {
        fastScrolling
    }

    /** 帧回调开头调用：重置本帧文本测量预算。 */
    public func beginFrameTextBudget(): Unit {
        frameCounter += 1
        textMeasuresThisFrame = 0
        cardTextsPaintedThisFrame = 0
        // 滚动检测：所有页面的滚动状态求快照，单帧位移 >3px 就算"正在滚动"。
        // 为什么按位移而不是等 ScrollView 回调：滚动惯性/滚轮平滑都是逐帧改状态的，
        // 位移是"这一帧画面会动"的直接证据。
        // 注意：这个标记**只**给详情页评论限流用，绝不用于让卡片/封面/书名消失。
        let scrollNow = homeScroll.value + searchScroll.value + favoritesScroll.value +
            booklistsScroll.value + booklistDetailScroll.value + detailScroll.value +
            downloadsScroll.value + settingsScroll.value + accountScroll.value
        let scrollDelta = scrollNow - lastScrollSnapshot
        fastScrolling = scrollDelta > 3.0 || scrollDelta < -3.0
        lastScrollSnapshot = scrollNow
        diagUploadMs = 0.0
        diagCoverMs = 0.0
        diagCardMs = 0.0
        diagCardCount = 0
        diagCardTotal = 0
        // 用 -1 作"本帧还没记录"的哨兵：Float32.Max 转 Int64 会溢出（踩过）
        diagCardMinY = -1.0
        diagCardMaxY = -1.0
        diagUploadCount = 0
        // 闭环调整文字首绘预算：上一帧超 20ms 就收缩，明显有余量（<13ms）再放开
        if (lastFrameDeltaMs > 20.0) {
            if (cardTextBudget > 1) {
                cardTextBudget -= 1
            }
        } else if (lastFrameDeltaMs < 13.0) {
            if (cardTextBudget < 3) {
                cardTextBudget += 1
            }
        }
    }

    /*
     * 卡片文字的"首绘预算"。
     *
     * 首次绘制一段没见过的新文字时，SDL_ttf 要做 shaping + 字形栅格化；实测一屏
     * 13 张书单卡（约 50 段文字）一次性首绘会卡 200~600ms —— 这就是"书单页
     * 一下卡住"的真凶（release 实测 557ms）。
     *
     * 做法：每帧只允许 N 张卡片做"文字首绘"，其余卡片这一帧只画底板/封面并
     * `requestFrame()`，下一帧继续 —— 文字在 4~5 帧内（约 80ms）补齐，用户看到
     * 的是轻微淡入，而不是一次卡死。已经绘过的文字记在 `warmedCardTexts` 里，
     * 之后每帧都能正常绘制，不再受预算限制。
     */
    private var cardTextsPaintedThisFrame: Int64 = 0
    private let warmedCardTexts = HashSet<String>()
    /**
     * 本帧允许多少张卡片做"文字首绘"——**自适应**。
     *
     * 单段文字首绘 1~5ms，一张书单卡有 4 段，固定 3 张/帧时一帧就要 30~60ms，
     * 正好落在"数据刚到"那几帧上（实测 273ms/130ms/62ms 的尖峰）。
     * 这里按上一帧的实际耗时闭环调整：帧超时就把预算降到 1，帧很快才逐步放开。
     * 文字会晚几帧补齐（看着像淡入），但每一帧都在预算内。
     */
    public var cardTextBudget: Int64 = 2
    /** 上一帧的总耗时（帧回调写入），用于上面的自适应。 */
    public var lastFrameDeltaMs: Float32 = 16.0

    /**
     * 一张卡片是否可以在本帧绘制文字（首次绘制受**自适应**每帧预算限制）。
     *
     * 单段文字首绘 1~5ms、一张书单卡 4 段，固定 3 张/帧时一帧要 30~60ms；
     * 这里是按上一帧耗时闭环的预算（1~3 张/帧），把首绘摊到多帧里。
     */
    public func grantCardText(warmKey: String): Bool {
        if (warmedCardTexts.contains(warmKey)) {
            return true
        }
        // 滚动中**不**做首绘限流：卡片标题必须一直可见。
        //
        // 首绘预算的初衷是把"一屏新文字"摊到多帧，避免一次卡 200~600ms；但它的副作用
        // 是滚动时新滚进视口的卡片会先露封面、过几帧才出书名，用户看到的正是
        // "滚动时书名消失、停下才出现"。这里改成：滚动帧全部放行（文字本来就已经
        // 由后台预热队列灌过字形缓存，单段成本远低于冷启动），只有静止帧才用预算
        // 分摊首绘。宁可偶尔多花几毫秒，也不能让内容在滚动中消失。
        if (fastScrolling) {
            if (warmedCardTexts.size > 8192) {
                warmedCardTexts.clear()
            }
            warmedCardTexts.add(warmKey)
            return true
        }
        if (cardTextsPaintedThisFrame >= cardTextBudget) {
            return false
        }
        cardTextsPaintedThisFrame += 1
        if (warmedCardTexts.size > 8192) {
            warmedCardTexts.clear()
        }
        warmedCardTexts.add(warmKey)
        true
    }

    /** 估算一段文字的像素宽度（上界）：CJK/emoji 按 1.0 字宽，其它按 0.6。 */
    private func estimatedTextWidth(text: String, pointSize: Float32, bold: Bool): Float32 {
        var width = Float32(0.0)
        for (rune in text.toRuneArray()) {
            // UTF-8 字节数 ≥ 3 → CJK/全角/emoji，按一个字宽算
            width += if (rune.toString().size >= 3) { pointSize } else { pointSize * 0.6 }
        }
        if (bold) {
            width = width * 1.03
        }
        width
    }

    /** 不测量、按估算宽度截断（含省略号）。 */
    private func estimatedTruncate(text: String, maxWidth: Float32, pointSize: Float32,
        bold: Bool): String {
        if (text.isEmpty() || maxWidth <= 0.0) {
            return ""
        }
        if (estimatedTextWidth(text, pointSize, bold) <= maxWidth) {
            return text
        }
        let runes = text.toRuneArray()
        let ellipsisWidth = pointSize
        var width = Float32(0.0)
        var count: Int64 = 0
        for (rune in runes) {
            let advance = if (rune.toString().size >= 3) { pointSize } else { pointSize * 0.6 }
            if (width + advance + ellipsisWidth > maxWidth) {
                break
            }
            width += advance
            count += 1
        }
        if (count >= Int64(runes.size)) {
            return text
        }
        var result = ""
        var index: Int64 = 0
        for (rune in runes) {
            if (index >= count) {
                break
            }
            result += rune.toString()
            index += 1
        }
        result + "…"
    }

    /** 推进队列：本帧最多精确测量 2 段，且累计耗时超过 4ms 就停。 */
    /**
     * 文本测量队列超过上限时丢掉最旧的一半。
     *
     * 快速滚动/切页会瞬间排进大量"已经滚出屏幕"的精确测量任务；每帧只处理 2 个，
     * 积压会一直占着 key/text 字符串。丢掉后如果这些文字再出现，`fittedText` 会重新排队。
     */
    private func trimPendingTextMeasuresIfNeeded(): Unit {
        if (!pendingTextMeasureOverCap(Int64(pendingTextMeasures.size))) {
            return
        }
        let dropCount = pendingTextMeasures.size / 2
        var index: Int64 = 0
        while (index < dropCount) {
            let request = pendingTextMeasures.remove(at: 0)
            pendingFittedText.remove(request.key)
            index += 1
        }
    }

    private func pumpPendingTextMeasures(ctx: UiContext): Unit {
        if (pendingTextMeasures.isEmpty()) {
            return
        }
        let started = MonoTime.now()
        while (textMeasuresThisFrame < 2 && !pendingTextMeasures.isEmpty()) {
            let request = pendingTextMeasures.remove(at: 0)
            match (pendingFittedText.get(request.key)) {
                case Some(_) => ()
                case None => continue   // 已经算过/作废
            }
            let fitted = fitTextWidth(ctx, request.text, request.maxWidth, request.pointSize,
                selineFontStyle(bold: request.bold), request.family)
            fittedTextCache[request.key] = fitted
            pendingFittedText.remove(request.key)
            textMeasuresThisFrame += 1
            if (Int64((MonoTime.now() - started).toNanoseconds()) > 4_000_000) {
                break
            }
        }
    }

    public func fittedText(ctx: UiContext, rawText: String, maxWidth: Float32,
        pointSize: Float32, bold: Bool, family: String): String {
        // 先去掉字体渲染不出来的字符（emoji 等补充平面字符 → 豆腐块 □）
        let text = displaySafeText(rawText)
        // 宽度按 8px 分桶（向下取整）：侧栏展开/窗口缩放时宽度每帧都在变，
        // 按像素做 key 会让每一帧都 miss 一次、把所有卡片文字重新测量一遍。
        // 分桶后宽度小幅变化直接命中缓存，文字略窄一点（≤8px）但完全看不出。
        let bucket = Int64(maxWidth / 8.0) * 8
        let key = "${bucket}|${pointSize}|${bold}|${text}"
        match (fittedTextCache.get(key)) {
            case Some(value) => return value
            case None => ()
        }
        // 先顺手推进排队中的精确测量（每帧有上界）
        pumpPendingTextMeasures(ctx)
        // 已经有估算值：先用它，精确值下一帧再补
        match (pendingFittedText.get(key)) {
            case Some(value) => return value
            case None => ()
        }
        let limit = Float32(bucket)
        // 1) 估算就放得下：不测量，直接缓存
        if (estimatedTextWidth(text, pointSize, bold) <= limit - 2.0) {
            if (fittedTextCache.size > 4096) {
                fittedTextCache.clear()
            }
            fittedTextCache[key] = text
            return text
        }
        // 2) 需要截断：先给估算结果，排队等精确测量
        let estimated = estimatedTruncate(text, limit, pointSize, bold)
        pendingFittedText[key] = estimated
        trimPendingTextMeasuresIfNeeded()
        pendingTextMeasures.add(PendingTextMeasure(key, text, limit, pointSize, bold, family))
        estimated
    }

    /** 默认封面纹理（懒加载，UI 线程 draw 时创建一次）。 */
    public func placeholderCoverTexture(ctx: UiContext): ?SelineImageTexture {
        match (placeholderTexture) {
            case Some(value) => return Some(value)
            case None => ()
        }
        if (placeholderDecoded.isNone() && !placeholderAsset.isEmpty()) {
            placeholderDecoded = decodeImageFile(placeholderAsset)
        }
        match (placeholderDecoded) {
            case Some(image) =>
                let texture = SelineImageTexture(ctx.renderer, image)
                // 纹理属于渲染器：交给 app 管理，chui 会在 window.close() 之前 close()
                match (this.app) {
                    case Some(value) => value.manage(texture)
                    case None => ()
                }
                placeholderTexture = Some(texture)
                Some(texture)
            case None => None
        }
    }

    /** 清空搜索态（含分页标记）。 */
    private func resetSearchState(): Unit {
        lastKeyword.value = ""
        results.value = ArrayList<BookCell>()
        searchPage = 1
        searchHasMore.value = false
        searchTotal.value = 0
        searchLoadingMore.value = false
    }

    /** 一级页签下标 → 根路由名。 */
    public func rootRouteName(index: Int64): String {
        if (index == TAB_HOME) {
            return ROUTE_HOME
        }
        if (index == TAB_FAVORITES) {
            return ROUTE_FAVORITES
        }
        if (index == TAB_BOOKLISTS) {
            return ROUTE_BOOKLISTS
        }
        if (index == TAB_DOWNLOADS) {
            return ROUTE_DOWNLOADS
        }
        if (index == TAB_SETTINGS) {
            return ROUTE_SETTINGS
        }
        if (index == TAB_ACCOUNT) {
            return ROUTE_ACCOUNT
        }
        ROUTE_HOME
    }

    /**
     * 统一改一级页签：同步导航栈根 + 归位旧 bool 镜像。
     *
     * 所有"切一级页签"的路径（侧栏、手机胶囊、搜索提交、站点切换）都走这里，
     * 保证导航栈和旧状态不会各说各话。
     */
    public func setRootTab(index: Int64): Unit {
        // 搜索框在「书单」页签搜的是书单、在其它页签搜的是书，两者共用一个输入框。
        // 不同步的话会出现"输入框是空的、列表却被关键词筛过"的隐形过滤。
        let wasBooklists = tab.value == TAB_BOOKLISTS
        tab.value = index
        if (wasBooklists && index != TAB_BOOKLISTS) {
            // 离开书单页：把书单搜索词换回"上一次搜书的词"（没有就是空）
            searchText.value = lastKeyword.value
            searchHistoryOpen.value = false
        } else if (index == TAB_BOOKLISTS) {
            searchText.value = booklistQuery.value
        }
        detailOpen.value = false
        booklistOpen.value = false
        nav.resetTo(rootRouteName(index))
    }

    /** 清掉书单搜索词并重载公开书单（书单页工具条上的「清除搜索」）。 */
    public func clearBooklistQuery(): Unit {
        if (booklistQuery.value.isEmpty()) {
            return
        }
        booklistQuery.value = ""
        searchText.value = ""
        booklistsLoaded = false
        booklists.value = ArrayList<BooklistCell>()
        booklistsNextPage.value = 0
        booklistsError.value = ""
        loadBooklists()
        writeDebugLog("booklist query cleared")
    }

    // 页签不做持久化：用户要求每次启动都从首页开始（见 main.cj 启动分支）。
    // 以前这里会 rememberLastTab / restoreLastTab，现在连同保存字段一起删掉。

    /* -------------------------------------------------- 快捷键帮助 */

    public func toggleShortcutHelp(): Unit {
        shortcutHelpScroll.value = 0.0
        shortcutHelpOpen.value = !shortcutHelpOpen.value
        // 打开时收起其它浮层，避免两层弹窗叠在一起
        if (shortcutHelpOpen.value) {
            searchHistoryOpen.value = false
            searchFilterOpen.value = false
            downloadMenuOpen.value = false
        }
        writeDebugLog("shortcut help: ${shortcutHelpOpen.value}")
    }

    public func closeShortcutHelp(): Unit {
        shortcutHelpOpen.value = false
    }

    /** 打开详情页：压栈 + 镜像。 */
    private func pushDetailRoute(id: Int64): Unit {
        // HarmonyOS 式写法：push(页面名称, param)；多个参数用 HashMap
        let args = HashMap<String, String>()
        args["id"] = "${id}"
        nav.push(ROUTE_DETAIL, args)
        detailOpen.value = true
    }

    /** 关闭详情页：出栈；历史回退时栈顶仍是 detail，镜像保持 true。 */
    private func popDetailRoute(): Unit {
        if (nav.canGoBack() && nav.current().name == ROUTE_DETAIL) {
            let _ = nav.pop()
        }
        detailOpen.value = nav.current().name == ROUTE_DETAIL
    }

    /** 打开书单详情：压栈 + 镜像。 */
    private func pushBooklistDetailRoute(id: Int64) {
        let args = HashMap<String, String>()
        args["id"] = "${id}"
        nav.push(ROUTE_BOOKLIST_DETAIL, args)
        booklistOpen.value = true
    }

    /** 关闭书单详情：出栈 + 镜像。 */
    private func popBooklistDetailRoute(): Unit {
        if (nav.canGoBack() && nav.current().name == ROUTE_BOOKLIST_DETAIL) {
            let _ = nav.pop()
        }
        booklistOpen.value = nav.current().name == ROUTE_BOOKLIST_DETAIL
    }

    /** 侧栏导航：切一级页签，并退出详情页。 */
    public func tabSelectFromRail(index: Int64): Unit {
        writeDebugLog("rail tab -> ${index}")
        detailOpen.value = false
        booklistOpen.value = false
        downloadMenuOpen.value = false
        detailHistory.clear()
        // 点「热门」= 退出搜索态，回到推荐墙
        if (index == TAB_HOME && !lastKeyword.value.isEmpty()) {
            searchGeneration += 1
            resetSearchState()
        }
        // 设置页内容删减后可能比上次短：从别的页签回来时回顶部，避免顶部被切掉
        if (index == TAB_SETTINGS && tab.value != TAB_SETTINGS) {
            settingsScroll.value = 0.0
        }
        setRootTab(index)
    }

    /**
     * 阻塞式初始化：建 API 客户端 + 拉首屏。
     *
     * 必须在建窗口之前完成：窗口会记下创建它的原生线程，之后拒绝别的线程轮询；
     * 而阻塞调用会让运行时把当前线程挪走。
     */
    public func bootstrapLocal(): Unit {
        // 持久化设置/账号都放 ~/.seline-app/SelineRead（旧位置会自动迁移）
        ensureAppDataDir()
        loadUserConfig()
        loadAccounts()
        // 启动只自动登录"默认账号"，其它账号作为备选（在账号页手动切换）
        match (defaultAccount()) {
            case Some(entry) =>
                let credential = entry.credential()
                if (credential.isLoggedIn) {
                    loggedIn.value = true
                    accountId.value = credential.userId
                    accountName.value = entry.label()
                    writeDebugLog("credential restored (default account): uid=${credential.userId}")
                }
            case None => ()
        }
        loading.value = true
        status.value = "正在加载…"
        writeDebugLog("bootstrap: local done (window can show now)")
    }

    /**
     * 启动第二步：**窗口显示之后**才做网络（建客户端、探测站点、拉首屏）。
     *
     * 建客户端/首屏请求可能要几秒甚至十几秒（网络差时），放在窗口之前会把
     * 启动卡成白屏；现在窗口先出来，首屏数据后台补，回投 UI。
     */
    /**
     * 后台初始化的看门狗：20 秒还没建好客户端就标记「站点连接失败」。
     *
     * 为什么要它：官方站点的 HEAD 探测虽然带 5 秒超时，但 DNS/TLS 卡住时实测
     * 会拖到远超 5 秒（断网那次一直没返回），页面就永远停在骨架。
     */
    private func startBootstrapWatchdog(attempt: Int64): Unit {
        let _ = spawn {=>
            sleep(20000 * Duration.millisecond)
            postToUi({=>
                if (attempt != bootstrapAttempt || isClientReady()) {
                    return
                }
                clientStalled.value = true
                error.value = bootstrapStalledMessage(error.value)
                loading.value = false
                status.value = "站点连接失败"
                writeDebugLog("bootstrap: stalled after 20s (attempt=${attempt})")
            })
        }
    }

    /**
     * 站点连不上时的「重试」：客户端还没建成就重新跑一次后台初始化。
     *
     * 之前首页错误卡的「重试」只调用 `reloadPopular()`，客户端没建好时那个请求
     * 根本发不出去 —— 点了等于没点。
     */
    public func retryClientBootstrap(): Unit {
        if (isClientReady()) {
            reloadPopular()
            return
        }
        clientStalled.value = false
        error.value = ""
        status.value = "正在连接站点…"
        loading.value = true
        startBackgroundBootstrap()
    }

    /** 首页错误卡的「重试」：客户端就绪就重拉热门，否则重连站点。 */
    public func retryHomeLoad(): Unit {
        if (!isClientReady()) {
            retryClientBootstrap()
        } else {
            reloadPopular()
        }
    }

    /** 后台初始化 attempt 序号（看门狗判断是否过期）。 */
    private var bootstrapAttempt: Int64 = 0

    public func startBackgroundBootstrap(): Unit {
        // 每次（重）连都换一个 attempt：旧的看门狗到期后据此判断"这批已经过期"，不再误报
        bootstrapAttempt += 1
        let attempt = bootstrapAttempt
        clientStalled.value = false
        startBootstrapWatchdog(attempt)
        // 离线模式（UI 截图/开发用）：跳过全部网络
        if (offlineMode()) {
            writeDebugLog("bootstrap: offline mode, skip network")
            status.value = "离线模式"
            loading.value = false
            return
        }
        let defaultEntry = defaultAccount()
        let credential = match (defaultEntry) {
            case Some(entry) => entry.credential()
            case None => ZlibCredential.anonymous()
        }
        let displayName = match (defaultEntry) {
            case Some(entry) => entry.label()
            case None => credential.userId
        }
        let isLoggedIn = credential.isLoggedIn
        // 站点：官方地址**不带种子站**（失败直接报错）；自定义地址才启用种子站回退
        let baseUrl = if (activeSite.value.isEmpty()) { OFFICIAL_SITES[0] } else { activeSite.value }
        let official = isOfficialSiteUrl(baseUrl)
        let seed = effectiveSeedSite()
        // 后台 bootstrap 期间用户可能手动换站：那时这批结果必须作废（否则会把用户
        // 刚选的站点/刚拉的数据又覆盖掉，界面上就是"切了没反应"）。
        let generation = siteGeneration
        writeDebugLog("bootstrap: begin (background) base=${baseUrl} official=${official} seed=${seed} " +
            "fallback=${!seed.isEmpty()} gen=${generation}")
        let _ = spawn {=>
            // 官方地址没有种子站兜底：先用 5 秒 HEAD 探一下，域名根本不可达就直接报错。
            // 否则要等首屏两个接口各自超时（实测几十秒），用户会以为"根本没反应"。
            if (official) {
                let probe = probeSite(baseUrl, timeoutSeconds: 5)
                // 只有「连不上」（status=0：DNS/TLS/连接超时）才断定网络失败；
                // 任何 HTTP 响应（含 403/404）都说明主机是通的，交给真实接口判断。
                if (probe.status == 0) {
                    postToUi({=>
                        if (generation != siteGeneration) {
                            writeDebugLog("drop stale official probe: gen=${generation}")
                            return
                        }
                        // 官方地址连不上：自动降到自定义站点/种子站，不要让用户卡在官方
                        if (tryFallbackFromOfficialSite("启动探测")) {
                            return
                        }
                        error.value = "网络链接失败"
                        status.value = "网络链接失败"
                        loading.value = false
                        writeDebugLog("bootstrap: official site unreachable " +
                            "(site=${baseUrl} status=${probe.status})")
                    })
                    return
                }
            }
            let created = try {
                ZlibClient.create(baseUrl: baseUrl, credential: credential, seed: seed,
                    config: clientConfigForSite(baseUrl))
            } catch (failure: ZlibError) {
                postToUi({=>
                    if (generation != siteGeneration) {
                        writeDebugLog("drop stale bootstrap failure: gen=${generation}")
                        return
                    }
                    if (tryFallbackFromOfficialSite("创建客户端")) {
                        return
                    }
                    // 官方地址失败：直接报「网络链接失败」，不回退种子站
                    error.value = if (official) { "网络链接失败" } else {
                        "创建客户端失败：${friendlyErrorMessage(failure)}"
                    }
                    status.value = if (official) { "网络链接失败" } else { "离线" }
                    loading.value = false
                    writeDebugLog("bootstrap: create client failed: ${failure.detail}")
                })
                return
            }
            let site = created.currentSiteUrl()
            // 首屏列表（登录态优先个性化推荐）
            let landing = LandingResult.load(created, isLoggedIn)
            postToUi({=>
                // 用户在等这批请求的期间已经手动换站：丢弃（含 client 赋值），
                // 否则会把新的客户端和新的数据一起盖掉。
                if (generation != siteGeneration) {
                    writeDebugLog("drop stale bootstrap result: gen=${generation} active=${siteGeneration}")
                    created.close()
                    return
                }
                // 官方地址返回 HTML 挑战页：自动降到自定义站点/种子站
                if (!landing.error.isEmpty() &&
                    landing.error.contains("无法识别") &&
                    tryFallbackFromOfficialSite("首屏")) {
                    created.close()
                    return
                }
                client = Some(ClientBox(created))
                if (isLoggedIn) {
                    loggedIn.value = true
                    accountId.value = credential.userId
                    accountName.value = displayName
                }
                if (activeSite.value.isEmpty()) {
                    activeSite.value = site
                }
                adoptRefreshedSite()
                // 换站后 currentSiteUrl() 才是真正在用的地址（封面补全/状态栏都用它）
                let liveSite = created.currentSiteUrl()
                if (landing.error.isEmpty()) {
                    popular.value = cellsFromBriefs(landing.briefs, liveSite)
                    popularVisible.value = 12
                    status.value = "${landing.label} ${popular.value.size} 本 · ${liveSite}"
                    error.value = ""
                    writeDebugLog("popular loaded: ${popular.value.size} (${landing.label})")
                    // 启动路径也要落盘：用户多半只看首屏，不点"刷新"永远不会有缓存
                    popularFromCache.value = false
                    writePopularCacheTo(popularCachePath(), popular.value, liveSite)
                    if (!popular.value.isEmpty()) {
                        let first = popular.value[0]
                        writeDebugLog("first book: id=${first.id} hash=${first.hash}")
                        writeDebugLog("first cover url: ${first.cover}")
                        if (!first.cover.isEmpty()) {
                            let _ = imagePath(first.cover, SelineImageKind.Cover)
                        }
                    }

                } else {
                    // 站点挂了：有上次缓存就先顶上书墙（比一张错误卡片强）
                    let cache = readPopularCacheFrom(popularCachePath())
                    let cachedCells = cellsFromPopularCache(cache)
                    if (canUsePopularCache(cache.siteUrl, liveSite, Int64(cachedCells.size))) {
                        popular.value = cachedCells
                        popularVisible.value = 12
                        popularFromCache.value = true
                        error.value = ""
                        status.value = "离线缓存 ${cachedCells.size} 本（站点连接失败）· ${liveSite}"
                        writeDebugLog("popular bootstrap: cache fallback ${cachedCells.size} " +
                            "err=${landing.error}")
                        showToastNow("站点连接失败，显示上次缓存的 ${cachedCells.size} 本书",
                            kind: ToastKind.Info)
                        return
                    }
                    popularFromCache.value = false
                    // 官方地址：失败就是「网络链接失败」，不尝试回退
                    error.value = if (official) { "网络链接失败" } else {
                        "加载失败：${landing.error}"
                    }
                    status.value = if (official) { "网络链接失败" } else { "加载失败" }
                }
                loading.value = false
                writeDebugLog("bootstrap: site=${site}")
                // 后台探测入口站 3xx（不阻塞 UI），探到再把新站写回配置
                startRedirectProbe(site)
                // 客户端就绪：补跑启动期排队的用户动作 + 刷新账号资料
                fireClientReady()
                refreshProfile()
                // 预热收藏：卡片星标查的是 favoriteIds，而它只在收藏页加载时重建。
                // 不预热的话，已收藏的书在首页/搜索里要等用户进过收藏页才带星。
                ensureFavoritesLoaded()
            })
        }
    }

    /**
     * 启动时跟随站点入口的 3xx 跳转。
     *
     * Z-Library 的入口域名经常只是一层跳转（例如 `zh.eva101.ru` 302 到
     * `zh.tmdgoogle.ru`）。客户端虽然会自动跟随重定向，但配置里仍写着旧域名，
     * 每次请求都多一跳；这里探测一次，把 `Location` 直接提升为当前站并落盘。
     */
    /** 后台探测入口站 3xx（如 zh.eva101.ru -> zh.tmdgoogle.ru），不阻塞 UI。 */
    private func startRedirectProbe(site: String): Unit {
        if (site.isEmpty()) {
            return
        }
        let _ = spawn {=>
            let probe = probeSite(site, timeoutSeconds: 5)
            if (!probe.isRedirect || probe.location.isEmpty()) {
                return
            }
            let location = probe.location
            postToUi({=> applySiteRedirect(site, location) })
        }
    }

    /** 应用 3xx 探测结果：把跳转目标作为当前站（写配置 + State）。 */
    private func applySiteRedirect(current: String, location: String): Unit {
        // 官方地址固定就是前端内置那 3 个：**不跟随 3xx 改写**（官方地址不可达直接报错）
        if (isOfficialSiteUrl(current) || activeSiteIsOfficial()) {
            writeDebugLog("startup redirect ignored (official): ${current} -> ${location}")
            return
        }
        // 探测是后台跑的：结果回来时用户可能已经手动换了站点，不能再把当前站点改回去
        if (activeSite.value != current) {
            writeDebugLog("startup redirect ignored (site changed): ${current} -> ${location} " +
                "active=${activeSite.value}")
            return
        }
        let target = try {
            ZlibHost.of(location)
        } catch (_: ZlibError) {
            return
        }
        if (target.url == current || target.url == activeSite.value) {
            return
        }
        activeSite.value = target.url
        match (this.client) {
            case Some(box) =>
                try {
                    box.value.setCustomSite(target.url)
                } catch (_: Exception) {
                    ()
                }
            case None => ()
        }
        saveUserConfig()
        writeDebugLog("startup redirect: ${current} -> ${target.url}")
    }

    /** 客户端就绪后执行（启动期网络在后台，依赖网络的验收钩子要用这个排队）。 */
    public func whenClientReady(handler: () -> Unit): Unit {
        if (clientReadyFired) {
            handler()
            return
        }
        clientReadyHooks.add(handler)
    }

    /** 客户端已可用：补跑启动期排队的动作（UI 线程）。 */
    private func fireClientReady(): Unit {
        clientReadyFired = true
        if (pendingLogin) {
            pendingLogin = false
            submitLogin()
        }
        if (!pendingSearchKeyword.isEmpty()) {
            let keyword = pendingSearchKeyword
            pendingSearchKeyword = ""
            searchText.value = keyword
            submitSearch()
        }
        if (pendingBookId > 0) {
            let id = pendingBookId
            let hash = pendingBookHash
            pendingBookId = 0
            pendingBookHash = ""
            openBookById(id, hash)
        }
        if (pendingDownloadId > 0) {
            let id = pendingDownloadId
            let hash = pendingDownloadHash
            pendingDownloadId = 0
            pendingDownloadHash = ""
            downloadById(id, hash)
        }
        for (handler in clientReadyHooks) {
            handler()
        }
        clientReadyHooks.clear()
        // 断网期间留下的"站点未连接"错误：连接恢复后自动重试，不用用户逐块点重试
        recoverFromOfflineErrors()
    }

    /**
     * 验收用：把各分区的错误写成「站点未连接」（模拟断网期打开应用）。
     *
     * 为什么要专门制造：`recoverFromOfflineErrors` 只在 `fireClientReady()` 里跑，
     * 而真实"断网 → 恢复"很难在自动化里复现（网络开关不由应用控制）。
     */
    @When[debug]
    public func seedOfflineErrorsForTest(): Unit {
        error.value = "站点未连接，请检查网络后重试"
        favoritesError.value = "站点未连接，请检查网络后重试"
        booklistsError.value = "站点未连接，请检查网络后重试"
        serverDownloadsError.value = "站点未连接，请检查网络后重试"
        favoritesLoaded = false
        booklistsLoaded = false
        serverDownloadsLoaded = false
        writeDebugLog("offline recovery test: seeded errors " +
            "(popular/favorites/booklists/serverDownloads)")
    }

    /** 验收用：当前还有几个分区停在「站点未连接」。 */
    @When[debug]
    public func offlineErrorSectionCount(): Int64 {
        var count: Int64 = 0
        if (isTransientOfflineError(error.value)) {
            count += 1
        }
        if (isTransientOfflineError(favoritesError.value)) {
            count += 1
        }
        if (isTransientOfflineError(booklistsError.value)) {
            count += 1
        }
        if (isTransientOfflineError(serverDownloadsError.value)) {
            count += 1
        }
        count
    }

    /**
     * 客户端就绪时，把"连不上站点"留下的错误清掉并按当前页面重新拉取。
     *
     * 场景：断网/站点抽风时打开应用 → 各分区都写「站点未连接」错误，而各 `ensure*`
     * 都有"有错误就不再自动拉"的守卫，于是网络恢复后页面**仍然停在错误态**，
     * 用户必须逐块点「重试」。这里在 `fireClientReady()` 时统一自愈一次。
     */
    public func recoverFromOfflineErrors(): Unit {
        if (!isClientReady()) {
            return
        }
        var recovered: Int64 = 0
        // 首页书墙
        if (isTransientOfflineError(error.value)) {
            error.value = ""
            reloadPopular()
            recovered += 1
        }
        // 收藏 / 书单
        if (isTransientOfflineError(favoritesError.value)) {
            favoritesError.value = ""
            ensureFavoritesLoaded()
            recovered += 1
        }
        if (isTransientOfflineError(booklistsError.value)) {
            booklistsError.value = ""
            ensureBooklistsLoaded()
            recovered += 1
        }
        // 下载页网站下载记录（服务端历史）
        if (isTransientOfflineError(serverDownloadsError.value)) {
            serverDownloadsError.value = ""
            serverDownloadsLoaded = false
            ensureServerDownloadsLoaded()
            recovered += 1
        }
        // 详情页本体 / 评论 / 相关书籍（只处理已经打开详情的情况）
        if (detailOpen.value) {
            if (isTransientOfflineError(detailError.value)) {
                detailError.value = ""
                retryDetail()
                recovered += 1
            }
            if (isTransientOfflineError(commentsError.value)) {
                retryComments()
                recovered += 1
            }
            if (isTransientOfflineError(detailRelatedError.value)) {
                retryRelated()
                recovered += 1
            }
        }
        // 书单详情
        if (booklistOpen.value && isTransientOfflineError(booklistError.value)) {
            booklistError.value = ""
            loadBooklistBooks(1)
            recovered += 1
        }
        if (recovered > 0) {
            writeDebugLog("recovered from offline errors: ${recovered} section(s)")
        }
    }

    /** 窗口建立后挂上；之后后台结果才回得来。 */
    /**
     * 下载历史为空但下载目录里有书（记录被删/损坏、或别的程序下的）时，后台自动登记一次。
     *
     * 必须在 `attach()` 之后调用：`postToUi` 在 app 未 attach 时会静默丢弃动作。
     */
    /* -------------------------------------------------- 未完成下载 */

    /** 首次进「下载设置」时后台数一下未完成下载的续存点（只统计，不删）。 */
    public func ensurePartialDownloadsScanned(): Unit {
        if (!shouldScanPartialDownloads(partialDownloadScanDone.value,
            partialDownloadScanBusy.value)) {
            return
        }
        partialDownloadScanBusy.value = true
        let dir = downloadDir.value
        let _ = spawn {=>
            let (count, bytes) = partialDownloadSummary(dir)
            postToUi({=> applyPartialDownloadSummary(count, bytes) })
        }
    }

    /**
     * 下载状态变了（完成 / 失败 / 停止）→ 标记「未完成下载」需要重新统计。
     *
     * 只翻标记、不做 IO：真正扫描仍发生在进入下载设置页时（`ensurePartialDownloadsScanned`）。
     * 不这么做的话：设置页显示的还是上次的旧数字（比如刚停止一个下载，页面仍写 0 个）。
     */
    public func invalidatePartialDownloadScan(): Unit {
        partialDownloadScanDone.value = false
    }

    /** 后台扫描结果回到 UI 线程。 */
    public func applyPartialDownloadSummary(count: Int64, bytes: Int64): Unit {
        partialDownloadCount.value = count
        partialDownloadBytes.value = bytes
        partialDownloadScanBusy.value = false
        partialDownloadScanDone.value = true
        writeDebugLog("partial downloads scanned: count=${count} bytes=${bytes}")
    }

    /** 「清理」按钮：确实有东西才弹确认框。 */
    public func askCleanPartialDownloads(): Unit {
        if (partialDownloadCount.value <= 0) {
            return
        }
        partialCleanConfirmOpen.value = true
    }

    public func cancelCleanPartialDownloads(): Unit {
        partialCleanConfirmOpen.value = false
    }

    /** 确认清理：删掉 `.tmp` 续存点目录，清完重扫一次让界面数字归零。 */
    public func confirmCleanPartialDownloads(): Unit {
        partialCleanConfirmOpen.value = false
        let dir = downloadDir.value
        partialDownloadScanBusy.value = true
        let _ = spawn {=>
            let (removed, failed) = removeAllPartialDownloads(dir)
            let (count, bytes) = partialDownloadSummary(dir)
            postToUi({=>
                applyPartialDownloadSummary(count, bytes)
                let text = if (failed > 0) {
                    "已清理 ${removed} 个未完成下载（${failed} 个删不掉，可能被占用）"
                } else {
                    "已清理 ${removed} 个未完成下载"
                }
                showToastNow(text, kind: ToastKind.Info)
                writeDebugLog("partial downloads cleaned: removed=${removed} " +
                    "failed=${failed} left=${count}")
            })
        }
    }

    public func autoScanDownloadDirOnce(): Unit {
        if (!shouldAutoScanDownloads(Int64(downloadItems.value.size), downloadDir.value,
            autoScanDone)) {
            return
        }
        autoScanDone = true
        let dir = downloadDir.value
        let _ = spawn {=>
            let found = localDownloadItemsFromDir(dir, ArrayList<String>())
            postToUi({=>
                if (found.isEmpty()) {
                    return
                }
                for (item in found) {
                    downloadItems.value.add(item)
                }
                downloadsTick.value += 1
                persistDownloadHistory()
                showToastNow("已自动登记下载目录里的 ${found.size} 个文件",
                    kind: ToastKind.Info)
                writeDebugLog("auto scan download dir: registered ${found.size} files")
            })
        }
    }

    public func attach(app: DesktopApp): Unit {
        this.app = app
        if (offlineMode()) {
            return
        }
        // 恢复出来的凭证要真的打一次接口才知道还有效（改密码/风控会让旧 key 失效）
        refreshProfile()
    }

    /**
     * 窗口关闭后收尾。
     *
     * **不要在这里 close 纹理**：`app.run` 返回时窗口与渲染器已经销毁，
     * 此时再 `SDL_DestroyTexture` 会访问已释放的渲染器，退出时随机触发
     * `0xc0000374` 堆损坏。纹理通过 `app.manage()` 交给 chui，在
     * `window.close()` **之前**统一释放。
     */
    public func shutdown(): Unit {
        writeDebugLog("shutdown: begin")
        synchronized(imageQueueLock) {
            imageWorkersStopped = true
        }
        // 等图片 worker 退出，但**必须有上限**：worker 可能正卡在一个封面下载的
        // 网络请求里（关闭窗口时实测 shutdown: begin 之后卡住十几秒甚至更久，
        // 进程一直退不掉）。
        //
        // 为什么可以不等完：主流程最后会 `terminateSelf(0)` 直接结束进程，
        // 不走「main 返回 → Cangjie 运行时回收线程」那条会踩 AV 的路径。
        waitImageWorkersExit(2000)
        writeDebugLog("shutdown: workers joined")
        writeDebugLog("shutdown: workers flagged")
        coverTextures.clear()
        coverTextureLastUsed.clear()
        decodedImages.clear()
        decodedImageOrder.clear()
        pendingImages.clear()
        placeholderTexture = None
        // 不在这里 close 网络客户端：有在途图片请求时 LinderHttp 的
        // close() 会等待连接回收，实测能挂住几十秒（窗口已关、进程却退不掉）。
        // 进程马上就被 terminateSelf 结束，socket 交给系统回收。
        client = None
        writeDebugLog("shutdown: client dropped")
        writeDebugLog("shutdown: end")
    }

    /**
     * 有上限地等图片 worker 退出（最多 `deadlineMs`）。
     *
     * 卡住的 worker 通常是"正在下载封面的网络请求"，超时可能是一分钟以上；
     * 关窗口后进程退不掉比"少等几个 worker"更糟糕，所以到点就放弃。
     */
    private func waitImageWorkersExit(deadlineMs: Int64): Unit {
        var waited: Int64 = 0
        while (true) {
            let exited = synchronized(imageWorkerExitLock) {
                imageWorkersExited
            }
            if (exited >= IMAGE_WORKERS) {
                return
            }
            if (imageWorkerWaitTimedOut(waited, deadlineMs)) {
                writeDebugLog("shutdown: ${IMAGE_WORKERS - exited} 个图片 worker 仍在忙" +
                    "（可能有在途封面请求），不再等")
                return
            }
            sleep(20 * Duration.millisecond)
            waited += 20
        }
    }

    /* -------------------------------------------------- 旧客户端退休 */

    /**
     * 换站/登出时"退休"的旧客户端：**延迟关闭**而不是立刻 `close()`。
     *
     * 为什么：图片 worker 正在用这个客户端下载封面、下载任务正在用它取链接
     * （`BookApi.file`），这些调用在别的线程上。stdx 的 `Client.close()` 会释放连接池，
     * 和"正在 send 的请求"撞上就是 use-after-free（不是能 catch 的异常）。
     * 等一个超过单次请求上限的时间再关，既不会打断在途请求，也不会长期攒客户端。
     */
    private let retiredClients = HashMap<String, ClientBox>()
    private var retiredClientSeq: Int64 = 0

    /** 旧客户端延迟关闭的时长：比单次读超时（30 秒）留足余量。 */
    public var clientRetireDelayMs: Int64 = CLIENT_RETIRE_DELAY_MS

    /** 让一个客户端退休（延迟关闭）。 */
    private func retireClient(box: ClientBox): Unit {
        retiredClientSeq += 1
        let key = "retired-${retiredClientSeq}"
        retiredClients[key] = box
        let _ = spawn {=>
            sleep(clientRetireDelayMs * Duration.millisecond)
            postToUi({=>
                match (retiredClients.remove(key)) {
                    case Some(value) =>
                        try {
                            value.value.close()
                            writeDebugLog("retired client closed")
                        } catch (_: Exception) {
                            ()
                        }
                    case None => ()
                }
            })
        }
        writeDebugLog("client retired (will close in ${clientRetireDelayMs / 1000}s): ${key}")
    }

    /** 当前还挂着等关闭的旧客户端数（诊断/测试用）。 */
    public func retiredClientCount(): Int64 {
        Int64(retiredClients.size)
    }

    /** 当前站点地址（相对封面/链接补全用）。 */
    private func currentSite(): String {
        match (this.client) {
            case Some(box) => box.value.currentSiteUrl()
            case None => OFFICIAL_SITES[0]
        }
    }

    /** 取窗口；未 attach 时抛异常（标题栏等必须存在的场景用）。 */
    public func window(): DesktopApp {
        match (app) {
            case Some(value) => value
            case None => throw IllegalStateException("window not attached")
        }
    }

    /* -------------------------------------------------- 热门 */

    /**
     * 首页书墙数据源：登录后用「个性化推荐」，未登录或推荐接口失败回退「热门」。
     *
     * 两个接口返回的都是精简列表（id/hash/标题/作者/封面），卡片点击后再补详情。
     */
    private func fetchLandingBriefs(clientValue: ZlibClient): (ArrayList<BookInfoBrief>, String) {
        landingBriefsFor(clientValue, loggedIn.value)
    }

    /** 重新拉热门（后台线程 + 回投 UI）。 */
    public func reloadPopular(): Unit {
        let clientBox = match (this.client) {
            case Some(value) => value
            // 客户端还在后台创建（启动期）：保持骨架，bootstrap 完成后会自己拉首屏；
            // 不要写成「客户端未就绪」错误 —— 那会把首页钉死在错误卡片上。
            case None =>
                loading.value = true
                return
        }
        loading.value = true
        error.value = ""
        let _ = spawn {=>
            try {
                let (briefs, sourceLabel) = fetchLandingBriefs(clientBox.value)
                let cells = cellsFromBriefs(briefs, clientBox.value.currentSiteUrl())
                postToUi({=>
                    popular.value = cells
                    enqueueBookWarmTexts(cells)
                    popularVisible.value = 12
                    popularFromCache.value = false
                    // 成功一次就把书墙落盘：站点挂了还能看到上次的内容
                    writePopularCacheTo(popularCachePath(), cells,
                        clientBox.value.currentSiteUrl())
                    status.value = "${sourceLabel} ${cells.size} 本 · ${clientBox.value.currentSiteUrl()}"
                    loading.value = false
                    error.value = ""
                    writeDebugLog("popular reloaded: ${cells.size} (${sourceLabel}) " +
                        "site=${clientBox.value.currentSiteUrl()}")
                })
            } catch (failure: ZlibError) {
                let site = clientBox.value.currentSiteUrl()
                // 站点连不上：有上次的缓存就先顶上（总比一张错误卡片好）；
                // 站点不一致/缓存空才回退错误态 —— 不能拿旧站的书墙冒充新站。
                let cache = readPopularCacheFrom(popularCachePath())
                let cachedCells = cellsFromPopularCache(cache)
                let useCache = canUsePopularCache(cache.siteUrl, site,
                    Int64(cachedCells.size))
                postToUi({=>
                    loading.value = false
                    writeDebugLog("popular reload failed: ${failure.detail} " +
                        "cache=${cachedCells.size} useCache=${useCache}")
                    if (useCache) {
                        popular.value = cachedCells
                        enqueueBookWarmTexts(cachedCells)
                        popularVisible.value = 12
                        popularFromCache.value = true
                        error.value = ""
                        status.value = "离线缓存 ${cachedCells.size} 本（站点连接失败）· ${site}"
                        showToastNow("站点连接失败，显示上次缓存的 ${cachedCells.size} 本书",
                            kind: ToastKind.Info)
                    } else {
                        error.value = "加载热门失败：${friendlyErrorMessage(failure)}"
                    }
                })
            }
        }
    }

    /* -------------------------------------------------- 搜索 */
    /**
     * 点作者名搜这位作者的书（详情页作者是"可点链接"）。
     *
     * 先 `setRootTab(TAB_HOME)`：搜索结果展示在热门页签，且切页签会顺带关掉详情页；
     * 再走 `submitSearch()` 复用已有的排队/竞态/历史记录逻辑。
     */
    public func searchByAuthor(name: String): Unit {
        let value = name.trimAscii()
        if (value.isEmpty()) {
            showToastNow("这本书没有作者信息")
            return
        }
        setRootTab(TAB_HOME)
        searchText.value = value
        submitSearch()
        writeDebugLog("search by author: '${value}'")
    }



    /** 回车提交搜索。 */
    /** 详情各分段请求的超时秒数（评论/相关/书单详情/网站下载记录）。 */
    private let SECTION_TIMEOUT_MS: Int64 = 15000

    /** 起一个分段超时看门狗（到点调 handleSectionTimeout，代次检查在回调里）。 */
    private func startSectionWatchdog(kind: String, generation: Int64): Unit {
        let _ = spawn {=>
            sleep(SECTION_TIMEOUT_MS * Duration.millisecond)
            postToUi({=> handleSectionTimeout(kind, generation) })
        }
    }

    /**
     * 分段请求超时回调（公开便于单测）。
     *
     * 站点偶发挂住时，评论/相关/书单详情/网站下载记录都会永远转骨架——
     * 超时后停转圈并给一条带「重试」的错误，晚到的结果会把这个错误清掉。
     */
    public func handleSectionTimeout(kind: String, generation: Int64): Unit {
        match (kind) {
            case "detail" =>
                if (detailOpen.value && generation == detailGeneration && detailLoading.value) {
                    detailLoading.value = false
                    detailError.value = "详情加载超时（15 秒无响应），点「重试」"
                    writeDebugLog("detail load timeout")
                }
            case "comments" =>
                if (generation == detailGeneration && commentsLoading.value) {
                    commentsLoading.value = false
                    commentsError.value = "加载评论超时（15 秒无响应）"
                    writeDebugLog("comments load timeout")
                }
            case "related" =>
                if (generation == detailGeneration && detailRelatedLoading.value) {
                    detailRelatedLoading.value = false
                    detailRelatedError.value = "相关书籍加载超时（15 秒无响应）"
                    writeDebugLog("related load timeout")
                }
            case "booklist" =>
                if (generation == booklistGeneration && booklistLoading.value) {
                    booklistLoading.value = false
                    booklistError.value = "加载书单内容超时（15 秒无响应）"
                    writeDebugLog("booklist detail timeout")
                }
            case "serverDownloads" =>
                if (generation == serverDownloadsGeneration && serverDownloadsLoading.value) {
                    serverDownloadsLoading.value = false
                    serverDownloadsError.value = "加载网站下载记录超时（15 秒无响应）"
                    writeDebugLog("server downloads timeout")
                }
            case _ => ()
        }
    }

    /** 搜索超时秒数：站点偶发"请求挂住"，没有看门狗就一直转圈。 */
    private let SEARCH_TIMEOUT_MS: Int64 = 15000

    /**
     * 搜索首屏超时回调（抽成公开方法便于单测）。
     *
     * 只有"还是同一个搜索代次、而且确实还在 loading"才生效：期间换了关键词（代次变了）
     * 或结果已经回来（loading=false）就什么都不做。
     */
    public func handleSearchTimeout(generation: Int64): Unit {
        if (!shouldFireListTimeout(generation, searchGeneration, loading.value)) {
            return
        }
        loading.value = false
        searchHasMore.value = false
        error.value = "搜索超时（15 秒无响应），按 Enter 重试"
        writeDebugLog("search timeout: generation=${generation}")
    }

    /** 验收用：按当前搜索代次触发一次超时（截图验证错误横幅）。 */
    public func forceSearchTimeoutForShot(): Unit {
        loading.value = true
        handleSearchTimeout(searchGeneration)
    }

    /** 首屏结果到达时清掉看门狗/上次失败留下的错误（抽成方法便于单测）。 */
    public func clearSearchError(): Unit {
        error.value = ""
    }

    /** 「加载更多」超时回调：关掉转圈和"还有更多"，避免滚到底反复请求。 */
    public func handleSearchMoreTimeout(generation: Int64): Unit {
        if (generation != searchGeneration || !searchLoadingMore.value) {
            return
        }
        searchLoadingMore.value = false
        searchHasMore.value = false
        showToastNow("加载更多超时，稍后再试", kind: ToastKind.Error)
        writeDebugLog("search more timeout: generation=${generation}")
    }

    /** 起一个超时看门狗（到点调对应回调；代次检查在回调里做）。 */
    private func startSearchWatchdog(generation: Int64, more: Bool): Unit {
        let _ = spawn {=>
            sleep(SEARCH_TIMEOUT_MS * Duration.millisecond)
            postToUi({=>
                if (more) {
                    handleSearchMoreTimeout(generation)
                } else {
                    handleSearchTimeout(generation)
                }
            })
        }
    }

    public func submitSearch(): Unit {
        let keyword = searchText.value.trimAscii()
        // 把筛选一起打日志：验证"配置里的筛选真的传给了接口"只能靠这一行
        let (logYearFrom, logYearTo) = normalizeSearchYears(searchYearFromText.value,
            searchYearToText.value)
        writeDebugLog("submitSearch: '${keyword}' order='${searchOrder.value}' " +
            "lang='${searchLanguage.value}' ext='${searchExtension.value}' " +
            "yearFrom=${logYearFrom} yearTo=${logYearTo}")
        // 启动期客户端还在后台创建：先排队，等客户端就绪再真正搜
        match (this.client) {
            case None =>
                pendingSearchKeyword = keyword
                writeDebugLog("search queued until client ready")
                return
            case Some(_) => ()
        }
        // 「书单」页签下，标题栏搜索框搜的是书单，不是书
        if (tab.value == TAB_BOOKLISTS) {
            booklistQuery.value = keyword
            booklistsLoaded = false
            booklistsError.value = ""
            booklists.value = ArrayList<BooklistCell>()
            booklistsNextPage.value = 0
            loadBooklists()
            return
        }
        searchGeneration += 1
        if (keyword.isEmpty()) {
            resetSearchState()
            setRootTab(TAB_HOME)
            return
        }
        // 真正发起搜索才记历史（空串/清空搜索不算）
        rememberSearchKeyword(keyword)
        let generation = searchGeneration
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                error.value = "站点未连接，请检查网络后重试"
                return
        }
        // 搜索不再是独立页签：结果显示在「热门」页签里
        setRootTab(TAB_HOME)
        lastKeyword.value = keyword
        results.value = ArrayList<BookCell>()
        searchPage = 1
        searchHasMore.value = false
        searchTotal.value = 0
        searchLoadingMore.value = false
        loading.value = true
        error.value = ""
        // 站点偶发挂住：15s 还没回来就停转圈并给提示（否则页面永远转）
        startSearchWatchdog(generation, false)
        let _ = spawn {=>
            try {
                let page = SearchApi.search(clientBox.value, keyword, limit: 20,
                    languages: searchFilterArray(searchLanguage.value),
                    extensions: searchFilterArray(searchExtension.value),
                    order: searchFilterOrder(),
                    yearFrom: searchYearFilterFrom(),
                    yearTo: searchYearFilterTo())
                let cells = cellsFromBooks(page.books, clientBox.value.currentSiteUrl())
                postToUi({=>
                    // 期间又搜了别的词：这次结果已经过期，直接丢弃
                    if (generation != searchGeneration) {
                        writeDebugLog("drop stale search result: ${keyword}")
                        return
                    }
                    results.value = cells
                    enqueueBookWarmTexts(cells)
                    searchPage = 1
                    searchHasMore.value = page.pagination.hasMore()
                    searchTotal.value = page.pagination.totalItems
                    lastKeyword.value = keyword
                    status.value = "搜索「${keyword}」：共 ${formatCount(page.pagination.totalItems)} 条"
                    loading.value = false
                    // 结果晚到（看门狗已经报过"超时"）时要把那条错误清掉，
                    // 否则页面一边显示结果一边挂着红色超时提示
                    clearSearchError()
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    if (generation != searchGeneration) {
                        writeDebugLog("drop stale search error: ${keyword}")
                        return
                    }
                    error.value = "搜索失败：${friendlyErrorMessage(failure)}"
                    loading.value = false
                })
            }
        }
    }

    /**
     * 搜索结果「滚到底」：取下一页并追加。
     *
     * 搜索接口支持 `page`，但之前只取了第一页，所以往下滚没有更多内容。
     * 和 `submitSearch` 共用 `searchGeneration`：期间换了关键词，旧页结果直接丢。
     */
    public func loadMoreSearch(): Unit {
        if (loading.value || searchLoadingMore.value || !searchHasMore.value) {
            return
        }
        let keyword = lastKeyword.value
        if (keyword.isEmpty()) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                // 断网时滚到底原来毫无反应（哨兵只触发一次，用户以为"没有更多了"）：
                // 给一次明确提示，比静默更诚实。
                showToastNow("站点未连接，无法加载更多", kind: ToastKind.Error)
                return
        }
        let generation = searchGeneration
        let nextPage = searchPage + 1
        searchLoadingMore.value = true
        startSearchWatchdog(generation, true)
        let _ = spawn {=>
            try {
                // 分页必须沿用首页那组筛选，否则第二页会变成"默认条件"的结果
                let page = SearchApi.search(clientBox.value, keyword, page: nextPage, limit: 20,
                    languages: searchFilterArray(searchLanguage.value),
                    extensions: searchFilterArray(searchExtension.value),
                    order: searchFilterOrder(),
                    yearFrom: searchYearFilterFrom(),
                    yearTo: searchYearFilterTo())
                let cells = cellsFromBooks(page.books, clientBox.value.currentSiteUrl())
                postToUi({=>
                    if (generation != searchGeneration) {
                        writeDebugLog("drop stale search page: ${keyword} #${nextPage}")
                        return
                    }
                    searchPage = nextPage
                    searchHasMore.value = page.pagination.hasMore()
                searchTotal.value = page.pagination.totalItems
                    searchLoadingMore.value = false
                    if (cells.isEmpty()) {
                        searchHasMore.value = false
        searchTotal.value = 0
                        return
                    }
                    for (cell in cells) {
                        results.value.add(cell)
                    }
                    status.value = "搜索「${keyword}」：已加载 ${results.value.size} 本"
                    writeDebugLog("search page ${nextPage}: +${cells.size} 累计 ${results.value.size}" +
                        " total=${searchTotal.value} more=${searchHasMore.value}")
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    if (generation != searchGeneration) {
                        return
                    }
                    searchLoadingMore.value = false
                    // 出错不自动重试，避免滚到底反复请求；把「还有更多」关掉即可
                    searchHasMore.value = false
        searchTotal.value = 0
                    writeDebugLog("search page failed: ${failure.detail}")
                })
            }
        }
    }

    /** 首页「继续向下滚动」：每次多揭示 24 张卡片（渲染量有上限）。 */
    public func showMorePopular(): Unit {
        let total = Int64(popular.value.size)
        if (popularVisible.value >= total) {
            return
        }
        let next = popularVisible.value + 24
        popularVisible.value = if (next > total) { total } else { next }
    }

    /**
     * 标题栏搜索框内容变化：清空时退出搜索态。
     *
     * - 书单页签：清空书单搜索词，重新加载公开书单（留在书单页）；
     * - 其他页签：回到热门墙；
     * - 详情/书单详情内清空输入框不跳页。
     */
    public func onSearchTextChanged(text: String): Unit {
        if (!text.trimAscii().isEmpty()) {
            return
        }
        if (detailOpen.value || booklistOpen.value) {
            return
        }
        if (tab.value == TAB_BOOKLISTS) {
            if (!booklistQuery.value.isEmpty()) {
                booklistQuery.value = ""
                booklistsLoaded = false
                booklists.value = ArrayList<BooklistCell>()
                booklistsNextPage.value = 0
                loadBooklists()
            }
            return
        }
        if (!lastKeyword.value.isEmpty()) {
            searchGeneration += 1
            resetSearchState()
            setRootTab(TAB_HOME)
        }
    }

    /** 验收用：延迟 delayMs 后打开「相关书籍」里的第一本（验证详情返回栈）。 */
    @When[debug]
    public func scheduleOpenFirstRelatedForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=>
                if (!detailRelated.value.isEmpty()) {
                    writeDebugLog("test: open related ${detailRelated.value[0].id}")
                    openBook(detailRelated.value[0])
                }
            })
        }
    }

    /** 验收用：延迟后设置任意页面的滚动位置（内容加载完再滚）。 */
    @When[debug]
    public func postScrollForTest(target: State<Float32>, value: Float32): Unit {
        match (app) {
            case Some(appRef) =>
                let _ = appRef.postToUi({=>
                    target.value = value
                    writeDebugLog("scroll -> ${value}")
                })
            case None => ()
        }
    }

    /** 验收用：延迟后设置详情页滚动位置（内容加载完再滚）。 */
    @When[debug]
    public func postDetailScrollForTest(value: Float32): Unit {
        match (app) {
            case Some(appRef) =>
                let _ = appRef.postToUi({=>
                    detailScroll.value = value
                    writeDebugLog("detail scroll -> ${value}")
                })
            case None => ()
        }
    }

    /** 验收用：自检下载管理器（离线时应显示「失败」而不是崩溃）。 */
    @When[debug]
    public func runDownloadSelfTest(): Unit {
        let _ = spawn {=>
            // 等客户端就绪（bootstrap 要连站点/登录），否则下载会直接"站点未连接，请检查网络后重试"
            var waited: Int64 = 0
            while (!isClientReady() && waited < 30000) {
                sleep(500 * Duration.millisecond)
                waited += 500
            }
            postToUi({=>
                let id = startDownload(24126585, "217fd6", "下载自检")
                writeDebugLog("dlselftest: created ${id} ready=${isClientReady()}")
            })
            sleep(3000 * Duration.millisecond)
            postToUi({=>
                for (item in downloadItems.value) {
                    writeDebugLog("dlselftest: item ${item.taskId} status=${item.status} " +
                        "err=${item.error} progress=${item.percent()}")
                }
            })
        }
    }

    /**
     * 验收用（本地 mock eapi）：打开 111（服务端故意慢 4s）→ 150ms 后打开 222（立即返回）。
     *
     * 期望：最终详情是 222 / MOCK-B，111 的迟到响应被丢弃。
     */
    @When[debug]
    public func runMockRaceSelfTest(): Unit {
        let _ = spawn {=>
            sleep(900 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("mockrace: open 111 (slow)")
                openBookById(111, "mockhash")
            })
            sleep(150 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("mockrace: open 222 (fast)")
                openBookById(222, "mockhash")
            })
            sleep(7000 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("mockrace result: id=${detailId.value} title=${detailTitle.value} " +
                    "loading=${detailLoading.value} (expect 222 / MOCK-B")
            })
        }
    }

    /**
     * 验收用：把所有页面的错误/空态一次性摆出来（截图给设计看）。
     *
     * 只是往 State 里写文案，不请求网络。
     */
    @When[debug]
    public func forceErrorStatesForShot(mode: String): Unit {
        let site = "zh.eva101.ru"
        detailOpen.value = false
        booklistOpen.value = false
        nav.resetTo(rootRouteName(tab.value))
        // 首页 / 搜索
        error.value = "加载热门失败：站点 ${site} 返回 503 Service Unavailable，可能是站方维护或网络被阻断"
        loading.value = false
        popular.value = ArrayList<BookCell>()
        lastKeyword.value = if (mode == "search") { "三体" } else { "" }
        results.value = ArrayList<BookCell>()
        // 收藏（未登录态 + 错误态都摆上）
        favoritesError.value = "收藏加载失败：请求超时（${site} 30s 无响应）"
        favoritesLoading.value = false
        favorites.value = ArrayList<BookCell>()
        // 书单
        booklistsError.value = "书单加载失败：服务器返回 502 Bad Gateway"
        booklistsLoading.value = false
        booklists.value = ArrayList<BooklistCell>()
        // 书单详情（只在 mode=booklist 时打开，否则会盖住别的页面）
        if (mode == "booklist") {
        pushBooklistDetailRoute(424242)
        }
        if (mode == "booklist") {
        booklistId.value = 424242
        booklistTitle.value = "科幻小说精选"
        booklistAuthor.value = "mock"
        booklistDescription.value = ""
        booklistBooks.value = ArrayList<BookCell>()
        booklistError.value = "加载书单内容失败：网络连接被重置"
        booklistLoading.value = false
        }
        // 详情（只在 mode=detail 时打开）
        if (mode == "detail") {
        pushDetailRoute(24126585)
        detailId.value = 24126585
        detailHash.value = "217fd6"
        detailTitle.value = "毛泽东选集(1-7卷)"
        detailAuthor.value = "毛泽东"
        detailMeta.value = "epub · 2.78 MB"
        detailLoading.value = false
        detailError.value = "加载详情失败：下载链接签名过期，请刷新站点后重试"
        detailRelatedError.value = "相关书籍加载失败：429 Too Many Requests"
        commentsError.value = "加载评论失败：服务器错误（500）"
        }
        // 下载
        // 设置/网络
        networkMessage.value = "当前站和种子站都不可用，刷新失败"
        // 账号
        loginMessage.value = "登录失败：账号或密码错误"
        writeDebugLog("force error states for shot")
    }

    /** 验收用（离线可跑）：造一批假搜索结果，用来截图确认「加载更多」页脚渲染。 */
    @When[debug]
    public func forceFakeSearchForShot(empty!: Bool = false, count!: Int64 = 20,
        idsFrom!: Int64 = 1): Unit {
        setRootTab(TAB_HOME)
        loading.value = false
        if (empty) {
            // 空结果验收：只把"搜索态"建起来，结果列表故意留空
            results.value = ArrayList<BookCell>()
            searchPage = 1
            searchHasMore.value = false
        searchTotal.value = 0
            searchLoadingMore.value = false
            status.value = "搜索「fake」：0 本"
            writeDebugLog("fake search: empty result")
            return
        }
        let cells = ArrayList<BookCell>()
        for (index in 0..count) {
            cells.add(BookCell(idsFrom + Int64(index), "fake${index}",
                "测试书籍 ${index + 1}", "作者 ${index + 1}", "epub · 1.2 MB", ""))
        }
        results.value = cells
        searchPage = 1
        searchHasMore.value = true
        searchLoadingMore.value = false
        status.value = "搜索「fake」：${cells.size} 本"
    }

    /**
     * 验收用（离线可跑）：搜索分页的状态机不能在失败后卡死。
     *
     * 手动把 hasMore 置真 → loadMoreSearch（站点 503 时会失败）→
     * 期望 loadingMore 归位、hasMore 关掉，不会无限重试。
     */
    /**
     * 验收用：把界面切到「搜索结果页」（离线，配合 forceFakeSearchForShot）。
     *
     * 只造结果不设 `lastKeyword` 的话，`pageFor` 仍然渲染首页 —— 真机上搜索是
     * 用户点回车后才进搜索态；启动探针触发得太早（客户端没就绪，搜索被排队），
     * 所以截图探针需要自己把搜索态标记出来。
     */
    @When[debug]
    public func markFakeSearchPageForShot(keyword: String): Unit {
        searchText.value = keyword
        lastKeyword.value = keyword
    }

    @When[debug]
    public func runSearchPagingOfflineTest(): Unit {
        let _ = spawn {=>
            sleep(900 * Duration.millisecond)
            postToUi({=>
                lastKeyword.value = "selftest"
                searchPage = 1
                searchHasMore.value = true
                searchLoadingMore.value = false
                writeDebugLog("searchpaging: before hasMore=${searchHasMore.value}")
                loadMoreSearch()
            })
            sleep(15000 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("searchpaging: after loadingMore=${searchLoadingMore.value} " +
                    "hasMore=${searchHasMore.value} (expect false/false)")
            })
        }
    }

    /**
     * 验收用（离线可跑）：直接喂一个「上一本书」的过期详情结果，验证它会被丢弃。
     *
     * 步骤：开 A → 记录代数 → 开 B → 用 A 的代数调用 applyDetailPayload，
     * 期望栏目仍然是 B；再用当前代数调一次，期望这次真的生效。
     */
    @When[debug]
    public func runStalePayloadSelfTest(): Unit {
        let _ = spawn {=>
            sleep(700 * Duration.millisecond)
            postToUi({=>
                openBook(BookCell(111, "hashA", "书 A", "作者 A", "", ""))
                let staleGeneration = detailGeneration
                openBook(BookCell(222, "hashB", "书 B", "作者 B", "", ""))
                // 伪造 A 的迟到响应
                let info = BookInfo()
                info.title = "STALE-A"
                let payload = DetailPayload(Some(info), ArrayList<BookFormat>(), "")
                applyDetailPayload(payload, staleGeneration)
                writeDebugLog("staletest: after stale apply title=${detailTitle.value} " +
                    "id=${detailId.value} (expect 书 B / 222)")
                // 同代数再喂一次：应当生效（证明守卫没有一刀切）
                let info2 = BookInfo()
                info2.title = "FRESH-B"
                let payload2 = DetailPayload(Some(info2), ArrayList<BookFormat>(), "")
                applyDetailPayload(payload2, detailGeneration)
                writeDebugLog("staletest: after fresh apply title=${detailTitle.value} " +
                    "id=${detailId.value} (expect FRESH-B / 222)")
                // 评论：过期分页结果同样必须被丢弃
                comments.value = ArrayList<CommentCell>()
                let staleComments = CommentsPayload(ArrayList<CommentCell>(), false, 20, "")
                applyComments(staleComments, true, staleGeneration)
                writeDebugLog("staletest: after stale comments commentError='${commentsError.value}' " +
                    "loading=${commentsLoading.value} (expect empty/false)")
            })
        }
    }

    /**
     * 验收用：自检「A 未返回就点 B」的竞态。
     *
     * 等首页加载完 → 打开第 1 本 → 150ms 后立刻打开第 2 本 →
     * 等两本书的请求都回来，看最终显示的是不是 B。
     */
    @When[debug]
    public func runDetailRaceSelfTest(): Unit {
        let _ = spawn {=>
            sleep(3000 * Duration.millisecond)
            postToUi({=>
                if (popular.value.size < 2) {
                    writeDebugLog("race test: popular not enough (${popular.value.size})")
                    return
                }
                let a = popular.value[0]
                let b = popular.value[1]
                writeDebugLog("race test: A=${a.id} ${a.title} | B=${b.id} ${b.title}")
                openBook(a)
            })
            sleep(150 * Duration.millisecond)
            postToUi({=>
                if (popular.value.size >= 2) {
                    let b = popular.value[1]
                    writeDebugLog("race test: opening B=${b.id} ${b.title}")
                    openBook(b)
                }
            })
            sleep(8000 * Duration.millisecond)
            postToUi({=>
                let expected = if (popular.value.size >= 2) { popular.value[1].id } else { -1 }
                writeDebugLog("race result: id=${detailId.value} expected=${expected} " +
                    "title=${detailTitle.value} descLen=${detailDescription.value.size} " +
                    "loading=${detailLoading.value}")
            })
        }
    }

    /** 验收用：自检搜索结果分页（第 1 页 → 自动加载第 2 页）。 */
    @When[debug]
    public func runSearchPagingSelfTest(keyword: String): Unit {
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            postToUi({=>
                searchText.value = keyword
                submitSearch()
            })
            sleep(4000 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("search paging: page1 count=${results.value.size} hasMore=${searchHasMore.value}")
                loadMoreSearch()
            })
            sleep(4000 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("search paging: after page2 count=${results.value.size} " +
                    "hasMore=${searchHasMore.value} loadingMore=${searchLoadingMore.value}")
            })
        }
    }

    /** 验收用：自检详情返回栈（离线也能跑，不依赖网络数据）。 */
    @When[debug]
    public func runNavStackSelfTest(): Unit {
        let _ = spawn {=>
            sleep(900 * Duration.millisecond)
            postToUi({=>
                writeDebugLog("navselftest: open A id=${detailId.value}")
                openBook(BookCell(111, "hashA", "书 A", "作者 A", "", ""))
                writeDebugLog("navselftest: A opened id=${detailId.value} history=${detailHistory.size}")
            })
            sleep(400 * Duration.millisecond)
            postToUi({=>
                openBook(BookCell(222, "hashB", "书 B", "作者 B", "", ""))
                writeDebugLog("navselftest: B opened id=${detailId.value} history=${detailHistory.size}")
            })
            sleep(400 * Duration.millisecond)
            postToUi({=>
                closeDetail()
                writeDebugLog("navselftest: after back id=${detailId.value} title=${detailTitle.value} history=${detailHistory.size}")
            })
            sleep(300 * Duration.millisecond)
            postToUi({=>
                closeDetail()
                writeDebugLog("navselftest: after 2nd back open=${detailOpen.value} id=${detailId.value}")
            })
        }
    }

    /** 验收用：延迟 delayMs 后点「返回」。 */
    @When[debug]
    public func scheduleCloseDetailForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=>
                writeDebugLog("test: closeDetail (history=${detailHistory.size})")
                closeDetail()
            })
        }
    }

    /** 验收用：延迟 delayMs 后清空搜索框，验证「清空即回热门」。 */
    @When[debug]
    public func scheduleClearSearchForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=>
                searchText.value = ""
                onSearchTextChanged("")
            })
        }
    }

    /** 验收用：延迟 delayMs 后自动搜索一次（模拟「A 未返回时又搜 B」的竞态）。 */
    @When[debug]
    public func scheduleSearchForTest(keyword: String, delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=>
                searchText.value = keyword
                submitSearch()
            })
        }
    }

    /* -------------------------------------------------- 详情 */

    /** 打开图书详情页（二级页面）。 */
    public func openBook(cell: BookCell, pushRoute!: Bool = true): Unit {
        writeDebugLog("openBook: ${cell.id} ${cell.title} (push=${pushRoute})")
        // 先让上一本书还在路上的请求全部作废（见 applyDetailPayload 的 generation 检查）
        detailGeneration += 1
        // 已经在详情页（从「相关书籍」点进来）：把上一本压栈，返回可回退
        if (pushRoute && detailOpen.value && detailId.value > 0) {
            detailHistory.add(DetailSnapshot(this))
        }
        detailScroll.value = 0.0
        // 重试当前详情时不压栈：否则按几次「重试」就要按几次返回
        if (pushRoute) {
            pushDetailRoute(cell.id)
        }
        detailTitle.value = cell.title
        detailAuthor.value = cell.author
        detailMeta.value = cell.meta
        detailCover.value = cell.cover
        detailId.value = cell.id
        detailHash.value = cell.hash
        detailFormatIndex.value = 0
        detailSaved.value = false
        favoriteBusy.value = false
        comments.value = ArrayList<CommentCell>()
        commentsError.value = ""
        commentsDisabled.value = false
        commentsNextOffset.value = 0
        commentsVisible.value = 20
        commentsLoaded = false
        commentIndex.clear()
        // 不在打开详情时立刻拉评论：切到「书籍评论」分段时才加载
        detailDescription.value = ""
        detailFormats.value = ArrayList<BookFormat>()
        detailSection.value = 0
        detailMobileSection.value = 0
        detailRelated.value = ArrayList<BookCell>()
        detailRelatedError.value = ""
        detailRelatedLoaded = false
        detailYear.value = ""
        detailPublisher.value = ""
        detailIdentifier.value = ""
        detailLanguage.value = ""
        detailPages.value = ""
        detailEdition.value = ""
        detailSeries.value = ""
        detailExtension.value = ""
        detailFilesize.value = ""
        detailDescriptionOffset.value = 0.0
        detailLoading.value = true
        detailError.value = ""
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                detailLoading.value = false
                detailError.value = "站点未连接，请检查网络后重试"
                return
        }
        // 详情页首帧来自列表项，网络数据随后补上（不阻塞 UI）
        let generation = detailGeneration
        // 详情请求挂住时别一直转骨架：15s 看门狗
        startSectionWatchdog("detail", generation)
        let id = cell.id
        let hash = cell.hash
        match (cell.info) {
            case Some(info) =>
                // 搜索/收藏接口本来就返回完整书籍信息：直接渲染，不再请求详情。
                writeDebugLog("detail: from list (no fetch) id=${id}")
                // 只后台补「可选格式」（下载版本菜单需要，详情页本身不需要）。
                applyBookInfo(info)
                detailLoading.value = false
                let _ = spawn {=>
                    let formats = loadFormatsSafely(clientBox.value, id, hash)
                    postToUi({=> applyDetailFormats(formats, generation) })
                }
            case None =>
                writeDebugLog("detail: fetch required id=${id}")
                let _ = spawn {=>
                    let payload = DetailPayload.load(clientBox.value, id, hash)
                    postToUi({=> applyDetailPayload(payload, generation) })
                }
        }
    }

    /**
     * 把后台详情结果写回 State（UI 线程）。
     *
     * `generation` 必须仍是当前详情代数：A 还没返回就点开 B 时，A 的结果要丢掉，
     * 否则会把 B 的页面覆盖成 A 的内容。
     */
    private func applyDetailPayload(payload: DetailPayload, generation: Int64): Unit {
        if (generation != detailGeneration) {
            writeDebugLog("drop stale detail payload: gen=${generation} current=${detailGeneration}")
            return
        }
        match (payload.info) {
            case Some(info) =>
                detailError.value = ""
                applyBookInfo(info)
            case None =>
                // 官方地址被 DiamWall/Cloudflare 挑战：不把 HTML 当成详情错误，
                // 自动切到用户的自定义站点/种子站，避免用户卡在无解的风控页。
                if (payload.challenged && tryFallbackFromOfficialSite("详情")) {
                    return
                }
                detailError.value = "加载详情失败：${payload.error}"
        }
        detailFormats.value = payload.formats
        detailLoading.value = false
    }

    /**
     * 官方地址被 DiamWall/Cloudflare 挑战时的降级：
     * 优先切到用户配置的自定义站点，其次切到种子站。官方地址本身不重试
     * （反爬挑战不是网络错误，重试不会过），避免一直给用户看无解的错误页。
     */
    private func tryFallbackFromOfficialSite(context: String): Bool {
        if (!isOfficialSiteUrl(activeSite.value)) {
            return false
        }
        var target = ""
        for (site in customSites.value) {
            let normalized = normalizeSiteUrl(site)
            if (!normalized.isEmpty() && !isOfficialSiteUrl(normalized)) {
                target = normalized
                break
            }
        }
        if (target.isEmpty()) {
            target = normalizeSiteUrl(effectiveSeedSite())
        }
        if (target.isEmpty() || isOfficialSiteUrl(target)) {
            return false
        }
        writeDebugLog("official challenged (${context}), fallback -> ${target}")
        showToastNow("官方站点被风控，已切换到 ${displaySiteUrl(target)}", kind: ToastKind.Info)
        selectActiveSite(target)
        true
    }

    /** 把一本书的完整信息写进详情页 State（列表已经带全量数据时直接渲染）。 */    private func applyBookInfo(info: BookInfo): Unit {
        detailTitle.value = info.title
        var author = ""
        if (let Some(value) <- info.author) {
            author = value
        }
        detailAuthor.value = author
        detailMeta.value = "${info.extension} · ${info.filesizeString}"
        detailDescription.value = info.description
        detailYear.value = if (info.year > 0) { info.year.toString() } else { "" }
        detailPublisher.value = match (info.publisher) {
            case Some(value) => value
            case None => ""
        }
        detailIdentifier.value = match (info.identifier) {
            case Some(value) => value
            case None => ""
        }
        detailLanguage.value = info.language
        detailPages.value = if (info.pages > 0) { info.pages.toString() } else { "" }
        detailEdition.value = match (info.edition) {
            case Some(value) => value
            case None => ""
        }
        detailSeries.value = info.series
        detailExtension.value = info.extension
        detailFilesize.value = info.filesizeString
        detailCover.value = normalizeCoverUrl(info.cover, currentSite())
        detailSaved.value = info.saved()
        detailError.value = ""
        // 详情拿到真实书名/封面之后再记「最近阅读」
    }

    /** 拉「可选格式」：失败时返回空列表（详情页本身不受影响）。 */
    private func loadFormatsSafely(client: ZlibClient, id: Int64, hash: String): ArrayList<BookFormat> {
        try {
            BookApi.formats(client, id, hash)
        } catch (_: ZlibError) {
            ArrayList<BookFormat>()
        }
    }

    /** 后台补「可选格式」的结果（列表已给详情时只差这一项）。 */
    private func applyDetailFormats(formats: ArrayList<BookFormat>, generation: Int64): Unit {
        if (generation != detailGeneration) {
            return
        }
        detailFormats.value = formats
    }

    /** 验收用：延迟切手机详情页分段（避开 openBook 的重置）。 */
    @When[debug]
    public func postMobileDetailSectionForTest(index: Int64): Unit {
        let _ = spawn {=>
            // 同 postDetailSectionForTest：openBook 会重置分段，真实数据晚到会盖掉，
            // 所以隔一会儿再切几次（最后一次确保在网络数据都到位之后）。
            sleep(3000 * Duration.millisecond)
            var attempt: Int64 = 0
            while (attempt < 6) {
                postToUi({=> selectDetailMobileSection(index) })
                sleep(2500 * Duration.millisecond)
                attempt += 1
            }
            postToUi({=> writeDebugLog("mobile detail section (probe) -> ${detailMobileSection.value}") })
        }
    }

    /** 手机详情页分段切换：简介无需加载，评论/相关第一次点开才请求。 */
    public func selectDetailMobileSection(index: Int64): Unit {
        if (index < 0 || index > 3 || index == detailMobileSection.value) {
            return
        }
        detailMobileSection.value = index
        if (index == 2) {
            ensureCommentsLoaded()
        }
        if (index == 3) {
            ensureRelatedLoaded()
        }
    }

    /** 详情页分段切换：评论/相关书籍第一次点开才加载。 */
    public func selectDetailSection(index: Int64): Unit {
        if (index < 0 || index > 2 || index == detailSection.value) {
            return
        }
        detailSection.value = index
        if (index == 1) {
            ensureCommentsLoaded()
        }
        if (index == 2) {
            ensureRelatedLoaded()
        }
    }

    /** 相关书籍懒加载：第一次进入「相关书籍」分段才请求。 */
    public func ensureRelatedLoaded(): Unit {
        if (detailRelatedLoaded || detailRelatedLoading.value || !detailRelatedError.value.isEmpty()) {
            return
        }
        loadRelated()
    }

    /** 按可用宽度把简介折行（缓存，避免每帧重新测量）。 */
    public func wrappedDescriptionLines(ctx: UiContext, text: String,
        width: Float32): ArrayList<String> {
        let key = "${Int64(width)}|${text}"
        match (wrappedDescriptionCache.get(key)) {
            case Some(value) => return value
            case None => ()
        }
        let lines = wrapTextByWidth(ctx, text, max(80.0, width),
            selineTheme().fontBody, selineTheme().fontFamily)
        // 上限保护：key 里带整段简介正文，长会话翻很多本书会一直涨
        if (descriptionCacheOverCap(Int64(wrappedDescriptionCache.size))) {
            wrappedDescriptionCache.clear()
        }
        wrappedDescriptionCache[key] = lines
        lines
    }

    /**
     * 评论正文/父评论的折行缓存。
     *
     * `wrapTextByWidth` 自己带全局缓存，但它的 key 是 `宽度|字号|字体|整段正文`：
     * 每条评论每帧都要**拼一遍这个长字符串**（评论正文可能几百字）+ 哈希一次，
     * 60 条评论就是每帧 60 次长字符串分配 —— 实测详情页 60 条评论时 GC 每 5 帧一次、
     * 帧时间从 17ms 涨到 25ms。这里用「评论 id + 宽度桶 + 字号」做短 key 再挡一层。
     */
    private let commentWrapCache = HashMap<String, ArrayList<String>>()

    /** 评论正文折行（带短 key 缓存）；`tag` 区分正文/父评论。 */
    public func cachedCommentLines(ctx: UiContext, commentId: Int64, tag: String, text: String,
        width: Float32, pointSize: Float32): ArrayList<String> {
        let key = commentWrapCacheKey(commentId, tag, width, pointSize)
        match (commentWrapCache.get(key)) {
            case Some(value) => return value
            case None => ()
        }
        let theme = selineTheme()
        let lines = wrapTextByWidth(ctx, text, width, pointSize, theme.fontFamily)
        // 上限保护：主题/缩放切换会产生新 bucket，旧条目没用了就整表清掉
        if (commentWrapCache.size > 4096) {
            commentWrapCache.clear()
        }
        commentWrapCache[key] = lines
        lines
    }

    /* -------------------------------------------------- 收藏 */

    /**
     * 详情页「收藏 / 取消收藏」。
     *
     * 收藏只需要 book id；失败时用 toast 说明原因（登录过期会被明确提示）。
     * 成功后让「收藏」页下次进入时重新拉取。
     */
    public func toggleDetailFavorite(): Unit {
        if (!loggedIn.value) {
            showToastNow("收藏需要登录：请先在「账号」页登录")
            return
        }
        if (detailLoading.value) {
            showToastNow("正在获取中，请稍后")
            return
        }
        if (favoriteBusy.value || detailId.value <= 0) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
                return
        }
        let id = detailId.value
        let saving = !detailSaved.value
        favoriteBusy.value = true
        let _ = spawn {=>
            try {
                if (saving) {
                    BookApi.save(clientBox.value, id)
                } else {
                    BookApi.unsave(clientBox.value, id)
                }
                postToUi({=>
                    favoriteBusy.value = false
                    // 请求期间换了书：不要改动当前详情页的收藏态
                    if (detailId.value == id) {
                        detailSaved.value = saving
                    }
                    applyFavoriteToggleToBadges(id, saving)
                    invalidateFavorites()
                    showToastNow(if (saving) { "已收藏" } else { "已取消收藏" },
                kind: if (saving) { ToastKind.Success } else { ToastKind.Info })
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    favoriteBusy.value = false
                    showToastNow("收藏失败：${friendlyErrorMessage(failure)}", kind: ToastKind.Error)
                })
            }
        }
    }

    /**
     * 详情页收藏/取消收藏成功后立刻同步"已收藏 id"集合。
     *
     * 星标查的是 `favoriteIds`，而它只在 `rebuildFavoritesSorted()`（收藏列表加载/排序时）
     * 重建。不在这里同步的话：收藏一本书返回列表，星标不会出现（要等进过收藏页才更新）。
     */
    public func applyFavoriteToggleToBadges(id: Int64, saved: Bool): Unit {
        if (id <= 0) {
            return
        }
        if (saved) {
            favoriteIds.add(id)
        } else {
            let _ = favoriteIds.remove(id)
        }
    }

    /** 发送到 Kindle 的按钮/请求是否可用（要登录且资料里绑定了 Kindle 邮箱）。 */
    public func canSendToKindle(): Bool {
        canSendToKindleFor(loggedIn.value, accountKindleEmail.value)
    }

    public let sendToKindleBusy = State<Bool>(false)

    /**
     * 把当前详情页的书发送到 Kindle（`GET /book/{id}/{hash}/send-to-kindle`）。
     *
     * 服务端要求账号绑定了 Kindle 邮箱；没有绑定就别发请求，直接提示去账号页设置。
     */
    public func sendCurrentBookToKindle(): Unit {
        if (!loggedIn.value) {
            showToastNow("发送到 Kindle 需要登录", kind: ToastKind.Info)
            return
        }
        if (accountKindleEmail.value.trimAscii().isEmpty()) {
            showToastNow("先到「账号」页绑定 Kindle 推送邮箱", kind: ToastKind.Info)
            return
        }
        if (sendToKindleBusy.value || detailId.value <= 0 || detailHash.value.isEmpty()) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
                return
        }
        let id = detailId.value
        let hash = detailHash.value
        sendToKindleBusy.value = true
        let _ = spawn {=>
            try {
                BookApi.sendTo(clientBox.value, id, hash, "kindle")
                postToUi({=>
                    sendToKindleBusy.value = false
                    showToastNow("已发送到 Kindle", kind: ToastKind.Success)
                    writeDebugLog("send to kindle ok: id=${id}")
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    sendToKindleBusy.value = false
                    showToastNow("发送到 Kindle 失败：${friendlyErrorMessage(failure)}",
                        kind: ToastKind.Error)
                    writeDebugLog("send to kindle failed: ${failure.detail}")
                })
            }
        }
    }

    /** 收藏变了：收藏页下次进入时重新拉一次。 */
    public func invalidateFavorites(): Unit {
        favoritesLoaded = false
        favoritesNextPage.value = 0
        if (!favoritesLoading.value) {
            favorites.value = ArrayList<BookCell>()
        }
    }

    /** 验收用：延迟后点一次「收藏」按钮。 */
    @When[debug]
    public func scheduleToggleFavoriteForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=> toggleDetailFavorite() })
        }
    }

    private func loadRelated(): Unit {
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                detailRelatedError.value = "站点未连接，请检查网络后重试"
                return
        }
        let id = detailId.value
        let hash = detailHash.value
        if (id <= 0 || hash.isEmpty()) {
            return
        }
        let generation = detailGeneration
        writeDebugLog("loadRelated: id=${id} gen=${generation}")
        detailRelatedLoading.value = true
        detailRelatedError.value = ""
        startSectionWatchdog("related", generation)
        let _ = spawn {=>
            try {
                let briefs = BookApi.similar(clientBox.value, id, hash)
                let cells = cellsFromBriefs(briefs, clientBox.value.currentSiteUrl())
                postToUi({=>
                    if (generation != detailGeneration) {
                        writeDebugLog("drop stale related: gen=${generation}")
                        return
                    }
                    detailRelated.value = cells
                    writeDebugLog("related loaded: count=${cells.size}")
                    detailRelatedLoaded = true
                    detailRelatedLoading.value = false
                    detailRelatedError.value = ""
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    if (generation != detailGeneration) {
                        return
                    }
                    detailRelatedError.value = "相关书籍加载失败：${friendlyErrorMessage(failure)}"
                    writeDebugLog("related failed: ${failure.detail}")
                    detailRelatedLoading.value = false
                })
            }
        }
    }

    /** 验收/脚本用：没有列表项时按 id + hash 直接打开详情页。 */
    /**
     * 详情加载失败后的「重试」：按当前 id/hash 原地重拉，不压导航栈。
     *
     * 之前详情失败只弹一个 toast，页面留着一本"半空"的详情且没有任何重试入口。
     */
    public func retryDetail(): Unit {
        if (detailId.value <= 0 || detailHash.value.isEmpty()) {
            return
        }
        let title = if (detailTitle.value.isEmpty()) {
            "（加载中…）"
        } else {
            detailTitle.value
        }
        let cell = BookCell(detailId.value, detailHash.value, title,
            detailAuthor.value, detailCover.value, detailMeta.value)
        openBook(cell, pushRoute: false)
    }

    public func openBookById(id: Int64, hash: String): Unit {
        match (this.client) {
            case None =>
                pendingBookId = id
                pendingBookHash = hash
                writeDebugLog("openBook queued until client ready: id=${id}")
                return
            case Some(_) => ()
        }
        openBook(BookCell(id, hash, "（加载中…）", "", "", ""))
    }

    /**
     * 验收用：**不联网**直接造一个"详情页已打开"的状态。
     *
     * 用来在站点不可达 / 断网时验证详情页 UI（按钮文字、下载菜单项等）。
     * 只填详情页渲染需要的字段，不发任何请求。
     */
    @When[debug]
    public func openFakeDetailForTest(id: Int64, hash: String, title: String): Unit {
        pinProbeDataForTest()
        detailId.value = id
        detailHash.value = hash
        detailTitle.value = title
        detailAuthor.value = "MOCK 作者"
        detailMeta.value = "EPUB · 1.2 MB"
        detailDescription.value = "这是离线假详情页的简介：用于在站点不可达时验证详情页 UI。"
        detailCover.value = ""
        detailLoading.value = false
        detailError.value = ""
        detailSaved.value = false
        detailFormats.value = ArrayList<BookFormat>()
        detailExtension.value = "EPUB"
        detailFilesize.value = "1.2 MB"
        detailYear.value = "2020"
        detailPublisher.value = "MOCK 出版社"
        detailLanguage.value = "中文"
        detailPages.value = "100"
        detailSection.value = 0
        detailMobileSection.value = 0
        pushDetailRoute(id)
        writeDebugLog("fake detail: id=${id} title=${title} " +
            "downloadLabel=${detailDownloadStateLabel()} " +
            "menu=${downloadMenuItems().size}")
    }

    /**
     * 验收用：用**极长**的书名/作者/简介打开详情页。
     *
     * 真实 Z-Library 书名经常带一长串副标题（中英对照 + 译者 + 出版社），
     * 详情页顶部卡片在手机上很容易被撑破 —— 之前的假详情全是短标题。
     */
    @When[debug]
    public func openLongDetailForTest(): Unit {
        pinProbeDataForTest()
        let longTitle = longLabelForTest("超长书名：", 6)
        let longAuthor = longLabelForTest("作者：", 4)
        openFakeDetailForTest(9700, "longdetail", longTitle)
        detailAuthor.value = longAuthor
        detailMeta.value = "EPUB · 12.3 MB"
        detailDescription.value = longLabelForTest("简介：", 12)
        detailPublisher.value = longLabelForTest("出版社：", 3)
        detailIdentifier.value = "9787000000000,7200000000001"
        detailMobileSection.value = 0
        writeDebugLog("long detail seeded: titleLen=${detailTitle.value.size} " +
            "authorLen=${detailAuthor.value.size}")
    }

    /** 验收用：按热门列表下标打开一本书（走真实卡片路径，带封面）。 */
    @When[debug]
    public func openPopularForTest(index: Int64): Unit {
        if (index < 0 || index >= Int64(popular.value.size)) {
            writeDebugLog("openPopularForTest: index ${index} out of range ${popular.value.size}")
            return
        }
        openBook(popular.value[index])
    }

    /** 验收用：延时切换侧栏展开状态（观察动画）。 */
    @When[debug]
    public func scheduleRailToggleForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=> railExpanded.value = !railExpanded.value })
        }
    }

    /** 验收用：等搜索结果出来后打开第 index 本。 */
    @When[debug]
    public func openSearchResultForTest(index: Int64): Unit {
        let _ = spawn {=>
            var tries: Int64 = 0
            while (tries < 240) {
                sleep(50 * Duration.millisecond)
                tries += 1
                postToUi({=>
                    if (!detailOpen.value && results.value.size > index) {
                        openBook(results.value[index])
                    }
                })
            }
        }
    }

    /** 验收用：切到收藏页，等收藏加载完后打开第 index 本。 */
    @When[debug]
    public func openFavoriteForTest(index: Int64): Unit {
        setRootTab(TAB_FAVORITES)
        let _ = spawn {=>
            var tries: Int64 = 0
            while (tries < 200) {
                sleep(50 * Duration.millisecond)
                tries += 1
                postToUi({=>
                    if (!detailOpen.value && favorites.value.size > index) {
                        openBook(favorites.value[index])
                    }
                })
            }
        }
    }

    /** 关闭详情页，回到来处。 */
    public func closeDetail(): Unit {
        detailGeneration += 1
        downloadMenuOpen.value = false
        if (!detailHistory.isEmpty()) {
            let previous = detailHistory[detailHistory.size - 1]
            detailHistory.remove(at: detailHistory.size - 1)
            restoreDetail(previous)
            let _ = nav.pop()
            return
        }
        popDetailRoute()
    }

    /** 恢复上一本详情（不重新请求；评论按需重新加载）。 */
    private func restoreDetail(snapshot: DetailSnapshot): Unit {
        detailGeneration += 1
        detailId.value = snapshot.id
        detailHash.value = snapshot.hash
        detailTitle.value = snapshot.title
        detailAuthor.value = snapshot.author
        detailMeta.value = snapshot.meta
        detailCover.value = snapshot.cover
        detailDescription.value = snapshot.description
        detailFormats.value = snapshot.formats
        detailExtension.value = snapshot.extension
        detailFilesize.value = snapshot.filesize
        detailYear.value = snapshot.year
        detailPublisher.value = snapshot.publisher
        detailIdentifier.value = snapshot.identifier
        detailLanguage.value = snapshot.language
        detailPages.value = snapshot.pages
        detailEdition.value = snapshot.edition
        detailSeries.value = snapshot.series
        detailSection.value = snapshot.section
        detailScroll.value = snapshot.scroll
        detailLoading.value = false
        detailError.value = ""
        detailFormatIndex.value = snapshot.formatIndex
        detailSaved.value = snapshot.saved
        favoriteBusy.value = false
        // 相关书籍 / 评论直接复用快照：不再清空重拉，返回时页面内容与滚动位置保持不变。
        detailRelated.value = snapshot.related
        detailRelatedError.value = ""
        detailRelatedLoading.value = false
        detailRelatedLoaded = snapshot.relatedLoaded
        comments.value = snapshot.comments
        commentsError.value = ""
        commentsDisabled.value = snapshot.commentsDisabled
        commentsNextOffset.value = snapshot.commentsNextOffset
        commentsVisible.value = snapshot.commentsVisible
        commentsLoaded = snapshot.commentsLoaded
        // 只有当时还没加载过的分段才补一次请求
        if (snapshot.section == 1 && !snapshot.commentsLoaded) {
            ensureCommentsLoaded()
        } else if (snapshot.section == 2 && !snapshot.relatedLoaded) {
            ensureRelatedLoaded()
        }
        writeDebugLog("detail back: ${snapshot.id} ${snapshot.title}")
    }

    /* -------------------------------------------------- 书单 */

    /** 客户端是否已就绪（网络 bootstrap 在后台跑，窗口先出来）。 */
    public func isClientReady(): Bool {
        // fakeClientReady 只由 debug 探针置真：断网时截图收藏页需要绕过"没客户端就骨架"
        client.isSome() || fakeClientReady
    }

    /** 构建期懒加载：第一次进入「书单」页签时拉一次列表。 */
    public func ensureBooklistsLoaded(): Unit {
        if (probePinnedForTest) {
            return
        }
        if (booklistsLoaded || booklistsLoading.value || !booklistsError.value.isEmpty()) {
            return
        }
        // 客户端还没建好（启动后几百毫秒内）：先排队，就绪后自动补拉，
        // 不要写成「客户端未就绪」错误 —— 那会把书单页钉死在错误卡片上。
        if (client.isNone()) {
            if (!booklistsWaitingClient) {
                booklistsWaitingClient = true
                whenClientReady({=>
                    booklistsWaitingClient = false
                    ensureBooklistsLoaded()
                })
            }
            return
        }
        loadBooklists()
    }

    /** 验收用：书单列表第一次加载成功后自动打开第一份。 */
    @When[debug]
    public func setAutoOpenFirstBooklist(): Unit {
        autoOpenFirstBooklist = true
    }

        /* -------------------------------------------------- 书单排序 */

    /** 排序下标：0 热门 / 1 最新。 */
    public func booklistSortIndex(): Int64 {
        if (booklistOrder.value == "newest") {
            1
        } else {
            0
        }
    }

    /** 排序名称（按钮文案）。 */
    public func booklistSortLabel(): String {
        if (booklistOrder.value == "newest") {
            "最新"
        } else {
            "热门"
        }
    }

    public func setBooklistSort(index: Int64): Unit {
        let next = if (index == 1) {
            "newest"
        } else {
            "popular"
        }
        if (booklistOrder.value == next) {
            return
        }
        booklistOrder.value = next
        resetBooklistsForReload()
    }

    /** 切换范围/排序后清空列表并重拉第一页（分页状态必须一起重置）。 */
    private func resetBooklistsForReload(): Unit {
        booklistsLoaded = false
        booklists.value = ArrayList<BooklistCell>()
        booklistsNextPage.value = 0
        booklistsError.value = ""
        loadBooklists()
    }

    /** 刷新/搜索公开书单。 */
    public func loadBooklists(reset!: Bool = true): Unit {
        let clientBox = match (this.client) {
            case Some(value) => value
            // 就绪前的调用直接忽略（ensureBooklistsLoaded 会在就绪后补拉），不写错误态。
            case None => return
        }
        let targetPage = if (reset) { 1 } else { booklistsNextPage.value }
        if (targetPage <= 0) {
            return
        }
        let query = booklistQuery.value
        let order = booklistOrder.value
        booklistsGeneration += 1
        let generation = booklistsGeneration
        booklistsLoading.value = true
        booklistsError.value = ""
        // 同收藏页：站点挂起时不要永远停在骨架
        let _ = spawn {=>
            sleep(15000 * Duration.millisecond)
            postToUi({=>
                if (shouldFireListTimeout(generation, booklistsGeneration,
                    booklistsLoading.value)) {
                    booklistsLoading.value = false
                    booklistsError.value = "加载超时：站点 15 秒没有响应，点「重试」再试"
                    writeDebugLog("booklists timeout: gen=${generation}")
                }
            })
        }
        // 记下这次请求的参数：排查"切了排序/搜索但结果没变"时，先看这一行
        writeDebugLog("booklists: load page=${targetPage} order=${order} " +
            "query='${query}'")
        let _ = spawn {=>
            let payload = BooklistsPayload.load(clientBox.value, targetPage, query, order)
            postToUi({=>
                if (generation != booklistsGeneration) {
                    writeDebugLog("drop stale booklists result: page=${targetPage}")
                    return
                }
                applyBooklists(payload, reset)
            })
        }
    }

    private func applyBooklists(payload: BooklistsPayload, reset: Bool): Unit {
        booklistsLoading.value = false
        match (payload.page) {
            case Some(page) =>
                let cells = booklistCells(page, currentSite())
                if (reset) {
                    booklists.value = cells
                enqueueBooklistWarmTexts(cells)
                } else {
                    for (cell in cells) {
                        booklists.value.add(cell)
                let single = ArrayList<BooklistCell>()
                single.add(cell)
                enqueueBooklistWarmTexts(single)
                    }
                }
                booklistsNextPage.value = page.nextPage
                booklistsError.value = ""
                booklistsLoaded = true
                writeDebugLog("booklists: cells=${booklists.value.size} nextPage=${page.nextPage}")
            case None =>
                booklistsError.value = "加载书单失败：${payload.error}"
        }
        if (autoOpenFirstBooklist && !booklists.value.isEmpty()) {
            autoOpenFirstBooklist = false
            openBooklist(booklists.value[0])
        }
    }

    /** 打开一份书单（二级页面）。 */
    public func openBooklist(cell: BooklistCell): Unit {
        booklistGeneration += 1
        pushBooklistDetailRoute(cell.id)
        booklistId.value = cell.id
        booklistTitle.value = cell.title
        booklistLink.value = cell.link
        booklistAuthor.value = cell.author
        booklistDescription.value = cell.description
        booklistBooks.value = ArrayList<BookCell>()
        booklistTotal.value = 0
        booklistNextPage.value = 1
        booklistError.value = ""
        loadBooklistBooks(1)
    }

    /**
     * 书单网页版 URL。
     *
     * `link` 是接口给的相对地址（`/booklist/{id}/{hash}/{slug}.html`）；老数据/假数据可能没有，
     * 那就退回 `/booklist/{id}`（站点会自己跳转）。也兼容接口哪天返回绝对地址。
     */
    public func booklistWebUrl(link: String, id: Int64): String {
        if (link.startsWith("http")) {
            return link
        }
        if (!link.isEmpty()) {
            return "${currentSite()}${link}"
        }
        if (id > 0) {
            return "${currentSite()}/booklist/${id}"
        }
        ""
    }

    /** 在浏览器打开当前书单的网页版。 */
    public func openBooklistWebPage(): Unit {
        let url = booklistWebUrl(booklistLink.value, booklistId.value)
        if (url.isEmpty()) {
            showToastNow("书单还没加载出来")
            return
        }
        selineOpenUrl(url)
        writeDebugLog("booklist web page: ${url}")
    }

    /** 关闭书单详情。 */
    public func closeBooklist(): Unit {
        booklistGeneration += 1
        popBooklistDetailRoute()
    }

    /** 加载书单里的某一页书。 */
    public func loadBooklistBooks(page: Int64): Unit {
        let readlistId = booklistId.value
        if (readlistId <= 0) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                booklistError.value = "站点未连接，请检查网络后重试"
                return
        }
        let site = currentSite()
        let generation = booklistGeneration
        booklistLoading.value = true
        startSectionWatchdog("booklist", generation)
        let _ = spawn {=>
            let payload = BooklistBooksPayload.load(clientBox.value, readlistId, page, site)
            postToUi({=> applyBooklistBooks(payload, page, generation) })
        }
    }

    private func applyBooklistBooks(payload: BooklistBooksPayload, page: Int64, generation: Int64): Unit {
        // 期间点开了别的书单：这批结果属于上一个书单，丢掉
        if (generation != booklistGeneration) {
            writeDebugLog("drop stale booklist books: gen=${generation} page=${page}")
            return
        }
        booklistLoading.value = false
        if (!payload.error.isEmpty()) {
            booklistError.value = "加载书单内容失败：${payload.error}"
            writeDebugLog("booklist detail failed: page=${page} ${payload.error}")
            return
        }
        booklistError.value = ""
        if (page <= 1) {
            booklistBooks.value = payload.cells
        } else {
            for (cell in payload.cells) {
                booklistBooks.value.add(cell)
            }
        }
        booklistTotal.value = payload.totalItems
        booklistNextPage.value = if (page < payload.totalPages) { page + 1 } else { 0 }
        writeDebugLog("booklist detail: page=${page} count=${payload.cells.size} " +
            "total=${payload.totalItems} next=${booklistNextPage.value}")
    }

    /** 继续加载书单里的书（滚到底时调用）。 */
    public func loadMoreBooklistBooks(): Unit {
        let next = booklistNextPage.value
        if (next > 0 && !booklistLoading.value) {
            loadBooklistBooks(next)
        }
    }

    /* -------------------------------------------------- 账号 */

    /** 用设置页填的邮箱/密码登录。 */
    public func submitLogin(): Unit {
        let email = loginEmail.value.trimAscii()
        let password = loginPassword.value
        if (email.isEmpty() || password.isEmpty()) {
            loginMessage.value = "请输入邮箱和密码"
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                // 启动期客户端还在后台创建：先记下，就绪后自动重试
                pendingLogin = true
                loginMessage.value = "正在连接…"
                writeDebugLog("login queued until client ready")
                return
        }
        loginBusy.value = true
        loginMessage.value = ""
        let _ = spawn {=>
            let outcome = LoginOutcome.load(clientBox.value, email, password)
            postToUi({=> applyLoginOutcome(outcome) })
        }
    }

    private func applyLoginOutcome(outcome: LoginOutcome): Unit {
        loginBusy.value = false
        match (outcome.client) {
            case Some(value) =>
                // 新客户端共享旧客户端的连接池，直接替换即可
                this.client = Some(ClientBox(value))
            case None => ()
        }
        if (!outcome.ok) {
            loginMessage.value = "登录失败：${outcome.message}"
            writeDebugLog("login failed: ${outcome.message}")
            return
        }
        // 登录（尤其是"已登录状态下换成另一个号"）要先把旧账号维度的数据清干净
        clearAccountScopedData()
        loggedIn.value = true
        writeDebugLog("login ok: uid=${outcome.uid} name=${outcome.name}")
        // 新账号的收藏也要预热（星标数据），否则要点进收藏页才刷新
        ensureFavoritesLoaded()
        accountName.value = outcome.name
        accountId.value = outcome.uid
        loginMessage.value = "登录成功"
        loginPassword.value = ""
        let loginEmailValue = loginEmail.value
        match (outcome.credential) {
            case Some(credential) =>
                // 新账号加入账号列表；列表里还没有默认账号时它就是默认
                upsertAccount(credential, loginEmailValue, outcome.name)
            case None => ()
        }
        loginDialogOpen.value = false
        loginPassword.value = ""
        loginMessage.value = "登录成功"
        refreshProfile()
        // 登录后首页从「热门」换成「个性化推荐」
        reloadPopular()
        triggerAutoDownload()
    }

    /** 验收开关：登录成功后立即下载预先指定的书。 */
    private func triggerAutoDownload(): Unit {
        if (autoDownloadTarget.isEmpty()) {
            return
        }
        let parts = autoDownloadTarget.split("|")
        autoDownloadTarget = ""
        if (parts.size < 2) {
            return
        }
        let id = Int64.tryParse(parts[0]) ?? 0
        if (id > 0) {
            downloadById(id, parts[1])
        }
    }

    /** 退出登录：删凭证、换回游客客户端。 */
    /**
     * 清掉"按账号"的所有数据（退出登录 / 换号时调用）。
     *
     * 抽出来是为了不漏项：第 60 轮的「网站下载记录」就漏了在 logout 里清，
     * 退出后账号页还会显示上一个账号的下载历史；弹窗也得关（里面预填着旧账号的昵称）。
     */
    public func clearAccountScopedData(): Unit {
        loggedIn.value = false
        favoritesGeneration += 1
        profileGeneration += 1
        favoritesLoaded = false
        favorites.value = ArrayList<BookCell>()
        favoritesSorted.value = ArrayList<BookCell>()
        favoritesNextPage.value = 0
        favoritesTotal.value = 0
        favoritesError.value = ""
        invalidateServerDownloads()
        accountName.value = ""
        accountId.value = ""
        accountKindleEmail.value = ""
        accountPremium.value = false
        accountConfirmed.value = false
        accountProfileKnown.value = false
        quotaKnown.value = false
        quotaToday.value = 0
        quotaLimit.value = 0
        quotaLoading.value = false
        // "已收藏"星标集合也是账号维度：不清的话换号后卡片还带上一个账号的星
        favoriteIds.clear()
        // 书单页回到干净状态：换号后重新拉公开书单，书单详情也要关掉
        booklistsGeneration += 1
        booklistsLoaded = false
        booklists.value = ArrayList<BooklistCell>()
        booklistsNextPage.value = 0
        booklistsError.value = ""
        booklistsLoading.value = false
        booklistOpen.value = false
        booklistBooks.value = ArrayList<BookCell>()
        booklistNextPage.value = 0
        booklistError.value = ""
        sendToKindleBusy.value = false
        // 详情页「已收藏」是账号维度的：不重置的话换号后按钮还停在"已收藏"，
        // 点下去会走"取消收藏"分支（对当前账号其实没收藏过）。
        detailSaved.value = false
        favoriteBusy.value = false
        // 多选模式是"针对上一个账号这批收藏"的选择，换号后必须退出
        favoritesSelection.clear()
        favoritesSelectMode.value = false
        // 这些弹窗里预填的是旧账号数据，必须关掉
        profileEditOpen.value = false
        profileEditBusy.value = false
        profileEditMessage.value = ""
        accountNoteOpen.value = false
    }

    public func logout(): Unit {
        // 只退出当前会话；已保存的账号仍留在列表里（下次可切换回来）
        clearAccountScopedData()
        loginMessage.value = "已退出登录"
        let site = match (this.client) {
            case Some(box) => box.value.currentSiteUrl()
            case None => OFFICIAL_SITES[0]
        }
        match (this.client) {
            case Some(box) =>
                // 延迟关闭：在途的封面/下载请求可能还在用它
                retireClient(box)
            case None => ()
        }
        let anonymous = try {
            ZlibClient.create(baseUrl: site, seed: effectiveSeedSite(),
                config: clientConfigForSite(site))
        } catch (_: ZlibError) {
            ZlibClient.create(baseUrl: OFFICIAL_SITES[0],
                config: clientConfigForSite(OFFICIAL_SITES[0]))
        }
        this.client = Some(ClientBox(anonymous))
        // 回到游客态：首页换回热门
        reloadPopular()
    }

    /** 拉一次 `/user/profile`，补全昵称与下载配额。 */
    /* -------------------------------------------------- 账号资料编辑 */

    /** 打开「编辑资料」弹窗（昵称 / Kindle 邮箱，预填当前值）。 */
    public func openProfileEdit(): Unit {
        if (!loggedIn.value) {
            showToastNow("登录后编辑账号资料")
            return
        }
        profileEditName.value = accountName.value
        profileEditKindle.value = accountKindleEmail.value
        profileEditMessage.value = ""
        profileEditBusy.value = false
        profileEditOpen.value = true
        writeDebugLog("profile edit open: name='${accountName.value}' " +
            "kindle='${accountKindleEmail.value}'")
    }

    public func closeProfileEdit(): Unit {
        profileEditOpen.value = false
        profileEditBusy.value = false
        profileEditMessage.value = ""
    }

    /**
     * 保存账号资料（昵称 / Kindle 邮箱）。
     *
     * 只提交**改动过且非空**的字段：`zlibraryAPI4CJ` 的 update 接口把"字段存在"当"要更新"，
     * 无脑提交空串有清空已有值/触发校验的风险。所以这里不支持"清空 Kindle 邮箱"，
     * 需要清空请去网页端。
     */
    public func saveProfileEdit(): Unit {
        if (profileEditBusy.value) {
            return
        }
        let newName = profileEditName.value.trimAscii()
        let newKindle = profileEditKindle.value.trimAscii()
        if (newName.isEmpty()) {
            profileEditMessage.value = "昵称不能为空"
            return
        }
        let nameChanged = newName != accountName.value
        let kindleChanged = newKindle != accountKindleEmail.value
        if (!nameChanged && !kindleChanged) {
            profileEditMessage.value = "没有改动"
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                profileEditMessage.value = "站点未连接，请检查网络后重试"
                return
        }
        profileEditBusy.value = true
        profileEditMessage.value = ""
        let _ = spawn {=>
            try {
                UserApi.update(clientBox.value,
                    name: if (nameChanged) { Some(newName) } else { None },
                    kindleEmail: if (!newKindle.isEmpty() && kindleChanged) {
                        Some(newKindle)
                    } else {
                        None
                    })
                postToUi({=>
                    profileEditBusy.value = false
                    // 本地账号条目上的昵称也同步（账号列表展示的就是它）
                    var updated = false
                    for (entry in accounts.value) {
                        if (entry.userId == accountId.value) {
                            entry.name = newName
                            updated = true
                            break
                        }
                    }
                    if (updated) {
                        saveAccounts()
                    }
                    accountName.value = newName
                    if (!newKindle.isEmpty()) {
                        accountKindleEmail.value = newKindle
                    }
                    profileEditOpen.value = false
                    showToastNow("账号资料已更新", kind: ToastKind.Success)
                    writeDebugLog("profile updated: name='${newName}' " +
                        "kindleChanged=${kindleChanged}")
                    refreshProfile()
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    profileEditBusy.value = false
                    profileEditMessage.value = "保存失败：${friendlyErrorMessage(failure)}"
                    writeDebugLog("profile update failed: ${failure.detail}")
                })
            }
        }
    }

    public func refreshProfile(): Unit {
        if (!loggedIn.value) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None => return
        }
        profileGeneration += 1
        let generation = profileGeneration
        quotaLoading.value = true
        let _ = spawn {=>
            let outcome = ProfileOutcome.load(clientBox.value)
            postToUi({=> applyProfileOutcome(outcome, generation) })
        }
    }

    private func applyProfileOutcome(outcome: ProfileOutcome, generation: Int64): Unit {
        // 期间换号/登出了：旧账号的资料不能写进来
        if (generation != profileGeneration) {
            writeDebugLog("drop stale profile: gen=${generation}")
            return
        }
        quotaLoading.value = false
        if (!outcome.ok) {
            // 凭证失效（改密码/风控）时提示用户重新登录，但不静默清掉本地状态
            loginMessage.value = "账号状态失效：${outcome.error}"
            return
        }
        quotaToday.value = outcome.today
        quotaLimit.value = outcome.limit
        quotaKnown.value = true
        if (!outcome.name.isEmpty()) {
            accountName.value = outcome.name
        }
        if (!outcome.uid.isEmpty()) {
            accountId.value = outcome.uid
        }
        accountKindleEmail.value = outcome.kindleEmail
        accountPremium.value = outcome.premium
        accountConfirmed.value = outcome.confirmed
        accountProfileKnown.value = true
        loginMessage.value = "已登录 · ${outcome.quota}"
        writeDebugLog("profile ok: ${outcome.quota}")
    }

    /* -------------------------------------------------- 设置 / 网络配置 */

    /** 启动时读回配置（主题 / 下载目录 / 站点）。 */
    /**
     * 首次运行（或配置里站点为空）时，把库内默认站点落盘。
     *
     * - `activeSite` 默认第一个官方地址（前端 OFFICIAL_SITES[0]）；
     * - `seedSite` 默认 `DEFAULT_SEED_SITE`（单值）；
     * - `officialSites` 是只读的官方地址（前端内置 3 个，设置页展示/可直接点选）。
     */
    private func seedDefaultSitesIfNeeded(): Unit {
        officialSites.value = ArrayList<String>()
        for (site in OFFICIAL_SITES) {
            officialSites.value.add(site)
        }
        var changed = false
        if (activeSite.value.isEmpty()) {
            activeSite.value = OFFICIAL_SITES[0]
            changed = true
        }
        if (seedSite.value.isEmpty()) {
            seedSite.value = DEFAULT_SEED_SITE
            changed = true
        }
        seedInput.value = seedSite.value
        if (changed) {
            saveUserConfig()
            writeDebugLog("seeded default sites: active=${activeSite.value} seed=${seedSite.value}")
        }
    }

    /** 启动时读回配置（CJson 反序列化：`~/.seline-app/SelineRead/config.json`）。 */
    private func loadUserConfig(): Unit {
        let config = readAppConfig(configJsonPath())
        // 显示设置
        if (!config.display.theme.isEmpty()) {
            let dark = config.display.theme != "light"
            darkMode.value = dark
            setSelineTheme(if (dark) { SelineTheme.dark() } else { SelineTheme.light() })
        }
        // 上次页签不再读取：每次启动固定首页（config 里的旧值忽略，下次保存写 0）
        // 下载设置
        if (!config.download.dir.isEmpty()) {
            downloadDir.value = config.download.dir
        }
        if (config.display.uiScale >= 1.0 && config.display.uiScale <= 2.0) {
            uiScale.value = config.display.uiScale
        }
        if (config.download.concurrency > 0) {
            downloadConcurrency.value = config.download.concurrency
            applySavedDownloadConcurrency()
        }
        // 视图偏好：越界值夹回 0（手改配置 / 旧版本残留）
        favoritesSort.value = clampIndex(config.display.favoritesSort,
            Int64(FAVORITES_SORT_LABELS.size))
        downloadSort.value = clampIndex(config.download.sort,
            Int64(DOWNLOAD_SORT_LABELS.size))
        downloadFilter.value = clampIndex(config.download.filter,
            Int64(DOWNLOAD_FILTER_LABELS.size))
        // 网络设置
        activeSite.value = normalizeSiteUrl(config.network.activeSite)
        customSites.value = ArrayList<String>()
        for (site in config.network.customSites) {
            let text = normalizeSiteUrl(site)
            if (!text.isEmpty()) {
                customSites.value.add(text)
            }
        }
        seedSite.value = normalizeSiteUrl(config.network.seedSite)
        seedInput.value = seedSite.value
        // 搜索历史（去重 + 截断，防止手改过的配置把面板撑爆）
        searchHistory.value = ArrayList<String>()
        for (item in config.search.history) {
            let text = item.trimAscii()
            if (!text.isEmpty() && !hasSearchKeyword(searchHistory.value, text) &&
                searchHistory.value.size < SEARCH_HISTORY_CAP) {
                searchHistory.value.add(text)
            }
        }
        // 搜索筛选（手改配置里的非法值由 searchFilterIndex 兜底回退到"不过滤"）
        searchOrder.value = config.search.order
        searchLanguage.value = config.search.language
        searchExtension.value = config.search.extension
        searchYearFromText.value = if (config.search.yearFrom > 0) {
            "${config.search.yearFrom}"
        } else {
            ""
        }
        searchYearToText.value = if (config.search.yearTo > 0) {
            "${config.search.yearTo}"
        } else {
            ""
        }
        downloadPathInput.value = downloadDir.value
        // ⚠ 种子站兜底必须放在**所有字段都读进 state 之后**：它会调用
        // `saveUserConfig()` 写盘，早写会把"还没加载"的搜索历史/筛选当成空值冲掉
        // （实测：配置里明明有 order/language，第二次启动就丢了）。
        seedDefaultSitesIfNeeded()
        // 下载历史最后载：它要读 downloadDir 之外的自己的文件
        loadDownloadHistory()
        // 自动扫目录不能在这里做：此时 `app` 还没 attach，postToUi 投回的结果会被丢掉
        // （实测：spawn 里 found=1，UI 回调一行日志都没有）。见 attach()。

        writeDebugLog("config loaded: dark=${darkMode.value} sites=${customSites.value.size} " +
            "seed=${seedSite.value} active=${activeSite.value}")
    }

    /** 把当前配置写回磁盘（CJson 序列化，按显示/下载/网络分组）。 */
    public func saveUserConfig(): Unit {
        if (!persistenceEnabled) {
            return
        }
        // 验收探针运行（任意 SELINE_READ_*）不是用户正常使用：别把临时主题/缩放/筛选
        // 写进用户 config（这个坑踩过很多次，每次都要手工还原）。持久化验收用
        // SELINE_READ_ALLOW_CONFIG_WRITE=1 显式放行。
        if (shouldSkipConfigWrite(probeRunActive, probeConfigWritesAllowed)) {
            writeDebugLog("config write skipped: probe run")
            return
        }
        ensureAppDataDir()
        let config = AppConfig()
        // 保住 window 段（窗口几何由退出时单独写，但它不能在这里被冲掉）
        carryWindowSettings(readAppConfig(configJsonPath()), config)
        config.display.theme = if (darkMode.value) { "dark" } else { "light" }
        // 不再记录上次页签：固定写 0，旧配置文件里的值也会在下次保存时被清掉
        config.display.lastTab = 0
        config.display.uiScale = uiScale.value
        config.download.dir = downloadDir.value
        config.download.concurrency = downloadConcurrency.value
        config.display.favoritesSort = favoritesSort.value
        config.download.sort = downloadSort.value
        config.download.filter = downloadFilter.value
        config.network.activeSite = activeSite.value
        config.network.customSites = customSites.value
        config.network.seedSite = seedSite.value
        config.search.history = searchHistory.value
        config.search.order = searchOrder.value
        config.search.language = searchLanguage.value
        config.search.extension = searchExtension.value
        let (fromYear, toYear) = normalizeSearchYears(searchYearFromText.value,
            searchYearToText.value)
        config.search.yearFrom = fromYear
        config.search.yearTo = toYear
        writeAppConfig(configJsonPath(), config)
    }
    /** 设置页页签切换。 */
    public func selectSettingsTab(index: Int64): Unit {
        if (index >= 0 && index <= 2) {
            if (settingsTab.value != index) {
                // 三个分页的内容高度不同：沿用上一个分页的滚动量会把新分页顶部切掉
                // （用户截图："下载目录"标题飞到内容区上面）。切分页一律回顶部。
                settingsTab.value = index
                settingsScroll.value = 0.0
            }
        }
    }

    /** 下载路径输入框：应用到 downloadDir 并持久化。 */
    public func applyDownloadPath(): Unit {
        let value = downloadPathInput.value.trimAscii()
        if (value.isEmpty()) {
            return
        }
        downloadDir.value = value
        try {
            Directory.create(Path(value), recursive: true)
        } catch (_: Exception) {
            ()
        }
        saveUserConfig()
        networkMessage.value = "下载目录已保存：${value}"
    }

    /** 打开应用内目录选择器：从当前下载目录（或用户主目录）开始。 */
    public func openFolderPicker(): Unit {
        let start = if (!downloadDir.value.trimAscii().isEmpty() &&
            exists(Path(downloadDir.value))) {
            downloadDir.value
        } else {
            getVariable("USERPROFILE") ?? "C:\\"
        }
        folderPickerOpen.value = true
        folderPickerGo(start)
    }

    public func closeFolderPicker(): Unit {
        folderPickerOpen.value = false
    }

    /** 进入/跳转到某个目录，读出子文件夹列表。 */
    public func folderPickerGo(raw: String): Unit {
        let text = raw.trimAscii()
        if (text.isEmpty()) {
            return
        }
        let dirPath = Path(text)
        if (!exists(dirPath)) {
            folderPickerError.value = "目录不存在：${text}"
            return
        }
        let dirs = ArrayList<FolderEntry>()
        try {
            for (info in Directory.readFrom(dirPath)) {
                if (info.isDirectory()) {
                    dirs.add(FolderEntry(info.name, dirPath.join(info.name).toString()))
                }
            }
        } catch (failure: Exception) {
            folderPickerError.value = "无法读取这个目录：${failure.message}"
            return
        }
        sort(dirs, key: {entry => entry.name.toAsciiLower()}, stable: true)
        folderPickerPath.value = text
        folderPickerPathInput.value = text
        folderPickerDirs.value = dirs
        folderPickerError.value = ""
    }

    /** 目录选择器：上一级。 */
    public func folderPickerParent(): Unit {
        let parent = Path(folderPickerPath.value).parent.toString()
        if (!parent.isEmpty() && parent != folderPickerPath.value) {
            folderPickerGo(parent)
        }
    }

    /** 目录选择器：确认当前目录。 */
    public func confirmFolderPicker(): Unit {
        downloadPathInput.value = folderPickerPath.value
        applyDownloadPath()
        showToastNow("下载目录已保存", kind: ToastKind.Info)
        folderPickerOpen.value = false
    }

    /** 添加一个自定义站点（会去重并规范成 `https://host`）。 */
    public func addCustomSite(): Unit {
        let value = normalizeSiteInput(siteInput.value)
        if (value.isEmpty()) {
            networkMessage.value = "站点地址不能为空"
            return
        }
        for (existing in customSites.value) {
            if (existing == value) {
                networkMessage.value = "已经在列表里：${value}"
                return
            }
        }
        customSites.value.add(value)
        siteInput.value = ""
        networkMessage.value = "已添加站点：${value}"
        saveUserConfig()
    }

    /** 删除自定义站点（官方 3 个占位不可删）。 */
    public func removeCustomSite(url: String): Unit {
        for (index in 0..customSites.value.size) {
            if (customSites.value[index] == url) {
                customSites.value.remove(at: index)
                if (activeSite.value == url) {
                    // 删掉的正好是当前站：退到剩余自定义站；没有就回官方地址
                    activeSite.value = if (customSites.value.isEmpty()) {
                        OFFICIAL_SITES[0]
                    } else {
                        customSites.value[0]
                    }
                    rebuildClientForActiveSite()
                }
                networkMessage.value = "已删除站点：${url}"
                saveUserConfig()
                return
            }
        }
    }

    /**
     * 保存种子站（**单值**，仅对自定义站生效）。
     *
     * 种子站只在「当前选中的是自定义地址」时才会传给后端用于换站；
     * 官方地址永远不带种子站（官方地址失败直接报错）。
     */
    public func applySeedSite(): Unit {
        var value = normalizeSiteInput(seedInput.value)
        if (value.isEmpty()) {
            value = seedSite.value
        }
        if (value.isEmpty()) {
            value = DEFAULT_SEED_SITE
        }
        // 失去焦点也会走到这里：值没变就不重复落盘/重建客户端
        if (value == seedSite.value) {
            seedInput.value = value
            return
        }
        seedSite.value = value
        seedInput.value = value
        saveUserConfig()
        rebuildClientForActiveSite()
        showToastNow("种子站已保存", kind: ToastKind.Info)
        writeDebugLog("seed site -> ${value}")
    }

    /** 当前选中的是否官方地址（官方地址失败时不走种子站回退）。 */
    public func activeSiteIsOfficial(): Bool {
        isOfficialSiteUrl(activeSite.value)
    }

    /**
     * 实际生效的种子站（单值）。
     *
     * - 官方地址 → 空串：客户端没有种子站，请求失败直接报错，**不会**自动换站；
     * - 自定义地址 → 用户配置的种子站；没配置就用 `DEFAULT_SEED_SITE`。
     */
    private func effectiveSeedSite(): String {
        if (activeSiteIsOfficial()) {
            return ""
        }
        if (seedSite.value.isEmpty()) {
            return DEFAULT_SEED_SITE
        }
        seedSite.value
    }

    /**
     * 建客户端用的配置。
     *
     * 官方地址**没有种子站兜底**（失败就是「网络链接失败」），所以把超时/重试收紧：
     * 默认是 3 次尝试 + 60 秒总超时，域名不可达时要等好几分钟才报错，用户会以为
     * "根本没反应"。这里改成单次尝试 + 25 秒总超时，尽快给结论。
     * 自定义站保持默认（有种子站换站兜底，值得多试几次）。
     */
    private func clientConfigForSite(baseUrl: String): ZlibClientConfig {
        let config = ZlibClientConfig()
        applyCaptureTls(config)
        let proxy = effectiveSystemProxy()
        writeDebugLog("proxy: http=${proxy.http} https=${proxy.https}")
        if (isOfficialSiteUrl(baseUrl)) {
            config.maxAttempts = 1
            config.readTimeout = Duration.second * 12
            config.totalTimeout = Duration.second * 25
        }
        config
    }

    /** 抓包代理（HTTPS 解密）调试入口：
     * - `SELINE_READ_CA_FILE=<pem>`：信任抓包工具的根证书；
     * - `SELINE_READ_TRUST_ALL=1`：临时信任所有证书（仅本地调试）。
     * 两者都不设置时走系统 CA，生产行为不变。
     */
    private func applyCaptureTls(config: ZlibClientConfig): Unit {
        match (getVariable("SELINE_READ_TRUST_ALL")) {
            case Some(value) =>
                if (value == "1") {
                    config.trustAllCertificates = true
                    writeDebugLog("tls: trust all certificates (capture debug)")
                }
            case None => ()
        }
        match (getVariable("SELINE_READ_CA_FILE")) {
            case Some(path) =>
                if (!path.trimAscii().isEmpty()) {
                    try {
                        let pem = String.fromUtf8(File.readFrom(Path(path))).trimAscii()
                        if (!pem.isEmpty()) {
                            config.caPem = pem
                            writeDebugLog("tls: custom CA loaded: ${path}")
                        }
                    } catch (failure: Exception) {
                        writeDebugLog("tls: failed to read CA ${path}: ${failure}")
                    }
                }
            case None => ()
        }
    }
    /**
     * 按「当前选中的站点」重建客户端。
     *
     * 站点本体与种子站都只在创建客户端时传给后端（`ZlibSites` 是单值构造），
     * 所以「官方 ↔ 自定义」切换必须重建：官方地址的客户端不带 seed，自定义站才带。
     */
    private func rebuildClientForActiveSite(): Unit {
        let baseUrl = if (activeSite.value.isEmpty()) { OFFICIAL_SITES[0] } else { activeSite.value }
        let seed = effectiveSeedSite()
        // 站点变了：在途的旧 bootstrap / 旧请求结果都不再可信（见 startBackgroundBootstrap 里的代次判断）
        siteGeneration += 1
        let current = this.client
        // 客户端可能还没建好（启动期 bootstrap 还在后台跑，例如官方站不可达一直卡着）：
        // 这时也要能立刻切过去 —— 用默认账号的凭证新建一个，而不是直接 return。
        let credential = match (current) {
            case Some(box) => box.value.credential
            case None => match (defaultAccount()) {
                case Some(entry) => entry.credential()
                case None => ZlibCredential.anonymous()
            }
        }
        try {
            let rebuilt = ZlibClient.create(baseUrl: baseUrl, credential: credential, seed: seed,
                config: clientConfigForSite(baseUrl))
            match (current) {
                case Some(box) =>
                    // 不能立刻 close：图片 worker / 下载任务可能正在用它发请求（见 retireClient）
                    retireClient(box)
                case None => ()
            }
            this.client = Some(ClientBox(rebuilt))
            writeDebugLog("client rebuilt: site=${baseUrl} official=${isOfficialSiteUrl(baseUrl)} " +
                "seed=${seed} fallback=${!seed.isEmpty()}")
            // 客户端第一次就绪：补跑启动期排队的动作（收藏/书单的懒加载、pending 搜索/下载等）
            if (!clientReadyFired) {
                fireClientReady()
            }
        } catch (failure: ZlibError) {
            writeDebugLog("client rebuild failed: ${failure.detail}")
            networkMessage.value = "切换站点失败：${friendlyErrorMessage(failure)}"
        }
    }

    /**
     * 换站后把「按站点取的数据」全部作废并重拉。
     *
     * 首页推荐、收藏、书单都是**当前站点**的数据；切完站点不重拉，用户看到的还是
     * 旧站点的书，点进详情/下载拿到的地址也可能指向旧域名。二级页面（详情、单份
     * 书单）同理：直接退出比留在旧数据上更安全。
     *
     * 收藏/书单不在这里直接请求：清掉"已加载"标记后，由页面构建期的
     * `ensureFavoritesLoaded` / `ensureBooklistsLoaded` 懒加载（当前页签下一帧就会补）。
     */
    public func reloadContentForSiteChange(): Unit {
        // 一层页
        popular.value = ArrayList<BookCell>()
        popularVisible.value = 12
        error.value = ""
        loading.value = true

        // generation++ 会让在途请求的结果被丢弃；这里同时把 loading 归位，
        // 否则被丢弃的那次请求不会清 loading，页面会一直停在骨架。
        favoritesGeneration += 1
        favoritesLoaded = false
        favoritesLoading.value = false
        favorites.value = ArrayList<BookCell>()
        favoritesNextPage.value = 0
        favoritesError.value = ""

        booklistsGeneration += 1
        booklistsLoaded = false
        booklistsLoading.value = false
        booklists.value = ArrayList<BooklistCell>()
        booklistsNextPage.value = 0
        booklistsError.value = ""

        // 站点维度的缓存/派生列表也要清：
        // - favoritesSorted 是 visibleFavorites 的数据源，不清会**闪一下旧站的书**；
        // - favoriteIds 是卡片星标集合（按站点/账号各自算）；
        // - 网站下载记录来自「当前站点 + 当前账号」，换站后必须重拉；
        // - 多选模式是"针对上一站这批收藏"的选择，跨站保留毫无意义。
        favoritesSorted.value = ArrayList<BookCell>()
        favoritesTotal.value = 0
        favoritesSelection.clear()
        favoritesSelectMode.value = false
        favoriteIds.clear()
        invalidateServerDownloads()

        // 二层页
        detailGeneration += 1
        detailOpen.value = false
        booklistGeneration += 1
        booklistOpen.value = false
        detailHistory.clear()
        nav.resetTo(rootRouteName(tab.value))
        downloadMenuOpen.value = false

        // 首页立刻重拉（它没有构建期懒加载）
        reloadPopular()
        writeDebugLog("site changed: content reset (loggedIn=${loggedIn.value})")
    }
    /**
     * 单选框选中某个站点：立刻切过去并持久化。
     *
     * 官方地址 → 重建出的客户端**不带种子站**：请求失败直接报「网络链接失败」；
     * 自定义地址 → 客户端带种子站：失败时后端用种子站换新域名，成功后回填这一条。
     */
    public func selectActiveSite(url: String): Unit {
        let target = normalizeSiteUrl(url)
        if (target.isEmpty()) {
            return
        }
        activeSite.value = target
        rebuildClientForActiveSite()
        saveUserConfig()
        networkMessage.value = if (isOfficialSiteUrl(target)) {
            "当前站点：${displaySiteUrl(target)}（官方地址失败时直接报错，不走种子站）"
        } else {
            "当前站点：${displaySiteUrl(target)}（访问失败时会用种子站自动换新域名）"
        }
        // 站点变了：首页推荐 / 收藏 / 书单都是按站点取的，必须重拉
        reloadContentForSiteChange()
    }

    /**
     * 种子站回退成功后：把新站点**覆盖**到自定义站点列表与当前站点，并持久化。
     *
     * zlibraryAPI4CJ 内部换站后 `currentSiteUrl()` 就是新地址；这里把它写回配置，
     * 下次启动直接用新地址，不用再走一遍种子站。
     */
    public func adoptRefreshedSite(): Unit {
        // 官方地址**不支持换站**：客户端里根本没有种子站，这里也绝不能改官方地址
        if (activeSiteIsOfficial()) {
            return
        }
        let current = match (this.client) {
            case Some(box) => box.value.currentSiteUrl()
            case None => ""
        }
        if (current.isEmpty() || current == activeSite.value) {
            return
        }
        writeDebugLog("site refreshed -> ${current}")
        let healthy = normalizeSiteUrl(current)
        // 覆盖：原来选中的自定义站换成新域名；配置里没有这一条（旧配置/手动填的）就补一条
        var replaced = false
        for (index in 0..customSites.value.size) {
            if (customSites.value[index] == activeSite.value) {
                customSites.value[index] = healthy
                replaced = true
            }
        }
        if (!replaced) {
            customSites.value.add(healthy)
        }
        activeSite.value = healthy
        saveUserConfig()
        status.value = "站点已更新：${displaySiteUrl(healthy)}"
        networkMessage.value = "自定义站已换成新域名：${displaySiteUrl(healthy)}"
    }

    /** 「重新拉取站点」：走种子站换新地址，成功后覆盖自定义站点（仅自定义站可用）。 */
    public func refreshSiteNow(): Unit {
        match (siteRefreshBlockReason(activeSiteIsOfficial(), !effectiveSeedSite().isEmpty(),
            siteRefreshBusy.value)) {
            case Some(reason) =>
                showToastNow(reason, kind: ToastKind.Info)
                return
            case None => ()
        }
        // 重建一次：确保客户端里的种子站就是配置里的最新值（只是建对象，不发请求）
        rebuildClientForActiveSite()
        let box = match (this.client) {
            case Some(value) => value
            case None =>
                showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
                return
        }
        // `refreshSite` 是网络调用（要访问种子站，超时按秒算）：
        // 以前直接在 UI 线程上跑，实测把界面冻了 **13.9 秒**（一帧 ms=13871）。
        siteRefreshBusy.value = true
        showToastNow("正在向种子站请求新域名…", kind: ToastKind.Info)
        let before = box.value.currentSiteUrl()
        let _ = spawn {=>
            let refreshed = try {
                box.value.refreshSite(force: true)
            } catch (_: ZlibError) {
                false
            }
            postToUi({=> applySiteRefreshResult(box, before, refreshed) })
        }
    }

    /** 站点刷新结果回 UI 线程处理（后台网络完成后调用）。 */
    private func applySiteRefreshResult(box: ClientBox, before: String,
        refreshed: Bool): Unit {
        siteRefreshBusy.value = false
        if (!refreshed) {
            showToastNow("当前站和种子站都不可用，刷新失败", kind: ToastKind.Error)
            writeDebugLog("site refresh failed (busy cleared)")
            return
        }
        let moved = box.value.currentSiteUrl() != before
        adoptRefreshedSite()
        showToastNow("站点已更新：${displaySiteUrl(box.value.currentSiteUrl())}",
            kind: ToastKind.Success)
        writeDebugLog("site refresh ok: '${before}' -> '${box.value.currentSiteUrl()}' moved=${moved}")
        // 换到了不同的域名：按站点取的数据全部重拉
        if (moved) {
            reloadContentForSiteChange()
        }
    }

    /** 规范化用户输入的站点地址（规则见 `sites.cj` 的 `normalizeSiteUrl`）。 */
    private func normalizeSiteInput(raw: String): String {
        normalizeSiteUrl(raw)
    }

    /* -------------------------------------------------- 主题 */

    /**
     * 切换深浅色：用 chui 自带的圆形揭示过渡（`DesktopApp.transitionTheme`）。
     *
     * 它以**鼠标位置（= 刚点的主题按钮）**为圆心冻结新旧两帧，再沿圆形边界切换，
     * 两个方向故意不对称（视觉上都是"波纹从按钮走 / 往按钮收"）：
     * - **浅 → 深**：深色以按钮为圆心**向外扩散**（`reverse: false`，新主题从圆内长出）；
     * - **深 → 浅**：浅色从四周铺开、旧深色收成圆**向内收拢**到按钮（`reverse: true`）。
     */
    /** 构建期钩子：主题过渡期间让"新帧"用目标主题构建（否则构建期抓色仍是旧主题）。 */
    public func prepareThemeBuild(): Unit {
        if (themeSwitching) {
            setSelineTheme(if (themeTargetDark) { SelineTheme.dark() } else { SelineTheme.light() })
        }
    }

    public func toggleTheme(originX: Float32, originY: Float32): Unit {
        if (themeSwitching) {
            return
        }
        let nextDark = !darkMode.value
        themeTargetDark = nextDark
        themeSwitching = true
        // 注意：**不立刻**改 darkMode —— 点击这一帧要按旧主题构建，chui 才会冻出正确的"旧帧"
        let ms = themeTransitionMs()
        writeDebugLog("theme: transition -> dark=${nextDark} (${ms}ms)")
        match (app) {
            case Some(value) =>
                // 变深：新主题从按钮向外长；变浅：旧主题收成圆、往里收拢
                value.transitionTheme(selineChuiThemeFor(nextDark), durationMs: UInt64(ms),
                    reverse: !nextDark)
            case None =>
                setSelineTheme(if (nextDark) { SelineTheme.dark() } else { SelineTheme.light() })
                darkMode.value = nextDark
                themeSwitching = false
        }
        // chui 不会回调过渡结束：自己按 duration 收尾
        let _ = spawn {=>
            sleep((ms + 150) * Duration.millisecond)
            postToUi({=>
                darkMode.value = themeTargetDark
                themeSwitching = false
                saveUserConfig()
                writeDebugLog("theme: finalized dark=${darkMode.value}")
            })
        }
    }

    /** 验收用：从侧栏主题按钮位置触发一次切换。 */
    @When[debug]
    public func postThemeToggleForTest(): Unit {
        let appRef = match (app) {
            case Some(value) => value
            case None => return
        }
        let _ = appRef.postToUi({=> toggleTheme(0.0, 0.0)})
    }

    /** 验收用：造几个假账号，用来截图账号页/登录弹窗。 */
    @When[debug]
    public func forceFakeAccountsForShot(openDialog: Bool): Unit {
        accounts.value = ArrayList<AccountEntry>()
        accounts.value.add(AccountEntry("liluo@example.com", "liluo", "43928338",
            "fakekey1", "zh", true))
        accounts.value.add(AccountEntry("work@example.com", "工作账号", "51234001",
            "fakekey2", "zh", false))
        accounts.value.add(AccountEntry("", "", "33445566", "fakekey3", "en", false))
        if (openDialog) {
            loginDialogOpen.value = true
        }
        writeDebugLog("fake accounts for shot: ${accounts.value.size}")
    }

    /* -------------------------------------------------- Toast */

    /** 弹一条 toast（右下角），3.2 秒后自动消失；`kind` 决定图标与颜色。 */
    public func showToast(text: String, kind!: ToastKind = ToastKind.Info): Unit {
        if (text.isEmpty()) {
            return
        }
        toastSeq += 1
        let seq = toastSeq
        toastText.value = text
        toastKind.value = kind
        toastSpring.reset(0.0)
        writeDebugLog("toast: ${text}")
        let _ = spawn {=>
            sleep(3200 * Duration.millisecond)
            postToUi({=>
                if (seq == toastSeq) {
                    toastText.value = ""
                }
            })
        }
    }

    /**
     * 页面渲染时调用：错误文案变了才弹 toast（避免每帧重复弹）。
     *
     * 用 `spawn + postToUi` 延后到构建之外再写 State：构建期写 State 会触发重建。
     */
    public func toastIfChanged(text: String): Unit {
        if (text.isEmpty()) {
            lastToastedText = ""
            return
        }
        if (text == lastToastedText) {
            return
        }
        lastToastedText = text
        let copy = text
        let _ = spawn {=>
            postToUi({=> showToast(copy, kind: ToastKind.Error) })
        }
    }

    /**
     * 立即弹一条 toast，**不走文案去重**。
     *
     * `toastIfChanged` 是给"页面错误态"用的：同一句话只弹一次。
     * 用户主动点按钮（如未登录点下载）每次都应该有反馈，用这个。
     */
    public func showToastNow(text: String, kind!: ToastKind = ToastKind.Info): Unit {
        lastToastedText = text
        showToast(text, kind: kind)
    }

    /** 验收用：循环弹同一条 toast，保证截图时一定能拍到。 */
    @When[debug]
    public func startToastLoopForTest(text: String, kind!: ToastKind): Unit {
        let _ = spawn {=>
            while (true) {
                sleep(1200 * Duration.millisecond)
                postToUi({=> showToastNow(text, kind: kind) })
            }
        }
    }

    /* -------------------------------------------------- 收藏 */

    /** 收藏页构建期懒加载：登录后第一次进入才请求。 */
    public func ensureFavoritesLoaded(): Unit {
        if (probePinnedForTest) {
            return
        }
        if (!loggedIn.value) {
            return
        }
        // 出错后不再每帧自动重试（否则每帧都发一次请求）：交给「重试」按钮
        if (favoritesLoaded || favoritesLoading.value || !favoritesError.value.isEmpty()) {
            return
        }
        // 客户端还没建好（启动后几百毫秒内）：排队等就绪再拉，
        // 不要写成「客户端未就绪」错误 —— 那会把收藏页钉死在错误卡片上。
        if (client.isNone()) {
            if (!favoritesWaitingClient) {
                favoritesWaitingClient = true
                whenClientReady({=>
                    favoritesWaitingClient = false
                    ensureFavoritesLoaded()
                })
            }
            return
        }
        loadFavorites(reset: true)
    }

    /** 拉取收藏（`UserApi.saved`，分页）。 */
    public func loadFavorites(reset!: Bool = true): Unit {
        if (!loggedIn.value) {
            favoritesError.value = "登录后查看收藏"
            favoritesLoading.value = false
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            // 启动期客户端还没就绪：直接返回（ensureFavoritesLoaded 会在就绪后补拉），
            // 不写错误态，避免页面停在「客户端未就绪」上。
            case None => return
        }
        let target = if (reset) { 1 } else { favoritesNextPage.value }
        if (target <= 0) {
            return
        }
        favoritesGeneration += 1
        let generation = favoritesGeneration
        favoritesLoading.value = true
        if (reset) {
            favoritesError.value = ""
        }
        // 超时看门狗：站点"挂起"（连接不返回）时不能让收藏页永远停在骨架。
        // 实测站点偶尔这样：popular/profile 正常，收藏接口一直不返回。
        let _ = spawn {=>
            sleep(15000 * Duration.millisecond)
            postToUi({=>
                if (shouldFireListTimeout(generation, favoritesGeneration,
                    favoritesLoading.value)) {
                    favoritesLoading.value = false
                    favoritesError.value = "加载超时：站点 15 秒没有响应，点「重试」再试"
                    writeDebugLog("favorites timeout: gen=${generation}")
                }
            })
        }
        let _ = spawn {=>
            try {
                let page = UserApi.saved(clientBox.value, page: target, limit: 20)
                // 收藏接口的元素不带 `_isUserSavedBook`，但这个列表本身就是已收藏
                for (book in page.books) {
                    book.isUserSavedBook = Some(true)
                }
                let cells = cellsFromBooks(page.books, clientBox.value.currentSiteUrl())
                writeDebugLog("favorites loaded: page=${target} count=${cells.size} " +
                    "current=${page.pagination.current} total=${page.pagination.totalItems}")
                let totalItems = page.pagination.totalItems
                postToUi({=>
                    // 期间登出/换号/重载了：这批结果已过期
                    if (generation != favoritesGeneration) {
                        writeDebugLog("drop stale favorites: gen=${generation}")
                        return
                    }
                    favoritesTotal.value = totalItems
                    if (reset) {
                        favorites.value = cells
                enqueueBookWarmTexts(cells)
                    } else {
                        for (cell in cells) {
                            favorites.value.add(cell)
                        }
                    }
                    rebuildFavoritesSorted()
                    favoritesNextPage.value = if (page.pagination.hasMore()) {
                        page.pagination.nextPage()
                    } else {
                        0
                    }
                    favoritesLoaded = true
                    favoritesLoading.value = false
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    if (generation != favoritesGeneration) {
                        return
                    }
                    favoritesError.value = "收藏加载失败：${friendlyErrorMessage(failure)}"
                    favoritesLoading.value = false
                })
            }
        }
    }

    /* -------------------------------------------------- 下载菜单 */

    /** 打开/关闭下载版本菜单；打开时把当前按钮位置锁成菜单锚点。 */
    public func toggleDownloadMenu(): Unit {
        if (downloadMenuOpen.value) {
            downloadMenuOpen.value = false
            return
        }
        openDownloadMenu()
    }

    /**
     * 点「下载」按钮：未登录时直接提示（详情页不再常驻「下载需要先登录」文案），
     * 已登录才展开下载菜单。
     */
    public func toggleDownloadMenuOrPrompt(): Unit {
        if (!loggedIn.value) {
            showToastNow("下载需要登录：请先在「账号」页登录")
            return
        }
        if (detailLoading.value) {
            showToastNow("正在获取中，请稍后")
            return
        }
        toggleDownloadMenu()
    }

    /** 用按钮当前矩形打开下载菜单（锚点只在打开瞬间取一次）。 */
    public func openDownloadMenu(): Unit {
        // 详情还在加载：格式列表和下载链接都还没拿到，弹菜单只会给一个不可用的
        // 「默认下载链接（原书）」，所以这里先提示「正在获取中」。
        if (detailLoading.value) {
            showToastNow("正在获取中，请稍后")
            return
        }
        menuAnchorX = downloadAnchor.x
        menuAnchorY = downloadAnchor.y + downloadAnchor.h + 6.0
        downloadMenuScroll.value = 0.0
        downloadMenuSpring.reset(0.0)
        downloadMenuClosing.value = false
        downloadMenuOpen.value = true
    }

    /** 验收用：延迟 delayMs 后打开下载菜单（等按钮完成 layout）。 */
    @When[debug]
    public func scheduleOpenDownloadMenuForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=> openDownloadMenu() })
        }
    }

    /** 菜单锚点（打开时锁定）。 */
    /**
     * 菜单左上角 X。
     *
     * 优先用按钮**当前**矩形（每帧 layout 上报）：锚点锁死在打开瞬间时，
     * 只要那一帧按钮还没完成布局（宽高为 0）或窗口刚变过尺寸，菜单就会飘到别处。
     * 按钮在固定工具栏里，位置本来就稳定，用实时值更安全。
     */
    public func downloadMenuX(): Float32 {
        if (downloadAnchor.w > 0.0) {
            downloadAnchor.x
        } else {
            menuAnchorX
        }
    }

    public func downloadMenuY(): Float32 {
        if (downloadAnchor.w > 0.0) {
            downloadAnchor.y + downloadAnchor.h + 6.0
        } else {
            menuAnchorY
        }
    }

    /** 关闭下载菜单：先播收起动画，动画结束再卸载。 */
    public func closeDownloadMenu(): Unit {
        if (!downloadMenuOpen.value || downloadMenuClosing.value) {
            return
        }
        downloadMenuClosing.value = true
        let _ = spawn {=>
            sleep(140 * Duration.millisecond)
            postToUi({=>
                downloadMenuOpen.value = false
                downloadMenuClosing.value = false
            })
        }
    }

    /** 这本书已经下载完成的记录（详情页显示「已下载」/ 打开文件用；重新下载过取最新一条）。 */
    public func completedDownloadForBook(bookId: Int64): ?DownloadItem {
        if (bookId <= 0) {
            return Option<DownloadItem>.None
        }
        var found: ?DownloadItem = Option<DownloadItem>.None
        for (item in downloadItems.value) {
            if (item.bookId == bookId && item.status == DL_COMPLETED) {
                found = Some(item)
            }
        }
        found
    }

    /**
     * 详情页下载按钮的文字。
     *
     * 之前只有「下载 / 下载中…」两种：已经下过的书再点还是「下载」，
     * 用户不知道其实已经有了（还要再花一次下载配额）。
     */
    public func detailDownloadStateLabel(): String {
        // 正在下（可能是重新下载）：优先显示下载中
        if (downloading.value) {
            return "下载中…"
        }
        match (completedDownloadForBook(detailId.value)) {
            case Some(_) => "已下载"
            case None => "下载"
        }
    }

    /** 详情页菜单「打开已下载文件」：只对下载过的书可用。 */
    public func openDownloadedForDetail(): Unit {
        match (completedDownloadForBook(detailId.value)) {
            case Some(item) => openDownloadedFile(item.taskId)
            case None => showToastNow("这本书还没有下载完成")
        }
    }

    /**
     * 下载菜单的条目：第一项是「默认下载链接（原书）」，
     * 之后是服务端给的可选格式（每项都有自己的 id/hash）。
     */
    public func downloadMenuItems(): Array<SelineMenuItem> {
        let items = ArrayList<SelineMenuItem>()
        // 已经下过的书：第一项直接是「打开已下载文件」，省得再去下载页翻
        if (completedDownloadForBook(detailId.value).isSome()) {
            items.add(SelineMenuItem("打开已下载文件", {=> openDownloadedForDetail()},
                glyph: "doc"))
        }
        let defaultLabel = if (detailMeta.value.isEmpty()) {
            "默认下载链接（原书）"
        } else {
            "${detailMeta.value}（原书）"
        }
        items.add(SelineMenuItem(defaultLabel, {=> selectDownloadFormat(0)},
            glyph: "download"))
        var index: Int64 = 0
        for (format in detailFormats.value) {
            let position = index + 1
            let label = if (format.sizeText().isEmpty()) {
                format.extension
            } else {
                "${format.extension} · ${format.sizeText()}"
            }
            items.add(SelineMenuItem(label, {=> selectDownloadFormat(position)},
                glyph: "download"))
            index += 1
        }
        // 菜单只保留下载格式：网页打开/复制链接这种通用操作不放这里，
        // 格式一多菜单会顶到窗口外面，用户根本点不到。
        // 发送到 Kindle：只有绑定过 Kindle 邮箱才出现（手机顶栏也放不下，统一放菜单）
        if (canSendToKindle()) {
            items.add(SelineMenuItem("发送到 Kindle", {=> sendCurrentBookToKindle()},
                glyph: "doc", enabled: !sendToKindleBusy.value))
        }
        items.toArray()
    }

    /** 选中某个版本并立即下载（0 = 原书）。 */
    public func selectDownloadFormat(index: Int64): Unit {
        detailFormatIndex.value = index
        downloadMenuOpen.value = false
        downloadMenuClosing.value = false
        downloadBook()
    }

    /* -------------------------------------------------- 评论 */

    /** 加载评论；`reset=true` 从 offset 0 开始，否则续接。 */
    public func loadComments(reset: Bool): Unit {
        let bookId = detailId.value
        if (bookId <= 0) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                // 和「相关书籍」保持一致：没客户端 ≠ 这本书没有评论。
                // 之前直接 return，UI 会显示"还没有评论"（假信息），用户以为评论被清了。
                commentsError.value = "站点未连接，请检查网络后重试"
                commentsLoading.value = false
                return
        }
        let offset = if (reset) { 0 } else { comments.value.size }
        let generation = detailGeneration
        commentsLoading.value = true
        commentsError.value = ""
        startSectionWatchdog("comments", generation)
        let _ = spawn {=>
            let payload = CommentsPayload.load(clientBox.value, bookId, offset)
            postToUi({=> applyComments(payload, reset, generation) })
        }
    }

    /** 评论加载失败后的「重试」：清掉错误，重新拉第一页。 */
    public func retryComments(): Unit {
        if (detailId.value <= 0) {
            return
        }
        commentsError.value = ""
        comments.value = ArrayList<CommentCell>()
        commentsVisible.value = 0
        commentsNextOffset.value = 0
        commentsDisabled.value = false
        loadComments(true)
    }

    /** 相关书籍加载失败后的「重试」。 */
    public func retryRelated(): Unit {
        if (detailId.value <= 0) {
            return
        }
        detailRelatedError.value = ""
        detailRelated.value = ArrayList<BookCell>()
        loadRelated()
    }

    private func applyComments(payload: CommentsPayload, reset: Bool, generation: Int64): Unit {
        // 期间换了书：这批评论属于上一本，丢掉
        if (generation != detailGeneration) {
            writeDebugLog("drop stale comments: gen=${generation} current=${detailGeneration}")
            return
        }
        commentsLoading.value = false
        if (!payload.error.isEmpty()) {
            commentsError.value = "加载评论失败：${payload.error}"
            return
        }
        // 看门狗可能已经报过"超时"：结果晚到时把那条错误清掉
        commentsError.value = ""
        if (reset) {
            comments.value = payload.cells
            commentsVisible.value = 20
            commentsLoaded = true
            commentIndex.clear()
        } else {
            for (cell in payload.cells) {
                comments.value.add(cell)
            }
        }
        // 跨页解析「回复」的原评论：父评论可能在更早的分页里
        for (cell in payload.cells) {
            commentIndex[cell.id] = cell
        }
        for (cell in comments.value) {
            if (!cell.isReply || !cell.parentText.isEmpty() || cell.parentId == 0) {
                continue
            }
            match (commentIndex.get(cell.parentId)) {
                case Some(parent) =>
                    cell.parentAuthor = parent.author
                    cell.parentText = parent.text
                case None => ()
            }
        }
        commentsDisabled.value = payload.disabled
        commentsNextOffset.value = payload.nextOffset
    }

    /** 评论区哨兵可见时调用：第一次才真正请求（懒加载）。 */
    public func ensureCommentsLoaded(): Unit {
        if (probePinnedForTest) {
            return
        }
        if (commentsLoaded || commentsLoading.value || !commentsError.value.isEmpty()) {
            return
        }
        if (detailId.value <= 0) {
            return
        }
        loadComments(true)
    }

    /** 「显示更多」：先揭示已加载的评论，再按需拉下一段。 */
    public func showMoreComments(): Unit {
        let loaded = Int64(comments.value.size)
        if (commentsVisible.value < loaded) {
            let next = commentsVisible.value + 20
            commentsVisible.value = if (next > loaded) { loaded } else { next }
            return
        }
        loadMoreComments()
    }

    /** 「加载更多评论」。 */
    public func loadMoreComments(): Unit {
        if (commentsNextOffset.value <= 0 || commentsLoading.value) {
            return
        }
        loadComments(false)
    }

    /* -------------------------------------------------- 下载 */

    /** 当前详情页选中的下载版本。 */
    private func chosenTarget(): DownloadTarget {
        let index = detailFormatIndex.value
        let formats = detailFormats.value
        if (index > 0 && index <= Int64(formats.size)) {
            let format = formats[index - 1]
            return DownloadTarget(format.id, format.hash)
        }
        DownloadTarget(detailId.value, detailHash.value)
    }

    /** 验收用：延迟后点一次「下载」按钮（未登录走提示，已登录开菜单）。 */
    @When[debug]
    public func scheduleClickDownloadForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=> toggleDownloadMenuOrPrompt() })
        }
    }

    /** 验收用：延迟后调用 downloadBook（验证「正在获取中，请稍后」提示）。 */
    @When[debug]
    public func scheduleDownloadBookForTest(delayMs: Int64): Unit {
        let _ = spawn {=>
            sleep(delayMs * Duration.millisecond)
            postToUi({=> downloadBook() })
        }
    }

    /** 验收/脚本用：直接按 id + hash 下载（会走与详情页按钮完全相同的路径）。 */
    public func downloadById(id: Int64, hash: String): Unit {
        match (this.client) {
            case None =>
                pendingDownloadId = id
                pendingDownloadHash = hash
                writeDebugLog("download queued until client ready: id=${id}")
                return
            case Some(_) => ()
        }
        detailId.value = id
        detailHash.value = hash
        detailFormatIndex.value = 0
        downloadBook()
    }

    /** 验收用：登录成功后自动下载指定书。 */
    @When[debug]
    public func setAutoDownload(id: Int64, hash: String): Unit {
        autoDownloadTarget = "${id}|${hash}"
    }

    /** 下载当前详情页选中的版本（走 selineDownload：Range/线程数由引擎探测决定）。 */
    public func downloadBook(): Unit {
        if (!loggedIn.value) {
            // 用户主动点击：每次都弹（不能走 toastIfChanged 的去重，否则第二次点击没反馈）
            showToastNow("下载需要登录：请先在「账号」页登录")
            return
        }
        if (detailId.value <= 0 || detailHash.value.isEmpty() || detailLoading.value) {
            // 详情还没回来：下载链接还在路上
            showToastNow("正在获取中，请稍后")
            return
        }
        // 链接由后台线程换（BookApi.file），先给即时反馈
        showToastNow("正在获取中，请稍后")
        let target = chosenTarget()
        let title = if (detailTitle.value.isEmpty()) {
            "书籍 ${target.id}"
        } else {
            detailTitle.value
        }
        let taskId = startDownload(target.id, target.hash, title, cover: detailCover.value)
        showToastNow("已加入下载队列（${taskId}）", kind: ToastKind.Success)
        detailError.value = ""
    }

    /**
     * 验收用：从**任意 URL** 走完整的应用层下载路径（新建任务 → 引擎 → 回调 → Toast）。
     *
     * 用本地 Range 服务器时完全不碰 Z-Library：不换下载链接、不消耗每日配额，
     * 却能验证「下载页进度显示 / 完成落盘 / 停止保留分片 / 再下续传」这些应用层接线。
     */
    @When[debug]
    public func startDownloadFromUrlForTest(url: String, fileName: String): String {
        downloadSeq += 1
        let taskId = "9900-${downloadSeq}"
        // 用文件名当标题：并行下载时截图里能分清哪一行是哪个任务
        let item = DownloadItem(taskId, fileName, bookId: 9900, hash: "testhash")
        item.fileName = fileName
        downloadItems.value.add(item)
        downloadsTick.value += 1
        let dirValue = downloadDir.value
        let savePath = Path(dirValue).join(fileName).toString()
        let startedAt = MonoTime.now()
        writeDebugLog("test download: task=${taskId} url=${url} -> ${savePath}")
        downloadLogAppend("test-start task=${taskId} url=${url} file=\"${fileName}\"")
        let _ = spawn {=>
            try {
                Directory.create(Path(dirValue), recursive: true)
            } catch (_: Exception) {
                ()
            }
            runEngineTask(taskId, item, url, fileName, savePath, startedAt)
        }
        taskId
    }

    /**
     * 配下载引擎 + 接线回调 + 跑任务（抽出来供验收复用）。
     *
     * 为什么要抽：`startDownloadFromUrlForTest` 要用**本地 Range 服务器**的 URL
     * 走完全一样的应用层路径（进度/完成/失败/停止回调、downloads.json、Toast），
     * 这样"下载 UI 接线"就能在**不向站点换链接、不消耗每日配额**的前提下端到端验证。
     */
    private func runEngineTask(taskId: String, item: DownloadItem, link: String,
        fileName: String, savePath: String, startedAt: MonoTime): Unit {
        // 交给 2.0 引擎自动决定：HEAD + 1 字节 Range 探测，服务器支持就分片
        // 多线程，不支持/回 416 就自动退化成单连接。
        //
        // 真正要调大的是**读超时**：书店 CDN 很慢（2.7MB 实测要 100~220 秒），
        // 默认值会在正文中途断掉（`Read body timeout and the connection is closed`）。
        // 2.0 的超时是**请求级**的，设 10 分钟只影响本任务的请求。
        let config = DownloadConfig()
            .setUrl(link)
            .setSavePath(savePath)
            .setThreadCount(0)
            .setEnableRange(true)
            .setProbeBeforeDownload(true)
            .setMaxRetries(6)
            .setReadTimeout(Duration.minute * 10)
            .setWriteTimeout(Duration.minute * 2)
            .setFileExistsAction(FileExistsAction.Rename)
        downloadLogAppend("link task=${taskId} file=\"${fileName}\" host=${urlHost(link)} " +
            "threads=auto range=auto retries=6 readTimeout=10m")
        let task = DownloadTask(config)
        // 每 10% 记一行进度：既能看出"卡在哪个百分比"，也不至于刷爆日志。
        let lastDecile = Array<Int64>(1, repeat: -1)
        task.setProgressCallback({progress =>
            let decile = if (progress.totalBytes > 0) {
                progress.downloadedBytes * 10 / progress.totalBytes
            } else {
                -1
            }
            if (decile > lastDecile[0]) {
                lastDecile[0] = decile
                downloadLogAppend("progress task=${taskId} ${logBytes(progress.downloadedBytes)}/" +
                    "${logBytes(progress.totalBytes)} (${decile * 10}%) ${progress.formattedSpeed} threads=${progress.threads}")
            }
            postToUi({=>
                item.downloadedBytes = progress.downloadedBytes
                item.totalBytes = progress.totalBytes
                item.speedText = progress.formattedSpeed
                item.speedBytes = progress.speed
                item.fileName = fileName
                item.savePath = savePath
                if (item.status != DL_STOPPED) {
                    item.status = DL_RUNNING
                }
                downloadsTick.value += 1
            })
        })
        task.setCompleteCallback({=>
            postToUi({=>
                item.downloadedBytes = item.totalBytes
                item.speedText = ""
                item.speedBytes = 0
                item.status = DL_COMPLETED
                downloadsTick.value += 1
                // 服务端下载记录多了一条、今日配额也用掉一次：
                // 都先本地同步，用户切到账号页时数字是对的
                markServerDownloadsStale()
                noteDownloadUsedQuota()
                let elapsedMs = Int64((MonoTime.now() - startedAt).toMilliseconds())
                let avg = if (elapsedMs > 0) {
                    item.totalBytes * 1000 / elapsedMs
                } else {
                    0
                }
                downloadLogAppend("done task=${taskId} ${logBytes(item.totalBytes)} " +
                    "elapsed=${elapsedMs / 1000}.${elapsedMs % 1000 / 100}s avg=${logBytes(avg)}/s")
                writeDebugLog("download complete: ${taskId} ${fileName}")
                // 完成时 .tmp 续存点已被引擎删掉：设置页的"未完成下载"数字要跟着变
                invalidatePartialDownloadScan()
                // 任务已结束：对象没必要再留着（否则 downloadTasks 只增不减）
                forgetDownloadTask(taskId)
                showToast("《${item.title}》下载完成", kind: ToastKind.Success)
                persistDownloadHistory()
            })
        })
        task.setErrorCallback({failure =>
            let elapsedMs = Int64((MonoTime.now() - startedAt).toMilliseconds())
            downloadLogAppend("FAIL task=${taskId} err=${failure.message} " +
                "downloaded=${logBytes(item.downloadedBytes)}/${logBytes(item.totalBytes)} " +
                "elapsed=${elapsedMs / 1000}s")
            postToUi({=>
                item.speedText = ""
                item.speedBytes = 0
                item.status = DL_FAILED
                // 引擎消息可能是 "下载失败: HTTP 522（不可重试）：<html>..."，
                // 完整内容在下载日志里；行里只放一行短提示
                item.error = shortDownloadError(failure.message)
                downloadsTick.value += 1
                writeDebugLog("download failed: ${taskId} ${failure.message}")
                // 失败可能留下 .tmp 续存点
                invalidatePartialDownloadScan()
                forgetDownloadTask(taskId)
                showToast("《${item.title}》下载失败：${shortDownloadError(failure.message)}",
                    kind: ToastKind.Error)
                persistDownloadHistory()
            })
        })
        task.setRetryCallback({attempt, total =>
            downloadLogAppend("retry task=${taskId} attempt=${attempt}/${total}")
        })
        task.setCancelCallback({=>
            postToUi({=>
                item.speedText = ""
                item.speedBytes = 0
                if (item.status != DL_COMPLETED) {
                    item.status = DL_STOPPED
                }
                downloadsTick.value += 1
                // 停止会保留 .tmp 续存点：设置页"未完成下载"要重新数
                invalidatePartialDownloadScan()
                forgetDownloadTask(taskId)
                persistDownloadHistory()
            })
        })
        synchronized(downloadTaskLock) {
            downloadTasks[taskId] = task
        }
        postToUi({=>
            item.fileName = fileName
            item.savePath = savePath
            item.status = DL_RUNNING
            downloadsTick.value += 1
        })
        task.start()
        task.await()
    }

    /**
     * 新建一个下载任务并立即开始。
     *
     * 阻塞的「换下载链接 + 下载」都在后台线程；进度通过 `postToUi` 写回。
     * 返回 taskId（下载页用它停止任务）。
     */
    public func startDownload(bookId: Int64, hash: String, title: String,
        cover!: String = ""): String {
        downloadSeq += 1
        let taskId = "${bookId}-${downloadSeq}"
        let item = DownloadItem(taskId, title, cover: cover, bookId: bookId, hash: hash)
        downloadItems.value.add(item)
        // 内存列表也套上限（只有落盘截断的话，会话内连下几百本会一直涨）
        downloadItems.value = trimDownloadItems(downloadItems.value)
        downloadsTick.value += 1
        writeDebugLog("download start: ${taskId} ${title}")
        ensureDownloadLog()
        let startedAt = MonoTime.now()
        downloadLogAppend("start task=${taskId} book=${bookId} title=\"${title}\"")
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                item.status = DL_FAILED
                item.error = "站点未连接，请检查网络后重试"
                downloadsTick.value += 1
                downloadLogAppend("FAIL task=${taskId} 客户端未就绪（未登录/站点未连上）")
                return taskId
        }
        let dirValue = downloadDir.value
        let _ = spawn {=>
            try {
                let info = BookApi.file(clientBox.value, bookId, hash)
                if (!info.available()) {
                    postToUi({=>
                        item.status = DL_FAILED
                        item.error = "服务端没有提供可下载链接（可能没有权限）"
                        downloadsTick.value += 1
                        persistDownloadHistory()
                    })
                    return
                }
                let fileName = info.fileName()
                try {
                    Directory.create(Path(dirValue), recursive: true)
                } catch (_: Exception) {
                    ()
                }
                let savePath = Path(dirValue).join(fileName).toString()
                runEngineTask(taskId, item, info.downloadLink, fileName, savePath, startedAt)
            } catch (failure: ZlibError) {
                downloadLogAppend("FAIL task=${taskId} 取下载链接失败: ${failure.detail}")
                let failureText = friendlyErrorMessage(failure)
                postToUi({=>
                    item.status = DL_FAILED
                    // 行里显示的必须是"人话"：failure.detail 是给日志的开发者文本
                    //（例如 "ZlibClient 已关闭"），toast 用 friendly 文案、行里却是原始文本，前后不一致
                    item.error = failureText
                    downloadsTick.value += 1
                    showToast("《${title}》下载失败：${failureText}", kind: ToastKind.Error)
                    persistDownloadHistory()
                })
            } catch (failure: Exception) {
                downloadLogAppend("FAIL task=${taskId} 异常: ${failure.message}")
                let failureText = shortDownloadError(failure.message)
                postToUi({=>
                    item.status = DL_FAILED
                    item.error = shortDownloadError(failure.message)
                    downloadsTick.value += 1
                    showToast("《${title}》下载失败：${failureText}", kind: ToastKind.Error)
                    persistDownloadHistory()
                })
            }
        }
        taskId
    }

    /**
     * 把任务对象从 `downloadTasks` 里摘掉。
     *
     * 这个 map 原来**只增不减**：每个 `DownloadTask` 持有 HttpPool、配置、以及一串
     * 捕获了 AppState/DownloadItem 的回调闭包；下完 100 本书就是 100 个永不释放的
     * 对象常驻（还牵着连接池）。终态（完成/失败/停止）之后它再没有任何用处。
     */
    private func forgetDownloadTask(taskId: String): Unit {
        synchronized(downloadTaskLock) {
            let _ = downloadTasks.remove(taskId)
        }
    }

    /** 当前还活着的任务对象数（诊断/测试用：正常应该在结束时回到 0）。 */
    public func activeDownloadTaskCount(): Int64 {
        synchronized(downloadTaskLock) {
            Int64(downloadTasks.size)
        }
    }

    /** 停止下载（新引擎会保留 .tmp/ 续存点，再次下载从断点继续）。 */
    public func stopDownload(taskId: String): Unit {
        let task = synchronized(downloadTaskLock) {
            match (downloadTasks.get(taskId)) {
                case Some(value) => Some(value)
                case None => Option<DownloadTask>.None
            }
        }
        match (task) {
            case Some(value) =>
                try {
                    value.cancel()
                    writeDebugLog("download cancel: ${taskId}")
                } catch (_: Exception) {
                    ()
                }
                forgetDownloadTask(taskId)
            case None => writeDebugLog("download cancel: task not found ${taskId}")
        }
    }

    /* -------------------------------------------------- 下载历史与文件操作 */

    /** 下载文件的路径：优先用实际落盘路径，否则用「下载目录 + 文件名」拼。 */
    public func downloadPathOf(item: DownloadItem): String {
        if (!item.savePath.isEmpty()) {
            return item.savePath
        }
        if (item.fileName.isEmpty()) {
            return ""
        }
        Path(downloadDir.value).join(item.fileName).toString()
    }

    /** 按 taskId 找下载项。 */
    public func downloadTaskById(taskId: String): ?DownloadItem {
        for (item in downloadItems.value) {
            if (item.taskId == taskId) {
                return Some(item)
            }
        }
        Option<DownloadItem>.None
    }

    /** 打开已下载的文件（交给系统默认程序）。 */
    public func openDownloadedFile(taskId: String): Unit {
        match (downloadTaskById(taskId)) {
            case Some(item) =>
                let path = downloadPathOf(item)
                if (path.isEmpty() || !exists(Path(path))) {
                    showToastNow("文件不存在，可能已被移动或删除")
                    return
                }
                selineOpenFile(path)
            case None => showToastNow("找不到这条下载记录")
        }
    }

    /** 在资源管理器里定位已下载的文件。 */
    public func revealDownloadedFile(taskId: String): Unit {
        match (downloadTaskById(taskId)) {
            case Some(item) =>
                let path = downloadPathOf(item)
                if (path.isEmpty() || !exists(Path(path))) {
                    showToastNow("文件不存在，可能已被移动或删除")
                    return
                }
                selineRevealInFolder(path)
            case None => showToastNow("找不到这条下载记录")
        }
    }

    /** 重新下载（失败/已停止/已完成都行；停止过的会用 .tmp 续存点断点续传）。 */
    public func retryDownload(taskId: String): Unit {
        let target = match (downloadTaskById(taskId)) {
            case Some(item) => item
            case None =>
                showToastNow("找不到这条下载记录")
                return
        }
        if (target.active()) {
            return
        }
        removeDownloadItem(taskId)
        let newTaskId = startDownload(target.bookId, target.hash, target.title, cover: target.cover)
        showToastNow("已重新加入下载队列（${newTaskId}）", kind: ToastKind.Success)
    }

    /** 失败/停止的任务数量（下载页「重试失败」按钮的计数）。 */
    public func failedDownloadCount(): Int64 {
        var count: Int64 = 0
        for (item in downloadItems.value) {
            if (!item.active() && (item.status == DL_FAILED || item.status == DL_STOPPED)) {
                count += 1
            }
        }
        count
    }

    /**
     * 一键重试所有失败/停止的任务。
     *
     * 先收集 taskId 再逐个重试：retryDownload 会把旧记录移除、插入新记录，
     * 边遍历边改会漏项。
     */
    public func retryAllFailedDownloads(): Unit {
        let taskIds = ArrayList<String>()
        for (item in downloadItems.value) {
            if (!item.active() && (item.status == DL_FAILED || item.status == DL_STOPPED)) {
                taskIds.add(item.taskId)
            }
        }
        if (taskIds.isEmpty()) {
            showToastNow("没有需要重试的任务", kind: ToastKind.Info)
            return
        }
        var retried: Int64 = 0
        for (taskId in taskIds) {
            if (downloadTaskById(taskId).isSome()) {
                retryDownload(taskId)
                retried += 1
            }
        }
        showToastNow("已重新排队 ${retried} 个任务", kind: ToastKind.Success)
        writeDebugLog("downloads: retry all failed -> ${retried}")
    }

    /** 清空已结束的记录（进行中的保留）。 */
    /**
     * 扫描下载目录，把「目录里存在但列表里没有」的电子书登记进下载列表。
     *
     * 之前下载记录只覆盖本应用发起的下载：downloads.json 被删、换机器、
     * 或者文件是别的程序下到同一个目录时，下载页就是空的（用户以为丢了）。
     */
    public func scanDownloadDirForLocalFiles(): Unit {
        if (downloadScanBusy.value) {
            return
        }
        let dir = downloadDir.value
        if (dir.isEmpty()) {
            showToastNow("还没设置下载目录", kind: ToastKind.Error)
            return
        }
        let known = ArrayList<String>()
        for (item in downloadItems.value) {
            if (!item.savePath.isEmpty()) {
                known.add(item.savePath)
            }
        }
        // 目录枚举要读几千个文件的大小，放 UI 线程会卡一下
        // （实测 3000 个文件同步扫 → 一帧 225ms）；这里丢后台线程，结果回 UI 再合并。
        downloadScanBusy.value = true
        showToastNow("正在扫描下载目录…", kind: ToastKind.Info)
        let _ = spawn {=>
            let found = localDownloadItemsFromDir(dir, known)
            postToUi({=> applyDownloadScanResult(found, dir) })
        }
    }

    /** 扫描结果回 UI 线程后合并（抽成方法便于单测）。 */
    public func applyDownloadScanResult(found: ArrayList<DownloadItem>, dir: String): Unit {
        downloadScanBusy.value = false
        if (found.isEmpty()) {
            showToastNow("下载目录里没有未登记的书", kind: ToastKind.Info)
            return
        }
        for (item in found) {
            downloadItems.value.add(item)
        }
        downloadItems.value = trimDownloadItems(downloadItems.value)
        downloadsTick.value += 1
        persistDownloadHistory()
        let capped = found.size > DOWNLOAD_HISTORY_CAP
        let hint = if (capped) {
            "（历史只保留最近 ${DOWNLOAD_HISTORY_CAP} 条）"
        } else {
            ""
        }
        showToastNow("已登记 ${found.size} 个下载文件${hint}", kind: ToastKind.Success)
        writeDebugLog("scan download dir: imported ${found.size} files from ${dir}")
    }

    /** 点「清空记录」：先确认（只清列表记录、不动磁盘文件，要说清楚）。 */
    public func askClearFinishedDownloads(): Unit {
        if (!hasFinishedDownloads()) {
            return
        }
        clearRecordsConfirmOpen.value = true
    }

    public func cancelClearFinishedDownloads(): Unit {
        clearRecordsConfirmOpen.value = false
    }

    /** 确认清空：清掉已结束的记录，并提示文件保留。 */
    public func confirmClearFinishedDownloads(): Unit {
        clearRecordsConfirmOpen.value = false
        var removed: Int64 = 0
        for (item in downloadItems.value) {
            if (!item.active()) {
                removed += 1
            }
        }
        clearFinishedDownloads()
        showToastNow("已清除 ${removed} 条记录；文件仍保留在下载目录",
            kind: ToastKind.Info)
        writeDebugLog("download records cleared: ${removed} (files kept)")
    }

    public func clearFinishedDownloads(): Unit {
        let kept = ArrayList<DownloadItem>()
        for (item in downloadItems.value) {
            if (item.active()) {
                kept.add(item)
            }
        }
        downloadItems.value = kept
        downloadsTick.value += 1
        persistDownloadHistory()
    }

    /** 是否有可清空的已结束记录。 */
    public func hasFinishedDownloads(): Bool {
        for (item in downloadItems.value) {
            if (!item.active()) {
                return true
            }
        }
        false
    }

    /** 从列表里删掉一条（按 taskId）。 */
    /** 删除一条下载记录（同时摘掉它的任务对象）。 */
    public func removeDownloadItem(taskId: String): Unit {
        forgetDownloadTask(taskId)
        let kept = ArrayList<DownloadItem>()
        for (item in downloadItems.value) {
            if (item.taskId != taskId) {
                kept.add(item)
            }
        }
        downloadItems.value = kept
        downloadsTick.value += 1
    }

    /**
     * 把已结束的任务写盘（进行中的不落盘：重启后连接已断，恢复没有意义）。
     *
     * 倒序遍历：列表是插入顺序（旧的在前），落盘要最近的在前，下次启动列表顺序才自然。
     */
    private func persistDownloadHistory(): Unit {
        if (!persistenceEnabled) {
            return
        }
        // 验收探针不是用户正常使用：别把种子/扫描测试数据写进用户 downloads.json
        if (shouldSkipConfigWrite(probeRunActive, probeConfigWritesAllowed)) {
            writeDebugLog("downloads.json write skipped: probe run")
            return
        }
        let file = DownloadsFile()
        var count: Int64 = 0
        var index = downloadItems.value.size - 1
        while (index >= 0 && count < DOWNLOAD_HISTORY_CAP) {
            let item = downloadItems.value[index]
            if (!item.active()) {
                let record = DownloadRecord()
                record.taskId = item.taskId
                record.bookId = item.bookId
                record.hash = item.hash
                record.title = item.title
                record.cover = item.cover
                record.fileName = item.fileName
                record.savePath = downloadPathOf(item)
                record.status = item.status
                record.totalBytes = item.totalBytes
                record.downloadedBytes = item.downloadedBytes
                file.records.add(record)
                count += 1
            }
            index -= 1
        }
        writeDownloadsFile(downloadsJsonPath(), file)
    }

    /** 启动时读回下载历史；上次"进行中"的记录收敛成「已停止」。 */
    private func loadDownloadHistory(): Unit {
        if (downloadHistoryLoaded) {
            return
        }
        downloadHistoryLoaded = true
        let file = readDownloadsFile(downloadsJsonPath())
        if (file.records.isEmpty()) {
            return
        }
        let restored = ArrayList<DownloadItem>()
        for (record in file.records) {
            let item = DownloadItem(record.taskId, record.title, cover: record.cover,
                bookId: record.bookId, hash: record.hash)
            item.fileName = record.fileName
            item.savePath = record.savePath
            item.totalBytes = record.totalBytes
            item.downloadedBytes = record.downloadedBytes
            item.status = sanitizeLoadedDownloadStatus(record.status)
            if (item.status == DL_FAILED) {
                item.error = "上次下载失败"
            }
            restored.add(item)
        }
        downloadItems.value = restored
        // 载入的 taskId 形如 "<bookId>-<seq>"：把序号抬到它们之上，避免新任务撞 id
        downloadSeq = Int64(restored.size) + 1000
        downloadsTick.value += 1
        writeDebugLog("download history loaded: ${restored.size}")
    }

    /* -------------------------------------------------- 搜索历史 */

    /** 记一次搜索关键词（去重、最多 10 条、写盘）。 */
    public func rememberSearchKeyword(keyword: String): Unit {
        searchHistory.value = pushSearchHistory(searchHistory.value, keyword, cap: SEARCH_HISTORY_CAP)
        saveUserConfig()
    }

    /** 搜索历史面板的键盘选中项（-1 = 未选中；↑/↓ 才进入）。 */
    public let searchHistoryIndex = State<Int64>(-1)

    /**
     * 键盘上下移动搜索历史选中项（带首尾环绕）。
     *
     * 面板只支持鼠标的话，习惯键盘的用户每次都要去摸鼠标；↑/↓ + Enter 是列表的通用操作。
     */
    public func moveSearchHistorySelection(delta: Int64): Unit {
        let size = Int64(searchHistory.value.size)
        if (size <= 0) {
            searchHistoryIndex.value = -1
            return
        }
        var next = searchHistoryIndex.value + delta
        if (searchHistoryIndex.value < 0) {
            next = if (delta >= 0) { 0 } else { size - 1 }
        }
        if (next < 0) {
            next = size - 1
        } else if (next >= size) {
            next = 0
        }
        searchHistoryIndex.value = next
    }

    /** 删除当前键盘选中的历史项（面板里按 Delete；删完选中项夹回有效范围）。 */
    public func removeSelectedSearchHistory(): Bool {
        let index = searchHistoryIndex.value
        let size = Int64(searchHistory.value.size)
        if (index < 0 || index >= size) {
            return false
        }
        let keyword = searchHistory.value[index]
        removeSearchKeyword(keyword)
        // removeSearchKeyword 已经夹过；面板仍然打开（和点 ✕ 删除一致，可连续删）
        true
    }

    /** Home/End：跳到历史列表第一项/最后一项。 */
    public func jumpSearchHistorySelection(toLast: Bool): Unit {
        let size = Int64(searchHistory.value.size)
        if (size <= 0) {
            searchHistoryIndex.value = -1
            return
        }
        searchHistoryIndex.value = if (toLast) { size - 1 } else { 0 }
    }

    /** 回车：把当前选中的历史关键词填进搜索并发起搜索（未选中返回 false）。 */
    public func activateSearchHistorySelection(): Bool {
        let index = searchHistoryIndex.value
        let size = Int64(searchHistory.value.size)
        if (index < 0 || index >= size) {
            return false
        }
        selectSearchKeyword(searchHistory.value[index])
        true
    }

    /** 搜索框被点：有历史就弹出面板。 */
    public func openSearchHistory(): Unit {
        if (searchHistory.value.isEmpty()) {
            return
        }
        searchHistoryIndex.value = -1
        searchHistoryOpen.value = true
    }

    public func closeSearchHistory(): Unit {
        searchHistoryOpen.value = false
    }

    /** 点历史条目：填回搜索框并立即搜。 */
    public func selectSearchKeyword(keyword: String): Unit {
        searchText.value = keyword
        searchHistoryOpen.value = false
        submitSearch()
    }

    /** 删除一条历史。 */
    public func removeSearchKeyword(keyword: String): Unit {
        searchHistory.value = removeSearchHistory(searchHistory.value, keyword)
        if (searchHistoryIndex.value >= Int64(searchHistory.value.size)) {
            searchHistoryIndex.value = Int64(searchHistory.value.size) - 1
        }
        saveUserConfig()
    }

    /** 清空全部搜索历史。 */
    public func clearSearchHistory(): Unit {
        searchHistory.value = ArrayList<String>()
        searchHistoryOpen.value = false
        saveUserConfig()
    }

    /* -------------------------------------------------- 验收探针（仅 debug） */

    /** 验收用：种入搜索历史（不写盘，截图用）。 */
    @When[debug]
    public func seedSearchHistoryForTest(text: String): Unit {
        searchHistory.value = ArrayList<String>()
        for (keyword in text.split(",")) {
            let value = keyword.trimAscii()
            if (!value.isEmpty()) {
                searchHistory.value.add(value)
            }
        }
        writeDebugLog("search history seeded: ${searchHistory.value.size}")
    }

    /** 验收用：延迟 300ms 展开搜索历史面板（等外壳建好）。 */
    @When[debug]
    public func openSearchHistoryForTest(): Unit {
        let _ = spawn {=>
            sleep(300 * Duration.millisecond)
            postToUi({=> searchHistoryOpen.value = true })
        }
    }

    /** 账号状态徽标：`""` = 不显示；`Premium` / `Premium · 已验证` / `未验证邮箱`。 */
    public func accountStatusBadge(): String {
        if (!loggedIn.value || !accountProfileKnown.value) {
            return ""
        }
        accountStatusBadgeFor(accountPremium.value, accountConfirmed.value)
    }

    /**
     * 下载成功后本地把"今日已下载"加 1（不用等下一次 /user/profile）。
     *
     * 不加的话：下完一本书去账号页，配额还显示下载前的数字，看着像没生效。
     * 只有已知配额时才动；失败/停止不计。
     */
    public func noteDownloadUsedQuota(): Unit {
        if (!quotaKnown.value) {
            return
        }
        quotaToday.value += 1
        if (quotaLimit.value > 0 && quotaToday.value > quotaLimit.value) {
            quotaToday.value = quotaLimit.value
        }
    }

    /** 验收用：种入三条不同状态的下载记录。 */
    @When[debug]
    public func seedDownloadHistoryForTest(extraCount!: Int64 = 3): Unit {
        pinProbeDataForTest()
        let seeded = ArrayList<DownloadItem>()
        seeded.add(testDownloadItem("9001-1", "三体全集", DL_COMPLETED, 4_200_000))
        seeded.add(testDownloadItem("9002-1", "人类简史", DL_FAILED, 0))
        seeded.add(testDownloadItem("9003-1", "活着", DL_STOPPED, 512_000))
        // 压测用：另外补 (count - 3) 条已完成任务，验证"下载记录很多时"的页帧成本
        var extra: Int64 = 3
        while (extra < extraCount) {
            seeded.add(testDownloadItem("9${100 + extra}-1", "测试下载 ${extra + 1}",
                DL_COMPLETED, 1_000_000 + extra))
            extra += 1
        }
        downloadItems.value = seeded
        downloadsTick.value += 1
        writeDebugLog("download history seeded: ${seeded.size}")
    }

    /** 验收用：锁住种子数据（之后的异步加载不再覆盖它）。 */
    @When[debug]
    public func pinProbeDataForTest(): Unit {
        probePinnedForTest = true
        writeDebugLog("probe data pinned")
    }

    /**
     * 验收用：把"种子数据的现状"写进日志（配合 SELINE_READ_SEED_AUDIT 用）。
     *
     * 目的：种子探针写进去的数据，可能在启动后的异步加载里被真实网络数据覆盖
     *（detail 详情页就因为这个原因让帧时间测量偶发失效）。这里在早/晚各记一次快照，
     * 两次不一致就说明"种子被覆盖了"，截图/测量结果都不可信。
     */
    @When[debug]
    public func logSeedAuditForTest(label: String): Unit {
        writeDebugLog("SEEDAUDIT label=${label} fav=${favorites.value.size} " +
            "bl=${booklists.value.size} blTitle='${booklistTitle.value}' " +
            "detailTitle='${detailTitle.value}' detailHash='${detailHash.value}' " +
            "detailSection=${detailSection.value} comments=${comments.value.size} " +
            "dl=${downloadItems.value.size} accounts=${accounts.value.size} " +
            "acctName='${accountName.value}' serverDl=${serverDownloads.value.size}")
    }

    /**
     * 验收用：一次性种入**所有状态**的下载记录（含边界）。
     *
     * 之前的种子只有 已完成/失败/已停止，没有"下载中"（速度/剩余时间）和
     * "总大小未知"（totalBytes=0）这类行 —— 这些行的布局最容易和别的状态不一致。
     */
    @When[debug]
    public func seedDownloadStatesForTest(): Unit {
        pinProbeDataForTest()
        let seeded = ArrayList<DownloadItem>()
        // 1) 下载中：已知总大小 + 速度 + 剩余时间
        let running = testDownloadItem("8001-1", "下载中：已知总大小（42%）", DL_RUNNING, 420_000)
        // 注意：testDownloadItem 会把 total 设成 bytes，这里显式改回真实总大小，
        // 否则百分比会是 100%（假数据也要能让百分比/剩余时间看着合理）
        running.totalBytes = 1_000_000
        running.speedBytes = 118_840
        running.speedText = "116 KB/s"
        seeded.add(running)
        // 2) 下载中：总大小未知（刚连上、还没拿到 Content-Length 的情况）
        let unknown = testDownloadItem("8002-1", "下载中：未知总大小", DL_RUNNING, 0)
        unknown.totalBytes = 0
        unknown.downloadedBytes = 128_000
        unknown.speedBytes = 64_000
        unknown.speedText = "62.5 KB/s"
        seeded.add(unknown)
        // 3) 下载中但一个字节都还没下（0 字节 → 进度条应该是 0）
        let zeroProgress = testDownloadItem("8003-1", "下载中：0 字节", DL_RUNNING, 0)
        zeroProgress.totalBytes = 2_097_152
        zeroProgress.downloadedBytes = 0
        seeded.add(zeroProgress)
        // 4) 已停止（有分片，可继续）
        let stopped = testDownloadItem("8004-1", "已停止：可继续", DL_STOPPED, 1_572_864)
        stopped.totalBytes = 2_097_152
        seeded.add(stopped)
        // 5) 失败：短错误
        seeded.add(testDownloadItem("8005-1", "失败：短错误", DL_FAILED, 0))
        // 6) 失败：超长错误（检查行内是否截断而不是撑破布局）
        let longError = testDownloadItem("8006-1", "失败：超长错误文案", DL_FAILED, 0)
        longError.error = "下载失败: HTTP 522（不可重试）：<html><body>Connection timed out after 100 seconds while reading upstream response from origin.example-cdn-provider.com</body></html>"
        seeded.add(longError)
        // 7) 已完成
        seeded.add(testDownloadItem("8007-1", "已完成：正常记录", DL_COMPLETED, 2_097_152))
        // 8) 等待中（排队，还没开始）
        seeded.add(testDownloadItem("8008-1", "等待中：排队", DL_PENDING, 0))
        downloadItems.value = seeded
        downloadsTick.value += 1
        writeDebugLog("download states seeded: ${seeded.size}")
    }

    @When[debug]
    private func testDownloadItem(taskId: String, title: String, status: String,
        bytes: Int64): DownloadItem {
        let item = DownloadItem(taskId, title, cover: "", bookId: 9000, hash: "testhash")
        item.status = status
        item.totalBytes = if (bytes > 0) {
            bytes
        } else {
            1_000_000
        }
        item.downloadedBytes = bytes
        item.fileName = "${title}.epub"
        item.savePath = Path(downloadDir.value).join(item.fileName).toString()
        if (status == DL_FAILED) {
            item.error = "网络连接中断"
        }
        item
    }

    /** 验收用：种入一条记录，并在下载目录里真的建一个同名空文件（测删除流程）。 */
    @When[debug]
    public func seedDeletableDownloadForTest(): Unit {
        // 写进 %TEMP% 而不是用户的下载目录：探针不该在用户目录里留垃圾文件
        //（之前 1KB 的 seline-delete-test.epub 会真的留在 Downloads\SelineRead 里，
        // 下次「扫描目录」还会把它当成一本已下载的书登记进去）。
        let probeDir = Path(getVariable("TEMP") ?? ".").join("seline-delete-probe").toString()
        try {
            Directory.create(Path(probeDir), recursive: true)
        } catch (_: Exception) {
            ()
        }
        let name = "seline-delete-test.epub"
        let path = Path(probeDir).join(name).toString()
        try {
            File.writeTo(Path(path), Array<Byte>())
        } catch (_: Exception) {
            ()
        }
        let item = DownloadItem("9999-1", "待删除测试书", cover: "", bookId: 9999, hash: "h")
        item.status = DL_COMPLETED
        item.fileName = name
        item.savePath = path
        item.totalBytes = 1024
        item.downloadedBytes = 1024
        let seeded = ArrayList<DownloadItem>()
        seeded.add(item)
        downloadItems.value = seeded
        downloadsTick.value += 1
        writeDebugLog("deletable download seeded: ${path}")
    }

    /** 验收用：给假搜索结果里的第 index 本书弹出右键菜单（截图/测试用）。 */
    @When[debug]
    public func openBookMenuForTest(index: Int64, x: Float32, y: Float32): Unit {
        if (index < 0 || index >= Int64(results.value.size)) {
            writeDebugLog("book menu test: index ${index} out of range")
            return
        }
        openBookMenu(results.value[index], x, y)
    }

    /** 验收用：直接进入「站点连接失败」状态（截图/测试用，不等 20 秒看门狗）。 */
    @When[debug]
    public func markClientStalledForTest(): Unit {
        clientStalled.value = true
        error.value = bootstrapStalledMessage(error.value)
        loading.value = false
        status.value = "站点连接失败"
        writeDebugLog("bootstrap: stalled (test)")
    }

    /** 验收用：设置书单排序（截图用；`newest` 走"最新"）。 */
    /**
     * 验收用：全页面冒烟巡检。
     *
     * 依次经过每个一级页、设置页三个分页、详情页三个分段、书单详情、各类弹层，
     * 每步 300ms 并把步骤写进日志。跑完 grep 日志：没有 error/异常、且步骤数齐全即通过。
     * 目的不是替代人工，而是把"某个页面一进来就崩/报错"这类回归变成一条命令能查的事。
     */
    /** Test helper: switch detail section after the detail has opened
     *  (openBook resets it to 0, so an immediate switch is overwritten). */
    @When[debug]
    public func postDetailSectionForTest(section: Int64): Unit {
        let _ = spawn {=>
            // 重复切几次：`openBook` 会把分段重置成 0，而真实详情数据可能在
            // 探针第一次切换之后才回来（慢网络实测 5~10 秒），只切一次会被盖掉。
            sleep(2500 * Duration.millisecond)
            var attempt: Int64 = 0
            while (attempt < 6) {
                postToUi({=> selectDetailSection(section) })
                sleep(2500 * Duration.millisecond)
                attempt += 1
            }
            postToUi({=> writeDebugLog("detail section (probe) -> ${detailSection.value}") })
        }
    }

    @When[debug]
    public func runSmokeTourForTest(): Unit {
        seedFavoritesForTest(count: 12)
        seedBooklistsForTest(count: 12)
        seedDownloadHistoryForTest(extraCount: 6)
        seedDetailWithCommentsForTest(count: 24, descriptionParagraphs: 2)
        seedAccountsForTest()
        let progress = SmokeTourProgress()
        let _ = spawn {=>
            sleep(1500 * Duration.millisecond)
            // 一级页
            var tab: Int64 = 0
            while (tab < ROOT_TAB_COUNT) {
                let target = tab
                postToUi({=> setRootTab(target) })
                logSmokeStep(progress, "tab=${target}")
                sleep(260 * Duration.millisecond)
                tab += 1
            }
            // 设置页三个分页（说明/下载/账号）
            var settingsIndex: Int64 = 0
            while (settingsIndex < 3) {
                let index = settingsIndex
                postToUi({=>
                    setRootTab(TAB_SETTINGS)
                    selectSettingsTab(index)
                })
                logSmokeStep(progress, "settingsTab=${index}")
                sleep(260 * Duration.millisecond)
                settingsIndex += 1
            }
            // 详情页三个分段（书籍信息/书评/相关）
            postToUi({=>
                setRootTab(TAB_HOME)
                openBook(BookCell(8802, "detailhash", "冒烟测试书", "测试作者", "", ""))
            })
            var section: Int64 = 0
            while (section < 3) {
                let target = section
                postToUi({=> detailSection.value = target })
                logSmokeStep(progress, "detailSection=${target}")
                sleep(260 * Duration.millisecond)
                section += 1
            }
            postToUi({=> closeDetail() })
            logSmokeStep(progress, "close detail")
            // 书单详情
            postToUi({=> seedBooklistDetailForTest() })
            logSmokeStep(progress, "booklist detail")
            sleep(280 * Duration.millisecond)
            postToUi({=> closeBooklist() })
            logSmokeStep(progress, "close booklist detail")
            // 弹层：快捷键帮助 / 搜索历史 / 下载菜单 / 图书右键菜单
            postToUi({=> toggleShortcutHelp() })
            logSmokeStep(progress, "shortcut help")
            sleep(220 * Duration.millisecond)
            postToUi({=> toggleShortcutHelp() })
            postToUi({=> openSearchHistory() })
            logSmokeStep(progress, "search history")
            sleep(220 * Duration.millisecond)
            postToUi({=> closeSearchHistory() })
            postToUi({=> openDownloadMenu() })
            logSmokeStep(progress, "download menu")
            sleep(220 * Duration.millisecond)
            postToUi({=> closeDownloadMenu() })
            postToUi({=>
                openBookMenu(BookCell(1, "smokehash", "冒烟书", "作者", "", ""), 200.0, 200.0)
            })
            logSmokeStep(progress, "book menu")
            sleep(220 * Duration.millisecond)
            postToUi({=> closeBookMenu() })
            // 动作类
            postToUi({=> setDownloadFilter(1) })
            postToUi({=> setDownloadFilter(2) })
            postToUi({=> setDownloadFilter(0) })
            logSmokeStep(progress, "download filters")
            postToUi({=> cycleFavoritesSort() })
            logSmokeStep(progress, "favorites sort")
            sleep(400 * Duration.millisecond)
            let total = progress.step
            postToUi({=>
                writeDebugLog("smoke: done steps=${total}")
                showToastNow("冒烟巡检完成：${total} 步", kind: ToastKind.Success)
            })
        }
    }

    /** 验收用：打开一个带 40 条评论的假详情（离线，详情滚动压测/截图用）。 */
    @When[debug]
    public func seedDetailWithCommentsForTest(count!: Int64 = 40,
        descriptionParagraphs!: Int64 = 12): Unit {
        pinProbeDataForTest()
        // 必须走"假详情"而不是 openBook：openBook 会真的去请求 /book/8802/detailhash，
        // 假哈希必然失败（"接口返回失败: 无效哈希"），失败回调随后把种子写的标题/简介/
        // 分段全部覆盖掉 → 页面变成"错误 + 书籍信息"，内容比视口还矮 → 根本滚不动。
        // 这就是之前 detail 帧时间测量偶发 NOT SCROLLED 的真正原因（种子坏掉了）。
        openFakeDetailForTest(8802, "detailhash", "详情滚动测试书")
        detailAuthor.value = "测试作者"
        detailMeta.value = "epub · 1.2 MB"
        // 简介长度可由探针控制：短简介用来分离"排版成本"和"评论数量成本"
        var description = "一段简短的简介。"
        var repeatIndex: Int64 = 0
        while (repeatIndex < descriptionParagraphs) {
            description += "这是一段用来把详情页撑高的简介，重复内容用于产生足够的滚动高度。"
            repeatIndex += 1
        }
        detailDescription.value = description
        detailId.value = 8802
        detailOpen.value = true
        let cells = ArrayList<CommentCell>()
        var index: Int64 = 0
        while (index < count) {
            cells.add(CommentCell(9000 + index, 0, "读者 ${index + 1}", "${index + 1} 天前",
                "这是第 ${index + 1} 条评论，用来把详情页撑高，方便量滚动帧时间。", index,
                false, false))
            index += 1
        }
        comments.value = cells
        commentsLoaded = true
        commentsLoading.value = false
        commentsVisible.value = count
        detailSection.value = 1
        // 手机分段是 信息/简介/评论/相关 = 0/1/2/3，评论是 2（之前写 3 截出来是"相关书籍"）
        detailMobileSection.value = 2
        pushDetailRoute(8802)
        writeDebugLog("detail seeded: comments=${cells.size}")
    }

    /**
     * 验收用：评论里塞**超长**作者名和超长正文。
     *
     * 评论行是自绘的（作者名 + 日期 + 赞 + 正文），作者名特别长时是否能正确截断，
     * 之前没有任何测试覆盖。
     */
    @When[debug]
    public func seedLongCommentsForTest(count!: Int64 = 6): Unit {
        pinProbeDataForTest()
        openFakeDetailForTest(9800, "longcomment", "超长评论测试书")
        detailAuthor.value = longLabelForTest("作者：", 4)
        let longAuthor = longLabelForTest("读者昵称：", 6)
        let longBody = longLabelForTest("这是一条很长的评论正文：", 8)
        let cells = ArrayList<CommentCell>()
        var index: Int64 = 0
        while (index < count) {
            cells.add(CommentCell(9800 + index, 0, longAuthor, "${index + 1} 天前",
                longBody, index, false, false))
            index += 1
        }
        comments.value = cells
        commentsLoaded = true
        commentsLoading.value = false
        commentsVisible.value = count
        detailSection.value = 1
        detailMobileSection.value = 2
        writeDebugLog("long comments seeded: count=${cells.size} " +
            "authorLen=${longAuthor.size} bodyLen=${longBody.size}")
    }

    /** 验收用：超长书单名/作者/描述的书单详情页。 */
    @When[debug]
    public func openLongBooklistDetailForTest(): Unit {
        pinProbeDataForTest()
        seedBooklistDetailForTest(count: 12)
        booklistTitle.value = longLabelForTest("超长书单名：", 6)
        booklistAuthor.value = longLabelForTest("书单作者：", 4)
        booklistDescription.value = longLabelForTest("描述：", 10)
        writeDebugLog("long booklist detail seeded: titleLen=${booklistTitle.value.size}")
    }

    /**
     * 验收用：填入假账号（默认两个，其中一个带备注），截图账号页用。
     *
     * `count` > 2 时继续补普通账号：账号页的"网站下载记录"移到下载页后，
     * 账号卡本身可能撑不满一屏；滚动压测要种够条数才滚得动。
     */
    @When[debug]
    public func seedAccountsForTest(count!: Int64 = 2): Unit {
        pinProbeDataForTest()
        accounts.value = ArrayList<AccountEntry>()
        accounts.value.add(AccountEntry("work@example.com", "工作号", "51234001",
            "fakekey1", "zh", true, note: "公司账号，下班别登"))
        accounts.value.add(AccountEntry("", "", "33445566", "fakekey2", "en", false))
        var index: Int64 = 2
        while (index < count) {
            accounts.value.add(AccountEntry("user${index + 1}@example.com",
                "测试账号 ${index + 1}", "${51234000 + index + 1}",
                "fakekey${index + 1}", "zh", false))
            index += 1
        }
        fakeClientReady = true
        writeDebugLog("accounts seeded: ${accounts.value.size}")
    }

    /**
     * 验收用：种入「下载」页「网站下载记录」的假数据（不发请求、也不被刷新覆盖）。
     *
     * 这块内容靠真实网络加载，种子锁定后它会变空 → 截图/测量没有内容。
     * 现在显式种够条数。
     */
    @When[debug]
    public func seedServerDownloadsForTest(count!: Int64 = 24): Unit {
        pinProbeDataForTest()
        let cells = ArrayList<BookCell>()
        var index: Int64 = 0
        while (index < count) {
            cells.add(BookCell(7000 + index, "srvhash${index}",
                "服务端下载记录 ${index + 1}", "作者 ${index + 1}", "", "epub · 1 MB"))
            index += 1
        }
        serverDownloads.value = cells
        serverDownloadsLoaded = true
        serverDownloadsLoading.value = false
        serverDownloadsError.value = ""
        writeDebugLog("server downloads seeded: ${cells.size}")
    }

    /** 验收用：填一页假书单（离线截图用，不发请求）。 */
    @When[debug]
    public func seedBooklistsForTest(count!: Int64 = 6): Unit {
        pinProbeDataForTest()
        let cells = ArrayList<BooklistCell>()
        for (index in 0..count) {
            let covers = ArrayList<String>()
            covers.add("")
            // 前几张卡故意带非中文字符：验证字体 fallback 覆盖（emoji/韩文/泰文/阿拉伯文）
            let title = match (index) {
                case 0 => "🌱测试书单🍀 ${index + 1}"
                case 1 => "한국어 제목 ${index + 1}"
                case 2 => "หนังสือไทย ${index + 1}"
                case 3 => "العربية ${index + 1}"
                case _ => "测试书单 ${index + 1}"
            }
            cells.add(BooklistCell(Int64(900 + index), title,
                "书单作者 ${index + 1}", "这是一份用来验收的假书单。",
                Int64(10 + index), Int64(100 + index * 7), Int64(3 + index), covers,
                link: "/booklist/${900 + index}/abc${index}/test.html"))
        }
        booklists.value = cells
        booklistsNextPage.value = 0
        booklistsError.value = ""
        booklistsLoading.value = false
        booklistsLoaded = true
        // 断网截图：绕过"没客户端就骨架"的分支，才能看到真实卡片
        fakeClientReady = true
        writeDebugLog("booklists seeded: ${cells.size}")
    }

    /** 验收用：直接用假数据打开一份书单详情（离线截图用，不发请求）。 */
    @When[debug]
    public func seedBooklistDetailForTest(count!: Int64 = 7): Unit {
        pinProbeDataForTest()
        let books = ArrayList<BookCell>()
        for (index in 0..count) {
            books.add(BookCell(Int64(7000 + index), "blhash${index}",
                "书单里的书 ${index + 1}", "作者 ${index + 1}", "epub · 1.2 MB", ""))
        }
        booklistId.value = 36258
        booklistTitle.value = "科幻小说精选"
        booklistLink.value = "/booklist/36258/31302b/btss-recommendations.html"
        booklistAuthor.value = "书单作者"
        booklistDescription.value = "一份用来验收「在网页打开」的假书单。"
        booklistTotal.value = 42
        booklistBooks.value = books
        booklistNextPage.value = 0
        booklistError.value = ""
        booklistLoading.value = false
        pushBooklistDetailRoute(36258)
        writeDebugLog("booklist detail seeded: books=${books.size} link=${booklistLink.value}")
    }

    @When[debug]
    public func seedBooklistOrderForTest(order: String): Unit {
        booklistOrder.value = order
        writeDebugLog("booklist order seeded: ${order}")
    }

    /** 验收用：直接设置搜索筛选（不触发重搜，截图用）。 */
    @When[debug]
    public func seedSearchFiltersForTest(text: String): Unit {
        let parts = text.split("|")
        if (parts.size >= 1) {
            searchOrder.value = parts[0]
        }
        if (parts.size >= 2) {
            searchLanguage.value = parts[1]
        }
        if (parts.size >= 3) {
            searchExtension.value = parts[2]
        }
        writeDebugLog("search filters seeded: order=${searchOrder.value} " +
            "lang=${searchLanguage.value} ext=${searchExtension.value}")
    }

    /** 验收用：延迟 1.2s 展开筛选面板（等搜索结果先回来）。 */
    @When[debug]
    public func openSearchFilterForTest(): Unit {
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            postToUi({=> searchFilterOpen.value = true })
        }
    }

    /** 验收用：种入 6 本假收藏（不联网），用来看收藏页的「取消收藏」按钮。 */
    /** 验收用：造一个超长文本（CJK），用来验证截断/换行不会撑破布局。 */
    private func longLabelForTest(prefix: String, units: Int64): String {
        let builder = StringBuilder()
        builder.append(prefix)
        var index: Int64 = 0
        while (index < units) {
            builder.append("超长测试文本")
            index += 1
        }
        builder.toString()
    }

    /**
     * 验收用：各页塞进**极长**的标题/作者/描述/书单名。
     *
     * 真实 Z-Library 数据里书名经常带一长串副标题、作者名带译者/出版社，
     * 手机上很容易撑破布局 —— 之前的所有截图用的都是短假数据，没覆盖到。
     */
    @When[debug]
    public func seedLongTextForTest(): Unit {
        pinProbeDataForTest()
        loggedIn.value = true
        fakeClientReady = true
        // 收藏页：超长书名 + 超长作者
        favoritesLoaded = true
        favoritesLoading.value = false
        favoritesError.value = ""
        favoritesNextPage.value = 0
        let longTitle = longLabelForTest("这是一个非常非常长的书名：", 8)
        let longAuthor = longLabelForTest("作者：", 6)
        let favs = ArrayList<BookCell>()
        var index: Int64 = 0
        while (index < 6) {
            favs.add(BookCell(9300 + index, "longhash${index}", longTitle, longAuthor, "",
                "epub · 12.3 MB"))
            index += 1
        }
        favorites.value = favs
        rebuildFavoritesSorted()
        // 书单页：超长书单名 / 作者 / 描述
        let longBooks = ArrayList<BookCell>()
        longBooks.add(BookCell(9400, "bh", longTitle, longAuthor, "", "epub · 1 MB"))
        let lists = ArrayList<BooklistCell>()
        index = 0
        while (index < 6) {
            lists.add(BooklistCell(9500 + index, longTitle, longAuthor,
                longLabelForTest("描述：", 10), 999, 123456, 789,
                ArrayList<String>(), link: "/booklist/9500/abc/t.html"))
            index += 1
        }
        booklists.value = lists
        booklistsNextPage.value = 0
        booklistsError.value = ""
        booklistsLoading.value = false
        booklistsLoaded = true
        // 下载页：超长书名
        let items = ArrayList<DownloadItem>()
        index = 0
        while (index < 4) {
            let item = DownloadItem("9600-${index}", longTitle, bookId: 9600 + index,
                hash: "lh${index}")
            item.status = DL_COMPLETED
            item.totalBytes = 12_300_000
            item.downloadedBytes = 12_300_000
            item.fileName = "long.epub"
            items.add(item)
            index += 1
        }
        downloadItems.value = items
        downloadsTick.value += 1
        // 账号页：超长昵称 + 超长邮箱（真实用户的邮箱/昵称也可能很长）
        let longName = longLabelForTest("超长昵称：", 3)
        let longEmail = "very.long.email.address.for.layout.testing@example-subdomain.example.com"
        accounts.value = ArrayList<AccountEntry>()
        accounts.value.add(AccountEntry(longEmail, longName, "43928338", "fakekey",
            "zh", true, note: longLabelForTest("备注：", 2)))
        accountId.value = "43928338"
        accountName.value = longName
        accountKindleEmail.value = ""
        writeDebugLog("long text seeded: favorites=${favs.size} booklists=${lists.size} " +
            "downloads=${items.size} titleLen=${longTitle.size}")
    }

    /** 验收用：清空各列表（0 条下载 / 0 个收藏 / 0 份书单），验证空态文案。 */
    @When[debug]
    public func seedEmptyDataForTest(): Unit {
        pinProbeDataForTest()
        loggedIn.value = true
        fakeClientReady = true
        favoritesLoaded = true
        favoritesLoading.value = false
        favoritesError.value = ""
        favorites.value = ArrayList<BookCell>()
        favoritesNextPage.value = 0
        rebuildFavoritesSorted()
        booklistsLoaded = true
        booklistsLoading.value = false
        booklistsError.value = ""
        booklists.value = ArrayList<BooklistCell>()
        booklistsNextPage.value = 0
        downloadItems.value = ArrayList<DownloadItem>()
        downloadsTick.value += 1
        serverDownloads.value = ArrayList<BookCell>()
        serverDownloadsLoading.value = false
        serverDownloadsError.value = ""
        serverDownloadsLoaded = false
        writeDebugLog("empty data seeded")
    }

    @When[debug]
    public func seedFavoritesForTest(count!: Int64 = 6): Unit {
        pinProbeDataForTest()
        loggedIn.value = true
        fakeClientReady = true
        favoritesLoaded = true
        favoritesLoading.value = false
        favoritesError.value = ""
        favoritesNextPage.value = 0
        let seeded = ArrayList<BookCell>()
        var index: Int64 = 0
        while (index < count) {
            seeded.add(BookCell(9100 + index, "testhash${index}",
                "测试收藏 ${index + 1}", "测试作者", "", "epub · 1 MB"))
            index += 1
        }
        favorites.value = seeded
        rebuildFavoritesSorted()
        writeDebugLog("favorites seeded: ${seeded.size}")
    }

    /** 读当前页面对应的滚动量（滚动压测用）。 */
    @When[debug]
    private func scrollForTargetForTest(target: String): Float32 {
        match (target) {
            case "favorites" => favoritesScroll.value
            case "search" => searchScroll.value
            case "detail" => detailScroll.value
            case "downloads" => downloadsScroll.value
            case "booklists" => booklistsScroll.value
            case "settings" => settingsScroll.value
            case "account" => accountScroll.value
            case "booklistdetail" => booklistDetailScroll.value
            case _ => homeScroll.value
        }
    }

    /** 给当前页面的滚动量加一个增量（滚动压测用）。 */
    @When[debug]
    private func addScrollForTargetForTest(target: String, delta: Float32): Unit {
        match (target) {
            case "favorites" => favoritesScroll.value = favoritesScroll.value + delta
            case "search" => searchScroll.value = searchScroll.value + delta
            case "detail" => detailScroll.value = detailScroll.value + delta
            case "downloads" => downloadsScroll.value = downloadsScroll.value + delta
            case "booklists" => booklistsScroll.value = booklistsScroll.value + delta
            case "settings" => settingsScroll.value = settingsScroll.value + delta
            case "account" => accountScroll.value = accountScroll.value + delta
            case "booklistdetail" =>
                booklistDetailScroll.value = booklistDetailScroll.value + delta
            case _ => homeScroll.value = homeScroll.value + delta
        }
    }

    /** 验收用：模拟连续滚动（每 16ms 往下 12px），用来量滚动期帧时间。 */
    @When[debug]
    public func startScrollPerfForTest(steps: Int64, target!: String = "home",
        delayMs!: Int64 = 1200): Unit {
        let _ = spawn {=>
            // 等首屏封面/文字都就位，避免把启动帧算进滚动统计。
            // 真实数据页（书单页要联网拉 33 份书单）需要更长延迟，由探针传 delayMs。
            sleep(delayMs * Duration.millisecond)
            // 自愈：UI 线程还没建好时 postToUi 会被丢弃，导致"启动了但一帧都没滚"
            //（detail 页实测偶发）。先确认滚动真的生效，再进正式压测循环。
            var warmup: Int64 = 0
            while (warmup < 6 && scrollForTargetForTest(target) < 1.0) {
                postToUi({=> addScrollForTargetForTest(target, 12.0) })
                sleep(200 * Duration.millisecond)
                warmup += 1
            }
            writeDebugLog("scrollperf: begin steps=${steps} target=${target} " +
                "warmup=${warmup} scroll=${Int64(scrollForTargetForTest(target))}")
            var i: Int64 = 0
            while (i < steps) {
                postToUi({=> addScrollForTargetForTest(target, 12.0) })
                sleep(16 * Duration.millisecond)
                i += 1
            }
            postToUi({=> writeDebugLog("scrollperf: end scroll=${Int64(scrollForTargetForTest(target))}") })
        }
    }

    /** 验收用：把当前已结束的记录落盘（验证持久化写入）。 */
    @When[debug]
    public func persistDownloadsForTest(): Unit {
        persistDownloadHistory()
        writeDebugLog("download history persisted")
    }

    /* -------------------------------------------------- 封面失败重试 */

    /**
     * 这个封面现在是否要跳过：已放弃（失败 3 次）或在退避窗口内。
     *
     * 之前是"失败一次永久占位图"，CDN 抖一下就再也恢复不了；现在是有限次退避。
     */
    private func coverBlocked(url: String): Bool {
        let attempts = match (coverFailureCounts.get(url)) {
            case Some(value) => value
            case None => 0
        }
        if (coverRetryGaveUp(attempts)) {
            return true
        }
        if (attempts <= 0) {
            return false
        }
        let retryAt = match (coverRetryFrame.get(url)) {
            case Some(value) => value
            case None => 0
        }
        frameCounter < retryAt
    }

    /** 记一次封面失败：次数 +1，按退避安排下次重试；到上限才永久放弃。 */
    private func noteCoverFailure(url: String): Unit {
        let attempts = match (coverFailureCounts.get(url)) {
            case Some(value) => value + 1
            case None => 1
        }
        coverFailureCounts[url] = attempts
        if (coverRetryGaveUp(attempts)) {
            failedCovers[url] = true
            writeDebugLog("cover gave up: ${url} attempts=${attempts}")
        } else {
            coverRetryFrame[url] = frameCounter + coverRetryDelayFrames(attempts)
            writeDebugLog("cover retry scheduled: ${url} attempts=${attempts}")
        }
    }

    /* -------------------------------------------------- 封面缓存 */

    /** 封面缓存目录（设置页「打开缓存目录」用）。 */
    public func coverCacheDir(): String {
        match (this.store) {
            case Some(value) => value.directoryFor(SelineImageKind.Cover)
            case None => ""
        }
    }

    /**
     * 封面缓存统计（文件数 / 字节数）。
     *
     * **不能在渲染路径上直接扫目录**：这两个值原来由 `coverCacheCount()` /
     * `coverCacheBytes()` 每次调用都 `Directory.readFrom` 一遍，而设置页每帧重建
     * → 每帧扫 2 次目录（实测「下载设置」55ms/帧，是文件 I/O 卡住了 UI 线程）。
     * 现在改成"进页面时后台统计一次 + 缓存 + 清理后失效"。
     */
    public var coverCacheFiles = State<Int64>(0)
    public var coverCacheByteSize = State<Int64>(0)
    private var coverCacheStatsKnown = false
    private var coverCacheStatsBusy = false

    /** 确保封面缓存统计可用（后台扫一次；已统计/正在统计时直接返回）。 */
    public func ensureCoverCacheStats(): Unit {
        if (coverCacheStatsKnown || coverCacheStatsBusy) {
            return
        }
        let directory = coverCacheDir()
        if (directory.isEmpty()) {
            coverCacheStatsKnown = true
            return
        }
        coverCacheStatsBusy = true
        // 闭包不能捕获 var（逃逸闭包限制），统计结果放进一个小对象里带回 UI 线程
        let result = CoverCacheScanResult()
        let _ = spawn {=>
            try {
                for (info in Directory.readFrom(Path(directory))) {
                    result.files += 1
                    result.bytes += info.size
                }
            } catch (_: Exception) {
                ()
            }
            postToUi({=>
                coverCacheFiles.value = result.files
                coverCacheByteSize.value = result.bytes
                coverCacheStatsKnown = true
                coverCacheStatsBusy = false
            })
        }
    }

    /** 统计失效（清理缓存 / 换站点后重新统计）。 */
    public func invalidateCoverCacheStats(): Unit {
        coverCacheStatsKnown = false
    }

    /** 设置页展示用的封面缓存摘要（统计未就绪时给"统计中…"，别显示假的 0 张）。 */
    public func coverCacheSummaryLabel(): String {
        if (!coverCacheStatsKnown) {
            return if (coverCacheStatsBusy) { "正在统计…" } else { "尚未统计" }
        }
        "${coverCacheFiles.value} 张 · ${formatBytes(coverCacheByteSize.value)}"
    }

    /** 封面缓存文件数（缓存的统计值；没统计过时为 0）。 */
    public func coverCacheCount(): Int64 {
        coverCacheFiles.value
    }

    /** 封面缓存占用字节数（缓存的统计值；没统计过时为 0）。 */
    public func coverCacheBytes(): Int64 {
        coverCacheByteSize.value
    }

    /** 清空封面磁盘缓存 + 内存里的纹理/解码结果（设置页按钮）。 */
    public func clearCoverCache(): Unit {
        match (this.store) {
            case Some(value) =>
                try {
                    value.clear(kind: Some(SelineImageKind.Cover))
                } catch (_: Exception) {
                    ()
                }
            case None => ()
        }
        coverTextures.clear()
        coverTextureLastUsed.clear()
        decodedImages.clear()
        decodedImageOrder.clear()
        pendingImages.clear()
        failedCovers.clear()
        coverFailureCounts.clear()
        coverRetryFrame.clear()
        decodeRetries.clear()
        // 统计值失效：下次进「下载设置」重新扫（不能在 UI 线程同步扫）
        invalidateCoverCacheStats()
        coverCacheFiles.value = 0
        coverCacheByteSize.value = 0
        showToastNow("已清理封面缓存", kind: ToastKind.Success)
    }

    /* -------------------------------------------------- 收藏页取消收藏 */

    /** 收藏页：取消某本书的收藏（本地列表立刻移除，后台调 unsave）。 */
    public func removeFavorite(bookId: Int64): Unit {
        if (!loggedIn.value) {
            showToastNow("取消收藏需要登录")
            return
        }
        if (favoriteBusy.value) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
                return
        }
        favoriteBusy.value = true
        let _ = spawn {=>
            try {
                BookApi.unsave(clientBox.value, bookId)
                postToUi({=>
                    favoriteBusy.value = false
                    let kept = ArrayList<BookCell>()
                    for (cell in favorites.value) {
                        if (cell.id != bookId) {
                            kept.add(cell)
                        }
                    }
                    favorites.value = kept
                    // 重建排序/筛选快照 + "已收藏 id" 集合：否则收藏页卡片和新加的
                    // 「已收藏」星标都还认为这本书在收藏里（之前漏了这一步）
                    rebuildFavoritesSorted()
                    showToastNow("已取消收藏", kind: ToastKind.Info)
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    favoriteBusy.value = false
                    showToastNow("取消收藏失败：${friendlyErrorMessage(failure)}", kind: ToastKind.Error)
                })
            } catch (failure: Exception) {
                postToUi({=>
                    favoriteBusy.value = false
                    showToastNow("取消收藏失败：${failure.message}", kind: ToastKind.Error)
                })
            }
        }
    }

    /* -------------------------------------------------- 网页打开 */

    /** 在浏览器里打开当前详情页的网页版（方便看完整简介/评论/加入书架）。 */
    public func openBookWebPage(): Unit {
        if (detailId.value <= 0 || detailHash.value.isEmpty()) {
            showToastNow("正在获取中，请稍后")
            return
        }
        if (this.client.isNone()) {
            showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
            return
        }
        selineOpenUrl("${currentSite()}/book/${detailId.value}/${detailHash.value}")
    }

    /* -------------------------------------------------- 搜索筛选 */

    /** 展开/收起筛选面板。 */
    public func toggleSearchFilter(): Unit {
        searchFilterOpen.value = !searchFilterOpen.value
    }

    public func searchOrderIndex(): Int64 {
        searchFilterIndex(SEARCH_ORDER_VALUES, searchOrder.value)
    }

    public func searchLanguageIndex(): Int64 {
        searchFilterIndex(SEARCH_LANGUAGE_VALUES, searchLanguage.value)
    }

    public func searchExtensionIndex(): Int64 {
        searchFilterIndex(SEARCH_EXTENSION_VALUES, searchExtension.value)
    }

    public func setSearchOrder(index: Int64): Unit {
        searchOrder.value = searchFilterValue(SEARCH_ORDER_VALUES, index)
        saveUserConfig()
        resubmitSearch()
    }

    public func setSearchLanguage(index: Int64): Unit {
        searchLanguage.value = searchFilterValue(SEARCH_LANGUAGE_VALUES, index)
        saveUserConfig()
        resubmitSearch()
    }

    public func setSearchExtension(index: Int64): Unit {
        searchExtension.value = searchFilterValue(SEARCH_EXTENSION_VALUES, index)
        saveUserConfig()
        resubmitSearch()
    }

    /** 筛选摘要（"默认排序 · 全部语言 · 全部格式"）。 */
    public func searchFilterSummary(): String {
        let orderText = match (searchOrder.value) {
            case "year" => "按出版年"
            case "popular" => "最热门"
            case _ => "默认排序"
        }
        let languageText = match (searchLanguage.value) {
            case "" => "全部语言"
            case "chinese" => "中文"
            case "english" => "英语"
            case "german" => "德语"
            case "french" => "法语"
            case _ => searchLanguage.value
        }
        let extensionText = match (searchExtension.value) {
            case "" => "全部格式"
            case "epub" => "EPUB"
            case "pdf" => "PDF"
            case "mobi" => "MOBI"
            case "azw3" => "AZW3"
            case _ => searchExtension.value
        }
        let (fromYear, toYear) = normalizeSearchYears(searchYearFromText.value,
            searchYearToText.value)
        let yearText = if (fromYear > 0 && toYear > 0) {
            "${fromYear}–${toYear} 年"
        } else if (fromYear > 0) {
            "${fromYear} 年之后"
        } else if (toYear > 0) {
            "${toYear} 年之前"
        } else {
            ""
        }
        if (yearText.isEmpty()) {
            "${orderText} · ${languageText} · ${extensionText}"
        } else {
            "${orderText} · ${languageText} · ${extensionText} · ${yearText}"
        }
    }

    /** 年份筛选：下限（`None` = 不过滤）。 */
    public func searchYearFilterFrom(): ?Int64 {
        let (from, _) = normalizeSearchYears(searchYearFromText.value, searchYearToText.value)
        if (from > 0) {
            Some(from)
        } else {
            None
        }
    }

    /** 年份筛选：上限（`None` = 不过滤）。 */
    public func searchYearFilterTo(): ?Int64 {
        let (_, to) = normalizeSearchYears(searchYearFromText.value, searchYearToText.value)
        if (to > 0) {
            Some(to)
        } else {
            None
        }
    }

    /** 设置年份筛选文本（输入框回调），归一化后重搜。 */
    public func setSearchYearTexts(fromText: String, toText: String): Unit {
        if (searchYearFromText.value == fromText && searchYearToText.value == toText) {
            return
        }
        searchYearFromText.value = fromText
        searchYearToText.value = toText
        resubmitSearch()
    }

    /** 筛选变化后按当前关键词重搜（不在搜索态就什么也不做）。 */
    private func resubmitSearch(): Unit {
        if (searchText.value.trimAscii().isEmpty() && lastKeyword.value.isEmpty()) {
            return
        }
        submitSearch()
    }

    /** 单值筛选项 → 接口的数组参数（空串 = 空数组 = 不过滤）。 */
    private func searchFilterArray(value: String): Array<String> {
        if (value.isEmpty()) {
            Array<String>()
        } else {
            [value]
        }
    }

    /** 排序参数：空串 → None（服务端默认排序）。 */
    private func searchFilterOrder(): ?String {
        if (searchOrder.value.isEmpty()) {
            None
        } else {
            Some(searchOrder.value)
        }
    }

    /* -------------------------------------------------- 下载页排序/筛选 */

    /** 切换下载排序：最近添加 → 按状态 → 按名称。 */
    public func cycleDownloadSort(): Unit {
        downloadSort.value = (downloadSort.value + 1) % Int64(DOWNLOAD_SORT_LABELS.size)
        saveUserConfig()
    }

    /** 当前排序名称（按钮文案）。 */
    public func downloadSortLabel(): String {
        let index = downloadSort.value
        if (index >= 0 && index < Int64(DOWNLOAD_SORT_LABELS.size)) {
            DOWNLOAD_SORT_LABELS[index]
        } else {
            DOWNLOAD_SORT_LABELS[0]
        }
    }

    public func setDownloadFilter(index: Int64): Unit {
        if (index >= 0 && index < Int64(DOWNLOAD_FILTER_LABELS.size)) {
            if (downloadFilter.value == index) {
                return
            }
            downloadFilter.value = index
            saveUserConfig()
        }
    }

    /** 下载页展示列表：按当前排序 + 筛选生成快照。 */
    public func visibleDownloads(): ArrayList<DownloadItem> {
        let base = downloadViewItems(downloadItems.value, downloadSort.value, downloadFilter.value)
        let needle = downloadQuery.value.trimAscii().toAsciiLower()
        if (needle.isEmpty()) {
            return base
        }
        // 书名过滤是本地匹配：任务多到要翻的时候，状态筛选不够用
        let kept = ArrayList<DownloadItem>()
        for (item in base) {
            if (item.title.toAsciiLower().contains(needle)) {
                kept.add(item)
            }
        }
        kept
    }

    /** 下载页"书名过滤"输入；空串 = 不过滤。 */
    public func setDownloadQuery(text: String): Unit {
        downloadQuery.value = text
    }

    public func clearDownloadQuery(): Unit {
        if (downloadQuery.value.isEmpty()) {
            return
        }
        downloadQuery.value = ""
    }

    /* -------------------------------------------------- 书籍右键菜单 */

    /** 右键一张书卡：在鼠标位置弹出「打开详情 / 在网页打开 / 收藏」。 */
    public func openBookMenu(cell: BookCell, x: Float32, y: Float32): Unit {
        // 同时只留一个菜单，避免叠在一起
        downloadMenuOpen.value = false
        downloadMenuClosing.value = false
        searchHistoryOpen.value = false
        bookMenuCell = Some(cell)
        bookMenuAnchorX = x
        bookMenuAnchorY = y
        bookMenuScroll.value = 0.0
        bookMenuOpen.value = true
        bookMenuClosing.value = false
        writeDebugLog("book menu: id=${cell.id} at (${x}, ${y})")
    }

    public func closeBookMenu(): Unit {
        if (!bookMenuOpen.value) {
            return
        }
        bookMenuOpen.value = false
        bookMenuClosing.value = false
        bookMenuCell = None
    }

    /** 菜单锚点（逻辑像素，直接来自鼠标事件）。 */
    public func bookMenuAnchor(): (Float32, Float32) {
        (bookMenuAnchorX, bookMenuAnchorY)
    }

    /** 这本书是否已收藏（决定菜单显示「收藏」还是「取消收藏」）。 */
    public func isBookSaved(cell: BookCell): Bool {
        if (cell.id <= 0) {
            return false
        }
        for (fav in favorites.value) {
            if (fav.id == cell.id) {
                return true
            }
        }
        // 列表接口自带 saved 标记时也认（详情页返回的 BookInfo）
        match (cell.info) {
            case Some(info) => info.saved()
            case None => false
        }
    }

    public func bookMenuItems(): Array<SelineMenuItem> {
        let items = ArrayList<SelineMenuItem>()
        let cell = match (bookMenuCell) {
            case Some(value) => value
            case None => return items.toArray()
        }
        items.add(SelineMenuItem("打开详情", {=> openBook(cell)}, glyph: "doc"))
        items.add(SelineMenuItem("在网页打开", {=> openWebPageFor(cell)}, glyph: "globe"))
        items.add(SelineMenuItem("复制书名", {=> copyBookTitle(cell)}, glyph: "doc"))
        items.add(SelineMenuItem("复制链接", {=> copyBookLink(cell)}, glyph: "globe"))
        if (isBookSaved(cell)) {
            items.add(SelineMenuItem("取消收藏", {=> toggleFavoriteFor(cell)}, glyph: "star"))
        } else {
            items.add(SelineMenuItem("收藏", {=> toggleFavoriteFor(cell)}, glyph: "star-o"))
        }
        items.toArray()
    }

    /**
     * 收藏 / 取消收藏某本书（不打开详情）。
     *
     * 成功后就地更新收藏列表并重建排序/筛选快照，收藏页立刻能看到变化。
     */
    public func toggleFavoriteFor(cell: BookCell): Unit {
        if (!loggedIn.value) {
            showToastNow("收藏需要先登录：请到「账号」页登录", kind: ToastKind.Info)
            return
        }
        if (favoriteBusy.value) {
            return
        }
        let clientBox = match (this.client) {
            case Some(value) => value
            case None =>
                showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
                return
        }
        let saving = !isBookSaved(cell)
        favoriteBusy.value = true
        let _ = spawn {=>
            try {
                if (saving) {
                    BookApi.save(clientBox.value, cell.id)
                } else {
                    BookApi.unsave(clientBox.value, cell.id)
                }
                postToUi({=>
                    favoriteBusy.value = false
                    let updated = ArrayList<BookCell>()
                    if (saving) {
                        // 刚收藏的放最前（收藏接口就是"最近在前"）
                        updated.add(cell)
                    }
                    for (fav in favorites.value) {
                        if (fav.id != cell.id) {
                            updated.add(fav)
                        }
                    }
                    favorites.value = updated
                    rebuildFavoritesSorted()
                    if (saving) {
                        showToastNow("已收藏：${cell.title}", kind: ToastKind.Success)
                    } else {
                        showToastNow("已取消收藏", kind: ToastKind.Info)
                    }
                    writeDebugLog("book favorite -> saved=${saving} id=${cell.id}")
                })
            } catch (failure: ZlibError) {
                postToUi({=>
                    favoriteBusy.value = false
                    showToastNow(
                        (if (saving) { "收藏失败：" } else { "取消收藏失败：" }) +
                        friendlyErrorMessage(failure), kind: ToastKind.Error)
                })
            } catch (failure: Exception) {
                postToUi({=>
                    favoriteBusy.value = false
                    showToastNow((if (saving) { "收藏失败：" } else { "取消收藏失败：" }) +
                        failure.message, kind: ToastKind.Error)
                })
            }
        }
    }

    /** 在浏览器打开某本书的网页版（不依赖详情页状态，卡片右键菜单用）。 */
    public func openWebPageFor(cell: BookCell): Unit {
        if (cell.id <= 0 || cell.hash.isEmpty()) {
            showToastNow("正在获取中，请稍后")
            return
        }
        if (this.client.isNone()) {
            showToastNow("站点未连接，请检查网络后重试", kind: ToastKind.Error)
            return
        }
        selineOpenUrl("${currentSite()}/book/${cell.id}/${cell.hash}")
    }

    /* -------------------------------------------------- 搜索筛选辅助 */

    /** 是否有生效中的搜索筛选（排序/语言/格式任一非空）。 */
    public func hasActiveSearchFilters(): Bool {
        let (fromYear, toYear) = normalizeSearchYears(searchYearFromText.value,
            searchYearToText.value)
        !searchOrder.value.isEmpty() || !searchLanguage.value.isEmpty() ||
            !searchExtension.value.isEmpty() || fromYear > 0 || toYear > 0
    }

    /**
     * 清空搜索筛选并用当前关键词重搜。
     *
     * 0 结果时如果筛选还开着，用户很容易以为"站里没有这本书" —— 其实是被条件筛掉了。
     */
    public func clearSearchFilters(): Unit {
        if (!hasActiveSearchFilters()) {
            return
        }
        searchOrder.value = ""
        searchLanguage.value = ""
        searchExtension.value = ""
        searchYearFromText.value = ""
        searchYearToText.value = ""
        saveUserConfig()
        writeDebugLog("search filters cleared")
        resubmitSearch()
    }

    /* -------------------------------------------------- 收藏排序 */

    /** 切换收藏排序：最近收藏 → 按书名 → 按作者。 */
    public func cycleFavoritesSort(): Unit {
        favoritesSort.value = (favoritesSort.value + 1) % Int64(FAVORITES_SORT_LABELS.size)
        // 排序是视图偏好：立刻落盘，重启后保持（不记的话每次都要重选）
        saveUserConfig()
        rebuildFavoritesSorted()
        writeDebugLog("favorites sort -> ${favoritesSortLabel()}")
    }

    public func favoritesSortLabel(): String {
        let index = favoritesSort.value
        if (index >= 0 && index < Int64(FAVORITES_SORT_LABELS.size)) {
            FAVORITES_SORT_LABELS[index]
        } else {
            FAVORITES_SORT_LABELS[0]
        }
    }

    /** 收藏页展示列表（筛选 + 排序快照）。 */
    public func visibleFavorites(): ArrayList<BookCell> {
        favoritesSorted.value
    }

    /** 设置本地筛选关键词（空串 = 清除）。 */
    public func setFavoritesFilter(text: String): Unit {
        if (favoritesFilter.value == text) {
            return
        }
        favoritesFilter.value = text
        rebuildFavoritesSorted()
    }

    public func clearFavoritesFilter(): Unit {
        setFavoritesFilter("")
        writeDebugLog("favorites filter cleared")
    }

    /** 重算展示快照（收藏数据变化 / 切换排序 / 改筛选时调用）。 */
    private func rebuildFavoritesSorted(): Unit {
        favoritesSorted.value = sortedFavorites(favorites.value, favoritesSort.value,
            filter: favoritesFilter.value)
        // 同时刷新"哪些书已收藏"的集合：卡片画星标时按 id 查，避免每帧遍历收藏列表
        favoriteIds.clear()
        for (cell in favorites.value) {
            favoriteIds.add(cell.id)
        }
    }

    /** 验收用：走一遍"收藏数据变化 → 重算星标集合"的路径（不用 @When[debug]：测试构建里会被裁掉）。 */
    public func rebuildFavoritesForTest(): Unit {
        rebuildFavoritesSorted()
    }

    /** 验收/测试用：直接把某本书写进"已收藏星标集合"（不联网）。 */
    public func markFavoriteForTest(id: Int64): Unit {
        favoriteIds.add(id)
    }

    /** 这本书在（已加载的）收藏里吗——面包屑/卡片星标用。 */
    public func isFavoriteBook(id: Int64): Bool {
        favoriteIds.contains(id)
    }

    /**
     * 一键清空「浏览记录」。
     *
     * 「最近阅读」区块已按用户要求下线，所以这里只清搜索历史；
     * 方法名保留是因为设置页「数据与配置」里的入口还在用（不需要用户理解内部结构）。
     */
    public func clearBrowserHistory(): Unit {
        if (searchHistory.value.isEmpty()) {
            showToastNow("没有可清理的浏览记录", kind: ToastKind.Info)
            return
        }
        searchHistory.value = ArrayList<String>()
        saveUserConfig()
        showToastNow("已清空搜索历史", kind: ToastKind.Success)
        writeDebugLog("browser history cleared: search only")
    }

    /* -------------------------------------------------- 窗口几何 */

    /** 清掉记住的窗口大小/位置：下次启动回到默认尺寸并居中。 */
    public func resetWindowGeometry(): Unit {
        if (!persistenceEnabled) {
            return
        }
        writeWindowSettings(WindowSettings())
        showToastNow("已重置窗口大小/位置，下次启动生效", kind: ToastKind.Success)
        writeDebugLog("window geometry reset")
    }

    /* -------------------------------------------------- 删除下载文件 */

    /** 点「删除」：先弹确认框（文件删了不可恢复）。 */
    public func askDeleteDownloadedFile(taskId: String): Unit {
        let target = match (downloadTaskById(taskId)) {
            case Some(item) => item
            case None =>
                showToastNow("找不到这条下载记录")
                return
        }
        if (target.active()) {
            showToastNow("任务还在下载中，请先停止")
            return
        }
        pendingDeleteTaskId.value = taskId
    }

    public func cancelDeleteDownloadedFile(): Unit {
        pendingDeleteTaskId.value = ""
    }

    /** 确认删除：删磁盘文件 + 移除记录 + 落盘。 */
    public func confirmDeleteDownloadedFile(): Unit {
        let taskId = pendingDeleteTaskId.value
        pendingDeleteTaskId.value = ""
        let target = match (downloadTaskById(taskId)) {
            case Some(item) => item
            case None =>
                showToastNow("找不到这条下载记录")
                return
        }
        let path = downloadPathOf(target)
        let removed = deleteFileQuietly(path)
        removeDownloadItem(taskId)
        persistDownloadHistory()
        if (removed) {
            showToastNow("已删除文件：${target.title}", kind: ToastKind.Success)
        } else {
            showToastNow("文件已不存在，已移除这条记录", kind: ToastKind.Info)
        }
    }

    /** 待确认删除的那条记录（弹窗渲染用）。 */
    public func pendingDeleteItem(): ?DownloadItem {
        downloadTaskById(pendingDeleteTaskId.value)
    }

    /* -------------------------------------------------- 全局快捷键 */

    /**
     * Esc 的优先级：从最上层浮层开始关。
     *
     * 顺序：目录选择器 → 搜索筛选面板 → 搜索历史 → 下载菜单 → 登录框 → 详情 → 书单详情 → 退出搜索。
     * 返回 true 表示按键被消费；调用方据此决定是否继续往下传。
     */
    public func handleEscapeShortcut(): Bool {
        if (folderPickerOpen.value) {
            closeFolderPicker()
            return true
        }
        if (shortcutHelpOpen.value) {
            closeShortcutHelp()
            return true
        }
        if (!pendingRemoveAccountId.value.isEmpty()) {
            cancelRemoveAccount()
            return true
        }
        if (clearRecordsConfirmOpen.value) {
            cancelClearFinishedDownloads()
            return true
        }
        if (profileEditOpen.value) {
            closeProfileEdit()
            return true
        }
        if (accountNoteOpen.value) {
            closeAccountNoteDialog()
            return true
        }
        if (favoritesSelectMode.value) {
            exitFavoritesSelectMode()
            return true
        }
        if (searchFilterOpen.value) {
            searchFilterOpen.value = false
            return true
        }
        if (searchHistoryOpen.value) {
            searchHistoryOpen.value = false
            return true
        }
        if (bookMenuOpen.value || bookMenuClosing.value) {
            closeBookMenu()
            return true
        }
        if (downloadMenuOpen.value) {
            closeDownloadMenu()
            return true
        }
        if (loginDialogOpen.value) {
            closeLoginDialog()
            return true
        }
        if (detailOpen.value) {
            closeDetail()
            return true
        }
        if (booklistOpen.value) {
            closeBooklist()
            return true
        }
        if (!lastKeyword.value.isEmpty()) {
            searchGeneration += 1
            resetSearchState()
            setRootTab(TAB_HOME)
            return true
        }
        false
    }

    /** Ctrl+R：按当前页面重新加载列表数据（二级页面请先 Esc 返回）。 */
    public func reloadCurrentPage(): Unit {
        if (detailOpen.value || booklistOpen.value) {
            showToastNow("当前页面不支持直接刷新；按 Esc 返回后再试", kind: ToastKind.Info)
            return
        }
        if (!lastKeyword.value.isEmpty()) {
            submitSearch()
            return
        }
        if (tab.value == TAB_FAVORITES) {
            invalidateFavorites()
            loadFavorites()
            return
        }
        if (tab.value == TAB_BOOKLISTS) {
            loadBooklists()
            return
        }
        reloadPopular()
    }

    /* -------------------------------------------------- 网络封面 */

    /**
     * 返回封面本地路径；未命中时安排后台下载+解码并返回 None。
     *
     * 缓存命中也要排一次解码：文件在磁盘上不等于有像素。
     */
    public func imagePath(url: String, kind: SelineImageKind): Option<String> {
        if (url.isEmpty()) {
            return None
        }
        let imageStore = match (this.store) {
            case Some(value) => value
            case None => return None
        }
        let cached = imageStore.fastPath(url, kind)
        if (cached.isSome()) {
            scheduleDecode(cached.getOrThrow(), url)
            return cached
        }
        scheduleImageFetch(url, kind, imageStore)
        Option<String>.None
    }

    /** 诊断用：当前缓存了多少张封面纹理（每张 ~0.5MB VRAM，看是否无上限增长）。 */
    public func coverTextureCount(): Int64 {
        Int64(coverTextures.size)
    }

    /** 诊断用：后台已解码、等待上传的图片数。 */
    public func decodedImageCount(): Int64 {
        Int64(decodedImages.size)
    }

    /** 已建好的封面纹理（顺带记下"这一帧还在用"，供 LRU 淘汰）。 */
    public func coverTexture(url: String): Option<SelineImageTexture> {
        match (coverTextures.get(url)) {
            case Some(texture) =>
                coverTextureLastUsed[url] = frameCounter
                Some(texture)
            case None => None
        }
    }

    /*
     * 纹理上传预算：一屏几十张封面同时解好时，若同一帧全部上传，单帧会被
     * 纹理创建/拷贝拖到几十毫秒（滚动时就表现为一顿一顿的）。每帧只上传
     * 固定数量，其余先画占位图、下一帧继续，帧时间就平稳了。
     */
    private var textureUploadsThisFrame: Int64 = 0
    private let TEXTURE_UPLOADS_PER_FRAME: Int64 = 3
    /** 本帧纹理上传总耗时（毫秒；诊断用，实测每次 <1ms）。 */
    public var diagUploadMs: Float32 = 0.0

    /** 帧回调开头调用：重置本帧纹理上传预算。 */
    public func beginFrameTextureBudget(): Unit {
        textureUploadsThisFrame = 0
    }

    /** 本帧是否还能再上传一张纹理（用于封面/头像等按需纹理）。 */
    public func canUploadTextureThisFrame(): Bool {
        textureUploadsThisFrame < TEXTURE_UPLOADS_PER_FRAME
    }

    /** 记一次本帧纹理上传。 */
    public func noteTextureUpload(): Unit {
        textureUploadsThisFrame += 1
    }

    /** 取后台解好的像素（取出即删，避免长期占内存）。 */
    public func takeDecodedImage(url: String): Option<DecodedImage> {
        match (decodedImages.get(url)) {
            case Some(value) =>
                decodedImages.remove(url)
                Some(value)
            case None => None
        }
    }

    /** 记住一张解码结果，并按上限淘汰最旧的（没人来取的老结果先丢，需要时重新解码）。 */
    private func rememberDecodedImage(url: String, image: DecodedImage): Unit {
        if (decodedImages.contains(url)) {
            decodedImages[url] = image
            return
        }
        decodedImages[url] = image
        decodedImageOrder.add(url)
        while (decodedImagesOverCap(Int64(decodedImages.size), cap: DECODED_IMAGE_CAP)) {
            if (decodedImageOrder.isEmpty()) {
                return
            }
            let oldest = decodedImageOrder.remove(at: 0)
            // 顺序表里可能有"已经被 take 走"的陈旧条目，跳过即可
            let _ = decodedImages.remove(oldest)
        }
    }

    /** 记住新纹理（同时清掉下载标记）。 */
    public func rememberCoverTexture(url: String, texture: SelineImageTexture): Unit {
        // 纹理的生命周期归 chui 的 managed resources：它在 window.close() **之前**
        // 统一 close()，避免渲染器销毁后再 SDL_DestroyTexture（会导致堆损坏）。
        match (this.app) {
            case Some(value) => value.manage(texture)
            case None => ()
        }
        coverTextures[url] = texture
        coverTextureLastUsed[url] = frameCounter
        pendingImages.remove(url)
        evictCoverTexturesIfNeeded()
    }

    /**
     * 封面纹理超过上限时按 LRU 淘汰（只淘汰"闲置了一会儿"的，避免刚画过的被踢掉导致闪烁）。
     *
     * 到上限时若没有闲置项（全都刚用过），就按最久未用淘汰，保证内存**有硬上限**。
     */
    private func evictCoverTexturesIfNeeded(): Unit {
        if (Int64(coverTextures.size) <= coverTextureCap) {
            return
        }
        let cutoff = coverTextureEvictionCutoff(frameCounter)
        // 先删明显闲置的
        let victims = ArrayList<String>()
        for ((url, used) in coverTextureLastUsed) {
            if (shouldEvictCoverTexture(used, cutoff)) {
                victims.add(url)
            }
        }
        for (url in victims) {
            dropCoverTexture(url)
        }
        // 还是超上限：按最久未用继续删，直到回到上限
        while (Int64(coverTextures.size) > coverTextureCap) {
            var oldestUrl = ""
            var oldestFrame = Int64.Max
            for ((url, used) in coverTextureLastUsed) {
                if (used < oldestFrame) {
                    oldestFrame = used
                    oldestUrl = url
                }
            }
            if (oldestUrl.isEmpty()) {
                return
            }
            dropCoverTexture(oldestUrl)
        }
        writeDebugLog("cover textures evicted: now=${coverTextures.size} cap=${coverTextureCap}")
    }

    /** 关闭并移除一张封面纹理（纹理归 chui managed resources，close 幂等）。 */
    private func dropCoverTexture(url: String): Unit {
        match (coverTextures.remove(url)) {
            case Some(texture) =>
                try {
                    texture.close()
                } catch (_: Exception) {
                    ()
                }
            case None => ()
        }
        coverTextureLastUsed.remove(url)
        // 允许下次需要时重新下载/解码
        pendingImages.remove(url)
    }

    private func scheduleDecode(path: String, url: String): Unit {
        if (coverBlocked(url) || pendingImages.contains(url) ||
            decodedImages.contains(url) || coverTextures.contains(url)) {
            return
        }
        pendingImages[url] = true
        enqueueImageJob(ImageJob(ImageJobKind.DecodeCached, url, path, SelineImageKind.Cover))
    }

    private func scheduleImageFetch(url: String, kind: SelineImageKind,
        imageStore: SelineImageStore): Unit {
        if (coverBlocked(url) || pendingImages.contains(url)) {
            return
        }
        // 同时压太多 HTTPS 请求会拖慢整体（底层 TLS 在部分环境下还不稳定），
        // 限制并发，其余任务排队由固定 worker 顺序处理。
        if (activeFetches >= IMAGE_FETCH_LIMIT) {
            return
        }
        match (this.client) {
            case Some(_) => ()
            case None => return
        }
        pendingImages[url] = true
        activeFetches += 1
        enqueueImageJob(ImageJob(ImageJobKind.FetchAndDecode, url, "", kind))
    }

    private func enqueueImageJob(job: ImageJob): Unit {
        startImageWorkers()
        synchronized(imageQueueLock) {
            while (Int64(imageQueue.size) >= IMAGE_QUEUE_CAP) {
                let dropped = imageQueue[0]
                imageQueue.remove(at: 0)
                // 丢掉的任务要"解除占位"，否则它的 url 永远标记为 pending、再也不会重试
                pendingImages.remove(dropped.url)
                match (dropped.kind) {
                    case ImageJobKind.FetchAndDecode =>
                        if (activeFetches > 0) {
                            activeFetches -= 1
                        }
                    case _ => ()
                }
            }
            imageQueue.add(job)
        }
    }

    /** 固定 worker：线程数恒定，下载/解码都走队列，不再每张图 spawn 一个线程。 */
    private func startImageWorkers(): Unit {
        if (imageWorkersStarted) {
            return
        }
        imageWorkersStarted = true
        writeDebugLog("image workers: ${IMAGE_WORKERS} (fetch limit ${IMAGE_FETCH_LIMIT})")
        var index: Int64 = 0
        while (index < IMAGE_WORKERS) {
            let worker = spawn {=> imageWorkerLoop() }
            imageWorkerFutures.add(worker)
            index += 1
        }
    }

    private func imageWorkerLoop(): Unit {
        while (true) {
            var job: ?ImageJob = None
            var stop = false
            synchronized(imageQueueLock) {
                if (!imageQueue.isEmpty()) {
                    job = Some(imageQueue[0])
                    imageQueue.remove(at: 0)
                } else if (imageWorkersStopped) {
                    stop = true
                }
            }
            match (job) {
                case Some(value) =>
                    try {
                        runImageJob(value)
                    } catch (_: Exception) {
                        ()
                    }
                case None =>
                    if (stop) {
                        synchronized(imageWorkerExitLock) {
                            imageWorkersExited += 1
                        }
                        return
                    }
                    sleep(8 * Duration.millisecond)
            }
        }
    }

    private func runImageJob(job: ImageJob): Unit {
        match (job.kind) {
            case ImageJobKind.DecodeCached =>
                let decoded = decodeImageFile(job.path)
                postToUi({=> finishImageDecode(job, decoded) })
            case ImageJobKind.FetchAndDecode =>
                let clientBox = match (this.client) {
                    case Some(value) => value
                    case None =>
                        postToUi({=> finishImageFetch(job, Option<DecodedImage>.None) })
                        return
                }
                let storeValue = match (this.store) {
                    case Some(value) => value
                    case None =>
                        postToUi({=> finishImageFetch(job, Option<DecodedImage>.None) })
                        return
                }
                let result = storeValue.fetchDecoded(job.url, job.imageKind, {link =>
                    try {
                        Some(clientBox.value.fetchBytes(link))
                    } catch (_: ZlibError) {
                        Option<Array<Byte>>.None
                    }
                })
                postToUi({=> finishImageFetch(job, result) })
        }
    }

    /** 下载+解码完成（UI 线程）：存像素或标记失败。 */
    private func finishImageFetch(job: ImageJob, result: ?DecodedImage): Unit {
        pendingImages.remove(job.url)
        if (activeFetches > 0) {
            activeFetches -= 1
        }
        match (result) {
            case Some(image) =>
                rememberDecodedImage(job.url, image)
            case None =>
                noteCoverFailure(job.url)
        }
    }

    /** 纯解码完成（UI 线程）：存像素；缓存损坏删掉重下一次。 */
    private func finishImageDecode(job: ImageJob, decoded: ?DecodedImage): Unit {
        match (decoded) {
            case Some(image) =>
                rememberDecodedImage(job.url, image)
                pendingImages.remove(job.url)
            case None =>
                pendingImages.remove(job.url)
                let retries = match (decodeRetries.get(job.url)) {
                    case Some(value) => value
                    case None => 0
                }
                if (retries < 1) {
                    decodeRetries[job.url] = retries + 1
                    try {
                        remove(Path(job.path))
                    } catch (_: Exception) {
                        ()
                    }
                    match (this.store) {
                        case Some(storeValue) =>
                            scheduleImageFetch(job.url, SelineImageKind.Cover, storeValue)
                        case None => ()
                    }
                } else {
                    noteCoverFailure(job.url)
                }
        }
    }
    /* -------------------------------------------------- UI 线程投递 */

    /** 把一段状态更新投递到 UI 线程执行（窗口未建好时丢弃）。 */
    private func postToUi(action: () -> Unit): Unit {
        match (app) {
            case Some(value) =>
                try {
                    let _ = value.postToUi(action)
                } catch (_: Exception) {
                    ()
                }
            case None => ()
        }
    }
}

/** 批量取消收藏的计数容器（闭包不能捕获 `var`，只能捕获不可变引用 + 可变字段）。 */
private class BatchUnfavoriteCounts {
    var done: Int64 = 0
    var failed: Int64 = 0
}
