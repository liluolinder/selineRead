/*
 * 图书详情页（二级页面）：封面 + 元信息 + 下载 + 可选格式 + 简介。
 *
 * 数据由 `AppState.openBook` 在后台拉取，页面只读 State；
 * 首帧直接显示列表项已有的标题/作者/封面，不阻塞打开动作。
 */
package seline_read

import std.collection.{ArrayList, HashMap}
import chui.*
import seline_ui.*

/**
 * 可点击的作者名：点一下搜这位作者的书。
 *
 * 为什么自绘而不是"Label + 点击区"：需要 hover 变色 + 下划线提示，而且自绘只在
 * 自己的文字矩形内吃事件，不会和详情页的滚动/返回手势打架。
 * 作者为空（部分书没有作者信息）时退化成不可点的灰字「未知作者」。
 */
class AuthorLink <: Widget {
    private let state: AppState
    private let name: String
    private let textSize: Float32
    private let centered: Bool
    private let widthLimit: Float32
    private var frame = Rect.zero()
    private var hovered = false

    init(state: AppState, name: String, textSize: Float32, centered!: Bool = false,
        widthLimit!: Float32 = 0.0) {
        this.state = state
        this.name = name
        this.textSize = textSize
        this.centered = centered
        this.widthLimit = widthLimit
        emit(this)
    }

    private func text(): String {
        if (name.trimAscii().isEmpty()) {
            "未知作者"
        } else {
            name
        }
    }

    private func clickable(): Bool {
        !name.trimAscii().isEmpty()
    }

