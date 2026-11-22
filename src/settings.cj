/*
 * 设置页与下载管理器页。
 *
 * 设置页：左侧竖直页签（显示设置 / 下载设置 / 网络设置），右侧内容区。
 * 下载页：selineDownload 的任务列表，带进度、速度、停止按钮。
 */
package seline_read

import std.collection.ArrayList
import std.fs.Path
import chui.*
import seline_ui.*

/**
 * 下载行高度（固定：虚拟化要按它算滚动几何）。
 *
 * 内容最高的情况（标题行 + 进度条 + 错误行 + 动作按钮）是 78，所以 88 够用；
 * 之前定 104 是"先安全再收"，实际看下来行距偏空。
 */
let DOWNLOAD_ROW_H: Float32 = 88.0

/** 虚拟化占位：只占高度、不建任何子控件（列表里被裁掉的那些行用它顶位）。 */
class FixedHeightSpacer <: Widget {
    private let fixedHeight: Float32

    init(height: Float32) {
        this.fixedHeight = height
        emit(this)
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, fixedHeight)
    }

    public func layout(_: UiContext, _: Rect): Unit {
        ()
    }

    public func draw(_: UiContext): Unit {
        ()
    }

    public func handle(_: UiContext, _: UiEvent): Bool {
        false
    }
}




/* -------------------------------------------------- 设置页 */

let SETTINGS_TABS: Array<SelineRailItem> = [
    SelineRailItem("显示设置", "moon", "moon"),
    SelineRailItem("下载设置", "download", "download"),
    SelineRailItem("网络设置", "cloud", "cloud")
]

/** 设置内容列宽：窗口很宽时也不让卡片横跨整屏（设置项是读的，不是看图的）。 */
let SETTINGS_CONTENT_W: Float32 = 760.0

/** 桌面设置行左侧文字列宽度（内容自适应会抖动，给固定值让它折行稳定）。 */
private let SETTINGS_ROW_TEXT_W: Float32 = 560.0

func settingsPage(state: AppState): Unit {
    // 手机视图没有横向空间放左侧图标列：页签改成顶部横排（见 mobileSettingsPage）。
    if (isMobileLayout()) {
        mobileSettingsPage(state)
        return
    }
    VStack(spacing: vp(0.0)) {
        pageHeader("设置", "外观、下载与网络", {=> ()})
        HStack(spacing: vp(SELINE_SPACE_LG)) {
            VStack(spacing: vp(0.0)) {
                // 图标列：文字只在悬浮时以 tooltip 出现（showLabels = false）
                SelineVerticalTabs(SETTINGS_TABS, state.settingsTab.value,
                    {index => state.selectSettingsTab(index)}, width: 56.0,
                    itemHeight: 46.0, showLabels: false, stretch: false)
                Spacer()
            }.hug()
            pageScrollView(scrollState: state.settingsScroll) {
                // 内容固定宽度并水平居中：窗口再宽也不让设置卡片拉满整屏
                HStack(spacing: vp(0.0)) {
                    Spacer()
                    VStack(spacing: vp(SELINE_SPACE_LG)) {
                        settingsSectionContent(state)
                    }.hug().width(SETTINGS_CONTENT_W)
                    Spacer()
                }.hug().fillWidth()
                    // 底部留 96：40 时滚到最底，最后一行被窗口下边缘切掉一半（实测截图）；
                    // 72 能露出整行但贴着边，96 让卡片底部也留出呼吸空间。
                    .padding(8.0, SELINE_SPACE_SM, 8.0, 96.0)
            }
            .fillWidth()
        }.hug().fillWidth().fillHeight()
            .padding(PAGE_PAD, 0.0, 8.0, 0.0)
    }.fillWidth().fillHeight()
}

/**
 * 手机视图的设置页：左侧竖排图标页签改成**顶部横排分段按钮**。
 *
 * 竖排图标列只有 56 宽，手机上会把设置内容挤成一条；横排分段与详情页的手机
 * 分段是同一个控件（`SelineSegmented`），交互一致。
 */
func mobileSettingsPage(state: AppState): Unit {
    VStack(spacing: vp(0.0)) {
        pageHeader("设置", "外观、下载与网络", {=> ()})
        SelineSegmented(["显示设置", "下载设置", "网络设置"],
            state.settingsTab.value,
            {index => state.selectSettingsTab(index)},
            stretch: true, minSegment: 60.0).fillWidth()
            .padding(vp(PAGE_PAD), vp(0.0), vp(PAGE_PAD), vp(SELINE_SPACE_MD))
        pageScrollView(scrollState: state.settingsScroll) {
            VStack(spacing: vp(SELINE_SPACE_LG)) {
                settingsSectionContent(state)
            }.fillWidth().padding(PAGE_PAD, SELINE_SPACE_SM, PAGE_PAD, 40.0)
        }.fillWidth().flex()
    }.fillWidth().fillHeight()
}

/** 当前选中的设置分区内容（桌面侧栏 / 手机分段共用）。 */
func settingsSectionContent(state: AppState): Unit {
    if (state.settingsTab.value == 0) {
        displaySettings(state)
    } else if (state.settingsTab.value == 1) {
        downloadSettings(state)
    } else {
        networkSettings(state)
    }
}

/** 设置页分区卡片：图标方块 + 标题 + 右侧提示 + 内容。 */
func settingsSection(icon: String, title: String, hint!: String = "", body!: () -> Unit): Unit {
    // 图标名必须真实存在：`drawGlyph` 找不到就**静默不画**（只剩一个空色块）。
    // 之前"关于/诊断"用了不存在的 "info"、"快捷键"用了 "keyboard"，都是空白方块。
    // 这里兜一层：名字不认识就退回通用图标，至少不会空着。
    let resolvedIcon = if (hasGlyph(icon)) { icon } else { "about" }
    if (resolvedIcon != icon) {
        writeDebugLog("settings icon missing, fallback to about: ${icon}")
    }
    let theme = selineTheme()
    let palette = theme.palette
    VStack(spacing: vp(SELINE_SPACE_MD)) {
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            HStack(spacing: vp(0.0)) {
                SelineIcon(resolvedIcon, size: 15.0, color: palette.accent)
            }.hug().padding(7.0).background(palette.accentSoft, vp(8.0))
            SettingsSectionTitle(title, hint).flex()
        }.hug().fillWidth()
        body()
    }.hug().fillWidth()
        .padding(18.0)
        .background(palette.surfaceRaised, vp(theme.radiusCard))
}

/**
 * 设置行的文字部分（标题 + 灰色说明），自绘。
 *
 * 之前这里是两个 `Label`（详情还带 `.wrap()`）：设置页 8 行 → 16 个 Label，
 * 每帧都要走一遍文本测量/折行，实测整页 37ms/帧；换成自绘 + 折行缓存后明显下降。
 * 折行结果按 (宽度, 文本) 缓存，宽度不变就不重算。
 */
class SettingsRowText <: Widget {
    private let title: String
    private let detail: String
    private var frame = Rect.zero()
    private var cachedWidth: Float32 = -1.0
    private var cachedLines: ArrayList<String> = ArrayList<String>()

    init(title: String, detail: String) {
        this.title = title
        this.detail = detail
        emit(this)
    }

