/*
 * 搜索历史面板（自绘浮层）。
 *
 * 为什么不用通用的 `SelineContextMenuOverlay`：那个菜单一行只有一个动作，而历史
 * 记录需要"点关键词 = 搜索、点右侧 ✕ = 删除这一条"两种命中区。自绘面板把每行拆成
 * 正文区 + 删除区，并保留底部「清空搜索历史」。
 *
 * 锚点跟下载菜单一致：贴在标题栏搜索框正下方（桌面居中、手机靠左），越界自动夹回视口。
 */
package seline_read

import chui.*
import seline_ui.*

/** 面板宽度 / 行高 / 视口边距。 */
let SEARCH_HISTORY_PANEL_W: Float32 = 300.0
let SEARCH_HISTORY_ROW_H: Float32 = 36.0
/** 每行右侧删除区的宽度（含留白）。 */
let SEARCH_HISTORY_DELETE_W: Float32 = 34.0

/**
 * 搜索历史浮层。
 *
 * `handle` 里对面板内的按下/抬起全部消费（避免点穿到下面的书卡），
 * 面板外点击 = 关闭（与上下文菜单一致）。
 */
class SearchHistoryPanel <: Widget {
    private let state: AppState
    private let onDismiss: () -> Unit
    private var frame = Rect.zero()