    public func measure(ctx: UiContext, available: Size): Size {
        let theme = selineTheme()
        let textW = ctx.renderer.textWidth(text(), pointSize: textSize)
        var width = textW + 2.0
        if (centered && widthLimit > 0.0) {
            width = min(widthLimit, max(available.w, widthLimit))
        } else if (available.w > 0.0 && available.w < Float32.Max) {
            width = min(max(widthLimit, textW + 2.0), available.w)
        }
        Size(width, textSize + 8.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        // 先按 frame 宽度截断再居中：之前是"按全宽居中"——作者名超长时
        // (frame.w - textW)/2 变成负数，文字从卡片左边一直溢出到右边（手机实测）。
        let limit = if (frame.w > 4.0) { frame.w } else { Float32(4.0) }
        let shown = state.fittedText(ctx, text(), limit, textSize, true, theme.fontFamily)
        let textW = ctx.renderer.textWidth(shown, pointSize: textSize)
        var x = frame.x
        if (centered) {
            x = frame.x + (frame.w - textW) / 2.0
        }
        if (x < frame.x) {
            x = frame.x
        }
        // 可点时悬停变强调色；不可点保持 muted
        let color = if (clickable() && hovered) { palette.accent } else { palette.textMuted }
        paintText(ctx.renderer, shown, Rect(x, frame.y, textW + 2.0, frame.h), color,
            textSize, style: selineFontStyle(), family: theme.fontFamily)
        if (clickable() && hovered) {
            // 悬停下划线：暗示"可以点"
            paintSurface(ctx.renderer,
                Rect(x, frame.y + frame.h - 2.0, textW, 1.0), palette.accent, 0.0)
        }
    }

    public func handle(_: UiContext, event: UiEvent): Bool {
        match (event) {
            case UiEvent.MouseMove(x, y) =>
                hovered = clickable() && frame.contains(x, y)
                false
            case UiEvent.MouseDown(MouseButton.Left, x, y) =>
                clickable() && frame.contains(x, y)
            case UiEvent.MouseUp(MouseButton.Left, x, y) =>
                if (clickable() && frame.contains(x, y)) {
                    state.searchByAuthor(name)
                    true
                } else {
                    false
                }
            case _ => false
        }
    }

    public func isFlexible(): Bool {
        false
    }

    public func acceptsStretch(_: Axis): Bool {
        // 居中的手机版铺满卡片宽度；桌面版按文字宽度自适应
        centered
    }
}

/** 详情页顶部两张卡片的总高度。 */
let DETAIL_TOP_HEIGHT: Float32 = 272.0
/** 卡片内边距 / 圆角。 */
let DETAIL_CARD_PAD: Float32 = 12.0
let DETAIL_CARD_RADIUS: Float32 = 12.0
/** 左右两张卡的宽度分配：封面卡 6 : 简介卡 4。 */
let DETAIL_CARD_LEFT_WEIGHT: Float32 = 6.0
let DETAIL_CARD_RIGHT_WEIGHT: Float32 = 4.0
/** 卡片内可用高度（总高 - 上下内边距）：封面高度取它。 */
let DETAIL_CARD_INNER_H: Float32 = 248.0
/** 手机详情页封面高度（桌面 248 在小屏上太高，标题会被挤到下面）。 */
let MOBILE_DETAIL_COVER_H: Float32 = 200.0
/** 手机「简介」分段里正文的滚动区高度。 */
let MOBILE_DETAIL_DESC_H: Float32 = 320.0
/** 简介滚动区高度（内高 - 「简介」标题行）。 */
let DETAIL_DESC_H: Float32 = 218.0

func detailPage(state: AppState): Unit {
    VStack(spacing: vp(0.0)) {
        detailToolRow(state)
        pageScrollView(scrollState: state.detailScroll, mobileBottomInset: false) {
            VStack(spacing: vp(SELINE_SPACE_MD)) {
                if (!state.detailError.value.isEmpty()) {
                    // 详情失败以前只弹 toast：消失后页面就是"半空"的，也没有重试入口
                    sectionErrorRow(state.detailError.value, {=> state.retryDetail()})
                }
                if (isMobileLayout()) {
                    // 手机：竖排。「简介」不再当右卡（那样会被挤成一条缝，
                    // 见用户反馈截图），而是并进下方分段控件里切换。
                    mobileDetailHero(state)
                    mobileDetailSections(state)
                } else {
                    // 桌面：
                    //   左卡：封面 + 书名 + 作者/元信息
                    //   右卡：简介（与左卡同高，内部可滚动）
                    detailTopCards(state)
                    detailSections(state)
                }
            }.padding(PAGE_PAD, SELINE_SPACE_MD, PAGE_PAD, 32.0)
        }
    }.fillWidth().fillHeight()
}

/** 工具行：返回贴左；收藏、下载贴右。 */
func detailToolRow(state: AppState): Unit {
    HStack(spacing: vp(SELINE_SPACE_SM)) {
        SelineButton("返回", {=> state.closeDetail()}, glyph: "home",
            kind: SelineButtonKind.Ghost, compact: true)
        Spacer()
        // 收藏：星形图标 + 文案，已收藏用实心星并高亮
        SelineButton(if (state.detailSaved.value) { "已收藏" } else { "收藏" },
            {=> state.toggleDetailFavorite()},
            glyph: if (state.detailSaved.value) { "star" } else { "star-o" },
            kind: if (state.detailSaved.value) {
                SelineButtonKind.Secondary
            } else {
                SelineButtonKind.Ghost
            }, compact: true)
        // 发送到 Kindle：只有登录且绑定了 Kindle 邮箱才出现（服务端要求）。
        // 手机顶栏 360 宽放不下第 4 个按钮（会把「下载」挤出去），入口放下载菜单里。
        if (state.canSendToKindle() && !isMobileLayout()) {
            SelineButton(if (state.sendToKindleBusy.value) { "发送中…" } else { "Kindle" },
                {=> state.sendCurrentBookToKindle()}, glyph: "doc",
                kind: SelineButtonKind.Ghost, compact: true,
                busy: state.sendToKindleBusy.value)
        }
        // 网页版：浏览器打开完整页面（简介/评论/加入书架那边更全）。
        // 手机顶栏 360 宽放不下第 4 个按钮，入口改到「下载」菜单里。
        if (!isMobileLayout()) {
            SelineButton("网页", {=> state.openBookWebPage()}, glyph: "globe",
                kind: SelineButtonKind.Ghost, compact: true)
        }
        DownloadMenuButton(state)
    }.hug().fillWidth().padding(PAGE_PAD, 10.0, PAGE_PAD, 2.0)
}

/** 桌面顶部两张卡：封面卡（6）+ 简介卡（4），同高。 */
func detailTopCards(state: AppState): Unit {
    let theme = selineTheme()
    HStack(spacing: vp(SELINE_SPACE_MD)) {
        HStack(spacing: vp(SELINE_SPACE_MD)) {
            DetailCover(state, height: DETAIL_CARD_INNER_H)
            VStack(spacing: vp(SELINE_SPACE_XS)) {
                Label(state.detailTitle.value).fontSize(theme.fontHeading).bold()
                    .wrap()
                // 作者可点：点一下搜这位作者的书（自绘控件，只在文字矩形内吃点击）
                AuthorLink(state, state.detailAuthor.value, theme.fontBody)
                Label(state.detailMeta.value).fontSize(theme.fontCaption).muted()
                Spacer()
            }.flex()
        }.flex(DETAIL_CARD_LEFT_WEIGHT)
            .padding(DETAIL_CARD_PAD)
            .background(theme.palette.surfaceRaised, vp(DETAIL_CARD_RADIUS))
        VStack(spacing: vp(SELINE_SPACE_XS)) {
            Label("简介").fontSize(theme.fontHeading).bold()
            if (state.detailLoading.value &&
                state.detailDescription.value.isEmpty()) {
                descriptionSkeleton()
                ()
            } else if (state.detailDescription.value.isEmpty()) {
                Label("暂无简介").fontSize(theme.fontBody).muted()
                ()
            } else {
                DescriptionScroll(state, DETAIL_DESC_H)
                ()
            }
        }.flex(DETAIL_CARD_RIGHT_WEIGHT)
            .padding(DETAIL_CARD_PAD)
            .background(theme.palette.surfaceRaised, vp(DETAIL_CARD_RADIUS))
    }.height(DETAIL_TOP_HEIGHT).fillWidth()
}

/** 桌面分段：书籍信息 / 书籍评论 / 相关书籍。 */
func detailSections(state: AppState): Unit {
    HStack(spacing: vp(SELINE_SPACE_SM)) {
        SelineSegmented(["书籍信息", "书籍评论", "相关书籍"],
            state.detailSection.value,
            {index => state.selectDetailSection(index)}, minSegment: 96.0)
        Spacer()
    }.hug().fillWidth()
    match (state.detailSection.value) {
        case 0 => bookInfoSection(state)
        case 1 => commentsSection(state)
        case _ => relatedSection(state)
    }
}

/**
 * 手机顶部：封面 + 书名/作者/元信息，单卡横排。
 *
 * 桌面左卡是「封面 + 文字」；手机上封面缩到 200 高，文字占剩余宽度。
 */
func mobileDetailHero(state: AppState): Unit {
    let theme = selineTheme()
    // 竖排：封面居中在上，书名/作者/元信息在下。
    // 横排（封面 + 文字并排）在 390 宽下文字列只有 200 出头，长书名会折成
    // 五六行、把卡片撑破（实测文字溢出到卡片外）。
    // 文字宽度按视口算死，而不是靠 fillWidth 让布局去约束。
    //
    // 为什么：只写 `fillWidth() + wrap()` 时，居中 VStack 的第一遍测量可能拿到
    // 未约束宽度 → 量成"一行高"，实际绘制却折成两三行，多出来的行就溢到下面的
    // 分段按钮底下（用户截图：书名被「信息/简介」那一排压住）。显式宽度后
    // 测量高度 = 绘制高度，长标题也不会和下一块重叠。
    let rawTextWidth = SELINE_WINDOW.width - 2.0 * PAGE_PAD - 2.0 * DETAIL_CARD_PAD
    let textWidth: Float32 = if (rawTextWidth < 160.0) {
        160.0
    } else {
        rawTextWidth
    }
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        HStack(spacing: vp(0.0)) {
            Spacer()
            DetailCover(state, height: MOBILE_DETAIL_COVER_H)
            Spacer()
        }.hug().fillWidth()
        // 封面居中，书名/作者/元信息也跟着居中（用户反馈"书名不居中"）
        Label(state.detailTitle.value).fontSize(theme.fontHeading).bold().wrap()
            .textAlign(TextAlign.Center).width(textWidth)
        AuthorLink(state, state.detailAuthor.value, theme.fontBody, centered: true,
            widthLimit: textWidth)
        Label(state.detailMeta.value).fontSize(theme.fontCaption).muted().wrap()
            .textAlign(TextAlign.Center).width(textWidth)
    }.crossAxisAlignment(CrossAxisAlignment.Center).padding(DETAIL_CARD_PAD)
        .background(theme.palette.surfaceRaised, vp(DETAIL_CARD_RADIUS))
        .fillWidth()
}

