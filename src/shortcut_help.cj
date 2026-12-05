/*
 * 快捷键帮助面板（Ctrl+K 或 设置 → 显示 → 快捷键）。
 *
 * 快捷键散在代码里用户看不到：不写出来，等于只有作者自己知道。
 * 面板本身就是一张说明卡：左列按键、右列作用，底部「知道了」关闭。
 */
package seline_read

import std.collection.ArrayList
import chui.*
import seline_ui.*

/** 一行快捷键说明（按键 / 作用）。 */
class ShortcutEntry {
    let keys: String
    let action: String

    init(keys: String, action: String) {
        this.keys = keys
        this.action = action
    }
}

/** 全部快捷键（顺序 = 面板里的展示顺序）。 */
func shortcutEntries(): ArrayList<ShortcutEntry> {
    let rows = ArrayList<ShortcutEntry>()
    rows.add(ShortcutEntry("Ctrl + F", "聚焦标题栏搜索框"))
    rows.add(ShortcutEntry("Ctrl + K", "打开/关闭这个快捷键面板"))
    rows.add(ShortcutEntry("Ctrl + R", "重新加载当前页面"))
    rows.add(ShortcutEntry("Ctrl + H", "打开搜索历史"))
    rows.add(ShortcutEntry("↑ / ↓ / Home / End", "搜索历史面板：选择条目（首尾环绕）"))
    rows.add(ShortcutEntry("Enter / Delete", "搜索历史面板：搜索选中 / 删除选中"))
    rows.add(ShortcutEntry("Esc", "逐层关闭浮层，或从详情/搜索返回"))
    rows.add(ShortcutEntry("鼠标侧键 / 返回键", "二级页面返回"))
    rows.add(ShortcutEntry("双击标题栏", "最大化 / 还原"))
    rows
}

/** 快捷键帮助浮层。 */
func shortcutHelpPanel(state: AppState): Unit {
    let theme = selineTheme()
    let palette = theme.palette
    let rows = shortcutEntries()
    ZStack {
        DialogScrim({=> state.closeShortcutHelp()})
        VStack(spacing: vp(0.0)) {
            Spacer()
            HStack(spacing: vp(0.0)) {
                Spacer()
                dialogPanelBody {
                VStack(spacing: vp(SELINE_SPACE_SM)) {
                    ZStack {
                        Label("键盘快捷键").fontSize(theme.fontHeading).bold()
                            .textAlign(TextAlign.Center).fillWidth()
                        HStack(spacing: vp(0.0)) {
                            Spacer()
                            SelineButton("关闭", {=> state.closeShortcutHelp()},
                                glyph: "close", kind: SelineButtonKind.Ghost, compact: true)
                        }.hug().fillWidth()
                    }.fillWidth()
                    Label("这些组合在任何页面都能用（输入框聚焦时 Ctrl 组合仍然生效）。")
                        .fontSize(theme.fontCaption).muted().wrap()
                        .textAlign(TextAlign.Center).fillWidth()
                    // 条目有十几条，手机 844 高放不下（实测溢出到屏幕外）：
                    // 放进有高度上限的滚动区，桌面也一并受益（小窗口不会撑爆）
                    ScrollView(body: {=>
                        // 内容整体居中：用户要求去掉底部按钮后不要左对齐留一大片空白
                        HStack(spacing: vp(0.0)) {
                            Spacer()
                            VStack(spacing: vp(SELINE_SPACE_SM)) {
                                for (row in rows) {
                                    // 桌面：按键列固定 150 宽，说明对齐成一列；
                                    // 手机放不下两列（实测说明文字会溢出卡片），改成上下两行。
                                    if (isMobileLayout()) {
                                        VStack(spacing: vp(2.0)) {
                                            Label(row.keys).fontSize(theme.fontBody)
                                                .foregroundColor(palette.accent)
                                                .textAlign(TextAlign.Center).fillWidth()
                                            Label(row.action).fontSize(theme.fontCaption)
                                                .muted().wrap()
                                                .textAlign(TextAlign.Center).fillWidth()
                                        }.hug().fillWidth()
                                    } else {
                                        HStack(spacing: vp(SELINE_SPACE_SM)) {
                                            Label(row.keys).fontSize(theme.fontBody)
                                                .foregroundColor(palette.accent)
                                                .width(150.0)
                                            Label(row.action).fontSize(theme.fontBody).wrap()
                                            Spacer()
                                        }.hug().fillWidth()
                                    }
                                }
                            }.hug().width(if (isMobileLayout()) { 272.0 } else { 440.0 })
                            Spacer()
                        }.hug().fillWidth()
                    }).scrollOptions(appScrollOptions())
                        .scrollState(state.shortcutHelpScroll)
                        // height 是 Widget 的方法，必须最后调（否则返回类型是 Widget，
                        // 后面的 scrollOptions/scrollState 就不在接口上了）
                        .height(if (isMobileLayout()) { 430.0 } else { 350.0 })
                }.hug().width(if (isMobileLayout()) { 320.0 } else { 520.0 })
                    .padding(24.0, 22.0, 24.0, 22.0)
                    .background(palette.surfaceRaised, vp(16.0))
                }
                Spacer()
            }.hug().fillWidth()
            Spacer()
        }.fillWidth().fillHeight()
    }.fillWidth().fillHeight()
}