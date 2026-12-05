/*
 * 跨页面共用的小部件与文案。
 */
package seline_read

import std.collection.ArrayList
import chui.*
import std.env.getVariable
import std.convert.*
import seline_ui.*

/** 内容区左右留白，各页面共用。 */
let PAGE_PAD: Float32 = SELINE_PAGE_MARGIN

/**
 * 全局滚动手感。
 *
 * 目标是"滚轮一格 = 一小段、动画能看清但不停顿"：
 * - 步长 84px（约 2~3 行），比默认更大，滚轮响应跟手；
 * - 动画 200ms + ease-out：全程十几帧都在动，60Hz 下是连续滑动，
 *   而不是"一下就跳过去"；先快后慢的曲线收尾不生硬。
 *
 * 也支持 `SELINE_READ_SCROLL=immediate` 直接无动画（验收/低配机用）。
 */
/**
 * 滚轮每格位移（像素）。
 *
 * 手感经过几轮实测：chui 默认 72 太慢、200 太快；110 左右最合适。
 */
let SCROLL_WHEEL_STEP: Float32 = 110.0

/**
 * 全局滚动手感：**只用 chui 自带的平滑动画**。
 *
 * 之前加的自绘惯性会每帧改写滚动偏移，而 chui 的 `ScrollMotion.advance()` 一旦
 * 发现偏移被外部改写就会 `cancel()` 当前目标 —— 结果是动画被打断、位移丢失，
 * 表现为"步长改了没变化 / 一顿一顿"。所以现在把动画交还给 chui：
 * 220ms + ease-out，每格平滑推进 110px，连续滚轮会自然叠成连贯滑动。
 */
/**
 * 滚动条几何：宽度 / 外边距 / 条道宽度。
 *
 * `ScrollBarLayout.Reserved`（默认）会把 `width + margin` 从**内容宽度**里
 * 扣掉 —— 内容于是只在"窗口宽 - 条道宽"里居中：左边距 16、右边距 16+条道，
 * 看着偏左。`pageScrollView` 用"左边补一条道宽"把内容推回正中。
 *
 * margin 取 10：条道落在窗口右边 10~16px，避开 6px 的缩放感应带（否则拖
 * 滚动条会误触发"改窗口大小"，用户实测抱怨过）。
 */
let SCROLLBAR_WIDTH: Float32 = 6.0
let SCROLLBAR_MARGIN: Float32 = 10.0
let SCROLLBAR_LANE: Float32 = SCROLLBAR_WIDTH + SCROLLBAR_MARGIN

/**
 * 全应用统一的滚动手感（**模块级常量**）。
 *
 * ⚠ 滚动条要离**窗口右边缘**留出一段安全距离（默认 margin 2，轨道落在
 * 右边 2~8px；而窗口自绘的边缘缩放感应带是右边 6px —— 两者重叠，
 * 拖滚动条会误触发"改窗口大小"，用户实测抱怨过）。
 * margin 10 → 轨道落在右边 10~16px，与 6px 感应带完全分开；
 * 滚动条保持 **Reserved**（占自己的条道、不压内容），
 * 居中问题在 `pageScrollView` 里用"左边补条道宽"解决。
 *
 * 为什么是常量而不是函数里现造：以前 `appScrollOptions()` 每次调用都
 * `ScrollOptions.web(...)` 新建一份，每个页面每帧一次，白白产生一堆小对象喂 GC
 * （滚动时每秒 60 次）。这里只构造一次，所有页面共享。
 */
private let APP_SCROLL_OPTIONS: ScrollOptions = ScrollOptions.web(wheelStep: SCROLL_WHEEL_STEP,
    duration: 220, easing: Easing.EaseOutCubic,
    bar: ScrollBarStyle(width: SCROLLBAR_WIDTH, margin: SCROLLBAR_MARGIN))

/** 滚动配置（各页面滚动容器统一用它；共享同一份模块级常量）。 */
func appScrollOptions(): ScrollOptions {
    APP_SCROLL_OPTIONS
}

/**
 * 页面级滚动容器：统一使用 appScrollOptions（各页面滚动都不再用默认手感）。
 *
 * `scrollState` 传入外部 State 时，滚动位置在切页（进详情再返回）后仍保留。
 */