/**
 * 手机分段：书籍信息 / 简介 / 书籍评论 / 相关书籍。
 *
 * 「简介」在桌面上是右侧一张独立卡；手机宽度放不下两栏，所以并进这里
 * 一起切换（用户要求："手机端给简介也放到下面 SegmentButton 里面切换"）。
 */
func mobileDetailSections(state: AppState): Unit {
    // ⚠ 每个 segment 的最小宽度是 `max(minSegment, 文字宽 + 30)`：四个四字标签
    // 在 390 宽下天然需要 ~336px，比内容宽 326 还宽 → 控件会向右溢出（用户看到
    // "偏右、不居中"）。手机改用两字标签 + `stretch` 铺满内容宽，四项等分居中。
    SelineSegmented(["信息", "简介", "评论", "相关"],
        state.detailMobileSection.value,
        {index => state.selectDetailMobileSection(index)},
        stretch: true, minSegment: 60.0).fillWidth()
    match (state.detailMobileSection.value) {
        case 0 => bookInfoSection(state)
        case 1 => mobileDescriptionSection(state)
        case 2 => commentsSection(state)
        case _ => relatedSection(state)
    }
}

/** 手机「简介」：整卡排版，正文在卡片内独立滚动（与桌面同一控件）。 */
func mobileDescriptionSection(state: AppState): Unit {
    let theme = selineTheme()
    VStack(spacing: vp(SELINE_SPACE_XS)) {
        Label("简介").fontSize(theme.fontHeading).bold()
        if (state.detailLoading.value && state.detailDescription.value.isEmpty()) {
            descriptionSkeleton()
            ()
        } else if (state.detailDescription.value.isEmpty()) {
            Label("暂无简介").fontSize(theme.fontBody).muted()
            ()
        } else {
            // 手机不嵌内部滚动条：整段简介直接排版完（页面自己滚），
            // 用户明确要求"简介不需要用滚动条，直接渲染完"。
            // 用自绘折行：chui 的 Label 折行没有 CJK 禁则，长简介会出现"，"顶到行首。
            AppWrappedText(state.detailDescription.value, pointSize: theme.fontBody).fillWidth()
            ()
        }
    }.padding(DETAIL_CARD_PAD)
        .background(theme.palette.surfaceRaised, vp(DETAIL_CARD_RADIUS))
        .fillWidth()
}

/** 书籍信息：两列 key/value。 */
func bookInfoSection(state: AppState): Unit {
    let theme = selineTheme()
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        Label("书籍信息").fontSize(theme.fontHeading).bold()
        if (isMobileLayout()) {
            // 手机：单列。两列并排时，长值（ISBN、作者名）会越过中缝压到
            // 右列标签上（用户反馈截图里就是这么糊的）。
            VStack(spacing: vp(SELINE_SPACE_SM)) {
                detailInfoRow("ISBN", state.detailIdentifier.value)
                detailInfoRow("作者", state.detailAuthor.value)
                detailInfoRow("出版社", state.detailPublisher.value)
                detailInfoRow("年份", state.detailYear.value)
                detailInfoRow("版本", state.detailEdition.value)
                detailInfoRow("系列", state.detailSeries.value)
                detailInfoRow("格式", state.detailExtension.value)
                detailInfoRow("语言", state.detailLanguage.value)
                detailInfoRow("页数", state.detailPages.value)
                detailInfoRow("文件大小", state.detailFilesize.value)
            }.hug().fillWidth()
        } else {
            HStack(spacing: vp(SELINE_SPACE_XL)) {
                VStack(spacing: vp(SELINE_SPACE_SM)) {
                    detailInfoRow("ISBN", state.detailIdentifier.value)
                    detailInfoRow("出版社", state.detailPublisher.value)
                    detailInfoRow("年份", state.detailYear.value)
                    detailInfoRow("语言", state.detailLanguage.value)
                    detailInfoRow("页数", state.detailPages.value)
                }.flex()
                VStack(spacing: vp(SELINE_SPACE_SM)) {
                    detailInfoRow("版本", state.detailEdition.value)
                    detailInfoRow("系列", state.detailSeries.value)
                    detailInfoRow("格式", state.detailExtension.value)
                    detailInfoRow("文件大小", state.detailFilesize.value)
                    detailInfoRow("作者", state.detailAuthor.value)
                }.flex()
            }.hug().fillWidth()
        }
    }.hug().fillWidth()
        .padding(12.0)
        .background(theme.palette.surfaceRaised, vp(10.0))
}

