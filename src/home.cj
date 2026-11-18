/*
 * 热门页（一级页面）与图书卡片。
 *
 * 卡片是自绘控件：封面走 `drawBookCover`（后台下载/解码，UI 线程上传纹理），
 * 标题按可用宽度截断，整卡可点击进入详情页。
 */
package seline_read

import std.collection.ArrayList
import chui.*
import zlibraryAPI4CJ.core.*
import seline_ui.*

let BOOK_CELL_W: Float32 = 167.0

/** 热门页：页头 + 自适应网格。 */
func homePage(state: AppState): Unit {
    // 首页不要页头、不要常驻刷新按钮：直接一墙封面。
    // 只有获取失败时才出现错误块 + 「重试」（用户明确要求）。
    // 不论成功/失败/空，页面结构都保持同一个滚动容器（和书单页一致）：
    // 这样任何状态下页面都能正常滚到内容底部，不会出现"这一屏滚不动"。
    // 客户端没建好（断网/超时）时也要进"失败"态：否则骨架永远转
    let failedOnEmpty = (!state.error.value.isEmpty() || state.clientStalled.value) &&
        state.popular.value.isEmpty() && !state.loading.value
    VStack(spacing: vp(0.0)) {
        pageScrollView(scrollState: state.homeScroll) {
            VStack(spacing: vp(SELINE_SPACE_MD)) {
                // 最近阅读放在最上面：回访比"重新找一本"更常见。
                // 不想要这排的人可以在设置里关掉（配置项 showRecents）。
                if (state.showRecents.value) {
                    recentSection(state)
                }
                let failed = !state.error.value.isEmpty()
                if (failedOnEmpty) {
                    VStack(spacing: vp(0.0)) {
                        if (!state.isClientReady() && state.clientStalled.value) {
                            clientStalledCard(state)
                        } else {
                            errorStateCard("没能加载热门图书", state.error.value,
                                retry: Some({=> state.retryHomeLoad()}), busy: state.loading.value)
                        }
                    }.padding(0.0, 72.0, 0.0, 0.0)
                } else {
                    // 列表已经有内容、只是这次刷新失败：紧凑横幅
                    if (failed) {
                        state.toastIfChanged(state.error.value)
                    }
                    if (state.forceSkeleton.value ||
                        (state.loading.value && state.popular.value.isEmpty())) {
                        bookSkeletonGrid(count: 12)
                    } else {
                        bookGrid(state, state.popular.value, limit: state.popularVisible.value)
                    }
                    if (state.popularVisible.value < Int64(state.popular.value.size)) {
                        LoadMoreNotice(trigger: {=> state.showMorePopular()})
                    }
                    if (!state.loading.value && state.popular.value.isEmpty() && !failed) {
                        emptyBlock("cloud", "没有拿到热门图书", "检查站点状态后再试")
                    }
                }
            }.padding(PAGE_PAD, SELINE_SPACE_MD, PAGE_PAD, 32.0)
        }
    }.fillWidth().fillHeight()
}

/** 书脊网格：列数随窗口宽度自适应；`limit > 0` 时只渲染前 N 张（懒加载用）。 */
func bookGrid(state: AppState, items: ArrayList<BookCell>, limit!: Int64 = -1,
    unfavorite!: Bool = false, selectable!: Bool = false): Unit {
    if (items.isEmpty()) {
        return
    }
    let total = Int64(items.size)
    let count = if (limit > 0 && limit < total) { limit } else { total }
    AdaptiveGrid(BOOK_CELL_W, minColumns: 2, maxColumns: 10) {
        var index: Int64 = 0
        for (item in items) {
            if (index >= count) {
                break
            }
            BookCard(state, item, unfavorite: unfavorite, selectable: selectable)
            index += 1
        }
    }.spacing(SELINE_SPACE_MD, SELINE_SPACE_MD)
}



/** 卡片圆角；封面圆角 = 卡片圆角 - 内边距，两段圆弧才同心。 */
let BOOK_CARD_RADIUS: Float32 = 14.0
/**
 * 卡片列宽（见书单页同名注释）：167 让侧栏收起/展开都是 6 列，
 * 切换侧栏时列表不会重排、也不会有一批新卡片进入视口触发文字首绘。
 */
