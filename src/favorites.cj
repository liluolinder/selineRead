/*
 * 收藏页（一级页面）。
 *
 * 数据来自 eapi：`UserApi.saved`（`/user/book/saved`，分页）。
 * 必须登录；未登录时给出去「设置」登录的提示。
 *
 * 交互与首页一致：网格 + 滚到底自动加载下一页；没有页头/刷新按钮。
 */
package seline_read

import chui.*
import seline_ui.*

/**
 * 「还没有收藏」空态是否该显示（纯函数，便于单测）。
 *
 * 踩过的坑：骨架分支是 `!isClientReady()`，而空态是**另一条独立的 if**，
 * 两个条件同时成立时页面会同时画出 12 张骨架 + 「还没有收藏」——
 * 断网/启动期用户会以为"收藏被清空了"。所以空态必须要求客户端就绪。
 */
func favoritesShowsEmptyState(loading: Bool, itemCount: Int64, hasError: Bool,
    clientReady: Bool, forceSkeleton: Bool): Bool {
    !loading && itemCount == 0 && !hasError && clientReady && !forceSkeleton
}

func favoritesPage(state: AppState): Unit {
    state.ensureFavoritesLoaded()
    let failedOnEmpty = !state.favoritesError.value.isEmpty() &&
        state.favorites.value.isEmpty() && !state.favoritesLoading.value
    // 未登录 / 加载失败 / 空收藏 / 筛不出：整页居中。
    // 之前这些块塞在 ScrollView 内容顶部，下面一大片空白，看起来像"页面没画完"。
    if (!state.loggedIn.value) {
        VStack(spacing: vp(0.0)) {
            SelineCenteredState {
                emptyBlock("user", "登录后查看收藏",
                    "去「账号」页登录 Z-Library，就能在这里看到收藏的书籍",
                    actionLabel: "去账号页登录",
                    onAction: Some({=> state.tabSelectFromRail(TAB_ACCOUNT)}))
            }.fillWidth().flex()
        }.fillWidth().fillHeight()
        return
    }
    if (failedOnEmpty) {
        VStack(spacing: vp(0.0)) {
            SelineCenteredState {
                errorStateCard("收藏加载失败", state.favoritesError.value,
                    retry: Some({=> state.loadFavorites()}), busy: state.favoritesLoading.value)
            }.fillWidth().flex()
        }.fillWidth().fillHeight()
        return
    }
    if (favoritesShowsEmptyState(state.favoritesLoading.value,
        Int64(state.favorites.value.size), !state.favoritesError.value.isEmpty(),
        state.isClientReady(), state.forceSkeleton.value)) {
        VStack(spacing: vp(0.0)) {
            SelineCenteredState {
                emptyBlock("star", "还没有收藏", "在 Z-Library 网页端收藏书籍后会显示在这里")
            }.fillWidth().flex()
        }.fillWidth().fillHeight()
        return
    }
    if (!state.favoritesLoading.value && !state.favorites.value.isEmpty() &&
        state.visibleFavorites().isEmpty()) {
        // 有收藏、只是筛不出来：给一条"清除筛选"的出口，别让用户以为收藏没了
        VStack(spacing: vp(0.0)) {
            SelineCenteredState {
                emptyBlock("search", "没有匹配的收藏",
                    "换个关键词，或清除筛选看全部 ${state.favorites.value.size} 本",
                    actionLabel: "清除筛选",
                    onAction: Some({=> state.clearFavoritesFilter()}),
                    actionGlyph: "close")
            }.fillWidth().flex()
        }.fillWidth().fillHeight()
        return
    }
    // 加载中 / 客户端未就绪 / 有数据：回到滚动网格
    VStack(spacing: vp(0.0)) {
        pageScrollView(scrollState: state.favoritesScroll) {
            VStack(spacing: vp(SELINE_SPACE_MD)) {
                // 收藏多起来以后需要排序：接口固定"最近在前"，本地给书名/作者两种
                if (!state.favorites.value.isEmpty()) {
                    favoritesToolbar(state)
                }
                let failed = !state.favoritesError.value.isEmpty()
                if (failed && !state.favorites.value.isEmpty()) {
                    state.toastIfChanged(state.favoritesError.value)
                }
                // 客户端还没就绪时也走骨架：不然会显示「还没有收藏」，看起来像真的没有。
                // 但断网/超时（clientStalled）要给可操作卡片，不能永远转骨架。
                if (!state.isClientReady() && state.clientStalled.value) {
                    clientStalledCard(state)
                } else if (state.favoritesLoading.value || state.forceSkeleton.value ||
                    !state.isClientReady()) {
                    bookSkeletonGrid(count: 12)
                } else {
                    // 收藏页的卡片带「取消收藏」星钮（点一下直接从收藏移除）
                    bookGrid(state, state.visibleFavorites(),
                        unfavorite: !state.favoritesSelectMode.value,
                        selectable: state.favoritesSelectMode.value)
                }
                if (state.favoritesNextPage.value > 0) {
                    LoadMoreNotice(trigger: {=>
                        if (!state.favoritesLoading.value) {
                            // 首屏没铺满窗口时的自动补页同样要提示
                            state.showToastNow("正在加载更多收藏…", kind: ToastKind.Info)
                            state.loadFavorites(reset: false)
                        }
                    })
                }
            }.padding(PAGE_PAD, SELINE_SPACE_MD, PAGE_PAD, 32.0)
        }
    }.fillWidth().fillHeight()
}