/**
 * 书籍信息的一行（key/value），自绘。
 *
 * 原来是两个 `Label`（值还带 `.wrap()`）：书籍信息 10 行 → 20 个 Label，
 * 每帧都要走一遍文本测量/折行，实测这一分段 31ms/帧（评论段才 18ms）。
 * 和设置页 `SettingsRowText` 同一个病、同一个治法：自绘 + 折行结果按宽度缓存。
 */
class DetailInfoRowView <: Widget {
    private let label: String
    private let value: String
    private var frame = Rect.zero()
    private var cachedWidth: Float32 = -1.0
    private var cachedLines = ArrayList<String>()

    init(label: String, value: String) {
        this.label = label
        this.value = value
        emit(this)
    }

    private func labelWidth(): Float32 {
        72.0
    }

    private func gap(): Float32 {
        SELINE_SPACE_SM
    }

    private func lineHeight(): Float32 {
        selineTheme().fontBody + 6.0
    }

    private func valueLines(ctx: UiContext, width: Float32): ArrayList<String> {
        // 值必须吃满剩余宽度才能折行：按单行测量会让长作者名越过卡片右缘
        if (cachedWidth == width) {
            return cachedLines
        }
        let theme = selineTheme()
        cachedLines = wrapTextByWidth(ctx, value, max(40.0, width), theme.fontBody,
            theme.fontFamily)
        cachedWidth = width
        cachedLines
    }

    public func measure(ctx: UiContext, available: Size): Size {
        let width = available.w
        let valueWidth = width - labelWidth() - gap()
        let lines = valueLines(ctx, valueWidth)
        Size(width, lineHeight() * Float32(max(1, Int64(lines.size))))
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        let captionH = theme.fontCaption + 6.0
        paintText(ctx.renderer, label, Rect(frame.x, frame.y, labelWidth(), captionH),
            palette.textMuted, theme.fontCaption, family: theme.fontFamily)
        let valueX = frame.x + labelWidth() + gap()
        let valueWidth = frame.w - labelWidth() - gap()
        let lines = valueLines(ctx, valueWidth)
        let lineH = lineHeight()
        var index: Int64 = 0
        while (index < Int64(lines.size)) {
            let y = frame.y + Float32(index) * lineH
            paintText(ctx.renderer, lines[index], Rect(valueX, y, valueWidth, lineH),
                palette.text, theme.fontBody, family: theme.fontFamily)
            index += 1
        }
    }

    public func handle(_: UiContext, _: UiEvent): Bool {
        false
    }

    public func isFlexible(): Bool {
        false
    }
}

func detailInfoRow(label: String, value: String): Unit {
    DetailInfoRowView(label, if (value.isEmpty()) { "—" } else { value })
}

/** 书籍评论（懒加载：切到本分段才请求）。 */
/** 详情页分段里的错误行：红色说明 + 重试按钮（toast 消失后也能重试）。 */
func sectionErrorRow(message: String, onRetry: () -> Unit): Unit {
    let theme = selineTheme()
    HStack(spacing: vp(SELINE_SPACE_SM)) {
        Label(message).fontSize(theme.fontCaption)
            .foregroundColor(theme.palette.danger).wrap()
        Spacer()
        SelineButton("重试", onRetry, glyph: "refresh",
            kind: SelineButtonKind.Ghost, compact: true)
    }.hug().fillWidth()
}

func commentsSection(state: AppState): Unit {
    let theme = selineTheme()
    state.ensureCommentsLoaded()
    VStack(spacing: vp(SELINE_SPACE_XS)) {
        Label(if (state.comments.value.isEmpty()) {
            "评论"
        } else {
            "评论 ${state.comments.value.size}"
        }).fontSize(theme.fontHeading).bold()
        if (!state.commentsError.value.isEmpty()) {
            // 以前只弹 toast：toast 一消失就只剩空白，用户不知道发生了什么也没法重试。
            sectionErrorRow(state.commentsError.value, {=> state.retryComments()})
        }
        if (state.commentsDisabled.value) {
            Label("本书已关闭评论").fontSize(theme.fontCaption).muted()
        }
        if (state.commentsLoading.value && state.comments.value.isEmpty()) {
            commentSkeleton(rows: 3)
        }
        // 滚动中不再只构造前几条：少建的那几帧内容高度会突然变矮/变高，
        // 滚动位置跟着跳，用户看到的就是"评论一滚一抽"。一律按可见条数完整构建。
        let limit = state.commentsVisible.value
        var shown: Int64 = 0
        for (comment in state.comments.value) {
            if (shown >= limit) {
                break
            }
            commentRow(state, comment)
            shown += 1
        }
        if (!state.commentsLoading.value && state.comments.value.isEmpty() &&
            state.commentsError.value.isEmpty() && !state.commentsDisabled.value) {
            Label("还没有评论").fontSize(theme.fontCaption).muted()
        }
        // 滚到底自动加载：先揭示已加载的，再拉下一段
        if (state.commentsVisible.value < Int64(state.comments.value.size) ||
            state.commentsNextOffset.value > 0) {
            LoadMoreNotice(trigger: {=>
                if (!state.commentsLoading.value) {
                    if (state.commentsVisible.value < Int64(state.comments.value.size)) {
                        state.showMoreComments()
                    } else if (state.commentsNextOffset.value > 0) {
                        state.showToastNow("正在加载更多评论…", kind: ToastKind.Info)
                        state.loadMoreComments()
                    }
                }
            })
        }
    }.hug().fillWidth()
}

