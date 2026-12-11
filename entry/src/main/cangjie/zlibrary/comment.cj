/**
 * Created on 2026/12/10
 */
package ohos_app_cangjie_entry.zlibrary

import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import zlibraryAPI4CJ.*

/**
 * 评论作者的 ArkTS 绑定。
 *
 * papi 评论接口把用户信息内嵌在每条评论的 `user` 里，所以它只能作为
 * `BookCommentArk.user` 的子对象出现，由 [BookCommentArk.fromCJ] 内部创建。
 */
@Interop[ArkTS]
public class CommentUserArk {
    public var name: String = ""
    public var avatar: String = ""
    public var cover: String = ""
    /** 用户主页 hash（拼 `/profile/{id}/{hash}` 用）。 */
    public var hash: String = ""
    public var isPremium: Bool = false
    public var isCurrentUser: Bool = false
    public var isAdmin: Bool = false

    /** 对应的仓颉原始对象。 */
    var cjValue: CommentUser = CommentUser()

    /** 从仓颉 `CommentUser` 构造 ArkTS 对象。仅仓颉侧使用。 */
    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: CommentUser): CommentUserArk {
        let r = CommentUserArk()
        r.name = cjv.name
        r.avatar = cjv.avatar
        r.cover = cjv.cover
        r.hash = cjv.hash
        r.isPremium = cjv.isPremium
        r.isCurrentUser = cjv.isCurrentUser
        r.isAdmin = cjv.isAdmin
        r.cjValue = cjv
        r
    }

    public CommentUserArk() {}
}

/**
 * 单条评论的 ArkTS 绑定。
 *
 * 与 `BookInfoArk` 的约定一致：字段一律 `public var` + 默认值，
 * 原始对象存在 `cjValue` 里，方便仓颉侧后续做回复/点赞等操作。
 */
@Interop[ArkTS]
public class BookCommentArk {
    public var id: Int64 = 0
    /** 评论对象类型：`book` / `booklist`。 */
    public var objectType: String = ""
    /** 被评论对象的 id（书 id / 书单 id）。 */
    public var objectId: Int64 = 0
    /** 父评论 id；`0` 表示顶层评论。 */
    public var parentId: Int64 = 0
    public var userId: Int64 = 0
    public var text: String = ""
    /** 绝对时间（`2023-11-03 16:41:00`，站点本地时区）。 */
    public var date: String = ""
    /** 相对时间（`3年前`）。 */
    public var dateRelative: String = ""
    public var user: CommentUserArk = CommentUserArk()
    /** 点赞数（来自 `reactionsInfo`，可能为 0）。 */
    public var likes: Int64 = 0
    /** 当前账号是否点过赞。 */
    public var liked: Bool = false

    /** 对应的仓颉原始对象。 */
    var cjValue: BookComment = BookComment()

    /** 从仓颉 `BookComment` 构造 ArkTS 对象。仅仓颉侧使用。 */
    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BookComment): BookCommentArk {
        let r = BookCommentArk()
        r.id = cjv.id
        r.objectType = cjv.objectType
        r.objectId = cjv.objectId
        r.parentId = cjv.parentId
        r.userId = cjv.userId
        r.text = cjv.text
        r.date = cjv.date
        r.dateRelative = cjv.dateRelative
        r.user = CommentUserArk.fromCJ(cjv.user)
        r.likes = cjv.likes
        r.liked = cjv.liked
        r.cjValue = cjv
        r
    }

    public BookCommentArk() {}

    /** 是否是对某条评论的回复。 */
    public func isReply(): Bool {
        parentId != 0
    }

    /** 展示用时间：优先相对时间（`3年前`），没有则回退绝对时间。 */
    public func timeText(): String {
        if (!dateRelative.isEmpty()) {
            return dateRelative
        }
        date
    }
}

/**
 * 一页评论的 ArkTS 绑定。
 *
 * 服务端忽略 `limit`（实测固定最多 100 条），分页只能靠 `offset` 递增，
 * 所以这里把 `nextOffset` 一并暴露给 ArkTS，避免前端自己算步长。
 */
@Interop[ArkTS]
public class BookCommentsPageArk {
    public var comments: JSArrayEx<BookCommentArk> = JSArrayEx<BookCommentArk>(Array<BookCommentArk>())
    /** 该书是否关闭了评论。 */
    public var commentsDisabled: Bool = false
    /** 下一页的 offset（本页为空时为 0）。 */
    public var nextOffset: Int64 = 0
    /** 请求本页时使用的 offset。 */
    public var offset: Int64 = 0
    public var size:Int64 = 0

    public BookCommentsPageArk() {}

    /**
     * 从仓颉 `BookCommentsPage` 构造 ArkTS 对象。
     *
     * @param cjValue 原始评论页
     * @param offset 本次请求用的 offset，用于算 `nextOffset`
     */
    @Interop[ArkTS, Invisible]
    public static func fromCJ(cjv: BookCommentsPage, offset: Int64): BookCommentsPageArk {
        let r = BookCommentsPageArk()
        r.comments = JSArrayEx<BookCommentArk>(cjv.comments.toArray().map({v=>BookCommentArk.fromCJ(v)}))
        r.commentsDisabled = cjv.commentsDisabled
        r.nextOffset = cjv.nextOffset(offset)
        r.offset = offset
        r.size = cjv.size()
        r
    }

    /** 本页是否没有评论。 */
    public func isEmpty(): Bool {
        size == 0
    }
}
