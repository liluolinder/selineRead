/*
 * 下载记录行（**自绘**）。
 *
 * 为什么自绘：每行原来是 5~8 个组合控件（标题/状态/进度/三个按钮），而 chui 的 measure 是
 * 逐控件做的 —— 63 条记录实测 167ms/帧，窗口化到 13 行后仍要 ~14ms。自绘后一行只剩
 * 几次 paintText + 一次封面绘制，按钮也自己画（悬停高亮 + 命中区），不再依赖子控件树。
 */
package seline_read

import std.collection.ArrayList
import chui.*
import seline_ui.*

/** 行内动作按钮的尺寸（紧凑按钮：图标 + 文字）。 */
private let DL_ROW_PAD: Float32 = 12.0
private let DL_ROW_COVER_W: Float32 = 44.0
private let DL_ROW_BTN_H: Float32 = 26.0
private let DL_ROW_BTN_GAP: Float32 = 8.0
private let DL_ROW_ICON: Float32 = 14.0

/** 一个行内动作按钮（draw 里画、handle 里命中）。 */
private class DownloadRowButton {
    let id: String
    let glyph: String
    let label: String
    var rect: Rect

    init(id: String, glyph: String, label: String) {
        this.id = id
        this.glyph = glyph
        this.label = label
        this.rect = Rect.zero()
    }
}

/** 一条下载记录（固定高度行，供虚拟化使用）。 */
class DownloadRowView <: Widget {
    private let state: AppState
    private let item: DownloadItem
    private var frame = Rect.zero()
    /** 悬停中的按钮 id（空串 = 没有）。 */
    private var hoveredButton: String = ""
    private var hovered = false

    init(state: AppState, item: DownloadItem) {
        this.state = state
        this.item = item
        emit(this)
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, DOWNLOAD_ROW_H)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    private func coverRect(): Rect {
        let height = DL_ROW_COVER_W / BOOK_COVER_ASPECT
        Rect(frame.x + DL_ROW_PAD, frame.centerY() - height / 2.0, DL_ROW_COVER_W, height)
    }

    /** 内容块总高度（用于在固定行高里垂直居中，而不是贴顶留一大截空白）。 */
    private func contentHeight(): Float32 {
        let headerH: Float32 = 18.0
        let barH: Float32 = 6.0
        var height = headerH + 4.0 + barH
        if (!item.error.isEmpty()) {
            height += 4.0 + 16.0
        }
        if (!item.active()) {
            height += 4.0 + DL_ROW_BTN_H
        }
        height
    }

    private func textX(): Float32 {
        frame.x + DL_ROW_PAD + DL_ROW_COVER_W + 12.0
    }

    /**
     * 本行的动作按钮（顺序与旧 UI 一致）。
     *
     * 按钮矩形依赖文字宽度，所以需要 ctx；`handle` 里也有 ctx，可以直接算。
     */
    private func buttons(ctx: UiContext): ArrayList<DownloadRowButton> {
        let theme = selineTheme()
        let out = ArrayList<DownloadRowButton>()
        if (item.active()) {
            // 下载中：右侧「停止」，垂直居中
            let button = DownloadRowButton("stop", "close", "停止")
            let textW = ctx.renderer.textWidth("停止", pointSize: theme.fontCaption)
            let width = DL_ROW_ICON + 4.0 + textW + 16.0
            button.rect = Rect(frame.right() - DL_ROW_PAD - width,
                frame.centerY() - DL_ROW_BTN_H / 2.0, width, DL_ROW_BTN_H)
            out.add(button)
            return out
        }
        // 已结束：打开/重新下载 + 文件夹 + 删除
        if (item.status == DL_COMPLETED) {
            out.add(DownloadRowButton("open", "doc", "打开"))
        } else {
            // 停止/失败都有 .tmp 续存点，重试会从断点继续 —— 按钮文字别写"重新下载"，
            // 否则用户以为要从头下一遍（实测引擎 integrationPauseThenResumeReusesBytes 证明会复用）。
            out.add(DownloadRowButton("retry", "refresh", downloadRetryLabel(item.status)))
        }
        out.add(DownloadRowButton("folder", "folder-open", "文件夹"))
        out.add(DownloadRowButton("delete", "trash", "删除"))
        var x = textX()
        let y = frame.bottom() - DL_ROW_PAD - DL_ROW_BTN_H
        for (button in out) {
            let textW = ctx.renderer.textWidth(button.label, pointSize: theme.fontCaption)
            let width = DL_ROW_ICON + 4.0 + textW + 16.0
            button.rect = Rect(x, y, width, DL_ROW_BTN_H)
            x += width + DL_ROW_BTN_GAP
        }
        out
    }