/** 相关书籍（懒加载：切到本分段才请求）。 */
func relatedSection(state: AppState): Unit {
    let theme = selineTheme()
    state.ensureRelatedLoaded()
    VStack(spacing: vp(SELINE_SPACE_MD)) {
        Label("相关书籍").fontSize(theme.fontHeading).bold()
        if (!state.detailRelatedError.value.isEmpty()) {
            sectionErrorRow(state.detailRelatedError.value, {=> state.retryRelated()})
        }
        if (state.detailRelatedLoading.value && state.detailRelated.value.isEmpty()) {
            bookSkeletonGrid(count: 12)
        } else if (state.detailRelated.value.isEmpty() &&
            state.detailRelatedError.value.isEmpty()) {
            emptyBlock("cloud", "没有相关书籍", "服务端没有返回相似图书")
        } else {
            bookGrid(state, state.detailRelated.value)
        }
    }.hug().fillWidth()
}
/** 详情页大封面：2:3 固定槽位。 */
class DetailCover <: Widget {
    private let state: AppState
    private let coverHeight: Float32
    private var frame = Rect.zero()

    init(state: AppState, height!: Float32 = 270.0) {
        this.state = state
        this.coverHeight = height
        emit(this)
    }

    public func measure(_: UiContext, _: Size): Size {
        Size(coverHeight * 2.0 / 3.0, coverHeight)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        drawBookCover(ctx, state, state.detailCover.value, frame, 10.0)
    }

    public func handle(_: UiContext, _: UiEvent): Bool {
        false
    }

    public func isFlexible(): Bool {
        false
    }

    public func acceptsStretch(_: Axis): Bool {
        false
    }
}

/** 下载按钮：点击弹出「默认链接 + 可选格式」菜单，并把自身位置写给菜单定位。 */
class DownloadMenuButton <: Widget {
    private let state: AppState
    private var frame = Rect.zero()
    private var hovered = false

    init(state: AppState) {
        this.state = state
        emit(this)
    }