    private func lineHeight(): Float32 {
        selineTheme().fontCaption + 6.0
    }

    private func detailLines(ctx: UiContext, width: Float32): ArrayList<String> {
        if (detail.isEmpty()) {
            return ArrayList<String>()
        }
        if (cachedWidth == width) {
            return cachedLines
        }
        let theme = selineTheme()
        cachedLines = wrapTextByWidth(ctx, detail, max(80.0, width), theme.fontCaption,
            theme.fontFamily)
        cachedWidth = width
        cachedLines
    }

    public func measure(ctx: UiContext, available: Size): Size {
        let theme = selineTheme()
        let lines = detailLines(ctx, available.w)
        var height = theme.fontBody + 7.0
        if (lines.size > 0) {
            height += 2.0 + Float32(lines.size) * lineHeight()
        }
        Size(available.w, height)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        let titleH = theme.fontBody + 7.0
        paintText(ctx.renderer, title, Rect(frame.x, frame.y, frame.w, titleH),
            palette.text, theme.fontBody, family: theme.fontFamily)
        if (detail.isEmpty()) {
            return
        }
        let lines = detailLines(ctx, frame.w)
        var index: Int64 = 0
        let lineH = lineHeight()
        while (index < Int64(lines.size)) {
            let y = frame.y + titleH + 2.0 + Float32(index) * lineH
            paintText(ctx.renderer, lines[index], Rect(frame.x, y, frame.w, lineH),
                palette.textMuted, theme.fontCaption, family: theme.fontFamily)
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

/** 设置卡片标题行里的文字（标题粗体 + 右侧灰色提示），自绘以减少每帧 Label 测量。 */
class SettingsSectionTitle <: Widget {
    private let title: String
    private let hint: String
    private var frame = Rect.zero()

    init(title: String, hint: String) {
        this.title = title
        this.hint = hint
        emit(this)
    }

    public func measure(ctx: UiContext, available: Size): Size {
        let theme = selineTheme()
        let titleW = ctx.renderer.textWidth(title, pointSize: theme.fontHeading,
            style: selineFontStyle(bold: true), font: None<String>)
        var hintW: Float32 = 0.0
        if (!hint.isEmpty()) {
            hintW = ctx.renderer.textWidth(hint, pointSize: theme.fontCaption,
                style: selineFontStyle(), font: None<String>)
        }
        Size(min(available.w, titleW + hintW + 16.0), theme.fontHeading + 10.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        let h = frame.h
        paintText(ctx.renderer, title, Rect(frame.x, frame.y, frame.w * 0.6, h),
            palette.text, theme.fontHeading, style: selineFontStyle(bold: true),
            family: theme.fontFamily)
        if (!hint.isEmpty()) {
            paintText(ctx.renderer, hint, Rect(frame.x + frame.w * 0.6, frame.y, frame.w * 0.4, h),
                palette.textMuted, theme.fontCaption, family: theme.fontFamily,
                align: SelineTextAlign.Trailing)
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

/** 一行设置：标题/说明在左，控件在右。 */
func settingsRow(title: String, detail!: String = "", control!: () -> Unit): Unit {
    let theme = selineTheme()
    // 手机 390 宽：标题 + 说明 + 右侧控件（分段控件最宽 192）一行放不下，
    // 控件会被推到卡片外（实测「深色」「100%」被裁到卡片右边）。
    // 手机改成上下两行：文字在上、控件在下一行左对齐。
    if (isMobileLayout()) {
        VStack(spacing: vp(SELINE_SPACE_SM)) {
            SettingsRowText(title, detail).fillWidth()
            HStack(spacing: vp(0.0)) {
                control()
                Spacer()
            }.hug().fillWidth()
        }.hug().fillWidth().padding(2.0, 8.0, 2.0, 8.0)
    } else {
        HStack(spacing: vp(SELINE_SPACE_MD)) {
            SettingsRowText(title, detail).width(SETTINGS_ROW_TEXT_W)
            Spacer()
            control()
        }.hug().fillWidth().padding(2.0, 8.0, 2.0, 8.0)
    }
}

/** 设置页的一行小提示（图标 + 灰色说明）。 */
func settingsHint(icon: String, text: String): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    HStack(spacing: vp(SELINE_SPACE_SM)) {
        SelineIcon(icon, size: 14.0, color: palette.textFaint)
        AppWrappedText(text, pointSize: theme.fontCaption, tone: AppTextTone.Muted).flex()
    }.hug().fillWidth()
}

/** 站点行左侧的单选圆点。 */
class SettingsRadioDot <: Widget {
    private let selected: Bool
    private var frame = Rect.zero()

    init(selected: Bool) {
        this.selected = selected
        emit(this)
    }

    public func isFlexible(): Bool {
        false
    }

    public func acceptsStretch(_: Axis): Bool {
        false
    }

    public func measure(_: UiContext, _: Size): Size {
        Size(20.0, 20.0)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let palette = selineTheme().palette
        let ring = if (selected) { palette.accent } else { palette.borderStrong }
        ctx.renderer.strokeCircle(frame.centerX(), frame.centerY(), 8.5, Pen(width: 1.5, color: ring))
        if (selected) {
            paintDot(ctx.renderer, frame.centerX(), frame.centerY(), 4.5, palette.accent)
        }
    }

    public func handle(_: UiContext, _: UiEvent): Bool {
        false
    }
}

/** 一个可点选的站点行：单选圆点 + 地址 + 当前使用标记（自定义站带删除按钮）。 */
func settingsSiteRow(state: AppState, site: String, isOfficial: Bool): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    let current = state.activeSite.value == site
    // 注意：删除按钮必须放在 TapRegion **外面**（SelineTapRegion 是叶子控件，不向下分发事件，
    // 放在里面会永远点不到）。
    HStack(spacing: vp(SELINE_SPACE_SM)) {
        SelineTapRegion({=> state.selectActiveSite(site)}) {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                SettingsRadioDot(current)
                VStack(spacing: vp(1.0)) {
                    Label(displaySiteUrl(site)).fontSize(theme.fontBody)
                        .foregroundColor(if (current) { palette.accent } else { palette.text })
                    Label(if (isOfficial) { "内置 · 不可编辑" } else { "自定义 · 失败自动换域名" })
                        .fontSize(theme.fontCaption).muted()
                }.hug()
                Spacer()
                if (current) {
                    SelineBadge("当前使用", fill: palette.surfaceRaised,
                        foreground: palette.accent, border: palette.border)
                }
            }.hug().fillWidth()
        }
        if (!isOfficial) {
            SelineIconButton("trash", {=> state.removeCustomSite(site)}, side: 28.0,
                tint: palette.textMuted, tooltip: "删除这个站点")
        }
    }.hug().fillWidth().padding(12.0, 9.0, 12.0, 9.0)
        .background(if (current) { palette.accentSoft } else { palette.surfaceSunken },
            vp(theme.radiusSmall))
}

/** 显示设置：深浅色 + 数据目录。 */
func displaySettings(state: AppState): Unit {
    settingsSection("moon", "外观", hint: "切换立即生效，不需要重启") {
        settingsRow("主题", detail: "深色更省眼；切换时从按钮位置向外辐射过渡") {
            SelineSegmented(["深色", "浅色"],
                if (state.darkMode.value) { 0 } else { 1 },
                {index =>
                    let wantDark = index == 0
                    if (wantDark != state.darkMode.value) {
                        state.toggleTheme(100.0, 200.0)
                    }
                }, minSegment: 72.0)
        }
    }
    settingsSection("moon", "界面缩放", hint: "立即生效") {
        settingsRow("缩放比例",
            // 实测：缩放按比例放大整界面（窗口等比变大），布局断点仍按窗口宽度判断，
            // 不会因为缩放把桌面布局切成手机布局 —— 说明文案不能写反
            detail: "高分屏或字太小就调大；整个界面等比放大（窗口会一起变大）") {
            SelineSegmented(["100%", "125%", "150%"], state.uiScaleIndex(),
                {index => state.setUiScaleIndex(index)}, minSegment: 64.0)
        }
    }
    settingsSection("about", "关于 / 诊断", hint: "排障用") {
        settingsRow("版本", detail: "Seline Read ${APP_VERSION} · Cangjie 1.2.0") { () }
        selineDivider()
        settingsRow("日志文件", detail: "调试日志（排障时看这个）") {
            SelineButton("打开", {=> selineOpenFile(debugLogPath())}, glyph: "doc",
                kind: SelineButtonKind.Ghost, compact: true)
        }
        selineDivider()
        settingsRow("诊断信息", detail: "版本 / 窗口 / 站点 / 路径，复制给开发者") {
            SelineButton("复制", {=> state.copyDiagnostics()}, glyph: "check",
                kind: SelineButtonKind.Ghost, compact: true)
        }
    }
    settingsSection("list", "快捷键", hint: "Ctrl+K 随时打开") {
        settingsRow("键盘快捷键", detail: "搜索、刷新、切换页签、逐层返回") {
            SelineButton("查看", {=> state.toggleShortcutHelp()},
                glyph: "list", kind: SelineButtonKind.Ghost, compact: true)
        }
    }
    settingsSection("maximize", "窗口", hint: "记住上次的大小和位置") {
        settingsRow("窗口大小/位置", detail: "下次启动按上次的大小和位置打开；最大化也会记住") {
            SelineButton("重置", {=> state.resetWindowGeometry()},
                glyph: "refresh", kind: SelineButtonKind.Ghost, compact: true)
        }
    }
    settingsSection("folder", "数据与配置", hint: "全部保存在本地") {
        settingsRow("配置目录", detail: appDataDir().toString()) {
            SelineButton("打开", {=> selineOpenFolder(appDataDir().toString())},
                glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true)
        }
        selineDivider()
        settingsRow("下载目录", detail: state.downloadDir.value) {
            SelineButton("打开", {=> selineOpenFolder(state.downloadDir.value)},
                glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true)
        }
        selineDivider()
        // 搜索历史是本地记录的浏览痕迹，给一个总开关
        let searchCount = Int64(state.searchHistory.value.size)
        settingsRow("浏览记录", detail: "搜索历史 ${searchCount} 条") {
            if (searchCount > 0) {
                SelineButton("清空", {=> state.clearBrowserHistory()}, glyph: "trash",
                    kind: SelineButtonKind.Ghost, compact: true)
            }
        }
    }
}
/** 账号页：一个列表管所有账号，当前账号高亮。 */
func accountPage(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    VStack(spacing: vp(0.0)) {
        pageHeader("账号", "", {=>
            SelineButton("添加账号", {=> state.openLoginDialog()}, glyph: "plus",
                kind: SelineButtonKind.Secondary, compact: true)
        })
        pageScrollView(scrollState: state.accountScroll) {
            VStack(spacing: vp(SELINE_SPACE_MD)) {
                // 不单独做「退出登录」按钮：删掉当前账号就等于退出（并清掉本地保存的信息）
                Label("删除当前账号会同时退出登录；不需要单独退出。")
                    .fontSize(theme.fontCaption).muted()
                VStack(spacing: vp(SELINE_SPACE_SM)) {
                    if (state.accounts.value.isEmpty()) {
                        HStack(spacing: vp(SELINE_SPACE_MD)) {
                            AccountAvatar("", 44.0)
                            VStack(spacing: vp(2.0)) {
                                Label("还没有保存的账号").fontSize(theme.fontBody).bold()
                                Label("点右上角「添加账号」登录 Z-Library")
                                    .fontSize(theme.fontCaption).muted()
                            }.hug()
                            Spacer()
                            SelineButton("登录", {=> state.openLoginDialog()},
                                glyph: "person_fill", kind: SelineButtonKind.Secondary,
                                compact: true)
                        }.hug().fillWidth().padding(12.0)
                    }
                    for (entry in state.accounts.value) {
                        accountRow(state, entry)
                    }
                }.hug().fillWidth()
                // 网站下载记录（服务端，账号维度；本地「下载」页只记本应用发起的下载）
                if (state.loggedIn.value) {
                    serverDownloadsSection(state)
                }
            }.hug().fillWidth().padding(PAGE_PAD, 8.0, PAGE_PAD, 32.0)
        }
    }.fillWidth().fillHeight()
}

/** 账号卡片上的动作按钮（桌面放第一行右侧、手机放第二行）。 */
func accountRowActions(state: AppState, entry: AccountEntry, isCurrent: Bool): Unit {
    if (!isCurrent) {
        SelineButton("切换", {=> state.switchToAccount(entry.userId)},
            glyph: "refresh", kind: SelineButtonKind.Secondary, compact: true)
    }
    if (!entry.isDefault) {
        SelineButton("设为默认", {=> state.setDefaultAccount(entry.userId)},
            kind: SelineButtonKind.Ghost, compact: true)
    }
    if (isCurrent) {
        SelineButton("编辑资料", {=> state.openProfileEdit()}, glyph: "person_fill",
            kind: SelineButtonKind.Ghost, compact: true)
    }
    // 当前账号也用「删除」：删掉当前账号会自动退出登录
    SelineButton("删除", {=> state.askRemoveAccount(entry.userId)},
        glyph: "close", kind: SelineButtonKind.Ghost, compact: true)
}

/** 一条账号：头像 + 身份 + 当前账号的额度；当前项高亮（底色 + 强调色）。 */
func accountRow(state: AppState, entry: AccountEntry): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    let isCurrent = state.loggedIn.value && state.accountId.value == entry.userId
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        // 手机 390 一行放不下「头像 + 名字 + 切换 + 设为默认 + 删除」（实测删除被切掉），
        // 所以手机上把动作按钮挪到第二行右对齐。
        HStack(spacing: vp(SELINE_SPACE_MD)) {
            AccountAvatar(entry.label(), 44.0, accent: isCurrent)
            VStack(spacing: vp(2.0)) {
                HStack(spacing: vp(SELINE_SPACE_XS)) {
                    SingleLineText(state, entry.label(), textSize: theme.fontBody, bold: true)
                        .flex()
                    if (entry.isDefault) {
                        Label("默认").fontSize(theme.fontCaption)
                            .foregroundColor(palette.accent)
                    }
                    if (isCurrent) {
                        Label("当前").fontSize(theme.fontCaption)
                            .foregroundColor(palette.accent)
                        // Premium / 邮箱验证状态（来自 /user/profile；之前完全没展示）
                        let badge = state.accountStatusBadge()
                        if (!badge.isEmpty()) {
                            Label(badge).fontSize(theme.fontCaption)
                                .foregroundColor(if (state.accountPremium.value) {
                                    palette.accent
                                } else {
                                    palette.danger
                                })
                        }
                    }
                }.hug()
                SingleLineText(state, if (entry.email.isEmpty()) {
                    "uid ${entry.userId}"
                } else {
                    "${entry.email} · uid ${entry.userId}"
                }, textSize: theme.fontCaption, tone: AppTextTone.Muted)
            }.flex()
            Spacer()
            if (!isMobileLayout()) {
                accountRowActions(state, entry, isCurrent)
            }
        }.hug().fillWidth()
        if (isMobileLayout()) {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                Spacer()
                accountRowActions(state, entry, isCurrent)
            }.hug().fillWidth()
        }
        if (isCurrent) {
            // 当前账号的今日额度：数字 + 进度条 + 刷新
            VStack(spacing: vp(6.0)) {
                HStack(spacing: vp(SELINE_SPACE_SM)) {
                    SelineIcon("download", size: 15.0, color: palette.accent)
                    Label(if (state.quotaKnown.value) {
                        "今日下载 ${state.quotaToday.value} / ${state.quotaLimit.value}"
                    } else if (state.quotaLoading.value) {
                        "正在获取额度…"
                    } else {
                        "今日下载 — / —"
                    }).fontSize(theme.fontCaption).muted()
                    if (state.quotaKnown.value && state.quotaLimit.value > 0) {
                        let left = if (state.quotaLimit.value > state.quotaToday.value) {
                            state.quotaLimit.value - state.quotaToday.value
                        } else {
                            0
                        }
                        Label("剩余 ${left} 次").fontSize(theme.fontCaption).muted()
                    }
                    Spacer()
                    SelineButton("刷新", {=> state.refreshProfile()}, glyph: "refresh",
                        kind: SelineButtonKind.Ghost, compact: true,
                        busy: state.quotaLoading.value)
                }.hug().fillWidth()
                if (state.quotaKnown.value && state.quotaLimit.value > 0) {
                    DownloadProgressBar(
                        percent: Float32(state.quotaToday.value) /
                            Float32(state.quotaLimit.value) * 100.0,
                        height: 6.0, track: palette.border)
                }
            }.hug().fillWidth().padding(10.0)
                .background(palette.surfaceSunken, vp(8.0))
        }
        // 账号备注：多个账号时最缺的是"这个是干嘛的"（邮箱/uid 都认不出人）
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineIcon("list", size: 14.0, color: palette.textFaint)
            if (entry.note.isEmpty()) {
                Label("没有备注").fontSize(theme.fontCaption).muted()
            } else {
                Label(entry.note).fontSize(theme.fontCaption).muted()
            }
            Spacer()
            SelineButton(if (entry.note.isEmpty()) { "加备注" } else { "改备注" },
                {=> state.openAccountNoteDialog(entry.userId)},
                kind: SelineButtonKind.Ghost, compact: true)
        }.hug().fillWidth()
    }.hug().fillWidth()
        .padding(12.0)
        .background(if (isCurrent) { palette.accentSoft } else { palette.surfaceRaised },
            vp(10.0))
}
/** 圆形账号头像：取名字首字，没有名字就画人形图标。 */
class AccountAvatar <: Widget {
    private let name: String
    private let diameter: Float32
    private let accent: Bool
    private var frame = Rect.zero()

