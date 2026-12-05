/*
 * 「网站下载记录」：服务端记的下载历史（`GET /eapi/user/book/downloaded`）。
 *
 * 和「下载」页的本地记录是两回事：本地只记**本应用发起**的下载，换机器/重装就没了；
 * 服务端记的是这个账号在任意设备上的下载。
 *
 * 最初放在账号页；按用户要求（2026-11）移到「下载」页底部，和本地下载记录同屏，
 * 但仍分成独立区块并保留"本机/网站"的说明，避免两种记录混在一起。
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

/** 「下载」页的「网站下载记录」分段内容（登录/加载/错误/空/列表）。 */
func serverDownloadsPageSection(state: AppState): Unit {
    state.ensureServerDownloadsLoaded()
    let theme = selineTheme()
    if (!state.loggedIn.value) {
        SelineCenteredState {
            emptyBlock("person_fill", "登录后查看网站下载记录",
                "网站下载记录属于账号数据（含其它设备），登录后自动加载",
                actionLabel: "登录",
                onAction: Some({=> state.openLoginDialog()}))
        }.fillWidth().flex()
        return
    }
    if (!state.serverDownloadsError.value.isEmpty()) {
        SelineCenteredState {
            errorStateCard("网站下载记录加载失败", state.serverDownloadsError.value,
                retry: Some({=> state.loadServerDownloads()}),
                busy: state.serverDownloadsLoading.value)
        }.fillWidth().flex()
        return
    }
    if (state.serverDownloadsLoading.value && state.serverDownloads.value.isEmpty()) {
        SelineCenteredState {
            VStack(spacing: vp(SELINE_SPACE_SM)) {
                SelineSpinner(size: 26.0)
                Label("正在加载网站下载记录…").fontSize(theme.fontCaption).muted()
            }.hug()
        }.fillWidth().flex()
        return
    }
    if (state.serverDownloads.value.isEmpty()) {
        SelineCenteredState {
            emptyBlock("download", "这个账号还没有下载过书",
                "在网站上下载过的书会自动出现在这里",
                actionLabel: "刷新",
                onAction: Some({=> state.loadServerDownloads()}),
                actionGlyph: "refresh")
        }.fillWidth().flex()
        return
    }
    // 有数据：和首页书墙一样的卡片网格，不套整块白色背景
    pageScrollView(scrollState: state.downloadsScroll) {
        VStack(spacing: vp(0.0)) {
            bookGrid(state, state.serverDownloads.value)
            if (state.serverDownloadsNextPage.value > 0) {
                LoadMoreNotice(trigger: {=>
                    if (!state.serverDownloadsLoading.value) {
                        // 和书单页一致：滚到底自动补页时给 Toast，用户知道在加载什么
                        state.showToastNow("正在加载更多网站下载记录…", kind: ToastKind.Info)
                        state.showMoreServerDownloads()
                    }
                })
            }
        }.padding(PAGE_PAD, 4.0, PAGE_PAD, 96.0)
    }.fillWidth().flex()
}