// ⚠ 尾随闭包只绑定**最后一个**函数类型的命名参数，所以 `body` 必须放在最后：
// 之前把 `mobileBottomInset` 排在它后面，所有调用点都报"缺少 body 实参"。
func pageScrollView(scrollState!: ?State<Float32> = None,
    mobileBottomInset!: Bool = true, body!: () -> Unit): ScrollView {
    // 手机视图里底部胶囊是**浮在内容上**的：滚动内容末尾多留一截，
    // 否则滚到底时最后一行会被胶囊永久遮住。
    // 条道在右侧、由 `Reserved` 布局从内容宽度里扣掉（见 `SCROLLBAR_LANE`）。
    // 内容补同样的左边距，左右留白才对称 —— 否则右边永远多出一条道宽（偏左）。
    let view = ScrollView(key: Some("page-scroll-${Int64(railVisibleWidth())}"), body: {=>
        VStack(spacing: vp(0.0)) {
            VStack(spacing: vp(0.0)) {
                body()
                // 只有"有底部胶囊"的一级页面才需要这段留白（二级页面不显示胶囊）
                if (isMobileLayout() && mobileBottomInset) {
                    ZStack { }.fillWidth().height(MOBILE_TAB_BAR_SPACE)
                }
            }.fillWidth()
        }.padding(vp(SCROLLBAR_LANE), vp(0.0), vp(0.0), vp(0.0))
    }).scrollOptions(appScrollOptions())
    match (scrollState) {
        case Some(value) => view.scrollState(value)
        case None => view
    }
    view
}

/** emoji 兜底字体在 Fonts 注册表里的家族名。 */
const EMOJI_FALLBACK_FAMILY: String = "SelineEmojiFallback"

/** 是否已成功注册 emoji 兜底字体（由 main 启动时设置）。 */
private var displayFallbackFontInstalled = false

/** 启动时记录 emoji 兜底字体是否可用。 */
func setDisplayFallbackFontInstalled(installed: Bool): Unit {
    displayFallbackFontInstalled = installed
}

/**
 * 把"字体渲染不出来的字符"换成安全字符，避免界面上出现豆腐块 `□`。
 *
 * 真实数据实测：Z-Library 的书单名大量带 emoji（🌱、🍀、🔥…），这些码点在
 * **补充平面**（U+10000 以上），项目用的 CJK 字体不含对应字形，SDL_ttf 就画成方框。
 * chui（只读依赖）没有 per-glyph fallback，所以只能显示前把补充平面字符去掉。
 *
 * 只处理补充平面：BMP 内的中文/假名/全角标点/常见符号字体都有。
 */
func displaySafeText(text: String): String {
    // 已注册 emoji 兜底字体 → 字符能正常渲染，保留原样（emoji 比删掉好看）
    if (displayFallbackFontInstalled) {
        return text
    }
    // 不用 rune.value（仓颉 Rune 没有这个成员）：补充平面字符在 UTF-8 里是 4 字节，
    // 按其 UTF-8 编码长度判断即可。
    var needsFix = false
    for (rune in text.toRuneArray()) {
        if (("${rune}").toArray().size > 3) {
            needsFix = true
            break
        }
    }
    if (!needsFix) {
        return text
    }
    let buffer = StringBuilder()
    for (rune in text.toRuneArray()) {
        if (("${rune}").toArray().size <= 3) {
            buffer.append(rune)
        }
    }
    buffer.toString()
}

/**
 * 单行文字（超出容器宽度自动省略号）。
 *
 * 为什么不用 `Label`：chui 的 Label 不截断也不裁剪，放进窄容器（账号页的昵称/邮箱）
 * 会直接溢出到卡片外（手机 390 宽实测）。
 */
class SingleLineText <: Widget {
    private let state: AppState
    private let text: String
    private let textSize: Float32
    private let tone: AppTextTone
    private let isBold: Bool
    private var frame = Rect.zero()

    init(state: AppState, text: String, textSize!: Float32,
        tone!: AppTextTone = AppTextTone.Normal, bold!: Bool = false) {
        this.state = state
        this.text = text
        this.textSize = textSize
        this.tone = tone
        this.isBold = bold
        emit(this)
    }