    init(state: AppState, onDismiss: () -> Unit) {
        this.state = state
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

    /** 面板矩形：锚在搜索框下方，越界夹回视口。 */
    private func panelRect(): Rect {
        let historyCount = Int64(state.searchHistory.value.size)
        let rows = historyCount + 1
        let height = SEARCH_HISTORY_ROW_H * Float32(rows) + 8.0
        let margin: Float32 = 10.0
        var x: Float32 = if (isMobileLayout()) {
            Float32(16.0)
        } else {
            frame.w * 0.5 - SEARCH_HISTORY_PANEL_W * 0.5
        }
        var y = TITLE_BAR_HEIGHT + 6.0
        if (x + SEARCH_HISTORY_PANEL_W > frame.right() - margin) {
            x = fmax(margin, frame.right() - margin - SEARCH_HISTORY_PANEL_W)
        }
        if (y + height > frame.bottom() - margin) {
            y = fmax(margin, frame.bottom() - margin - height)
        }
        Rect(x, y, SEARCH_HISTORY_PANEL_W, height)
    }

    /** 第 `index` 行的矩形（`index == size` 是「清空」行）。 */
    private func rowRect(index: Int64): Rect {
        let panel = panelRect()
        Rect(panel.x + 4.0, panel.y + 4.0 + SEARCH_HISTORY_ROW_H * Float32(index),
            panel.w - 8.0, SEARCH_HISTORY_ROW_H)
    }

    /** 一行的删除区（右侧固定宽度）。 */
    private func deleteZone(row: Rect): Rect {
        Rect(row.right() - SEARCH_HISTORY_DELETE_W, row.y,
            SEARCH_HISTORY_DELETE_W - 4.0, row.h)
    }

    public func draw(ctx: UiContext): Unit {
        let theme = selineTheme()
        let palette = theme.palette
        let panel = panelRect()
        paintCard(ctx.renderer, panel, palette.surfaceRaised, theme.radiusSmall,
            border: palette.borderStrong, shadow: palette.shadow, shadowSpread: 18.0)
        let history = state.searchHistory.value
        var index = 0
        while (index < history.size) {
            let row = rowRect(index)
            let keyword = history[index]
            let hovered = ctx.isHovered("hist:${index}")
            // 键盘选中用 accentSoft（和 hover 区分开：否则看不出"现在按 Enter 会搜哪一条"）
            let selected = state.searchHistoryIndex.value == index
            if (hovered || selected) {
                paintSurface(ctx.renderer, row,
                    if (selected) { palette.accentSoft } else { palette.surfaceHover },
                    theme.radiusSmall)
            }
            drawGlyph(ctx.renderer, "history",
                Rect(row.x + 10.0, row.centerY() - 8.0, 16.0, 16.0), palette.textMuted, 1.0)
            let textWidth = row.w - 10.0 - 18.0 - SEARCH_HISTORY_DELETE_W
            let shown = state.fittedText(ctx, keyword, textWidth, theme.fontLabel, false,
                theme.fontFamily)
            paintText(ctx.renderer, shown,
                Rect(row.x + 32.0, row.y, textWidth, row.h), palette.text,
                theme.fontLabel, family: theme.fontFamily)
            // 删除区：hover 时换成危险色，提示"这一下是删"
            let deleteRect = deleteZone(row)
            let deleteHovered = ctx.isHovered("histdel:${index}")
            drawGlyph(ctx.renderer, "close",
                Rect(deleteRect.centerX() - 7.0, deleteRect.centerY() - 7.0, 14.0, 14.0),
                if (deleteHovered) { palette.danger } else { palette.textFaint }, 1.0)
            index += 1
        }
        // 底部「清空搜索历史」
        let clearRow = rowRect(Int64(history.size))
        if (ctx.isHovered("histclear")) {
            paintSurface(ctx.renderer, clearRow, palette.surfaceHover, theme.radiusSmall)
        }
        drawGlyph(ctx.renderer, "trash",
            Rect(clearRow.x + 10.0, clearRow.centerY() - 8.0, 16.0, 16.0),
            palette.textMuted, 1.0)
        paintText(ctx.renderer, "清空搜索历史",
            Rect(clearRow.x + 32.0, clearRow.y, clearRow.w - 40.0, clearRow.h),
            palette.textMuted, theme.fontLabel, family: theme.fontFamily)
    }

    public func handle(ctx: UiContext, event: UiEvent): Bool {
        // 滚轮：关面板并把滚动还给下面的内容
        match (event) {
            case UiEvent.MouseWheel(_, _, _, _) =>
                onDismiss()
                return false
            case _ => ()
        }
        let history = state.searchHistory.value
        var index = 0
        while (index < history.size) {
            let row = rowRect(index)
            let keyword = history[index]
            let deleteRect = deleteZone(row)
            claimHoverIfInside(ctx, event, row, "hist:${index}", CursorShape.Interactive)
            claimHoverIfInside(ctx, event, deleteRect, "histdel:${index}", CursorShape.Interactive)
            // ⚠ 删除区必须先判断：它包含在整行里，顺序反了就永远删不掉
            if (handlePointerClick(ctx, event, deleteRect, "histdel:${index}",
                {=> state.removeSearchKeyword(keyword)}, ink: false)) {
                return true
            }
            if (handlePointerClick(ctx, event, row, "hist:${index}",
                {=> state.selectSearchKeyword(keyword)}, ink: false)) {
                return true
            }
            index += 1
        }
        let clearRow = rowRect(Int64(history.size))
        claimHoverIfInside(ctx, event, clearRow, "histclear", CursorShape.Interactive)
        if (handlePointerClick(ctx, event, clearRow, "histclear",
            {=> state.clearSearchHistory()}, ink: false)) {
            return true
        }
        match (event) {
            case UiEvent.MouseDown(MouseButton.Left, _, _) => true
            case UiEvent.MouseDown(MouseButton.Right, _, _) =>
                onDismiss()
                true
            case UiEvent.MouseUp(MouseButton.Left, _, _) =>
                onDismiss()
                true
            case UiEvent.KeyDown(Key.Escape, _) =>
                onDismiss()
                true
            // ↑/↓ 选历史项，Enter 直接搜（纯键盘操作，不用去摸鼠标）
            case UiEvent.KeyDown(Key.Down, _) =>
                state.moveSearchHistorySelection(1)
                true
            case UiEvent.KeyDown(Key.Up, _) =>
                state.moveSearchHistorySelection(-1)
                true
            case UiEvent.KeyDown(Key.Enter, _) =>
                state.activateSearchHistorySelection()
                true
            // Delete 删选中项（和点 ✕ 等价，但键盘不用找鼠标）
            case UiEvent.KeyDown(Key.Delete, _) =>
                state.removeSelectedSearchHistory()
                true
            case UiEvent.KeyDown(Key.Home, _) =>
                state.jumpSearchHistorySelection(false)
                true
            case UiEvent.KeyDown(Key.End, _) =>
                state.jumpSearchHistorySelection(true)
                true
            case _ => false
        }
    }
}