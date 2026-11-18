/*
 * 首页顶部「最近阅读」横向书带。
 *
 * 用 `ScrollView.horizontalContent(...)`（chui 支持横向画布）而不是自己写拖拽：
 * 滚轮/拖动滚动条都是现成的；高度固定，页面纵向滚动不会被它吃掉。
 *
 * 卡片比首页网格小（96 宽）：这是一条"回访"用的书带，不是主浏览区。
 */
package seline_read

import chui.*
import seline_ui.*

/** 卡片宽度 / 间距 / 高度。 */
let RECENT_CARD_W: Float32 = 96.0
let RECENT_CARD_GAP: Float32 = 10.0
let RECENT_CARD_H: Float32 = 186.0
/** 卡片内边距 / 圆角。 */
private let RECENT_CARD_PAD: Float32 = 6.0
private let RECENT_CARD_RADIUS: Float32 = 10.0

/** 首页「最近阅读」小节：标题 + 清空 + 横向书带；没有记录时整块不出现。 */
func recentSection(state: AppState): Unit {
    let recents = state.recentBooks.value
    if (recents.isEmpty()) {
        return
    }
    let theme = selineTheme()
    // 横向内容宽度：n 张卡 + (n-1) 个间距（末尾不多留一个）
    let contentW = RECENT_CARD_W * Float32(recents.size) +
        RECENT_CARD_GAP * Float32(recents.size - 1)
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            Label("最近阅读").fontSize(theme.fontHeading).bold()
            Label("${recents.size} 本").fontSize(theme.fontCaption).muted()
            Spacer()
            SelineButton("清空", {=> state.clearRecentBooks()}, glyph: "trash",
                kind: SelineButtonKind.Ghost, compact: true)
        }.hug().fillWidth()
        ScrollView(body: {=>
            HStack(spacing: vp(RECENT_CARD_GAP)) {
                for (cell in recents) {
                    RecentBookCard(state, cell)
                }
            }.hug()
        })
            .horizontalContent(contentW)
            // 高度 = 卡片 + 横向滚动条那一条（不预留会被裁掉半截）
            .height(RECENT_CARD_H + 16.0)
    }.hug().fillWidth()
}

/** 最近阅读的一张卡：封面 + 书名 + 作者，整卡可点（点开详情）。 */
class RecentBookCard <: Widget {
    private let state: AppState
    private let cell: BookCell
    private let id: String
    private var frame = Rect.zero()

    /** 「从最近阅读移除」按钮的命中区（封面右上角，跟收藏页的星钮同一位置习惯）。 */
    private func removeRect(): Rect {
        let size: Float32 = 22.0
        Rect(frame.right() - RECENT_CARD_PAD - size - 2.0, frame.y + RECENT_CARD_PAD + 2.0,
            size, size)
    }

    init(state: AppState, cell: BookCell) {
        this.state = state
        this.cell = cell
        this.id = "recent:${cell.id}"
        emit(this)
    }

    public func measure(_: UiContext, _: Size): Size {
        Size(RECENT_CARD_W, RECENT_CARD_H)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        let hovered = ctx.isHovered(id)
        paintSurface(ctx.renderer, frame,
            if (hovered) { palette.surfaceHover } else { palette.surfaceRaised },
            RECENT_CARD_RADIUS)
        let coverW = frame.w - RECENT_CARD_PAD * 2.0
        let cover = Rect(frame.x + RECENT_CARD_PAD, frame.y + RECENT_CARD_PAD, coverW,
            coverW / BOOK_COVER_ASPECT)
        drawBookCover(ctx, state, cell.cover, cover, RECENT_CARD_RADIUS - RECENT_CARD_PAD)
        // 右上角 ✕：从最近阅读里移除（历史不需要二次确认，误删再打开一次就有）
        let remove = removeRect()
        let removeHovered = ctx.isHovered("recent-remove:${cell.id}")
        paintSurface(ctx.renderer, remove,
            if (removeHovered) { palette.danger } else { Color.rgba(0, 0, 0, 110) },
            remove.w * 0.5)
        drawGlyph(ctx.renderer, "close",
            centeredSquare(remove.centerX(), remove.centerY(), 11.0), Color.rgba(255, 255, 255, 235),
            1.0)
        // 滚动中的帧只画封面：文字 shaping 是滚动帧的大头（同首页卡片）
        if (state.isFastScrolling()) {
            return
        }
        let textY = cover.y + cover.h + 6.0
        let title = state.fittedText(ctx, cell.title, coverW, theme.fontCaption, true,
            theme.fontFamily)
        paintText(ctx.renderer, title, Rect(cover.x, textY, coverW, 17.0), palette.text,
            theme.fontCaption, style: selineFontStyle(bold: true),
            family: theme.fontFamily)
        if (!cell.author.isEmpty()) {
            let author = state.fittedText(ctx, cell.author, coverW, theme.fontCaption, false,
                theme.fontFamily)
            paintText(ctx.renderer, author, Rect(cover.x, textY + 18.0, coverW, 16.0),
                palette.textMuted, theme.fontCaption, family: theme.fontFamily)
        }
    }

    public func handle(ctx: UiContext, event: UiEvent): Bool {
        claimHoverIfInside(ctx, event, frame, id, CursorShape.Interactive)
        claimHoverIfInside(ctx, event, removeRect(), "recent-remove:${cell.id}",
            CursorShape.Interactive)
        // ✕ 必须先判：它落在卡片里，顺序反了就永远点不到
        if (handlePointerClick(ctx, event, removeRect(), "recent-remove:${cell.id}",
            {=> state.removeRecentBook(cell.id)}, ink: false)) {
            return true
        }
        handlePointerClick(ctx, event, frame, id, {=> state.openBook(cell)}, ink: false)
    }
}