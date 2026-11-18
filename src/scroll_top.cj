/*
 * 长列表的「回到顶部」浮动按钮。
 *
 * 滚动超过一屏多一点才出现（`SCROLL_TOP_THRESHOLD`）：短列表还没滚动时就冒出来很吵。
 * 铺满窗口只画右下角一小块，点在自己矩形外一律放行 —— 不能挡住底下内容。
 */
package seline_read

import chui.*
import seline_ui.*

/** 超过这个滚动量才显示按钮（约一屏多）。 */
let SCROLL_TOP_THRESHOLD: Float32 = 360.0
/** 按钮直径。 */
let SCROLL_TOP_SIZE: Float32 = 44.0

class ScrollTopButton <: Widget {
    private let state: AppState
    private var frame = Rect.zero()
    private var hovered = false

    init(state: AppState) {
        this.state = state
        emit(this)
    }

    /** 按钮矩形：右下角；手机上抬到底部胶囊上方。 */
    private func buttonRect(): Rect {
        let bottomInset: Float32 = if (isMobileLayout()) {
            MOBILE_TAB_BAR_SPACE + 16.0
        } else {
            32.0
        }
        // 右侧留 40：内容区右侧还有滚动条槽（12）+ 面板内边距，24 会压在滚动条上（实测截图）
        let rightInset: Float32 = if (isMobileLayout()) { 20.0 } else { 40.0 }
        Rect(frame.w - SCROLL_TOP_SIZE - rightInset,
            frame.h - SCROLL_TOP_SIZE - bottomInset,
            SCROLL_TOP_SIZE, SCROLL_TOP_SIZE)
    }

    public func measure(_: UiContext, available: Size): Size {
        Size(available.w, available.h)
    }

    public func layout(_: UiContext, rect: Rect): Unit {
        frame = rect
    }

    public func draw(ctx: UiContext): Unit {
        if (state.activeScrollOffset() <= SCROLL_TOP_THRESHOLD) {
            return
        }
        let theme = selineTheme()
        let palette = theme.palette
        let target = buttonRect()
        let center = target.centerX()
        paintSurface(ctx.renderer, target,
            if (hovered) { palette.surfaceHover } else { palette.surfaceRaised },
            target.w * 0.5)
        drawGlyph(ctx.renderer, "up", centeredSquare(center, target.centerY(), 20.0),
            if (hovered) { palette.accent } else { palette.text }, 1.0)
    }

    public func handle(ctx: UiContext, event: UiEvent): Bool {
        if (state.activeScrollOffset() <= SCROLL_TOP_THRESHOLD) {
            return false
        }
        let target = buttonRect()
        match (event) {
            case UiEvent.MouseMove(x, y) =>
                hovered = target.contains(x, y)
                false
            case UiEvent.MouseDown(MouseButton.Left, x, y) => target.contains(x, y)
            case UiEvent.MouseUp(MouseButton.Left, x, y) =>
                if (target.contains(x, y)) {
                    state.scrollActivePageToTop()
                    true
                } else {
                    false
                }
            case _ => false
        }
    }
}