    public func measure(ctx: UiContext, _: Size): Size {
        let theme = selineTheme()
        let textWidth = ctx.renderer.textWidth("下载", pointSize: theme.fontLabel,
            style: selineFontStyle(bold: true), font: None<String>)
        Size(max(100.0, textWidth + 64.0), 34.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
        // 菜单锚点：每帧同步（普通对象，不触发重建）
        state.downloadAnchor.x = rect.x
        state.downloadAnchor.y = rect.y
        state.downloadAnchor.w = rect.w
        state.downloadAnchor.h = rect.h
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        let open = state.downloadMenuOpen.value
        let fill = if (open) {
            palette.accentSoft
        } else if (hovered) {
            palette.surfaceHover
        } else {
            palette.surfaceSunken
        }
        paintSurface(ctx.renderer, frame, fill, 8.0,
            border: if (open) { palette.accent } else { palette.border })
        drawGlyph(ctx.renderer, "download",
            Rect(frame.x + 12.0, frame.centerY() - 8.0, 16.0, 16.0), palette.accent,
            1.0)
        let label = state.detailDownloadStateLabel()
        paintText(ctx.renderer, label,
            Rect(frame.x + 34.0, frame.y, frame.w - 58.0, frame.h), palette.text,
            theme.fontLabel, style: selineFontStyle(bold: true), family: theme.fontFamily)
        drawGlyph(ctx.renderer, "chevron_down_fill",
            Rect(frame.right() - 22.0, frame.centerY() - 6.0, 12.0, 12.0),
            palette.textMuted, 1.0)
    }

    public func handle(_: UiContext, event: UiEvent): Bool {
        match (event) {
            case UiEvent.MouseMove(x, y) =>
                hovered = frame.contains(x, y)
                false
            case UiEvent.MouseDown(MouseButton.Left, x, y) =>
                frame.contains(x, y)
            case UiEvent.MouseUp(MouseButton.Left, x, y) =>
                if (frame.contains(x, y)) {
                    state.toggleDownloadMenuOrPrompt()
                    true
                } else {
                    false
                }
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
/** 一条评论：作者 / 相对时间 / 点赞 + 正文（自动换行）。 */
/**
 * 一条评论（**自绘**）。
 *
 * 为什么不用 Label 组合：每条评论 4~5 个带 `.wrap()` 的 Label，折行要在 chui 的测量阶段
 * 逐行做文本测量；40 条评论时详情页每帧 88ms（`--perf` 实测）。这里把折行结果缓存起来，
 * `measure` 只算行数乘行高，`draw` 直接 paintText 逐行画，构建期不再做文本测量。
 */
class CommentRowView <: Widget {
    private let state: AppState
    private let comment: CommentCell
    private var frame = Rect.zero()
    /** 本帧折好的正文/父评论行（measure 里填，draw 里用）。 */
    private var bodyLines = ArrayList<String>()
    private var parentLines = ArrayList<String>()
    private var measuredWidth: Float32 = 0.0

    init(state: AppState, comment: CommentCell) {
        this.state = state
        this.comment = comment
        emit(this)
    }

    private func pad(): Float32 {
        12.0
    }

    private func lineHeight(): Float32 {
        selineTheme().fontBody + 7.0
    }

    private func captionHeight(): Float32 {
        selineTheme().fontCaption + 6.0
    }

    /** 头行高度：作者是 fontLabel 粗体，比 caption 高，按它留空间。 */
    private func headerHeight(): Float32 {
        selineTheme().fontLabel + 8.0
    }

    public func measure(ctx: UiContext, available: Size): Size {
        let width = if (available.w > 40.0 && available.w < Float32.Max) {
            available.w
        } else {
            Float32(600.0)
        }
        let theme = selineTheme()
        let inner = width - pad() * 2.0
        measuredWidth = width
        // 折行走 AppState 的短 key 缓存：之前每帧都对长正文重拼长 key + 重哈希，
        // 60 条评论时 GC 每 5 帧一次（详情页 17ms → 25ms）。
        bodyLines = state.cachedCommentLines(ctx, comment.id, "body", comment.text, inner,
            theme.fontBody)
        if (comment.isReply && !comment.parentText.isEmpty()) {
            let parent = state.cachedCommentLines(ctx, comment.id, "parent",
                comment.parentText, inner - 16.0, theme.fontCaption)
            // maxLines(3)：父评论最多三行（和原来的 UI 一致）
            parentLines = ArrayList<String>()
            var index: Int64 = 0
            for (line in parent) {
                if (index >= 3) {
                    break
                }
                parentLines.add(line)
                index += 1
            }
        } else {
            parentLines = ArrayList<String>()
        }
        var height = pad() * 2.0 + headerHeight()
        if (comment.isReply) {
            if (comment.parentText.isEmpty()) {
                height += captionHeight()
            } else {
                height += captionHeight() + captionHeight() * Float32(parentLines.size) + 12.0
            }
        }
        height += lineHeight() * Float32(bodyLines.size)
        Size(width, height)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        if (!visibleInViewport(ctx, frame)) {
            return
        }
        let theme = selineTheme()
        let palette = theme.palette
        paintSurface(ctx.renderer, frame, palette.surfaceRaised, 10.0,
            border: palette.border)
        var y = frame.y + pad()
        let caption = captionHeight()
        let header = headerHeight()
        var x = frame.x + pad()
        // 头行：作者 + 时间 + 赞
        if (comment.isReply) {
            paintText(ctx.renderer, "回复", Rect(x, y, 40.0, header), palette.accent,
                theme.fontCaption, family: theme.fontFamily)
            x += 34.0
        }
        // 头行宽度必须按"卡片可用宽度 - 日期/赞的预留"来夹，否则超长作者名会一路
        // 冲出卡片右边、把日期和赞挤到屏幕外（手机实测）。
        let dateW = ctx.renderer.textWidth(comment.dateRelative, pointSize: theme.fontCaption,
            font: Some(theme.fontFamily))
        let likesText = if (comment.likes > 0) { "· 赞 ${comment.likes}" } else { "" }
        let likesW = if (likesText.isEmpty()) {
            Float32(0.0)
        } else {
            ctx.renderer.textWidth(likesText, pointSize: theme.fontCaption,
                font: Some(theme.fontFamily))
        }
        let authorLimit = commentAuthorWidthLimit(frame.x + frame.w - pad(), x, dateW, likesW)
        let shownAuthor = state.fittedText(ctx, comment.author, authorLimit, theme.fontLabel,
            true, theme.fontFamily)
        // 作者是**粗体**：宽度必须按粗体量，否则日期会压在作者最后一个字上（用户截图）。
        let authorWidth = ctx.renderer.textWidth(shownAuthor, pointSize: theme.fontLabel,
            style: selineFontStyle(bold: true), font: Some(theme.fontFamily))
        paintText(ctx.renderer, shownAuthor, Rect(x, y, authorWidth + 2.0, header),
            palette.text, theme.fontLabel, style: selineFontStyle(bold: true),
            family: theme.fontFamily)
        x += authorWidth + 10.0
        paintText(ctx.renderer, comment.dateRelative, Rect(x, y, dateW + 2.0, header),
            palette.textMuted, theme.fontCaption, family: theme.fontFamily)
        x += dateW + 8.0
        if (!likesText.isEmpty()) {
            paintText(ctx.renderer, likesText, Rect(x, y, likesW + 2.0, header),
                palette.textFaint, theme.fontCaption, family: theme.fontFamily)
        }
        y += caption
        // 父评论块
        if (comment.isReply) {
            if (comment.parentText.isEmpty()) {
                paintText(ctx.renderer, "回复的原评论未在当前已加载的评论中",
                    Rect(frame.x + pad(), y, frame.w - pad() * 2.0, caption),
                    palette.textFaint, theme.fontCaption, family: theme.fontFamily)
                y += caption
            } else {
                let blockTop = y
                let blockHeight = caption + caption * Float32(parentLines.size) + 12.0
                paintSurface(ctx.renderer,
                    Rect(frame.x + pad(), blockTop, frame.w - pad() * 2.0, blockHeight),
                    palette.surfaceSunken, 7.0, border: palette.border)
                paintText(ctx.renderer, "回复 @${comment.parentAuthor}",
                    Rect(frame.x + pad() + 8.0, blockTop + 6.0, frame.w - pad() * 2.0 - 16.0,
                        caption), palette.accent, theme.fontCaption, family: theme.fontFamily)
                var lineY = blockTop + 6.0 + caption
                for (line in parentLines) {
                    paintText(ctx.renderer, line,
                        Rect(frame.x + pad() + 8.0, lineY, frame.w - pad() * 2.0 - 16.0,
                            caption), palette.textMuted, theme.fontCaption,
                        family: theme.fontFamily)
                    lineY += caption
                }
                y = blockTop + blockHeight
            }
        }
        // 正文
        let lineH = lineHeight()
        for (line in bodyLines) {
            paintText(ctx.renderer, line,
                Rect(frame.x + pad(), y, frame.w - pad() * 2.0, lineH),
                palette.text, theme.fontBody, family: theme.fontFamily)
            y += lineH
        }
    }

    public func handle(_: UiContext, _: UiEvent): Bool {
        false
    }
}

func commentRow(state: AppState, comment: CommentCell): Unit {
    CommentRowView(state, comment)
}

/** 固定高度、可滚动的简介区：自己折行并处理滚轮，避免与页面 ScrollView 嵌套。 */
/** 简介滚动条几何（相对 view 顶部）：`height == 0` 表示不需要滚动条。 */
struct DescScrollThumb {
    let y: Float32
    let height: Float32

    init(y: Float32, height: Float32) {
        this.y = y
        this.height = height
    }
}

/** 滚动条最小高度：太短的滑块不好看也不好点。 */
private let DESC_THUMB_MIN: Float32 = 20.0

/**
 * 算简介内部滚动条的滑块位置/高度（纯函数，便于单测）。
 *
 * 内容没超出就返回 0 高（不画）；超出时按比例算，并夹在 [0, viewHeight] 内。
 */
func descScrollThumb(viewHeight: Float32, contentHeight: Float32,
    offset: Float32): DescScrollThumb {
    if (viewHeight <= 0.0 || contentHeight <= viewHeight) {
        return DescScrollThumb(0.0, 0.0)
    }
    let thumb = max(DESC_THUMB_MIN, viewHeight * viewHeight / contentHeight)
    let clampedThumb = min(viewHeight, thumb)
    let travel = viewHeight - clampedThumb
    let maxOffset = contentHeight - viewHeight
    let ratio = if (maxOffset <= 0.0) {
        Float32(0.0)
    } else {
        // 字面量 0.0/1.0 会被推成 Float64，这里显式转 Float32（编译器会报分支类型不匹配）
        max(Float32(0.0), min(Float32(1.0), offset / maxOffset))
    }
    DescScrollThumb(travel * ratio, clampedThumb)
}

/**
 * 滚轮增量 → 简介内部偏移（纯函数，便于单测）。
 *
 * chui 的滚轮符号：**向下滚 `wheelY` 为负**（和 ScrollView 的
 * `scrollOffsetAfterWheel(0, -1) == +step` 一致）。所以偏移要减去它；
 * 之前写成 `offset + wheelY * 48`，滚轮方向整反了（用户截图报告"简介滚动反了"）。
 */
func descOffsetAfterWheel(current: Float32, wheelY: Float32, limit: Float32): Float32 {
    let step = -wheelY * 48.0
    max(0.0, min(limit, current + step))
}

class DescriptionScroll <: Widget {
    private let state: AppState
    private let viewHeight: Float32
    private var frame = Rect.zero()

    init(state: AppState, height: Float32) {
        this.state = state
        this.viewHeight = height
        emit(this)
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, viewHeight)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    private func lineHeight(): Float32 {
        selineTheme().fontBody + 7.0
    }

    private func lines(ctx: UiContext): ArrayList<String> {
        state.wrappedDescriptionLines(ctx, plainText(state.detailDescription.value),
            frame.w - 8.0)
    }

    private func maxOffset(ctx: UiContext): Float32 {
        let total = lineHeight() * Float32(lines(ctx).size)
        max(0.0, total - frame.h)
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let content = lines(ctx)
        let lineH = lineHeight()
        let limit = maxOffset(ctx)
        var offset = state.detailDescriptionOffset.value
        if (offset > limit) {
            offset = limit
        }
        ctx.renderer.pushClip(frame)
        var index: Int64 = 0
        while (index < content.size) {
            let y = frame.y + Float32(index) * lineH - offset
            if (y > frame.bottom()) {
                break
            }
            if (y + lineH >= frame.y) {
                paintText(ctx.renderer, content[index],
                    Rect(frame.x, y, frame.w, lineH), theme.palette.text,
                    theme.fontBody, family: theme.fontFamily)
            }
            index += 1
        }
        ctx.renderer.popClip()
        // 细滚动条：不画的话用户根本不知道这块能滚（实测有人以为简介被截断了）。
        // 只占右侧 3px（文字区本来就留了 8px）。
        let thumb = descScrollThumb(frame.h, frame.h + limit, offset)
        if (thumb.height > 0.0) {
            // 只画滑块不画轨道：深色主题下 surfaceSunken 比卡片底还亮，整条轨道反而像边框
            let barX = frame.right() - 3.0
            ctx.renderer.fill(Rect(barX, frame.y + thumb.y, 3.0, thumb.height),
                theme.palette.textMuted)
        }
    }

    public func handle(ctx: UiContext, event: UiEvent): Bool {
        match (event) {
            case UiEvent.MouseWheel(_, wheelY, x, y) =>
                if (!frame.contains(x, y)) {
                    return false
                }
                let limit = maxOffset(ctx)
                if (limit <= 0.0) {
                    // 简介没有超出高度：滚轮交给页面继续滚动
                    return false
                }
                let current = state.detailDescriptionOffset.value
                let next = descOffsetAfterWheel(current, wheelY, limit)
                if (next == current) {
                    // 已经到顶/到底：滚轮继续传给页面
                    return false
                }
                state.detailDescriptionOffset.value = next
                true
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

/**
 * 折行结果缓存（键 = 宽度分桶 | 字号 | 字体 | 正文）。
 *
 * 为什么必须有：折行是「每行结尾二分查找 + 每个候选都调 renderer.textWidth」，
 * 40 条评论在详情页每帧重算一次实测 **~85ms/帧**（`--perf` 量出来的，慢帧全是 80~90ms）。
 * 评论正文不会变、宽度也只在窗口缩放时变，缓存命中后这一项开销直接归零。
 *
 * 宽度按 8px 分桶（同 `AppState.fittedText`）：侧栏展开/缩放时宽度微抖动不该导致整屏 miss。
 */
private let wrapCache = HashMap<String, ArrayList<String>>()
private let WRAP_CACHE_LIMIT: Int64 = 1024

/** 把文本按像素宽度折行（贪心 + 二分查找每行结尾，结果缓存）。 */
/** 行首禁则标点集合。 */
let NO_LINE_START_RUNES: String = "，。、；：！？）》」』】〕｝”’…—～·％‰℃"

/** 行尾禁则标点集合（开括号/开引号）。 */
let NO_LINE_END_RUNES: String = "（《「『【〔｛“‘"

/**
 * 行首禁则标点（CJK 排版）：这些字符不能出现在一行的开头。
 *
 * 为什么需要：chui 的折行只按"字宽塞得下就塞"，不看标点规则 —— 对话框里实测出现过
 * 「…仍保留在下载目录\n，不会被删除。」这种**逗号顶到下一行行首**的排版。
 */
func isNoLineStartRune(r: Rune): Bool {
    // 用一个常量串做成员判断（仓颉的 match 不支持"多个 case 值写一行"）
    NO_LINE_START_RUNES.contains(r.toString())
}

/** 行尾禁则标点（CJK 排版）：开括号/开引号不能留在行尾。 */
func isNoLineEndRune(r: Rune): Bool {
    NO_LINE_END_RUNES.contains(r.toString())
}

/**
 * 把"刚好塞得下"的断点往前挪到符合禁则的位置（纯函数，便于单测）。
 *
 * - 断点后第一个字符是行首禁则标点 → 往前挪一格（让标点留在上一行）；
 * - 断点前一个字符是行尾禁则标点（开括号）→ 也往前挪（把开括号带到下一行）。
 * 只会往前挪，不会越过 `start + 1`，因此折行一定向前推进。
 */
func cjkAdjustedBreak(runes: Array<Rune>, start: Int64, best: Int64): Int64 {
    var adjusted = best
    while (adjusted > start + 1 && adjusted < Int64(runes.size) &&
        isNoLineStartRune(runes[adjusted])) {
        adjusted -= 1
    }
    while (adjusted > start + 1 && isNoLineEndRune(runes[adjusted - 1])) {
        adjusted -= 1
    }
    adjusted
}

func wrapTextByWidth(ctx: UiContext, rawText: String, width: Float32, pointSize: Float32,
    family: String): ArrayList<String> {
    // 去掉字体渲染不出来的字符（emoji 等），否则正文里会出现豆腐块
    let text = displaySafeText(rawText)
    let bucket = Int64(width / 8.0) * 8
    let key = "${bucket}|${Int64(pointSize)}|${family}|${text}"
    match (wrapCache.get(key)) {
        case Some(cached) => return cached
        case None => ()
    }
    let out = ArrayList<String>()
    let fontValue: ?String = if (family.isEmpty()) {
        None<String>
    } else {
        Some(family)
    }
    for (paragraph in text.split("\n")) {
        let runes = paragraph.toRuneArray()
        if (runes.isEmpty()) {
            out.add("")
            continue
        }
        var start: Int64 = 0
        while (start < Int64(runes.size)) {
            var low = start + 1
            var high = Int64(runes.size)
            var best = low
            while (low <= high) {
                let mid = (low + high) / 2
                let candidate = runesSlice(runes, start, mid)
                if (ctx.renderer.textWidth(candidate, pointSize: pointSize,
                    font: fontValue) <= width) {
                    best = mid
                    low = mid + 1
                } else {
                    high = mid - 1
                }
            }
            // 按标点规则微调断点（避免"，"顶到行首、"（"留在行尾）
            best = cjkAdjustedBreak(runes, start, best)
            out.add(runesSlice(runes, start, best))
            start = best
        }
    }
    // 写缓存：超过上限整表清空（评论折行结果不贵在内存，贵在重算）
    if (Int64(wrapCache.size) > WRAP_CACHE_LIMIT) {
        wrapCache.clear()
    }
    wrapCache[key] = out
    out
}

func runesSlice(runes: Array<Rune>, start: Int64, end: Int64): String {
    let builder = StringBuilder()
    var index = start
    while (index < end && index < Int64(runes.size)) {
        builder.append(runes[index].toString())
        index += 1
    }
    builder.toString()
}

/**
 * 评论头行里作者名可用的最大宽度（纯函数，便于单测）。
 *
 * 头行结构是「作者 + 日期 + 赞」，后两者要留出位置：
 * `limit = 右侧边界 - 当前 x - 日期宽 - 赞宽 - 间距`，并且至少留 48px 显示作者。
 *
 * 不夹取的后果：超长作者名会把日期和"赞"挤到卡片外（手机 390 宽实测溢出）。
 */
func commentAuthorWidthLimit(headerRight: Float32, startX: Float32, dateWidth: Float32,
    likesWidth: Float32): Float32 {
    var reserved = 10.0 + dateWidth
    if (likesWidth > 0.0) {
        reserved += 10.0 + likesWidth
    }
    let available = headerRight - startX - reserved
    if (available < 48.0) {
        48.0
    } else {
        available
    }
}