    init(name: String, diameter: Float32, accent!: Bool = false) {
        this.name = name
        this.diameter = diameter
        this.accent = accent
        emit(this)
    }

    public func acceptsStretch(_: Axis): Bool {
        false
    }

    public func isFlexible(): Bool {
        false
    }

    public func measure(_: UiContext, _: Size): Size {
        Size(diameter, diameter)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        paintSurface(ctx.renderer, frame,
            if (accent) { palette.accent } else { palette.surfaceSunken }, frame.w * 0.5)
        let initial = firstRuneText(name)
        if (initial.isEmpty()) {
            drawGlyph(ctx.renderer, "person_fill",
                centeredSquare(frame.centerX(), frame.centerY(), frame.w * 0.46),
                if (accent) { palette.onAccent } else { palette.textMuted }, 2.0)
            return
        }
        paintText(ctx.renderer, initial, frame,
            if (accent) { palette.onAccent } else { palette.text },
            theme.fontHeading, style: selineFontStyle(bold: true),
            align: SelineTextAlign.Center)
    }

    public func handle(_: UiContext, _: UiEvent): Bool {
        false
    }
}

/** 取字符串首个字符（按 Rune，中文/emoji 不会被截断）。 */
func firstRuneText(text: String): String {
    let runes = text.trimAscii().toRuneArray()
    if (runes.size == 0) {
        return ""
    }
    runes[0].toString().toAsciiUpper()
}
/**
 * 登录弹窗。
 *
 * 半透明遮罩铺满窗口（同时吞掉底层点击），中间一张卡片：
 * 邮箱 / 密码 / 登录 / 取消。登录成功后由状态层写账号列表并自动关闭。
 */