let BOOK_CARD_PAD: Float32 = 8.0

/** 一本书的卡片。 */
class BookCard <: Widget {
    private let state: AppState
    private let cell: BookCell
    /**
     * 收藏页专用：封面右上角画「取消收藏」星钮。
     *
     * 放进卡片本身而不是另做一个收藏专用卡片：网格/懒加载/骨架/深色适配全复用，
     * 只是多一个可点区域（手机没有 hover，所以按钮常显）。
     */
    private let unfavorite: Bool
    /** 收藏页多选模式：封面右上角画勾选圈，点卡片是"选中/取消选中"。 */
    private let selectable: Bool
    private var frame = Rect.zero()
    private var hovered = false
    private var unfavHovered = false

    init(state: AppState, cell: BookCell, unfavorite!: Bool = false,
        selectable!: Bool = false) {
        this.state = state
        this.cell = cell
        this.unfavorite = unfavorite
        this.selectable = selectable
        emit(this)
    }

    public func measure(_: UiContext, available: Size): Size {
        let width = if (available.w > Float32(0.0) && available.w < Float32.Max) {
            available.w
        } else {
            Float32(180.0)
        }
        Size(width, width / BOOK_COVER_ASPECT + 62.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    /** 多选模式的勾选圈矩形（和星钮同一位置，两者不会同时出现）。 */
    private func selectRect(): Rect {
        unfavRect()
    }

    /** 「取消收藏」星钮的矩形：贴在封面右上角。 */
    private func unfavRect(): Rect {
        let coverW = frame.w - BOOK_CARD_PAD * 2.0
        let size: Float32 = 26.0
        Rect(frame.x + BOOK_CARD_PAD + coverW - size - 6.0,
            frame.y + BOOK_CARD_PAD + 6.0, size, size)
    }

    public func draw(ctx: UiContext): Unit {
        // 视口外的卡片不画（长列表滚动时最有效的一刀）。
        if (!visibleInViewport(ctx, frame)) {
            return
        }
        let theme = selineTheme()
        let palette = theme.palette
        // 卡片必须有一层比内容面板更亮的底色（同 seline_bili 的 surfaceRaised），
        // 否则卡片与页面同色，圆角和卡片边界完全看不出来。
        let fill = if (hovered) { palette.surfaceHover } else { palette.surfaceRaised }
        paintSurface(ctx.renderer, frame, fill, BOOK_CARD_RADIUS)
        let coverW = frame.w - BOOK_CARD_PAD * 2.0
        let coverH = coverW / BOOK_COVER_ASPECT
        let cover = Rect(frame.x + BOOK_CARD_PAD, frame.y + BOOK_CARD_PAD, coverW, coverH)
        // 封面圆角 = 卡片圆角 - 内边距，两条圆弧同心
        drawBookCover(ctx, state, cell.cover, cover, BOOK_CARD_RADIUS - BOOK_CARD_PAD)
        // 「已收藏」星标：封面左上角。浏览热门/搜索结果时一眼看出哪些已经收过，
        // 避免重复点开详情再收藏。收藏页本身不用画（每本都是收藏），多选模式也不画。
        if (!unfavorite && !selectable && state.isFavoriteBook(cell.id)) {
            let badgeSize: Float32 = 22.0
            let badge = Rect(cover.x + 6.0, cover.y + 6.0, badgeSize, badgeSize)
            paintSurface(ctx.renderer, badge, Color.rgba(0, 0, 0, 130), badgeSize * 0.5)
            drawGlyph(ctx.renderer, "star",
                centeredSquare(badge.centerX(), badge.centerY(), 13.0),
                Color.rgba(255, 214, 102, 240), 1.0)
        }
        // 多选模式：封面右上角勾选圈（选中 = 实心强调色 + 勾；未选 = 半透明空心圈）
        if (selectable) {
            let target = selectRect()
            let selected = state.isFavoriteSelected(cell.id)
            if (selected) {
                paintSurface(ctx.renderer, target, palette.accent, target.w * 0.5)
                drawGlyph(ctx.renderer, "check",
                    centeredSquare(target.centerX(), target.centerY(), 14.0),
                    Color.rgba(255, 255, 255, 235), 1.0)
            } else {
                // 未选中：深色描边 + 白色内芯的"空心圈"。
                // 纯白半透明圈在白色封面上完全看不见；纯黑圈在深色封面上又像脏点。
                paintSurface(ctx.renderer, target, Color.rgba(0, 0, 0, 120), target.w * 0.5)
                let inner = Rect(target.x + 3.0, target.y + 3.0, target.w - 6.0, target.h - 6.0)
                paintSurface(ctx.renderer, inner, Color.rgba(255, 255, 255, 225),
                    inner.w * 0.5)
            }
        }
        // 收藏页：封面右上角「取消收藏」（深色圆底 + 星，hover 变红提示是"移除"）
        if (unfavorite) {
            let target = unfavRect()
            let tint = if (unfavHovered) { palette.danger } else { palette.text }
            paintSurface(ctx.renderer, target, Color.rgba(0, 0, 0, 120), target.w * 0.5)
            drawGlyph(ctx.renderer, "star",
                centeredSquare(target.centerX(), target.centerY(), 15.0), tint, 1.0)
        }
        // 滚动中的帧只画封面：文字 shaping 是滚动帧的大头，跟手优先；停下就补字
        if (state.isFastScrolling()) {
            return
        }
        // 文字首绘受每帧预算限制（同书单卡）：没轮到的这一帧只画封面，下一帧补
        if (!state.grantCardText(cell.warmKey)) {
            ctx.requestFrame()
            return
        }
        let textX = cover.x
        let titleY = cover.y + cover.h + 8.0
        let titleStyle = selineFontStyle(bold: true)
        // 按实际像素宽度截断（结果缓存），避免混排时超出卡片
        let title = state.fittedText(ctx, cell.title, coverW, theme.fontLabel, true,
            theme.fontFamily)
        let author = if (cell.author.isEmpty()) { "未知作者" } else { cell.author }
        let authorText = state.fittedText(ctx, author, coverW, theme.fontCaption, false,
            theme.fontFamily)
        // 文本裁剪到卡片内：即使测量误差/字体回退，也不会"飞"出卡片
        ctx.renderer.pushClip(Rect(frame.x, titleY, frame.w, frame.bottom() - titleY))
        paintText(ctx.renderer, title, Rect(textX, titleY, coverW, 18.0), palette.text,
            theme.fontLabel, style: titleStyle, family: theme.fontFamily)
        paintText(ctx.renderer, authorText, Rect(textX, titleY + 20.0, coverW, 16.0),
            palette.textMuted, theme.fontCaption, family: theme.fontFamily)
        ctx.renderer.popClip()
    }

    public func handle(_: UiContext, event: UiEvent): Bool {
        match (event) {
            case UiEvent.MouseMove(x, y) =>
                hovered = frame.contains(x, y)
                unfavHovered = unfavorite && unfavRect().contains(x, y)
                false
            case UiEvent.MouseDown(MouseButton.Left, x, y) =>
                if (unfavorite && unfavRect().contains(x, y)) {
                    true
                } else {
                    frame.contains(x, y)
                }
            case UiEvent.MouseUp(MouseButton.Left, x, y) =>
                if (selectable && frame.contains(x, y)) {
                    // 多选模式：整卡都是"切换选中"，不打开详情
                    state.toggleFavoriteSelected(cell.id)
                    true
                } else if (unfavorite && unfavRect().contains(x, y)) {
                    state.removeFavorite(cell.id)
                    true
                } else if (frame.contains(x, y)) {
                    state.openBook(cell)
                    true
                } else {
                    false
                }
            // 右键：弹「打开详情 / 在网页打开 / 收藏」菜单（卡片不用先点开）
            case UiEvent.MouseDown(MouseButton.Right, x, y) =>
                if (frame.contains(x, y)) {
                    state.openBookMenu(cell, x, y)
                    true
                } else {
                    false
                }
            case UiEvent.MouseUp(MouseButton.Right, _, _) => true
            case _ => false
        }
    }

    public func isFlexible(): Bool {
        false
    }

    public func acceptsStretch(_: Axis): Bool {
        false
    }
}