    public func draw(ctx: UiContext): Unit {
        if (!visibleInViewport(ctx, frame)) {
            return
        }
        let theme = selineTheme()
        let palette = theme.palette
        paintSurface(ctx.renderer, frame,
            if (hovered) { palette.surfaceHover } else { palette.surfaceRaised }, 10.0)
        drawBookCover(ctx, state, item.cover, coverRect(), 6.0)

        let actions = buttons(ctx)
        // 文字列右侧边界：下载中的行要给「停止」按钮让位
        var right = frame.right() - DL_ROW_PAD
        for (action in actions) {
            if (action.id == "stop") {
                right = action.rect.x - 12.0
            }
        }
        let left = textX()
        let available = max(Float32(80.0), right - left)
        // 内容垂直居中：固定行高 104 是为了虚拟化，内容本身只有 ~58-78 高
        let contentTop = frame.y + max(Float32(0.0),
            (DOWNLOAD_ROW_H - contentHeight()) / 2.0)
        let headerY = contentTop
        let headerH: Float32 = 18.0
        // 状态 + 进度文字先量，标题用剩下的宽度（超长省略号由 fittedText 处理）
        // 窄行（手机）放不下"标题 + 状态 + 完整进度文字"：把百分比并进状态，
        // 右侧进度文字整段不画。否则 `right - progressW` 会跑到标题左边，两段字叠在一起
        //（手机 390 宽实测叠成一团）。
        let narrow = available < 260.0
        let statusLabel = if (narrow && !item.percentText().isEmpty()) {
            "${item.status} ${item.percentText()}"
        } else {
            item.status
        }
        var progress = if (narrow) { "" } else { item.progressText() }
        var progressW = if (progress.isEmpty()) {
            Float32(0.0)
        } else {
            ctx.renderer.textWidth(progress, pointSize: theme.fontCaption)
        }
        // 进度文字占掉一半以上可用宽度 → 标题会被挤没：干脆不画进度文字（标题优先）。
        if (!progress.isEmpty() && progressW > available * 0.55) {
            progress = ""
            progressW = 0.0
        }
        var statusW: Float32 = ctx.renderer.textWidth(statusLabel, pointSize: theme.fontCaption) + 8.0
        let titleMax: Float32 = max(Float32(60.0), available - statusW - progressW - 16.0)
        let title = state.fittedText(ctx, item.title, titleMax, theme.fontBody, true,
            theme.fontFamily)
        paintText(ctx.renderer, title, Rect(left, headerY, titleMax, headerH),
            palette.text, theme.fontBody, style: selineFontStyle(bold: true),
            family: theme.fontFamily)
        let titleW = min(titleMax, ctx.renderer.textWidth(title, pointSize: theme.fontBody,
            style: selineFontStyle(bold: true)))
        paintText(ctx.renderer, statusLabel,
            Rect(left + titleW + 8.0, headerY, statusW, headerH),
            if (item.status == DL_FAILED) { palette.danger } else { palette.textMuted },
            theme.fontCaption, family: theme.fontFamily)
        if (!progress.isEmpty()) {
            let progressX = downloadRowProgressX(left, titleW, statusW, right, progressW)
            if (progressX >= 0.0) {
                paintText(ctx.renderer, progress,
                    Rect(progressX, headerY, progressW, headerH), palette.textMuted,
                    theme.fontCaption, family: theme.fontFamily)
            }
        }

        // 进度条
        let barY = headerY + headerH + 4.0
        let barRect = Rect(left, barY, available, 6.0)
        paintSurface(ctx.renderer, barRect, palette.border, 3.0)
        let percent = item.percent()
        if (percent > 0.0) {
            let fillW = barRect.w * min(100.0, percent) / 100.0
            paintSurface(ctx.renderer, Rect(barRect.x, barRect.y, fillW, barRect.h),
                if (item.status == DL_FAILED) { palette.danger } else { palette.accent }, 3.0)
        }
        // 错误行（固定一行，虚拟化要求行高稳定）
        if (!item.error.isEmpty()) {
            let errorY = barY + 6.0 + 4.0
            let errorText = state.fittedText(ctx, item.error, available, theme.fontCaption,
                false, theme.fontFamily)
            paintText(ctx.renderer, errorText, Rect(left, errorY, available, 16.0),
                palette.danger, theme.fontCaption, family: theme.fontFamily)
        }
        // 动作按钮
        for (action in actions) {
            if (hoveredButton == action.id) {
                paintSurface(ctx.renderer, action.rect, palette.surfaceHover, 6.0)
            }
            let iconRect = Rect(action.rect.x + 8.0,
                action.rect.centerY() - DL_ROW_ICON / 2.0, DL_ROW_ICON, DL_ROW_ICON)
            drawGlyph(ctx.renderer, action.glyph, iconRect, palette.textMuted, 1.0)
            paintText(ctx.renderer, action.label,
                Rect(iconRect.right() + 4.0, action.rect.y, action.rect.w - 8.0, DL_ROW_BTN_H),
                palette.textMuted, theme.fontCaption, family: theme.fontFamily)
        }
    }