func loginDialogPanel(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    ZStack {
        DialogScrim({=> state.closeLoginDialog()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
            Spacer()
            VStack(spacing: vp(SELINE_SPACE_MD)) {
                Label("登录 Z-Library").fontSize(theme.fontHeading).bold()
            AppWrappedText("登录后可下载图书；账号会保存到 ~/.seline-app/SelineRead，可随时切换。", pointSize: theme.fontCaption, tone: AppTextTone.Muted)
            SelineTextField(state.loginEmail.value,
                {text => state.loginEmail.value = text},
                placeholder: "邮箱", glyph: "person_fill", height: 38.0, width: 340.0)
            SelineTextField(state.loginPassword.value,
                {text => state.loginPassword.value = text},
                placeholder: "密码", glyph: "clock_fill", height: 38.0, width: 340.0,
                secure: true, onSubmit: {=> state.submitLogin()})
            if (!state.loginMessage.value.isEmpty() && state.loginMessage.value.contains("失败")) {
                AppWrappedText(state.loginMessage.value, pointSize: theme.fontCaption, tone: AppTextTone.Danger)
            }
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                Spacer()
                SelineButton("取消", {=> state.closeLoginDialog()}, kind: SelineButtonKind.Ghost,
                    compact: true)
                SelineButton("登录", {=> state.submitLogin()}, glyph: "person_fill",
                    kind: SelineButtonKind.Secondary, compact: true, busy: state.loginBusy.value)
            }.hug().fillWidth()
            }.hug().width(400.0)
                .padding(24.0, 22.0, 24.0, 22.0)
                .background(palette.surfaceRaised, vp(16.0))
            Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

/** 账号备注编辑框（小弹窗，和登录框同一套样式）。 */
func accountNoteDialogPanel(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    ZStack {
        DialogScrim({=> state.closeAccountNoteDialog()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                VStack(spacing: vp(SELINE_SPACE_MD)) {
                    Label("账号备注").fontSize(theme.fontHeading).bold()
                    AppWrappedText("只给自己看，用来区分「工作号 / 小号」这类账号；清空就是删除备注。", pointSize: theme.fontCaption, tone: AppTextTone.Muted)
                    SelineTextField(state.accountNoteText.value,
                        {text => state.accountNoteText.value = text},
                        placeholder: "例如：工作号", glyph: "list", height: 38.0,
                        width: 340.0, onSubmit: {=> state.saveAccountNote()})
                    HStack(spacing: vp(SELINE_SPACE_SM)) {
                        Spacer()
                        SelineButton("取消", {=> state.closeAccountNoteDialog()},
                            kind: SelineButtonKind.Ghost, compact: true)
                        SelineButton("保存", {=> state.saveAccountNote()}, glyph: "check",
                            kind: SelineButtonKind.Secondary, compact: true)
                    }.hug().fillWidth()
                }.hug().width(400.0)
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

/** 账号资料编辑弹窗（昵称 / Kindle 推送邮箱）。 */
func profileEditDialogPanel(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    ZStack {
        DialogScrim({=> state.closeProfileEdit()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                VStack(spacing: vp(SELINE_SPACE_MD)) {
                    Label("编辑账号资料").fontSize(theme.fontHeading).bold()
                    AppWrappedText("只提交改动过的字段；要清空 Kindle 邮箱请去网页端。", pointSize: theme.fontCaption, tone: AppTextTone.Muted)
                    SelineTextField(state.profileEditName.value,
                        {text => state.profileEditName.value = text},
                        placeholder: "昵称", glyph: "person_fill", height: 38.0,
                        width: 340.0)
                    SelineTextField(state.profileEditKindle.value,
                        {text => state.profileEditKindle.value = text},
                        placeholder: "Kindle 推送邮箱（可留空）", glyph: "doc", height: 38.0,
                        width: 340.0)
                    if (!state.profileEditMessage.value.isEmpty()) {
                        AppWrappedText(state.profileEditMessage.value, pointSize: theme.fontCaption, tone: AppTextTone.Danger)
                    }
                    HStack(spacing: vp(SELINE_SPACE_SM)) {
                        Spacer()
                        SelineButton("取消", {=> state.closeProfileEdit()},
                            kind: SelineButtonKind.Ghost, compact: true)
                        SelineButton("保存", {=> state.saveProfileEdit()}, glyph: "check",
                            kind: SelineButtonKind.Secondary, compact: true,
                            busy: state.profileEditBusy.value)
                    }.hug().fillWidth()
                }.hug().width(400.0)
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

/** 弹窗遮罩：画一层 scrim，并且吞掉点击（点空白处关闭）。 */
class DialogScrim <: Widget {
    private let onDismiss: () -> Unit
    private var frame = Rect.zero()

    init(onDismiss: () -> Unit) {
        this.onDismiss = onDismiss
        emit(this)
    }

    public func isFlexible(): Bool {
        true
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, available.h)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        if (frame.w > 0.0 && frame.h > 0.0) {
            ctx.renderer.fill(frame, selineTheme().palette.scrim)
        }
    }

    public func handle(_: UiContext, event: UiEvent): Bool {
        match (event) {
            case UiEvent.MouseDown(MouseButton.Left, _, _) =>
                onDismiss()
                true
            case UiEvent.MouseUp(_, _, _) => true
            case UiEvent.MouseWheel(_, _, _, _) => true
            case _ => false
        }
    }
}
/** 「删除下载文件」确认弹窗：文件删了不可恢复，必须先确认。 */
func deleteDownloadDialog(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    let title = match (state.pendingDeleteItem()) {
        case Some(item) => item.title
        case None => ""
    }
    let path = match (state.pendingDeleteItem()) {
        case Some(item) => state.downloadPathOf(item)
        case None => ""
    }
    ZStack {
        DialogScrim({=> state.cancelDeleteDownloadedFile()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                VStack(spacing: vp(SELINE_SPACE_MD)) {
                    Label("删除下载文件？").fontSize(theme.fontHeading).bold()
                    Label("《${title}》").fontSize(theme.fontBody)
                    AppWrappedText("文件会从磁盘删除，无法恢复（下载记录也会一起移除）。", pointSize: theme.fontCaption, tone: AppTextTone.Muted)
                    // 路径可能很长：单独一行小字，避免把按钮挤走
                    AppWrappedText(path, pointSize: theme.fontCaption, tone: AppTextTone.Faint)
                    HStack(spacing: vp(SELINE_SPACE_SM)) {
                        Spacer()
                        SelineButton("取消", {=> state.cancelDeleteDownloadedFile()},
                            kind: SelineButtonKind.Ghost, compact: true)
                        SelineButton("删除", {=> state.confirmDeleteDownloadedFile()},
                            glyph: "trash", kind: SelineButtonKind.Danger, compact: true)
                    }.hug().fillWidth()
                }.hug().width(400.0)
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

/** 「清空已结束的下载记录」确认框：强调"只清记录、不删文件"。 */
func clearRecordsDialog(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    ZStack {
        DialogScrim({=> state.cancelClearFinishedDownloads()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                VStack(spacing: vp(SELINE_SPACE_MD)) {
                    Label("清空已结束的下载记录？").fontSize(theme.fontHeading).bold()
                    AppWrappedText("只会从列表里移除已结束/失败/已停止的记录；" +
                        "已经下载好的文件仍保留在下载目录，不会被删除。",
                        pointSize: theme.fontCaption, tone: AppTextTone.Muted)
                    HStack(spacing: vp(SELINE_SPACE_SM)) {
                        Spacer()
                        SelineButton("取消", {=> state.cancelClearFinishedDownloads()},
                            kind: SelineButtonKind.Ghost, compact: true)
                        SelineButton("清空记录", {=> state.confirmClearFinishedDownloads()},
                            glyph: "trash", kind: SelineButtonKind.Secondary, compact: true)
                    }.hug().fillWidth()
                }.hug().width(420.0)
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

/** 下载设置：下载目录 + 引擎限制说明。 */
/** Delete-account confirmation: removing the local credential needs a re-login. */
func removeAccountDialog(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    ZStack {
        DialogScrim({=> state.cancelRemoveAccount()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                VStack(spacing: vp(SELINE_SPACE_MD)) {
                    Label("删除这个账号？").fontSize(theme.fontHeading).bold()
                    Label(state.pendingRemoveAccountLabel()).fontSize(theme.fontBody)
                    AppWrappedText("会从本机移除保存的账号信息；如果它正在登录，会同时退出登录。" +
                        "以后要再用需要重新输入密码登录。",
                        pointSize: theme.fontCaption, tone: AppTextTone.Muted)
                    HStack(spacing: vp(SELINE_SPACE_SM)) {
                        Spacer()
                        SelineButton("取消", {=> state.cancelRemoveAccount()},
                            kind: SelineButtonKind.Ghost, compact: true)
                        SelineButton("删除账号", {=> state.confirmRemoveAccount()},
                            glyph: "trash", kind: SelineButtonKind.Danger, compact: true)
                    }.hug().fillWidth()
                }.hug().width(420.0)
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

/** 「未完成下载」一行的文案；扫描中由按钮 busy 表示，这里只给数字。 */
func partialDownloadSummaryLabel(state: AppState): String {
    if (state.partialDownloadScanBusy.value) {
        return "正在统计…"
    }
    if (!state.partialDownloadScanDone.value) {
        return "尚未统计"
    }
    "${state.partialDownloadCount.value} 个 · ${formatBytes(state.partialDownloadBytes.value)}"
}

/** 「清理未完成下载」确认弹窗：删的是半成品目录，必须二次确认。 */
func partialCleanDialog(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    ZStack {
        DialogScrim({=> state.cancelCleanPartialDownloads()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                VStack(spacing: vp(SELINE_SPACE_MD)) {
                    Label("清理未完成下载？").fontSize(theme.fontHeading).bold()
                    AppWrappedText("会删除下载目录里的 ${state.partialDownloadCount.value} 个 .tmp 续存点" +
                        "（共 ${formatBytes(state.partialDownloadBytes.value)}）。",
                        pointSize: theme.fontBody)
                    AppWrappedText("已经下载好的书不受影响；这些半成品删掉后，下次下载从头开始。", pointSize: theme.fontCaption, tone: AppTextTone.Muted)
                    HStack(spacing: vp(SELINE_SPACE_SM)) {
                        Spacer()
                        SelineButton("取消", {=> state.cancelCleanPartialDownloads()},
                            kind: SelineButtonKind.Ghost, compact: true)
                        SelineButton("清理", {=> state.confirmCleanPartialDownloads()},
                            glyph: "trash", kind: SelineButtonKind.Danger, compact: true)
                    }.hug().fillWidth()
                }.hug().width(420.0)
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}

func downloadSettings(state: AppState): Unit {
    // 封面缓存统计走后台扫一次 + 缓存：以前这里每帧 `Directory.readFrom` 两次命中磁盘
    state.ensureCoverCacheStats()
    let theme = selineTheme()
    let palette = theme.palette
    settingsSection("download", "下载目录", hint: "不存在会自动创建") {

        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineTextField(state.downloadPathInput.value,
                {text => state.downloadPathInput.value = text},
                placeholder: state.downloadDir.value, glyph: "folder", height: 38.0,
                width: 460.0, onSubmit: {=> state.applyDownloadPath()})
            SelineButton("保存", {=> state.applyDownloadPath()}, glyph: "check",
                kind: SelineButtonKind.Secondary, compact: true)
            SelineButton("打开文件夹", {=> selineOpenFolder(state.downloadDir.value)},
                glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true)
            Spacer()
        }.hug().fillWidth()
    }
    settingsSection("download", "下载并发", hint: "每站点同时下载几个") {
        settingsRow("同时下载数",
            detail: "站点慢/被限流时调小能减少超时；调大立即生效，调小下次启动生效") {
            SelineButton("${state.downloadConcurrencyLabel()}（点一下换档）",
                {=> state.cycleDownloadConcurrency()}, glyph: "list",
                kind: SelineButtonKind.Ghost, compact: true)
        }
    }
    settingsSection("grid", "封面缓存", hint: "可随时清理") {
        // 手机放不下一行"统计 + 两个按钮"（实测 390 宽会把第二个按钮挤出卡片），
        // 所以手机改成两行：统计一行、按钮一行。
        if (isMobileLayout()) {
            VStack(spacing: vp(SELINE_SPACE_SM)) {
                Label(state.coverCacheSummaryLabel())
                    .fontSize(theme.fontBody).muted()
                HStack(spacing: vp(SELINE_SPACE_SM)) {
                    SelineButton("清理缓存", {=> state.clearCoverCache()}, glyph: "trash",
                        kind: SelineButtonKind.Ghost, compact: true)
                    SelineButton("打开缓存目录", {=> selineOpenFolder(state.coverCacheDir())},
                        glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true)
                    Spacer()
                }.hug().fillWidth()
            }.hug().fillWidth()
        } else {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                Label(state.coverCacheSummaryLabel())
                    .fontSize(theme.fontBody).muted()
                Spacer()
                SelineButton("清理缓存", {=> state.clearCoverCache()}, glyph: "trash",
                    kind: SelineButtonKind.Ghost, compact: true)
                SelineButton("打开缓存目录", {=> selineOpenFolder(state.coverCacheDir())},
                    glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true)
            }.hug().fillWidth()
        }
        settingsHint("about", "封面缓存在临时目录（%TEMP%\\SelineRead\\covers）：删掉只影响下次加载速度。")
    }
    settingsSection("trash", "未完成下载", hint: "半成品可清理") {
        // 进本页时后台数一次（只统计，不删任何东西）
        state.ensurePartialDownloadsScanned()
        if (isMobileLayout()) {
            VStack(spacing: vp(SELINE_SPACE_SM)) {
                Label(partialDownloadSummaryLabel(state))
                    .fontSize(theme.fontBody).muted()
                HStack(spacing: vp(SELINE_SPACE_SM)) {
                    SelineButton("清理", {=> state.askCleanPartialDownloads()}, glyph: "trash",
                        kind: SelineButtonKind.Ghost, compact: true,
                        busy: state.partialDownloadScanBusy.value)
                    Spacer()
                }.hug().fillWidth()
            }.hug().fillWidth()
        } else {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                Label(partialDownloadSummaryLabel(state))
                    .fontSize(theme.fontBody).muted()
                Spacer()
                SelineButton("清理", {=> state.askCleanPartialDownloads()}, glyph: "trash",
                    kind: SelineButtonKind.Ghost, compact: true,
                    busy: state.partialDownloadScanBusy.value)
            }.hug().fillWidth()
        }
        settingsHint("about", "停止 / 中断的下载会在下载目录留下 .tmp 续存点；" +
            "清理后下次从头下载，已下载好的书不受影响。")
    }
    settingsSection("warn", "下载说明", hint: "zlib 链接的限制") {
        settingsHint("about", "下载引擎会先探测服务器是否支持 Range：支持就自动多线程分片，" +
            "不支持（zlib 的 CDN 常见）就退化成单线程。")
        settingsHint("warn", "「停止」会保留 .tmp 续存点：点「继续下载 / 重试」会从断点接着下，" +
            "不想保留可在上面「未完成下载」里清理。")
        settingsHint("about", "失败原因会写进下载页与 ~/.seline-app/SelineRead/download-log.log。")
        // 说明里提了日志文件，却没有任何入口能打开它 —— 用户排障只能自己去找路径
        settingsRow("下载日志", detail: "失败 / 卡住的原因按任务逐行记录，排障时看这个") {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                SelineButton("打开", {=> openDownloadLogForUi()}, glyph: "doc",
                    kind: SelineButtonKind.Ghost, compact: true)
                SelineButton("复制路径", {=> state.copyDownloadLogPath()}, glyph: "check",
                    kind: SelineButtonKind.Ghost, compact: true)
                Spacer()
            }.hug()
        }
    }
}

/** 网络设置：官方地址（前端内置 3 个）+ 自定义站（数组）+ 种子站（单值，仅对自定义站生效）。 */
func networkSettings(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    settingsSection("bolt", "连接测试", hint: "当前站点是否可达") {
        settingsRow("测试当前站点",
            detail: if (state.connectionTestResult.value.isEmpty()) {
                "点一下测试 ${displaySiteUrl(state.activeSite.value)} 是否连得上"
            } else {
                state.connectionTestResult.value
            }) {
            SelineButton("测试", {=> state.testSiteConnection()}, glyph: "refresh",
                kind: SelineButtonKind.Secondary, compact: true,
                busy: state.connectionTestBusy.value)
        }
    }
    settingsSection("cloud", "官方地址", hint: "内置 3 个，不可编辑") {
        settingsHint("warn", "官方地址不可达时直接报「网络链接失败」，不会用种子站回退。")
        VStack(spacing: vp(6.0)) {
            for (site in state.officialSites.value) {
                settingsSiteRow(state, site, true)
            }
        }.hug().fillWidth()
    }
    settingsSection("globe", "自定义站点", hint: "数组，可增删") {
        settingsHint("about", "选中的自定义站访问失败时：用种子站查询新域名，成功后覆盖这一条。")
        if (state.customSites.value.isEmpty()) {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                SelineIcon("globe", size: 15.0, color: palette.textFaint)
                Label("还没有自定义站点").fontSize(theme.fontCaption).muted()
                Spacer()
            }.hug().fillWidth().padding(12.0, 10.0, 12.0, 10.0)
                .background(palette.surfaceSunken, vp(theme.radiusSmall))
        } else {
            VStack(spacing: vp(6.0)) {
                for (site in state.customSites.value) {
                    settingsSiteRow(state, site, false)
                }
            }.hug().fillWidth()
        }
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineTextField(state.siteInput.value,
                {text => state.siteInput.value = text},
                placeholder: "https://example.com", glyph: "cloud", height: 36.0,
                width: 340.0, onSubmit: {=> state.addCustomSite()})
            SelineButton("添加站点", {=> state.addCustomSite()}, glyph: "plus",
                kind: SelineButtonKind.Secondary, compact: true)
            Spacer()
        }.hug().fillWidth()
    }
    settingsSection("link", "种子站", hint: "单值，仅对自定义站点生效") {
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineIcon("link", size: 15.0, color: palette.accent)
            Label(displaySiteUrl(state.seedSite.value)).fontSize(theme.fontBody)
            Spacer()
            if (state.activeSiteIsOfficial()) {
                SelineBadge("暂不生效", fill: palette.surfaceSunken,
                    foreground: palette.textMuted, border: palette.border)
            } else {
                SelineBadge("生效中", fill: palette.accentSoft, foreground: palette.accent,
                    border: palette.border)
            }
        }.hug().fillWidth().padding(12.0, 10.0, 12.0, 10.0)
            .background(palette.surfaceSunken, vp(theme.radiusSmall))
        if (state.activeSiteIsOfficial()) {
            settingsHint("warn", "当前选中的是官方地址：种子站不参与回退；改选自定义站点后生效。")
        }
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineTextField(state.seedInput.value,
                {text => state.seedInput.value = text},
                placeholder: state.seedSite.value, glyph: "cloud", height: 36.0,
                width: 340.0, onSubmit: {=> state.applySeedSite()})
            SelineButton("保存种子站", {=> state.applySeedSite()}, glyph: "check",
                kind: SelineButtonKind.Secondary, compact: true)
            Spacer()
        }.hug().fillWidth()
        if (!state.networkMessage.value.isEmpty()) {
            settingsHint("check", state.networkMessage.value)
        }
        selineDivider()
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineButton("重新拉取站点", {=> state.refreshSiteNow()}, glyph: "refresh",
                kind: SelineButtonKind.Ghost, compact: true, busy: state.siteRefreshBusy.value)
            Label("状态：${state.status.value}").fontSize(theme.fontCaption).muted()
            Spacer()
        }.hug().fillWidth()
    }
}
/* -------------------------------------------------- 下载管理器页 */

/** 下载页悬浮按钮的底部避让：手机视图要把按钮抬到胶囊上方（否则被盖住、点不到）。 */
func downloadFabInset(): Float32 {
    if (isMobileLayout()) {
        // 胶囊高 56 + 离底边 14；FAB 自身有 20 内边距，再留 10 间隙。
        SELINE_MOBILE_TAB_BAR_HEIGHT + SELINE_MOBILE_TAB_BAR_GAP - 10.0
    } else {
        0.0
    }
}

func downloadsPage(state: AppState): Unit {
    // 下载页不要页头（标题 / 路径 / 清空已结束 三个都去掉）：侧栏「下载」已经表明页面，
    // 列表直接从顶部开始；右下角放一个圆形悬浮按钮打开下载文件夹。
    if (state.downloadItems.value.isEmpty()) {
        // 空态：上下两段 Spacer 把「还没有下载」顶到页面正中
        ZStack {
            VStack(spacing: vp(0.0)) {
                Spacer()
                emptyBlock("download", "还没有下载",
                    "打开一本书 → 详情页点「下载」（需要先在「账号」页登录）；下载记录会保存在本地")
                Spacer()
            }.fillWidth().fillHeight()
            downloadFolderFab(state)
        }.alignment(Alignment.BottomTrailing).fillWidth().fillHeight()
            .padding(vp(0.0), vp(0.0), vp(0.0), vp(downloadFabInset()))
    } else {
        ZStack {
            pageScrollView(scrollState: state.downloadsScroll) {
                VStack(spacing: vp(SELINE_SPACE_SM)) {
                    downloadToolbar(state)
                    let visible = state.visibleDownloads()
                    if (visible.isEmpty()) {
                        if (!state.downloadQuery.value.trimAscii().isEmpty()) {
                            emptyBlock("search", "没有匹配的下载记录",
                                "书名过滤：${state.downloadQuery.value}；清除后再看",
                                actionLabel: "清除过滤",
                                onAction: Some({=> state.clearDownloadQuery()}))
                        } else {
                            emptyBlock("tune", "没有符合筛选的下载", "把筛选切回「全部」看看")
                        }
                    } else {
                        // 窗口化：只构造视口附近的行，其它行用一个零子控件的占位块顶高度。
                        // 每行 5~8 个组合控件，63 行实测 167ms/帧；chui 的 measure/layout 是
                        // 逐控件做的，所以"少建控件"是唯一有效的办法（自绘行是另一个方向）。
                        let total = Int64(visible.size)
                        let pitch = DOWNLOAD_ROW_H + SELINE_SPACE_SM
                        let viewport = if (SELINE_WINDOW.height > 200.0) {
                            SELINE_WINDOW.height
                        } else {
                            Float32(800.0)
                        }
                        // 用纯函数算可见区间：直接拿 downloadsScroll 算会在"滚过头"时
                        // 得到 first > total → 一行都不建 → 整页空白（和书单页那个 bug 同源）。
                        let window = downloadWindowRange(state.downloadsScroll.value, pitch,
                            viewport, total)
                        var first = window[0]
                        var last = window[1]
                        if (first > 0) {
                            // 前面被裁掉的行：占位高度 = 它们的高度 + 行距（VStack 会再加一个行距）
                            FixedHeightSpacer(Float32(first) * pitch - SELINE_SPACE_SM)
                        }
                        var index = first
                        while (index < last) {
                            DownloadRowView(state, visible[index])
                            index += 1
                        }
                        if (last < total) {
                            // 尾部剩余行同理，减掉 VStack 自己加的那个行距
                            FixedHeightSpacer(Float32(total - last) * pitch - SELINE_SPACE_SM)
                        }
                    }
                }.padding(PAGE_PAD, 12.0, PAGE_PAD, 96.0)
            }.fillWidth().fillHeight()
            downloadFolderFab(state)
        }.alignment(Alignment.BottomTrailing).fillWidth().fillHeight()
            .padding(vp(0.0), vp(0.0), vp(0.0), vp(downloadFabInset()))
    }
}

/**
 * 右下角「打开下载文件夹」按钮。
 *
 * 手机视图的底部悬浮胶囊会盖住原来的右下角（胶囊几乎占满宽度），所以用
 * `downloadFabInset()` 把按钮抬到胶囊上方。
 */
func downloadFolderFab(state: AppState): Unit {
    SelineFab("folder-open", {=> selineOpenFolder(state.downloadDir.value)})
}

/** 下载页顶部小工具条：任务数 + 排序 + 状态筛选 + 「清空已结束」。 */
func downloadToolbar(state: AppState): Unit {
    let theme = selineTheme()
    // 失败/停止的任务一键重试：失败的多时不用一条条点
    let retryable = state.failedDownloadCount()
    let hasFinished = state.hasFinishedDownloads()
    // 手机上"计数 + 重试 + 排序 + 清空"一行放不下（实测清空会被挤出屏幕），
    // 所以桌面保持一行、手机把「清空已结束」挪到第二行右侧。
    let clearOnTopRow = hasFinished && !isMobileLayout()
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            let query = state.downloadQuery.value.trimAscii()
            let countText = if (query.isEmpty()) {
                "${state.downloadItems.value.size} 个任务"
            } else {
                "${state.downloadItems.value.size} 个任务 · 匹配 ${state.visibleDownloads().size} 个"
            }
            Label(countText).fontSize(theme.fontCaption).muted()
            Spacer()
            if (retryable > 0) {
                SelineButton("重试失败 ${retryable}", {=> state.retryAllFailedDownloads()},
                    glyph: "refresh", kind: SelineButtonKind.Secondary, compact: true)
            }
            // 排序做成"点一下换一种"：三个模式不值得占一行分段控件
            // 手机上「匹配 N 个 + 重试 + 排序 + 清空」一行放不下（实测排序被切掉），
            // 所以手机把排序/清空挪到第二行。
            if (!isMobileLayout()) {
                // 目录里有、列表里没有的书（记录被删/外部下载）可以一键登记回来
                SelineButton("扫描目录", {=> state.scanDownloadDirForLocalFiles()},
                    glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true,
                    busy: state.downloadScanBusy.value)
                SelineButton("排序：${state.downloadSortLabel()}", {=> state.cycleDownloadSort()},
                    glyph: "list", kind: SelineButtonKind.Ghost, compact: true)
                if (clearOnTopRow) {
                    SelineButton("清空记录", {=> state.askClearFinishedDownloads()},
                        glyph: "trash", kind: SelineButtonKind.Ghost, compact: true)
                }
            } else {
                // 手机 320 宽时「扫描 + 排序：最近添加 + 清空记录」一行放不下
                // （实测清空记录被窗口右边缘切掉），所以扫描放第一行右侧、排序清空放第二行。
                SelineButton("扫描", {=> state.scanDownloadDirForLocalFiles()},
                    glyph: "folder-open", kind: SelineButtonKind.Ghost, compact: true,
                    busy: state.downloadScanBusy.value)
            }
        }.hug().fillWidth()
        if (isMobileLayout()) {
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                Spacer()
                SelineButton("排序：${state.downloadSortLabel()}", {=> state.cycleDownloadSort()},
                    glyph: "list", kind: SelineButtonKind.Ghost, compact: true)
                if (hasFinished) {
                    SelineButton("清空记录", {=> state.askClearFinishedDownloads()},
                        glyph: "trash", kind: SelineButtonKind.Ghost, compact: true)
                }
            }.hug().fillWidth()
        }
        // 书名过滤：任务多时状态筛选不够用（只筛本地记录，不发请求）
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineTextField(state.downloadQuery.value,
                {text => state.setDownloadQuery(text)},
                placeholder: "按书名过滤下载记录", glyph: "search", height: 34.0,
                width: if (isMobileLayout()) { 0.0 } else { 320.0 })
                .flex()
            if (!state.downloadQuery.value.trimAscii().isEmpty()) {
                SelineButton("清除", {=> state.clearDownloadQuery()}, glyph: "close",
                    kind: SelineButtonKind.Ghost, compact: true)
            }
        }.hug().fillWidth()
        SelineSegmented(DOWNLOAD_FILTER_LABELS, state.downloadFilter.value,
            {index => state.setDownloadFilter(index)}, stretch: true, minSegment: 72.0)
            .fillWidth()
    }.hug().fillWidth().padding(2.0, 0.0, 2.0, 0.0)
}


/** 细进度条。 */
class DownloadProgressBar <: Widget {
    private let percent: Float32
    private let barHeight: Float32
    private let trackColor: ?Color
    private var frame = Rect.zero()

    init(percent!: Float32, height!: Float32, track!: ?Color = None) {
        this.percent = percent
        this.barHeight = height
        this.trackColor = track
        emit(this)
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, barHeight)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        let palette = selineTheme().palette
        let radius = barHeight * 0.5
        let track = match (trackColor) {
            case Some(value) => value
            case None => palette.surfaceSunken
        }
        paintSurface(ctx.renderer, frame, track, radius)
        let filled = frame.w * clamp01(percent / 100.0)
        if (filled > 0.5) {
            paintSurface(ctx.renderer,
                Rect(frame.x, frame.y, max(filled, barHeight), frame.h),
                palette.accent, radius)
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
 * 下载列表窗口化：[first, last) 的可见行区间（纯函数，便于单测）。
 *
 * 为什么必须夹取：chui 的 ScrollView 只在渲染期夹滚动偏移，**不把夹取后的值写回
 * 外部 State**。用户滚到底继续滚滚轮时 `downloadsScroll.value` 会一直变大 ——
 * 如果直接用它算 first，就会得到 first > total，while 循环一行都不执行 →
 * 整页空白（书单页 2026-11 的"越滚内容越没"就是这个原因，这里是同一类）。
 */
func downloadWindowRange(scroll: Float32, pitch: Float32, viewport: Float32,
    total: Int64): Array<Int64> {
    if (total <= 0 || pitch <= 0.0) {
        return [0, 0]
    }
    let safeScroll = if (scroll > 0.0) { scroll } else { Float32(0.0) }
    // 关键：先把滚动量夹到**真实可滚范围**，再算可见行。
    // 只把 first 夹到 total-1 是不够的：列表从 63 条清到 10 条时，真实可视区是
    // [maxScroll, maxScroll+viewport]，只建最后一行会剩一大片空白。
    let contentHeight = Float32(total) * pitch
    let maxScroll = if (contentHeight - viewport > 0.0) { contentHeight - viewport } else { Float32(0.0) }
    let effective = if (safeScroll > maxScroll) { maxScroll } else { safeScroll }
    var first = Int64(effective / pitch) - 1
    if (first < 0) {
        first = 0
    }
    if (first > total - 1) {
        first = total - 1
    }
    let span = if (viewport > 0.0) { Int64(viewport / pitch) } else { Int64(0) }
    var last = first + span + 2
    if (last > total) {
        last = total
    }
    [first, last]
}