/**
 * 收藏页计数文案（纯函数，便于单测）。
 *
 * 服务端总数 > 0 时显示"共 N 本收藏（已加载 M）"——只显示已加载数会让人以为收藏不全；
 * 筛选态显示"共 N 本收藏 · 筛选后 K 本"。
 */
func favoritesCountLabel(filtering: Bool, total: Int64, loaded: Int64, filtered: Int64): String {
    let known = if (total > 0) { total } else { loaded }
    if (filtering) {
        return "共 ${formatCount(known)} 本收藏 · 筛选后 ${filtered} 本"
    }
    if (total > 0 && loaded < total) {
        return "共 ${formatCount(total)} 本收藏（已加载 ${loaded}）"
    }
    "${formatCount(known)} 本收藏"
}

/** 收藏页工具条：数量 + 本地筛选 + 排序（点一下换一种）。 */
func favoritesToolbar(state: AppState): Unit {
    let theme = selineTheme()
    let filtering = !state.favoritesFilter.value.trimAscii().isEmpty()
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        // 多选模式：工具条换成"完成 / 已选 N / 全选 / 取消收藏"，筛选与排序暂时收起
        if (state.favoritesSelectMode.value) {
            let selected = state.selectedFavoritesCount()
            // 手机 390 一行放不下 5 个控件（实测「取消收藏」被挤出屏幕）：
            // 第一行「完成 + 计数 + 全选」，第二行右侧放两个"取消"动作。
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                SelineButton("完成", {=> state.exitFavoritesSelectMode()}, glyph: "check",
                    kind: SelineButtonKind.Ghost, compact: true)
                Label("已选 ${selected} 本").fontSize(theme.fontCaption).muted()
                Spacer()
                SelineButton("全选", {=> state.selectAllVisibleFavorites()}, glyph: "list",
                    kind: SelineButtonKind.Ghost, compact: true)
                if (selected > 0 && !isMobileLayout()) {
                    SelineButton("取消选中", {=> state.clearFavoritesSelection()},
                        glyph: "close", kind: SelineButtonKind.Ghost, compact: true)
                    SelineButton("取消收藏 ${selected} 本",
                        {=> state.cancelSelectedFavorites()}, glyph: "trash",
                        kind: SelineButtonKind.Secondary, compact: true,
                        busy: state.favoriteBusy.value)
                }
            }.hug().fillWidth()
            if (selected > 0 && isMobileLayout()) {
                HStack(spacing: vp(SELINE_SPACE_SM)) {
                    Spacer()
                    SelineButton("取消选中", {=> state.clearFavoritesSelection()},
                        glyph: "close", kind: SelineButtonKind.Ghost, compact: true)
                    SelineButton("取消收藏 ${selected} 本",
                        {=> state.cancelSelectedFavorites()}, glyph: "trash",
                        kind: SelineButtonKind.Secondary, compact: true,
                        busy: state.favoriteBusy.value)
                }.hug().fillWidth()
            }
            return
        }
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            let count = favoritesCountLabel(filtering, state.favoritesTotal.value,
                Int64(state.favorites.value.size), Int64(state.visibleFavorites().size))
            Label(count).fontSize(theme.fontCaption).muted()
            Spacer()
            if (!state.favorites.value.isEmpty()) {
                SelineButton("选择", {=> state.enterFavoritesSelectMode()}, glyph: "check",
                    kind: SelineButtonKind.Ghost, compact: true)
            }
            SelineButton("排序：${state.favoritesSortLabel()}", {=> state.cycleFavoritesSort()},
                glyph: "list", kind: SelineButtonKind.Ghost, compact: true)
        }.hug().fillWidth()
        // 本地筛选：只筛已经加载的收藏，不发请求
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineTextField(state.favoritesFilter.value,
                {text => state.setFavoritesFilter(text)},
                placeholder: "在收藏里搜索书名 / 作者", glyph: "search",
                height: 34.0, width: if (isMobileLayout()) { 0.0 } else { 320.0 })
                .flex()
            if (filtering) {
                SelineButton("清除", {=> state.clearFavoritesFilter()}, glyph: "close",
                    kind: SelineButtonKind.Ghost, compact: true)
            }
        }.hug().fillWidth()
    }.hug().fillWidth()
}
