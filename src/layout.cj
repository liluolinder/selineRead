/*
 * 手机视图的适配层：断点、底部胶囊占位、手机列数。
 *
 * 通用逻辑（窗口度量、断点、悬浮胶囊控件）都在 `seline_ui`：
 * - `SELINE_WINDOW` / `SelineWindowMetricsDriver`：每帧记录窗口逻辑尺寸；
 * - `SelineFloatingTabBar`：底部悬浮页签胶囊；
 * - `selineAwareColumns`：按桌面/手机给最小列数。
 *
 * 这里只放本应用的外壳常量与便捷函数，避免各页面直接记数字。
 */
package seline_read

import seline_ui.*

/**
 * 窗口最小尺寸（逻辑像素）。
 *
 * 必须和 `app.setMinimumSize`、以及自绘边缘缩放的夹取用同一组值：
 * 早先边缘缩放的循环里写死了 900x600，于是"手动拖窗口永远进不了手机态"。
 */
let MIN_WINDOW_WIDTH: Float32 = 360.0
let MIN_WINDOW_HEIGHT: Float32 = 560.0

/** 是否手机布局（窗口逻辑宽度 < `SELINE_MOBILE_BREAKPOINT`）。 */
func isMobileLayout(): Bool {
    SELINE_WINDOW.mobile()
}

/** 底部悬浮页签胶囊：高度 / 上下留白 / 内容区底部预留（与 seline_ui 一致）。 */
let MOBILE_TAB_BAR_HEIGHT: Float32 = SELINE_MOBILE_TAB_BAR_HEIGHT
let MOBILE_TAB_BAR_GAP: Float32 = SELINE_MOBILE_TAB_BAR_GAP
let MOBILE_TAB_BAR_SPACE: Float32 = SELINE_MOBILE_TAB_BAR_SPACE

/** 网格最小列数：手机上一行少放一列（竖版书封在手机上 3 列会挤成一团）。 */
func mobileAwareColumns(desktop: Int64, mobile: Int64): Int64 {
    selineAwareColumns(desktop, mobile)
}