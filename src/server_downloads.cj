/*
 * 「网站下载记录」：服务端记的下载历史（`GET /eapi/user/book/downloaded`）。
 *
 * 和「下载」页的本地记录是两回事：本地只记**本应用发起**的下载，换机器/重装就没了；
 * 服务端记的是这个账号在任意设备上的下载，所以放在账号页而不是下载页。
 */
package seline_read

import std.collection.ArrayList
import chui.*
import seline_ui.*

/**
 * 合并一批书到已有列表：按 id 去重、保持顺序。
 *
 * 服务端分页可能因为"下载了新书"导致上一页末尾与下一页开头重复，
 * 直接 append 会出现两张一样的卡。
 */
func mergeBookCells(existing: ArrayList<BookCell>,
    incoming: ArrayList<BookCell>): ArrayList<BookCell> {
    let seen = ArrayList<Int64>()
    let out = ArrayList<BookCell>()
    for (cell in existing) {
        if (!seen.contains(cell.id)) {
            seen.add(cell.id)
            out.add(cell)
        }
    }
    for (cell in incoming) {
        if (!seen.contains(cell.id)) {
            seen.add(cell.id)
            out.add(cell)
        }
    }
    out
}

/** 账号页的「网站下载记录」区块（登录后才显示）。 */
func serverDownloadsSection(state: AppState): Unit {
    state.ensureServerDownloadsLoaded()
    let theme = selineTheme()
    let palette = theme.palette
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            Label("网站下载记录").fontSize(theme.fontHeading).bold()
            if (state.serverDownloadsLoading.value) {
                Label("加载中…").fontSize(theme.fontCaption).muted()
            } else if (state.serverDownloads.value.size > 0) {
                Label("${state.serverDownloads.value.size} 本").fontSize(theme.fontCaption).muted()
            }
            Spacer()
            SelineButton("刷新", {=> state.loadServerDownloads()}, glyph: "refresh",
                kind: SelineButtonKind.Ghost, compact: true,
                busy: state.serverDownloadsLoading.value)
        }.hug().fillWidth()
        AppWrappedText("这个账号在网站上的下载记录（含其它设备）；" +
            "本机「下载」页只记本应用发起的下载。", pointSize: theme.fontCaption,
            tone: AppTextTone.Muted)
        if (!state.serverDownloadsError.value.isEmpty()) {
            AppWrappedText(state.serverDownloadsError.value, pointSize: theme.fontCaption,
                tone: AppTextTone.Danger)
        } else if (state.serverDownloadsLoading.value &&
            state.serverDownloads.value.isEmpty()) {
            bookSkeletonGrid(count: 6)
        } else if (state.serverDownloads.value.isEmpty()) {
            Label("这个账号还没有下载过书").fontSize(theme.fontCaption).muted()
        } else {
            bookGrid(state, state.serverDownloads.value)
            if (state.serverDownloadsNextPage.value > 0) {
                LoadMoreNotice(trigger: {=> state.showMoreServerDownloads()})
            }
        }
    }.hug().fillWidth().padding(12.0)
        .background(palette.surfaceRaised, vp(12.0))
}