    private func color(): Color {
        let palette = selineTheme().palette
        match (tone) {
            case Normal => palette.text
            case Muted => palette.textMuted
            case Faint => palette.textFaint
            case Danger => palette.danger
        }
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, textSize + 6.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let width = if (frame.w > 4.0) { frame.w } else { Float32(4.0) }
        let shown = state.fittedText(ctx, text, width, textSize, isBold, theme.fontFamily)
        paintText(ctx.renderer, shown, Rect(frame.x, frame.y, width, frame.h), color(),
            textSize, style: selineFontStyle(bold: isBold), family: theme.fontFamily)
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

/** 自绘折行文字的色调。 */
enum AppTextTone <: ToString {
    | Normal
    | Muted
    | Faint
    | Danger

    public func toString(): String {
        match (this) {
            case Normal => "normal"
            case Muted => "muted"
            case Faint => "faint"
            case Danger => "danger"
        }
    }
}

/**
 * 自绘折行文字（带 CJK 禁则），用于对话框说明、设置小提示这类多行文字。
 *
 * 为什么不用 `Label(...).wrap()`：
 * 1. chui 的折行只按字宽塞字符，**没有 CJK 禁则** —— 实测对话框里出现过
 *    「…仍保留在下载目录」+ 下一行以「，不会被删除。」开头的排版；
 * 2. `Label` 每帧都要重新测量/折行，自绘版按宽度缓存，滚动/重绘更便宜。
 */
class AppWrappedText <: Widget {
    private let text: String
    private let pointSize: Float32
    private let tone: AppTextTone
    private var frame = Rect.zero()
    private var cachedWidth: Float32 = -1.0
    private var cachedLines = ArrayList<String>()

    private let centered: Bool

    init(text: String, pointSize!: Float32, tone!: AppTextTone = AppTextTone.Normal,
        centered!: Bool = false) {
        this.text = text
        this.pointSize = pointSize
        this.tone = tone
        this.centered = centered
        emit(this)
    }

    private func lineHeight(): Float32 {
        pointSize + 6.0
    }

    private func lines(ctx: UiContext, width: Float32): ArrayList<String> {
        if (cachedWidth == width) {
            return cachedLines
        }
        let theme = selineTheme()
        cachedLines = wrapTextByWidth(ctx, text, max(40.0, width), pointSize,
            theme.fontFamily)
        cachedWidth = width
        cachedLines
    }

    private func color(): Color {
        let palette = selineTheme().palette
        match (tone) {
            case Normal => palette.text
            case Muted => palette.textMuted
            case Faint => palette.textFaint
            case Danger => palette.danger
        }
    }

    public func measure(ctx: UiContext, available: Size): Size {
        let content = lines(ctx, available.w)
        let lineCount = if (content.isEmpty()) {
            Int64(1)
        } else {
            Int64(content.size)
        }
        Size(available.w, lineHeight() * Float32(lineCount))
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let content = lines(ctx, frame.w)
        let lineH = lineHeight()
        let col = color()
        let family = selineTheme().fontFamily
        var index: Int64 = 0
        while (index < Int64(content.size)) {
            let line = content[index]
            let y = frame.y + Float32(index) * lineH
            if (centered) {
                // 居中：按实测行宽偏移（drawGlyph/paintText 都不吃 align 参数）
                let w = ctx.renderer.textWidth(line, pointSize: pointSize, font: family)
                paintText(ctx.renderer, line, Rect(frame.x + (frame.w - w) / 2.0, y, w, lineH),
                    col, pointSize, family: family)
            } else {
                paintText(ctx.renderer, line, Rect(frame.x, y, frame.w, lineH), col,
                    pointSize, family: family)
            }
            index += 1
        }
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

/**
 * 绘制裁剪：卡片是否与当前视口相交。
 *
 * `ScrollView` 会把整棵内容树都画一遍（视口外只是被裁掉像素），长列表滚动时
 * 视口外几十张卡片每帧仍在做圆角/文字/贴图绘制。卡片自己的 `draw` 里用这个
 * 判断先退出，能省掉绝大部分无效绘制。
 */
func visibleInViewport(ctx: UiContext, frame: Rect, margin!: Float32 = 96.0): Bool {

    if (frame.h <= Float32(0.0) || frame.w <= Float32(0.0)) {
        return false
    }
    frame.bottom() > -margin && frame.y < ctx.viewportHeight + margin
}


/**
 * 「滚进视口就加载更多」的哨兵。
 *
 * 页面里**不再画任何提示文字**（"继续向下滚动"/"正在加载更多"都去掉），只保留
 * 一个薄薄的触发区；加载状态由调用方用 Toast 反馈。
 */
class LoadMoreNotice <: Widget {
    private let trigger: () -> Unit
    private var frame = Rect.zero()
    /**
     * 本次进入触发区是否已经触发过。
     *
     * 之前 `draw` 每帧都调 `trigger()`：触发方往往会写 State（"显示更多"、"加载下一页"）
     * 或写日志，于是滚动时每帧都在重排/写文件 —— 下载页 63 条记录滚动实测 165ms/帧，
     * 排除行渲染因素后定位到这里。改成"进区触发一次"，离开触发区再复位。
     */
    private var fired = false

    init(trigger!: () -> Unit) {
        this.trigger = trigger
        emit(this)
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, 24.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        if (frame.y < ctx.viewportHeight + 120.0) {
            if (!fired) {
                fired = true
                trigger()
            }
        } else if (fired) {
            // 内容变长了/往上滚回去了：离开触发区后复位，下次滚到底还能再触发
            fired = false
        }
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

/** 页面标题 + 右侧动作。 */
func pageHeader(title: String, subtitle: String, trailing: () -> Unit): Unit {
    HStack(spacing: vp(SELINE_SPACE_MD)) {
        VStack(spacing: vp(2.0)) {
            Label(title).fontSize(selineTheme().fontTitle).bold()
            // 副标题留空时不占高度（有些页面只要标题）
            if (!subtitle.isEmpty()) {
                Label(subtitle).fontSize(selineTheme().fontCaption).muted()
            }
        }.hug()
        Spacer()
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            trailing()
        }.hug()
    }.hug().fillWidth()
        .padding(PAGE_PAD, 14.0, PAGE_PAD, 8.0)
}


/** 错误提示条：红字 + 浅底，不弹窗（弹窗会打断用户）。 */
/**
 * 去掉错误文案里的"xxx失败："前缀。
 *
 * 卡片已经有标题了，正文再重复一遍前缀会显得啰嗦。
 */
private func stripErrorPrefix(text: String): String {
    for (colon in ["：", ": "]) {
        let index = text.indexOf(colon)
        if (let Some(at) <- index) {
            if (at > 0 && at + colon.size < text.size) {
                return text[at + colon.size..].trimAscii()
            }
        }
    }
    text
}

/**
 * 页面级错误态：居中的错误卡片（圆形图标底 + 标题 + 具体原因 + 重试）。
 *
 * 用于"整页数据都没拿到"的情况 —— 比原来一条红字横幅更能表达"这里出错了"。
 */
/**
 * 「站点连接失败」卡片：说明 + 重试 + 去网络设置。
 *
 * 用于**客户端根本没建好**的情况（断网/站点超时）：这时候普通错误卡的「重试」
 * 只能重发请求，没有客户端可发；这里给的是"重连站点"和"换站"两个真入口。
 */
func clientStalledCard(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    HStack(spacing: vp(0.0)) {
        Spacer()
        VStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineIcon("cloud", size: 34.0, color: palette.textMuted)
            Label("站点连接失败").fontSize(theme.fontHeading).bold()
            AppWrappedText(state.error.value, pointSize: theme.fontBody,
                tone: AppTextTone.Muted, centered: true).fillWidth()
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                SelineButton("重试", {=> state.retryClientBootstrap()},
                    glyph: "refresh", kind: SelineButtonKind.Secondary, compact: true)
                SelineButton("网络设置", {=>
                    state.tabSelectFromRail(TAB_SETTINGS)
                    state.selectSettingsTab(2)
                }, glyph: "cloud", kind: SelineButtonKind.Ghost, compact: true)
            }.hug()
        }.hug().width(420.0)
        Spacer()
    }.hug().fillWidth().padding(24.0)
}

func errorStateCard(title: String, detail: String, retry!: Option<() -> Unit> = None,
    busy!: Bool = false): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    // 不加底板：裸内容 + 整体居中（不靠背景块区分层级）
    HStack(spacing: vp(0.0)) {
        Spacer()
        VStack(spacing: vp(SELINE_SPACE_SM)) {
            HStack(spacing: vp(0.0)) {
                Spacer()
                SelineIcon("warn", size: 34.0, color: palette.danger)
                Spacer()
            }.hug().fillWidth()
            HStack(spacing: vp(0.0)) {
                Spacer()
                Label(title).fontSize(theme.fontHeading).bold()
                Spacer()
            }.hug().fillWidth()
            AppWrappedText(stripErrorPrefix(detail), pointSize: theme.fontCaption,
                tone: AppTextTone.Muted, centered: true).fillWidth()
            if (let Some(action) <- retry) {
                HStack(spacing: vp(0.0)) {
                    Spacer()
                    SelineButton("重试", action, glyph: "refresh",
                        kind: SelineButtonKind.Secondary, compact: true, busy: busy)
                    Spacer()
                }.hug().fillWidth()
                    .padding(0.0, SELINE_SPACE_MD, 0.0, 0.0)
            }
        }.hug().width(520.0)
            .padding(28.0, 32.0, 28.0, 32.0)
        Spacer()
    }.hug().fillWidth()
}

/**
 * 空状态：图标 + 标题 + 说明 + 可选动作按钮。
 *
 * 中性配色（不是错误），只表达"这里现在没有内容"。
 */
func emptyBlock(glyph: String, title: String, detail: String,
    actionLabel!: String = "", onAction!: Option<() -> Unit> = None,
    actionGlyph!: String = "person_fill"): Unit {
    let theme = selineTheme()
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        HStack(spacing: vp(0.0)) {
            Spacer()
            SelineIcon(glyph, size: 34.0, color: theme.palette.textFaint)
            Spacer()
        }.hug().fillWidth()
        HStack(spacing: vp(0.0)) {
            Spacer()
            Label(title).fontSize(theme.fontBody).bold()
            Spacer()
        }.hug().fillWidth()
        AppWrappedText(detail, pointSize: theme.fontCaption,
            tone: AppTextTone.Muted, centered: true).fillWidth()
        if (!actionLabel.isEmpty() && (let Some(action) <- onAction)) {
            HStack(spacing: vp(0.0)) {
                Spacer()
                SelineButton(actionLabel, action, glyph: actionGlyph,
                    kind: SelineButtonKind.Secondary, compact: true)
                Spacer()
            }.hug().fillWidth()
                .padding(0.0, SELINE_SPACE_SM, 0.0, 0.0)
        }
    }.hug()
        .fillWidth()
        .padding(0.0, 56.0, 0.0, 48.0)
}

/** 解 HTML 常见命名实体。 */
private func decodeHtmlEntity(name: String): String {
    if (name == "amp") {
        return "&"
    }
    if (name == "lt") {
        return "<"
    }
    if (name == "gt") {
        return ">"
    }
    if (name == "quot") {
        return "\""
    }
    if (name == "apos" || name == "#39") {
        return "'"
    }
    if (name == "nbsp") {
        return " "
    }
    "&" + name + ";"
}

/**
 * 把服务端简介里的 HTML 标签与常见实体转成纯文本。
 *
 * 只用于展示：服务端 `description` 是 HTML 片段（`<p>…</p>`），直接塞进
 * `Label` 会把标签本身显示出来。这里不追求完整 HTML 解析，只处理标签与实体。
 */
func plainText(markup: String): String {
    let runes = markup.toRuneArray()
    var result = ""
    var inTag = false
    var inEntity = false
    var entity = ""
    for (rune in runes) {
        let ch = rune.toString()
        if (inTag) {
            if (ch == ">") {
                inTag = false
            }
            continue
        }
        if (inEntity) {
            if (ch == ";") {
                result += decodeHtmlEntity(entity)
                entity = ""
                inEntity = false
            } else if (ch == "<") {
                result += "&" + entity
                entity = ""
                inEntity = false
                inTag = true
            } else {
                entity += ch
            }
            continue
        }
        if (ch == "<") {
            inTag = true
            continue
        }
        if (ch == "&") {
            inEntity = true
            entity = ""
            continue
        }
        result += ch
    }
    if (inEntity) {
        result += "&" + entity
    }
    result
}