    /** 执行一个按钮动作（和旧 UI 调的方法完全一致）。 */
    private func activate(id: String): Unit {
        match (id) {
            case "stop" => state.stopDownload(item.taskId)
            case "open" => state.openDownloadedFile(item.taskId)
            case "retry" => state.retryDownload(item.taskId)
            case "folder" => state.revealDownloadedFile(item.taskId)
            case "delete" => state.askDeleteDownloadedFile(item.taskId)
            case _ => ()
        }
    }

    private func buttonAt(ctx: UiContext, x: Float32, y: Float32): String {
        for (action in buttons(ctx)) {
            if (action.rect.contains(x, y)) {
                return action.id
            }
        }
        ""
    }

    public func handle(ctx: UiContext, event: UiEvent): Bool {
        match (event) {
            case UiEvent.MouseMove(x, y) =>
                hovered = frame.contains(x, y)
                hoveredButton = if (hovered) { buttonAt(ctx, x, y) } else { "" }
                false
            case UiEvent.MouseDown(MouseButton.Left, x, y) =>
                frame.contains(x, y)
            case UiEvent.MouseUp(MouseButton.Left, x, y) =>
                let id = buttonAt(ctx, x, y)
                if (!id.isEmpty()) {
                    activate(id)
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
        true
    }
}

/**
 * 右侧进度文字的起始 x；放不下时返回 -1（调用方就不画）。
 *
 * 原来的写法是 `right - progressW`：进度文字比可用宽度还宽时它会跑到标题左边，
 * 两段文字直接叠在一起（手机 390 宽、加上"剩余 x 秒"后必现）。
 */
func downloadRowProgressX(left: Float32, titleW: Float32, statusW: Float32,
    right: Float32, progressW: Float32): Float32 {
    if (progressW <= 0.0) {
        return -1.0
    }
    let minX = left + titleW + statusW + 8.0
    let naturalX = right - progressW
    let x = if (naturalX > minX) { naturalX } else { minX }
    if (x + progressW > right + 0.5) {
        -1.0
    } else {
        x
    }
}
