/*
 * 搜索历史 / 下载历史的纯逻辑与序列化回归测试。
 *
 * 这些函数不碰窗口、不联网，所以直接单测；`AppState` 那一层只做接线。
 */
package seline_read

import std.collection.ArrayList
import zlibraryAPI4CJ.core.*
import std.fs.{Directory, File, Path, exists, remove}
import chui.*
import seline_ui.*
import linderHttp.http.*
import std.unittest.*
import std.unittest.testmacro.*

/* -------------------------------------------------- 搜索历史 */

func searchHistoryKeepsMostRecentFirst(): Unit {
    var history = ArrayList<String>()
    history = pushSearchHistory(history, "三体")
    history = pushSearchHistory(history, "活着")
    @Expect(history.size, 2)
    @Expect(history[0], "活着")
    @Expect(history[1], "三体")
}

@Test
func searchHistoryTrimsAndDeduplicates(): Unit {
    var history = ArrayList<String>()
    history = pushSearchHistory(history, " 三体 ")
    history = pushSearchHistory(history, "活着")
    history = pushSearchHistory(history, "三体")
    @Expect(history.size, 2)
    @Expect(history[0], "三体")
    @Expect(history[1], "活着")
}

@Test
func searchHistoryCapsLength(): Unit {
    var history = ArrayList<String>()
    var i: Int64 = 0
    while (i < 15) {
        history = pushSearchHistory(history, "k${i}", cap: 3)
        i += 1
    }
    @Expect(history.size, 3)
    @Expect(history[0], "k14")
}

@Test
func searchHistoryIgnoresBlank(): Unit {
    var history = ArrayList<String>()
    history = pushSearchHistory(history, "三体")
    history = pushSearchHistory(history, "   ")
    @Expect(history.size, 1)
    @Expect(history[0], "三体")
}

@Test
func removeSearchHistoryDropsOnlyMatch(): Unit {
    var history = ArrayList<String>()
    history = pushSearchHistory(history, "a")
    history = pushSearchHistory(history, "b")
    let next = removeSearchHistory(history, "a")
    @Expect(next.size, 1)
    @Expect(next[0], "b")
}

/* -------------------------------------------------- 下载记录 */

@Test
func downloadStatusSanitize(): Unit {
    @Expect(sanitizeLoadedDownloadStatus(DL_RUNNING), DL_STOPPED)
    @Expect(sanitizeLoadedDownloadStatus(DL_PENDING), DL_STOPPED)
    @Expect(sanitizeLoadedDownloadStatus(DL_COMPLETED), DL_COMPLETED)
    @Expect(sanitizeLoadedDownloadStatus(DL_FAILED), DL_FAILED)
    @Expect(downloadRecordIsFinal(DL_PENDING), false)
    @Expect(downloadRecordIsFinal(DL_COMPLETED), true)
}

@Test
func downloadsFileRoundTrip(): Unit {
    let path = Path("target").join("test-downloads.json").toString()
    let file = DownloadsFile()
    let record = DownloadRecord()
    record.taskId = "123-1"
    record.bookId = 123
    record.hash = "abc"
    record.title = "三体"
    record.fileName = "三体.epub"
    record.savePath = "C:\\tmp\\三体.epub"
    record.status = DL_COMPLETED
    record.totalBytes = 1024
    record.downloadedBytes = 1024
    file.records.add(record)
    writeDownloadsFile(path, file)
    let loaded = readDownloadsFile(path)
    @Expect(loaded.records.size, 1)
    let first = loaded.records[0]
    @Expect(first.taskId, "123-1")
    @Expect(first.bookId, 123)
    @Expect(first.title, "三体")
    @Expect(first.savePath, "C:\\tmp\\三体.epub")
    @Expect(first.totalBytes, 1024)
}

@Test
func downloadsFileMissingIsEmpty(): Unit {
    let loaded = readDownloadsFile(Path("target").join("missing-downloads.json").toString())
    @Expect(loaded.records.size, 0)
}
/* -------------------------------------------------- 封面重试策略 */

@Test
func coverRetryBacksOff(): Unit {
    // 退避：第 1 次失败等 120 帧（约 2s），第 2 次 240 帧（约 4s）
    @Expect(coverRetryDelayFrames(1), 120)
    @Expect(coverRetryDelayFrames(2), 240)
    // 防御：0/负数按第 1 次算，别算出 0 帧（等于立刻重试）
    @Expect(coverRetryDelayFrames(0), 120)
}

@Test
func coverRetryGivesUpAtLimit(): Unit {
    @Expect(coverRetryGaveUp(0), false)
    @Expect(coverRetryGaveUp(2), false)
    @Expect(coverRetryGaveUp(3), true)
}

/* -------------------------------------------------- 搜索筛选下标换算 */

@Test
func searchFilterIndexRoundTrip(): Unit {
    @Expect(searchFilterIndex(SEARCH_ORDER_VALUES, ""), 0)
    @Expect(searchFilterIndex(SEARCH_ORDER_VALUES, "year"), 1)
    @Expect(searchFilterIndex(SEARCH_ORDER_VALUES, "popular"), 2)
    @Expect(searchFilterIndex(SEARCH_LANGUAGE_VALUES, "chinese"), 1)
    @Expect(searchFilterIndex(SEARCH_EXTENSION_VALUES, "pdf"), 2)
}

@Test
func searchFilterUnknownFallsBackToAll(): Unit {
    // 手改配置写了服务端不认识的排序：控件回到「默认」，不会空选
    @Expect(searchFilterIndex(SEARCH_ORDER_VALUES, "bogus"), 0)
    // 越界下标回退空串（不过滤）
    @Expect(searchFilterValue(SEARCH_ORDER_VALUES, 99), "")
    @Expect(searchFilterValue(SEARCH_ORDER_VALUES, -1), "")
    @Expect(searchFilterValue(SEARCH_LANGUAGE_VALUES, 1), "chinese")
}

/* -------------------------------------------------- Esc 优先级 */

@Test
func escapeClosesSearchFilterFirst(): Unit {
    let state = AppState(persist: false)
    state.searchFilterOpen.value = true
    state.searchHistoryOpen.value = true
    @Expect(state.handleEscapeShortcut(), true)
    @Expect(state.searchFilterOpen.value, false)
    // 只关最上面一层：历史面板还开着
    @Expect(state.searchHistoryOpen.value, true)
    @Expect(state.handleEscapeShortcut(), true)
    @Expect(state.searchHistoryOpen.value, false)
}

@Test
func escapeWithoutLayersIsIgnored(): Unit {
    let state = AppState(persist: false)
    // 没有任何浮层/二级页/搜索态：Esc 不消费，避免"按了没反应还吃键"
    @Expect(state.handleEscapeShortcut(), false)
}

@Test
func escapeExitsSearchMode(): Unit {
    let state = AppState(persist: false)
    state.searchText.value = "三体"
    state.lastKeyword.value = "三体"
    @Expect(state.handleEscapeShortcut(), true)
    @Expect(state.lastKeyword.value, "")
}

/* -------------------------------------------------- 下载排序 / 筛选 */

private func mkDownloadItem(title: String, status: String): DownloadItem {
    let item = DownloadItem("t-${title}", title, cover: "", bookId: 1, hash: "h")
    item.status = status
    item
}

@Test
func downloadViewNewestFirst(): Unit {
    // 列表是插入顺序（旧 → 新）：默认排序要"最近添加"在最前
    let items = ArrayList<DownloadItem>()
    items.add(mkDownloadItem("旧", DL_COMPLETED))
    items.add(mkDownloadItem("中", DL_COMPLETED))
    items.add(mkDownloadItem("新", DL_COMPLETED))
    let view = downloadViewItems(items, 0, 0)
    @Expect(view.size, 3)
    @Expect(view[0].title, "新")
    @Expect(view[2].title, "旧")
}

@Test
func downloadViewFiltersActiveOnly(): Unit {
    let items = ArrayList<DownloadItem>()
    items.add(mkDownloadItem("跑着的", DL_RUNNING))
    items.add(mkDownloadItem("完成的", DL_COMPLETED))
    items.add(mkDownloadItem("排队的", DL_PENDING))
    let active = downloadViewItems(items, 0, 1)
    @Expect(active.size, 2)
    let finished = downloadViewItems(items, 0, 2)
    @Expect(finished.size, 1)
    @Expect(finished[0].title, "完成的")
}

@Test
func downloadViewSortsByStatusThenName(): Unit {
    let items = ArrayList<DownloadItem>()
    items.add(mkDownloadItem("b-failed", DL_FAILED))
    items.add(mkDownloadItem("a-running", DL_RUNNING))
    items.add(mkDownloadItem("c-done", DL_COMPLETED))
    let byStatus = downloadViewItems(items, 1, 0)
    @Expect(byStatus[0].title, "a-running")
    @Expect(byStatus[1].title, "c-done")
    @Expect(byStatus[2].title, "b-failed")
    let byName = downloadViewItems(items, 2, 0)
    @Expect(byName[0].title, "a-running")
    @Expect(byName[1].title, "b-failed")
    @Expect(byName[2].title, "c-done")
}

/* -------------------------------------------------- 搜索历史面板（自绘浮层） */

/** 捕获面板回调写出的结果（仓颉 lambda 不能捕获可变 var，用对象持有）。 */
private class PanelCapture {
    public var selected: String = ""
    public var dismissed: Bool = false
}

private func makeHistoryPanel(ctx: UiContext, state: AppState,
    capture: PanelCapture): SearchHistoryPanel {
    state.searchHistory.value = ArrayList<String>()
    state.searchHistory.value.add("三体")
    state.searchHistory.value.add("活着")
    let panel = SearchHistoryPanel(state, {=> capture.dismissed = true})
    // 覆盖层铺满视口；给个 800x600 的视口让锚点/行矩形可算
    ctx.viewportWidth = 800.0
    ctx.viewportHeight = 600.0
    panel.layout(ctx, Rect(0.0, 0.0, 800.0, 600.0))
    panel
}

@Test
func searchHistoryPanelClickSearchesKeyword(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let state = AppState(persist: false)
    let capture = PanelCapture()
    let panel = makeHistoryPanel(ctx, state, capture)
    // 第 0 行正文区：点一下 → 该关键词进入搜索（searchText + lastKeyword 由 submitSearch 落）
    let y = panelRowY(0)
    let x = panelLeft(800.0) + 20.0
    let _ = panel.handle(ctx, UiEvent.MouseDown(MouseButton.Left, x, y))
    let _ = panel.handle(ctx, UiEvent.MouseUp(MouseButton.Left, x, y))
    @Expect(state.searchHistoryOpen.value, false)
    @Expect(state.searchText.value, "三体")
}

@Test
func searchHistoryPanelDeleteRemovesOneRow(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let state = AppState(persist: false)
    let capture = PanelCapture()
    let panel = makeHistoryPanel(ctx, state, capture)
    // 第 0 行右侧删除区：点一下 → 删掉「三体」，面板保持打开（可连续删）
    let y = panelRowY(0)
    // 删除区：面板右缘往左 34 的条带中间
    let x = panelLeft(800.0) + SEARCH_HISTORY_PANEL_W - 4.0 - SEARCH_HISTORY_DELETE_W * 0.5
    let _ = panel.handle(ctx, UiEvent.MouseDown(MouseButton.Left, x, y))
    let _ = panel.handle(ctx, UiEvent.MouseUp(MouseButton.Left, x, y))
    @Expect(state.searchHistory.value.size, 1)
    @Expect(state.searchHistory.value[0], "活着")
    @Expect(capture.dismissed, false)
}

/** 面板左缘 X（与面板实现同一套几何：手机靠左 16，桌面视口居中）。 */
private func panelLeft(viewportW: Float32): Float32 {
    if (SELINE_WINDOW.mobile()) {
        Float32(16.0)
    } else {
        viewportW * 0.5 - SEARCH_HISTORY_PANEL_W * 0.5
    }
}

/** 行中心 Y（与面板实现同一套几何：标题栏 52 + 6 + 4 + 行高/2）。 */
private func panelRowY(index: Int64): Float32 {
    TITLE_BAR_HEIGHT + 6.0 + 4.0 + SEARCH_HISTORY_ROW_H * Float32(index) + SEARCH_HISTORY_ROW_H * 0.5
}

/* -------------------------------------------------- 书单排序 */

@Test
func booklistSortTogglesAndResets(): Unit {
    let state = AppState(persist: false)
    @Expect(state.booklistSortIndex(), 0)
    @Expect(state.booklistSortLabel(), "热门")
    state.setBooklistSort(1)
    @Expect(state.booklistSortIndex(), 1)
    @Expect(state.booklistSortLabel(), "最新")
    // 重复设置同一值不再触发重载（分页状态不该被清）
    state.setBooklistSort(1)
    @Expect(state.booklistSortIndex(), 1)
}

/* -------------------------------------------------- 站点连接失败的提示文案 */

@Test
func stalledMessageFillsEmptyError(): Unit {
    let text = bootstrapStalledMessage("")
    @Expect(text.isEmpty(), false)
    // String.indexOf 返回 Option<Int64>：用 isSome 判"包含"
    @Expect(text.indexOf("网络").isSome(), true)
}

@Test
func stalledMessageKeepsExistingError(): Unit {
    // 已经有更具体的错误（例如「网络链接失败」）时不要盖掉
    @Expect(bootstrapStalledMessage("网络链接失败"), "网络链接失败")
}

/* -------------------------------------------------- 删除下载文件 */

@Test
func deleteFileQuietlyRemovesExistingFile(): Unit {
    let dir = Path("target")
    let path = dir.join("seline-delete-unit.epub").toString()
    try {
        Directory.create(dir, recursive: true)
    } catch (_: Exception) {
        ()
    }
    File.writeTo(Path(path), Array<Byte>())
    @Expect(exists(Path(path)), true)
    @Expect(deleteFileQuietly(path), true)
    @Expect(exists(Path(path)), false)
    // 第二次删：文件已经不在，返回 false 但不是错误（调用方仍会清记录）
    @Expect(deleteFileQuietly(path), false)
}

@Test
func confirmDeleteRemovesRecordAndFile(): Unit {
    let state = AppState(persist: false)
    let path = Path("target").join("seline-delete-flow.epub").toString()
    try {
        Directory.create(Path("target"), recursive: true)
    } catch (_: Exception) {
        ()
    }
    File.writeTo(Path(path), Array<Byte>())
    let item = DownloadItem("7777-1", "流程测试", cover: "", bookId: 7777, hash: "h")
    item.status = DL_COMPLETED
    item.fileName = "seline-delete-flow.epub"
    item.savePath = path
    state.downloadItems.value = ArrayList<DownloadItem>()
    state.downloadItems.value.add(item)
    // 先弹确认框（此时不该删任何东西）
    state.askDeleteDownloadedFile("7777-1")
    @Expect(state.pendingDeleteTaskId.value, "7777-1")
    @Expect(exists(Path(path)), true)
    // 确认后才删文件 + 移除记录
    state.confirmDeleteDownloadedFile()
    @Expect(state.pendingDeleteTaskId.value, "")
    @Expect(state.downloadItems.value.size, 0)
    @Expect(exists(Path(path)), false)
}

/* -------------------------------------------------- 窗口几何记忆 */

@Test
func windowSettingsRoundTrip(): Unit {
    let path = Path("target").join("seline-window-test.json").toString()
    let config = AppConfig()
    config.window.width = 1024
    config.window.height = 700
    config.window.x = 120
    config.window.y = 80
    config.window.hasPosition = true
    config.window.maximized = true
    writeAppConfig(path, config)
    let loaded = readAppConfig(path)
    @Expect(loaded.window.width, 1024)
    @Expect(loaded.window.height, 700)
    @Expect(loaded.window.x, 120)
    @Expect(loaded.window.y, 80)
    @Expect(loaded.window.hasPosition, true)
    @Expect(loaded.window.maximized, true)
    try {
        remove(Path(path))
    } catch (_: Exception) {
        ()
    }
}

@Test
func windowSettingsDefaultIsNoRestore(): Unit {
    // 缺省值必须是"没保存过"：0 尺寸 + 没有位置 → 启动时走默认尺寸并居中
    let settings = WindowSettings()
    @Expect(settings.width, 0)
    @Expect(settings.height, 0)
    @Expect(settings.hasPosition, false)
    @Expect(settings.maximized, false)
}

/* -------------------------------------------------- 配置写入不能冲掉窗口记忆 */

@Test
func saveConfigKeepsWindowSettings(): Unit {
    // saveUserConfig 是"按当前 state 拼一份新配置"：必须把旧文件的 window 段带回来
    let existing = AppConfig()
    existing.window.width = 1234
    existing.window.height = 777
    existing.window.hasPosition = true
    existing.window.maximized = true
    // 用一个和默认值不同的主题，验证"只带 window、不顺手搬别的分组"
    existing.display.theme = "light"
    let next = AppConfig()
    carryWindowSettings(existing, next)
    @Expect(next.window.width, 1234)
    @Expect(next.window.height, 777)
    @Expect(next.window.maximized, true)
    // 只带 window，别的分组仍由调用方负责（这里保持默认 dark）
    @Expect(next.display.theme, "dark")
}

/* -------------------------------------------------- 页签记忆 / 快捷键帮助 */

@Test
func validTabIndexClampsOutOfRange(): Unit {
    @Expect(validTabIndex(0), 0)
    @Expect(validTabIndex(3), 3)
    @Expect(validTabIndex(5), 5)
    // 越界（手改配置 / 旧版本残留）一律回到首页，别落到不存在的页面
    @Expect(validTabIndex(6), 0)
    @Expect(validTabIndex(-2), 0)
    @Expect(validTabIndex(999), 0)
}

@Test
func shortcutHelpTogglesAndEscCloses(): Unit {
    let state = AppState(persist: false)
    @Expect(state.shortcutHelpOpen.value, false)
    state.toggleShortcutHelp()
    @Expect(state.shortcutHelpOpen.value, true)
    // Esc 的第一优先级就是关它（先于搜索史/筛选/详情）
    @Expect(state.handleEscapeShortcut(), true)
    @Expect(state.shortcutHelpOpen.value, false)
    // 已经关了：Esc 不该再被它消费
    @Expect(state.handleEscapeShortcut(), false)
}

@Test
func shortcutEntriesAreNonEmpty(): Unit {
    let rows = shortcutEntries()
    @Expect(rows.size >= 6, true)
    for (row in rows) {
        @Expect(row.keys.isEmpty(), false)
        @Expect(row.action.isEmpty(), false)
    }
}

/* -------------------------------------------------- 收藏排序 */

private func favCell(title: String, author: String): BookCell {
    BookCell(1, "h", title, author, "", "")
}

func sortedFavoritesKeepsRecentOrderByDefault(): Unit {
    let items = ArrayList<BookCell>()
    items.add(favCell("C", "作者甲"))
    items.add(favCell("A", "作者乙"))
    let sorted = sortedFavorites(items, 0)
    // 默认保持接口顺序（最近收藏在前），不重排
    @Expect(sorted[0].title, "C")
    @Expect(sorted[1].title, "A")
    // 也不该改动原列表
    @Expect(items[0].title, "C")
}

@Test
func sortedFavoritesByTitleAndAuthor(): Unit {
    let items = ArrayList<BookCell>()
    items.add(favCell("b-book", "张三"))
    items.add(favCell("A-book", "李四"))
    items.add(favCell("c-book", "张三"))
    let byTitle = sortedFavorites(items, 1)
    @Expect(byTitle[0].title, "A-book")
    @Expect(byTitle[1].title, "b-book")
    @Expect(byTitle[2].title, "c-book")
    let byAuthor = sortedFavorites(items, 2)
    // 作者升序；同作者按书名
    @Expect(byAuthor[0].title, "b-book")
    @Expect(byAuthor[1].title, "c-book")
    @Expect(byAuthor[2].title, "A-book")
}

@Test
func favoritesSortCyclesAndRebuilds(): Unit {
    let state = AppState(persist: false)
    state.favorites.value.add(favCell("zzz", "作者"))
    state.favorites.value.add(favCell("aaa", "作者"))
    @Expect(state.favoritesSortLabel(), "最近收藏")
    state.cycleFavoritesSort()
    @Expect(state.favoritesSortLabel(), "按书名")
    @Expect(state.visibleFavorites()[0].title, "aaa")
    state.cycleFavoritesSort()
    @Expect(state.favoritesSortLabel(), "按作者")
    state.cycleFavoritesSort()
    @Expect(state.favoritesSortLabel(), "最近收藏")
}

@Test
func favoritesFilterMatchesTitleAndAuthor(): Unit {
    let items = ArrayList<BookCell>()
    items.add(favCell("三体", "刘慈欣"))
    items.add(favCell("活着", "余华"))
    items.add(favCell("Human History", "Harari"))
    // 书名命中（中文）
    @Expect(sortedFavorites(items, 0, filter: "三体").size, 1)
    // 作者命中
    @Expect(sortedFavorites(items, 0, filter: "余华").size, 1)
    // 忽略大小写
    @Expect(sortedFavorites(items, 0, filter: "human").size, 1)
    @Expect(sortedFavorites(items, 0, filter: "HUMAN").size, 1)
    // 空筛选 = 全部
    @Expect(sortedFavorites(items, 0, filter: "").size, 3)
    @Expect(sortedFavorites(items, 0, filter: "   ").size, 3)
    // 无命中
    @Expect(sortedFavorites(items, 0, filter: "不存在的书").size, 0)
}

@Test
func favoritesFilterCombinesWithSort(): Unit {
    let items = ArrayList<BookCell>()
    items.add(favCell("b-测试", "同一作者"))
    items.add(favCell("a-测试", "同一作者"))
    items.add(favCell("z-其它", "别的作者"))
    let result = sortedFavorites(items, 1, filter: "测试")
    @Expect(result.size, 2)
    @Expect(result[0].title, "a-测试")
    @Expect(result[1].title, "b-测试")
}

@Test
func favoritesFilterRebuildsSnapshot(): Unit {
    let state = AppState(persist: false)
    state.favorites.value.add(favCell("三体", "刘慈欣"))
    state.favorites.value.add(favCell("活着", "余华"))
    state.setFavoritesFilter("余华")
    @Expect(state.visibleFavorites().size, 1)
    @Expect(state.visibleFavorites()[0].title, "活着")
    state.clearFavoritesFilter()
    @Expect(state.visibleFavorites().size, 2)
}

/* -------------------------------------------------- 搜索筛选辅助 */

@Test
func searchFilterHelpersDetectAndClear(): Unit {
    let state = AppState(persist: false)
    @Expect(state.hasActiveSearchFilters(), false)
    state.setSearchOrder(1)
    @Expect(state.hasActiveSearchFilters(), true)
    state.setSearchLanguage(1)
    state.setSearchExtension(1)
    // 一键清空三种筛选
    state.clearSearchFilters()
    @Expect(state.hasActiveSearchFilters(), false)
    @Expect(state.searchOrder.value, "")
    @Expect(state.searchLanguage.value, "")
    @Expect(state.searchExtension.value, "")
}

@Test
func clearSearchFiltersIsNoOpWhenAlreadyClear(): Unit {
    let state = AppState(persist: false)
    // 没有筛选时调用不该有副作用（也不该重搜）
    state.clearSearchFilters()
    @Expect(state.hasActiveSearchFilters(), false)
}

/* -------------------------------------------------- 书籍右键菜单 */

@Test
func bookMenuShowsFavoriteState(): Unit {
    let state = AppState(persist: false)
    let cell = BookCell(42, "hash42", "三体", "刘慈欣", "", "")
    // 没收藏：菜单 5 项（打开详情 / 在网页打开 / 复制书名 / 复制链接 / 收藏）
    state.openBookMenu(cell, 100.0, 120.0)
    @Expect(state.bookMenuOpen.value, true)
    let items = state.bookMenuItems()
    @Expect(items.size, 5)
    @Expect(items[0].label, "打开详情")
    @Expect(items[1].label, "在网页打开")
    @Expect(items[2].label, "复制书名")
    @Expect(items[3].label, "复制链接")
    @Expect(items[4].label, "收藏")
    // 已收藏：文案变成「取消收藏」
    // isBookSaved 直接查收藏列表，不依赖排序快照（测试构建里 @When[debug] 方法不可见）
    state.favorites.value.add(BookCell(42, "hash42", "三体", "刘慈欣", "", ""))
    @Expect(state.isBookSaved(cell), true)
    @Expect(state.bookMenuItems()[4].label, "取消收藏")
    state.closeBookMenu()
    @Expect(state.bookMenuOpen.value, false)
    @Expect(state.bookMenuItems().size, 0)
}

@Test
func bookMenuRequiresLoginForFavorite(): Unit {
    let state = AppState(persist: false)
    // 未登录点收藏：只提示，不崩、不进 busy
    state.toggleFavoriteFor(BookCell(7, "h", "书", "作者", "", ""))
    @Expect(state.toastText.value.isEmpty(), false)
    @Expect(state.favoriteBusy.value, false)
}

/* -------------------------------------------------- 下载：一键重试失败 */

private func dlItem(id: String, status: String): DownloadItem {
    let item = DownloadItem(id, "书 ${id}", cover: "", bookId: 1, hash: "h")
    item.status = status
    item
}

@Test
func failedDownloadCountOnlyCountsFailedAndStopped(): Unit {
    let state = AppState(persist: false)
    state.downloadItems.value = ArrayList<DownloadItem>()
    state.downloadItems.value.add(dlItem("a", DL_COMPLETED))
    state.downloadItems.value.add(dlItem("b", DL_FAILED))
    state.downloadItems.value.add(dlItem("c", DL_STOPPED))
    state.downloadItems.value.add(dlItem("d", DL_RUNNING))
    state.downloadItems.value.add(dlItem("e", DL_PENDING))
    // 只数失败/停止：完成/进行中/排队都不算
    @Expect(state.failedDownloadCount(), 2)
}

@Test
func retryAllFailedWithoutTargetsIsNoOp(): Unit {
    let state = AppState(persist: false)
    state.downloadItems.value = ArrayList<DownloadItem>()
    state.downloadItems.value.add(dlItem("ok", DL_COMPLETED))
    state.retryAllFailedDownloads()
    // 没得重试：只提示，列表不变
    @Expect(state.downloadItems.value.size, 1)
    @Expect(state.toastText.value.isEmpty(), false)
}

/* -------------------------------------------------- 诊断信息 */

@Test
func diagnosticsTextHasKeyFacts(): Unit {
    let state = AppState(persist: false)
    let text = state.diagnosticsText()
    @Expect(text.isEmpty(), false)
    // 版本 + 日志路径 + 站点都要在，否则用户贴出来也定位不了问题
    @Expect(text.indexOf(APP_VERSION).isSome(), true)
    @Expect(text.indexOf("日志").isSome(), true)
    @Expect(text.indexOf("站点").isSome(), true)
    @Expect(text.indexOf("最近错误").isSome(), true)
    // 多行结构（每行一个事实）
    @Expect(text.split("\n").size >= 8, true)
}

@Test
func bookWebUrlBuiltFromIdAndHash(): Unit {
    let state = AppState(persist: false)
    let cell = BookCell(123, "abc123", "书", "作者", "", "")
    let url = state.bookWebUrl(cell)
    @Expect(url.endsWith("/book/123/abc123"), true)
    // id/hash 不全时不拼（否则会得到一个 404 链接）
    @Expect(state.bookWebUrl(BookCell(0, "h", "书", "作者", "", "")), "")
    @Expect(state.bookWebUrl(BookCell(9, "", "书", "作者", "", "")), "")
}

@Test
func clearBrowserHistoryOnEmptyIsNoOp(): Unit {
    let state = AppState(persist: false)
    state.clearBrowserHistory()
    // 没东西可清：只提示，不写盘、不报错
    @Expect(state.searchHistory.value.size, 0)
}

/* -------------------------------------------------- 连接测试结果文案 */

private func probeOf(status: UInt16, location: String): ZlibProbe {
    ZlibProbe("https://zh.z-library.sk", status, location)
}

@Test
func connectionSummaryForUnreachableSite(): Unit {
    let text = connectionTestSummary(probeOf(0, ""), "https://zh.z-library.sk")
    @Expect(text.isEmpty(), false)
    @Expect(text.indexOf("无响应").isSome(), true)
}

@Test
func connectionSummaryForHealthyAndRedirect(): Unit {
    // 200：正常
    @Expect(connectionTestSummary(probeOf(200, ""), "https://a.example").indexOf("连接正常")
        .isSome(), true)
    // 3xx：正常 + 跳转目标
    let redirected = connectionTestSummary(probeOf(302, "https://b.example"), "https://a.example")
    @Expect(redirected.indexOf("连接正常").isSome(), true)
    @Expect(redirected.indexOf("b.example").isSome(), true)
    // 403：有响应但异常
    @Expect(connectionTestSummary(probeOf(403, ""), "https://a.example").indexOf("状态异常")
        .isSome(), true)
}

/* -------------------------------------------------- 下载并发档位 */

@Test
func downloadConcurrencyCyclesThroughSteps(): Unit {
    let state = AppState(persist: false)
    // 未设置时按库默认 16 显示，且循环从 2 开始
    @Expect(state.downloadConcurrencyLabel(), "默认（16）")
    state.cycleDownloadConcurrency()
    @Expect(state.downloadConcurrency.value, 2)
    @Expect(state.downloadConcurrencyLabel(), "2 个")
    state.cycleDownloadConcurrency()
    @Expect(state.downloadConcurrency.value, 4)
    state.cycleDownloadConcurrency()
    @Expect(state.downloadConcurrency.value, 8)
    state.cycleDownloadConcurrency()
    @Expect(state.downloadConcurrency.value, 16)
    // 到顶再循环回 2
    state.cycleDownloadConcurrency()
    @Expect(state.downloadConcurrency.value, 2)
}

@Test
func setDownloadConcurrencyClampsToRange(): Unit {
    let state = AppState(persist: false)
    state.setDownloadConcurrency(0)
    @Expect(state.downloadConcurrency.value, 1)
    state.setDownloadConcurrency(99)
    @Expect(state.downloadConcurrency.value, 16)
    @Expect(state.downloadConcurrencyIndex(), 3)
}

/* -------------------------------------------------- 收藏批量取消（多选） */

@Test
func favoritesSelectionToggleAndCount(): Unit {
    let state = AppState(persist: false)
    state.enterFavoritesSelectMode()
    @Expect(state.favoritesSelectMode.value, true)
    @Expect(state.selectedFavoritesCount(), 0)
    state.toggleFavoriteSelected(11)
    state.toggleFavoriteSelected(22)
    @Expect(state.selectedFavoritesCount(), 2)
    @Expect(state.isFavoriteSelected(11), true)
    // 再点一次取消这一本
    state.toggleFavoriteSelected(11)
    @Expect(state.selectedFavoritesCount(), 1)
    @Expect(state.isFavoriteSelected(11), false)
    // 退出会清空选中
    state.exitFavoritesSelectMode()
    @Expect(state.favoritesSelectMode.value, false)
    @Expect(state.selectedFavoritesCount(), 0)
}

@Test
func selectAllVisibleFavoritesUsesFilteredList(): Unit {
    let state = AppState(persist: false)
    state.favorites.value.add(favCell("三体", "刘慈欣"))
    state.favorites.value.add(favCell("活着", "余华"))
    // 私有方法在测试里不可见：用公开的 setFavoritesFilter 触发快照重建
    state.setFavoritesFilter("")
    state.enterFavoritesSelectMode()
    state.setFavoritesFilter("三体")
    state.selectAllVisibleFavorites()
    // 只选筛选后可见的那一本
    @Expect(state.selectedFavoritesCount(), 1)
    state.clearFavoritesSelection()
    @Expect(state.selectedFavoritesCount(), 0)
}

@Test
func cancelSelectedFavoritesWithoutSelectionJustHints(): Unit {
    let state = AppState(persist: false)
    state.enterFavoritesSelectMode()
    state.cancelSelectedFavorites()
    // 没选中就点取消：只提示，不崩
    @Expect(state.toastText.value.isEmpty(), false)
    @Expect(state.favoriteBusy.value, false)
    @Expect(state.selectedFavoritesCount(), 0)
}

/* -------------------------------------------------- 书单网页地址 */

@Test
func booklistWebUrlHandlesRelativeAbsoluteAndFallback(): Unit {
    let state = AppState(persist: false)
    // 接口给的相对地址 → 拼站点前缀
    let relative = state.booklistWebUrl("/booklist/36258/31302b/btss.html", 36258)
    @Expect(relative.endsWith("/booklist/36258/31302b/btss.html"), true)
    // 绝对地址原样返回
    @Expect(state.booklistWebUrl("https://example.com/booklist/1", 1),
        "https://example.com/booklist/1")
    // 没有 link 时退回 /booklist/{id}
    @Expect(state.booklistWebUrl("", 42).endsWith("/booklist/42"), true)
    // id 也没有：空串（调用方提示"还没加载出来"）
    @Expect(state.booklistWebUrl("", 0), "")
}

/* -------------------------------------------------- 搜索框与页签同步 */

@Test
func searchBoxFollowsBooklistQueryOnTabSwitch(): Unit {
    let state = AppState(persist: false)
    state.booklistQuery.value = "科幻"
    state.setRootTab(TAB_BOOKLISTS)
    // 进书单页：输入框显示书单关键词，避免"列表被筛过但框是空的"
    @Expect(state.searchText.value, "科幻")
    // 离开书单页：换回上次搜书的词（这里没有 → 空）
    state.lastKeyword.value = "三体"
    state.setRootTab(TAB_HOME)
    @Expect(state.searchText.value, "三体")
}

@Test
func clearBooklistQueryResetsBothSides(): Unit {
    let state = AppState(persist: false)
    state.setRootTab(TAB_BOOKLISTS)
    state.booklistQuery.value = "科幻"
    state.searchText.value = "科幻"
    state.clearBooklistQuery()
    @Expect(state.booklistQuery.value, "")
    @Expect(state.searchText.value, "")
}

/* -------------------------------------------------- 下载页书名过滤 */

@Test
func downloadQueryFiltersByTitle(): Unit {
    let state = AppState(persist: false)
    state.downloadItems.value = ArrayList<DownloadItem>()
    state.downloadItems.value.add(dlItem("a", DL_COMPLETED))
    state.downloadItems.value.add(dlItem("b", DL_FAILED))
    state.downloadItems.value.add(dlItem("c", DL_COMPLETED))
    // dlItem 的标题是「书 <id>」：过滤 "书 a" 只命中 a
    state.setDownloadQuery("书 a")
    let visible = state.visibleDownloads()
    @Expect(visible.size, 1)
    @Expect(visible[0].taskId, "a")
    // 大小写与前后空格不敏感
    state.setDownloadQuery("  书 A ")
    @Expect(state.visibleDownloads().size, 1)
    // 清掉过滤：全部回来
    state.clearDownloadQuery()
    @Expect(state.visibleDownloads().size, 3)
}

/* -------------------------------------------------- 滚动位置保持 */

@Test
func listScrollSurvivesDetailAndTabSwitches(): Unit {
    let state = AppState(persist: false)
    state.favoritesScroll.value = 200.0
    let cell = BookCell(9100, "h", "测试收藏", "作者", "", "")
    // 进详情再返回：列表滚动位置不该被清掉
    state.openBook(cell)
    @Expect(state.detailOpen.value, true)
    // 打开新书时详情自己的滚动位置归零，列表的保持
    @Expect(state.detailScroll.value, 0.0)
    @Expect(state.favoritesScroll.value, 200.0)
    state.closeDetail()
    @Expect(state.detailOpen.value, false)
    @Expect(state.favoritesScroll.value, 200.0)
    // 切页签再回来也保持
    state.setRootTab(TAB_HOME)
    state.setRootTab(TAB_FAVORITES)
    @Expect(state.favoritesScroll.value, 200.0)
}

@Test
func detailScrollResetsPerBook(): Unit {
    let state = AppState(persist: false)
    state.openBook(BookCell(1, "a", "第一本", "作者", "", ""))
    state.detailScroll.value = 300.0
    // 从「相关书籍」打开另一本：新书从顶部开始
    state.openBook(BookCell(2, "b", "第二本", "作者", "", ""))
    @Expect(state.detailScroll.value, 0.0)
    // 返回上一本详情：恢复到上一本的滚动位置（详情内历史快照）
    state.closeDetail()
    @Expect(state.detailId.value, 1)
    @Expect(state.detailScroll.value, 300.0)
}

/* -------------------------------------------------- 已收藏星标 */

@Test
func favoriteIdsTrackLoadedFavorites(): Unit {
    let state = AppState(persist: false)
    @Expect(state.isFavoriteBook(9100), false)
    state.favorites.value.add(BookCell(9100, "h1", "三体", "刘慈欣", "", ""))
    state.favorites.value.add(BookCell(9200, "h2", "活着", "余华", "", ""))
    // 私有 rebuild 在测试里不可见：用公开的筛选接口改两次（值实际变化才会重建）
    state.setFavoritesFilter("三体")
    state.setFavoritesFilter("")
    @Expect(state.isFavoriteBook(9100), true)
    @Expect(state.isFavoriteBook(9200), true)
    // 不在收藏里的书不该误标
    @Expect(state.isFavoriteBook(1), false)
}

/* -------------------------------------------------- 界面缩放 */

@Test
func uiScaleStepsMapToIndices(): Unit {
    let state = AppState(persist: false)
    @Expect(state.uiScale.value, 1.0)
    @Expect(state.uiScaleIndex(), 0)
    state.setUiScaleIndex(1)
    @Expect(state.uiScale.value, 1.25)
    @Expect(state.uiScaleIndex(), 1)
    state.setUiScaleIndex(2)
    @Expect(state.uiScale.value, 1.5)
    // 越界夹住
    state.setUiScaleIndex(99)
    @Expect(state.uiScaleIndex(), 2)
    state.setUiScaleIndex(-3)
    @Expect(state.uiScale.value, 1.0)
}

/* -------------------------------------------------- 最大化圆角 */

@Test
func cornerRadiusZeroWhenMaximized(): Unit {
    // 最大化贴边：圆角必须是 0，否则四角会露出桌面底色
    @Expect(cornerRadiusFor(true), 0.0)
    // 普通窗口保持设计圆角
    @Expect(cornerRadiusFor(false), WINDOW_CORNER_RADIUS)
}

/* -------------------------------------------------- 回到顶部 */

@Test
func scrollActivePageToTopCoversPagesAndDetail(): Unit {
    let state = AppState(persist: false)
    // 一级页：收藏
    state.setRootTab(TAB_FAVORITES)
    state.favoritesScroll.value = 500.0
    @Expect(state.activeScrollOffset(), 500.0)
    state.scrollActivePageToTop()
    @Expect(state.favoritesScroll.value, 0.0)
    // 一级页：下载
    state.setRootTab(TAB_DOWNLOADS)
    state.downloadsScroll.value = 300.0
    @Expect(state.activeScrollOffset(), 300.0)
    state.scrollActivePageToTop()
    @Expect(state.downloadsScroll.value, 0.0)
    // 二级页优先：详情
    state.openBook(BookCell(1, "h", "书", "作者", "", ""))
    state.detailScroll.value = 420.0
    @Expect(state.activeScrollOffset(), 420.0)
    state.scrollActivePageToTop()
    @Expect(state.detailScroll.value, 0.0)
}

/* -------------------------------------------------- 账号备注 */

@Test
func accountNoteSavesAndClears(): Unit {
    let state = AppState(persist: false)
    state.accounts.value = ArrayList<AccountEntry>()
    state.accounts.value.add(AccountEntry("a@b.c", "A", "1001", "k1", "zh", true))
    // 打开预填空串
    state.openAccountNoteDialog("1001")
    @Expect(state.accountNoteOpen.value, true)
    @Expect(state.accountNoteText.value, "")
    state.accountNoteText.value = "  工作号  "
    state.saveAccountNote()
    @Expect(state.accountNoteOpen.value, false)
    @Expect(state.accounts.value[0].note, "工作号")
    // 再打开：预填已有备注；清空保存 = 删除备注
    state.openAccountNoteDialog("1001")
    @Expect(state.accountNoteText.value, "工作号")
    state.accountNoteText.value = ""
    state.saveAccountNote()
    @Expect(state.accounts.value[0].note, "")
}

@Test
func accountNoteDialogOnUnknownAccountIsSafe(): Unit {
    let state = AppState(persist: false)
    state.openAccountNoteDialog("nope")
    @Expect(state.accountNoteOpen.value, false)
    // 关闭 + 保存空操作也不会崩
    state.closeAccountNoteDialog()
    state.saveAccountNote()
    @Expect(state.accountNoteOpen.value, false)
}

/* -------------------------------------------------- 数据安全：persist=false 不写盘 */

/** 文件内容哈希（不存在算空）。 */
private func fileFingerprint(path: String): String {
    if (!exists(Path(path))) {
        return "<missing>"
    }
    try {
        String.fromUtf8(File.readFrom(Path(path)))
    } catch (_: Exception) {
        "<unreadable>"
    }
}

@Test
func persistenceDisabledNeverWritesUserData(): Unit {
    let state = AppState(persist: false)
    let files = state.userDataFiles()
    let before = ArrayList<String>()
    for (path in files) {
        before.add(fileFingerprint(path))
    }
    // 把所有"会落盘"的公开入口都跑一遍：任何一处漏了守卫，下面的指纹比对就会失败
    state.saveUserConfig()
    state.saveAccounts()
    state.resetWindowGeometry()
    state.setDownloadConcurrency(4)
    state.setFavoritesFilter("三体")
    state.clearFavoritesFilter()
    state.searchHistory.value.add("活着")
    state.clearBrowserHistory()
    state.clearSearchHistory()
    state.accounts.value = ArrayList<AccountEntry>()
    state.accounts.value.add(AccountEntry("t@t", "T", "1", "k", "zh", true))
    state.openAccountNoteDialog("1")
    state.accountNoteText.value = "测试备注"
    state.saveAccountNote()
    // 逐文件比对：读失败/不存在都当同一种指纹，只要"内容没变"就通过
    var index: Int64 = 0
    for (path in files) {
        @Expect(fileFingerprint(path), before[index])
        index += 1
    }
}

/* -------------------------------------------------- 视图偏好持久化 */

@Test
func clampIndexClampsOutOfRange(): Unit {
    // 合法值原样返回
    @Expect(clampIndex(0, 3), 0)
    @Expect(clampIndex(2, 3), 2)
    // 越界（手改配置 / 选项变少）一律回到 0
    @Expect(clampIndex(3, 3), 0)
    @Expect(clampIndex(-1, 3), 0)
    @Expect(clampIndex(99, 3), 0)
    // 空选项数组也不崩
    @Expect(clampIndex(0, 0), 0)
}

@Test
func viewPreferencesRoundTrip(): Unit {
    let path = Path("target").join("seline-view-prefs-test.json").toString()
    let config = AppConfig()
    config.display.favoritesSort = 2
    config.download.sort = 1
    config.download.filter = 2
    writeAppConfig(path, config)
    let loaded = readAppConfig(path)
    @Expect(loaded.display.favoritesSort, 2)
    @Expect(loaded.download.sort, 1)
    @Expect(loaded.download.filter, 2)
    try {
        remove(Path(path))
    } catch (_: Exception) {
        ()
    }
}

@Test
func viewPreferencesDefaultToZero(): Unit {
    // 老配置文件没有这些字段：默认 0，不能变成随机值
    let config = AppConfig()
    @Expect(config.display.favoritesSort, 0)
    @Expect(config.download.sort, 0)
    @Expect(config.download.filter, 0)
}

@Test
func cycleSortUpdatesStateAndStaysInRange(): Unit {
    let state = AppState(persist: false)
    let favoritesCount = Int64(FAVORITES_SORT_LABELS.size)
    var i: Int64 = 0
    while (i < favoritesCount) {
        @Expect(state.favoritesSort.value >= 0 && state.favoritesSort.value < favoritesCount, true)
        state.cycleFavoritesSort()
        i += 1
    }
    // 转一圈回到起点
    @Expect(state.favoritesSort.value, 0)
    let downloadCount = Int64(DOWNLOAD_SORT_LABELS.size)
    var j: Int64 = 0
    while (j < downloadCount) {
        state.cycleDownloadSort()
        j += 1
    }
    @Expect(state.downloadSort.value, 0)
}

/* -------------------------------------------------- 点作者名搜索 */

@Test
func searchByAuthorSetsKeywordAndClosesDetail(): Unit {
    let state = AppState(persist: false)
    state.openBook(BookCell(777, "h777", "某书", "某作者", "", ""))
    @Expect(state.detailOpen.value, true)
    state.searchByAuthor("  三体作者  ")
    // 去掉首尾空格后作为搜索词；搜索结果在热门页签，详情关闭
    @Expect(state.searchText.value, "三体作者")
    @Expect(state.detailOpen.value, false)
    @Expect(state.tab.value, TAB_HOME)
}

@Test
func searchByAuthorWithEmptyNameIsNoOp(): Unit {
    let state = AppState(persist: false)
    state.searchText.value = "原有关键词"
    state.searchByAuthor("   ")
    // 空作者：不搜索、不清空用户当前输入
    @Expect(state.searchText.value, "原有关键词")
}

/* -------------------------------------------------- 网站下载记录合并 */

@Test
func mergeBookCellsDedupesById(): Unit {
    let existing = ArrayList<BookCell>()
    existing.add(BookCell(1, "h1", "A", "作者", "", ""))
    existing.add(BookCell(2, "h2", "B", "作者", "", ""))
    let incoming = ArrayList<BookCell>()
    // 服务端分页错位时第 2 本可能重复出现
    incoming.add(BookCell(2, "h2", "B", "作者", "", ""))
    incoming.add(BookCell(3, "h3", "C", "作者", "", ""))
    let merged = mergeBookCells(existing, incoming)
    @Expect(merged.size, 3)
    @Expect(merged[0].id, 1)
    @Expect(merged[1].id, 2)
    @Expect(merged[2].id, 3)
}

@Test
func mergeBookCellsKeepsFirstOccurrence(): Unit {
    let existing = ArrayList<BookCell>()
    existing.add(BookCell(7, "old", "旧标题", "作者", "", ""))
    let incoming = ArrayList<BookCell>()
    incoming.add(BookCell(7, "new", "新标题", "作者", "", ""))
    let merged = mergeBookCells(existing, incoming)
    @Expect(merged.size, 1)
    // 已有条目优先：不因为"新一页提到同一本书"就替换已渲染的卡
    @Expect(merged[0].title, "旧标题")
}

/* -------------------------------------------------- 账号资料编辑 */

@Test
func profileEditPrefillsAndValidates(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    state.accountName.value = "liluo"
    state.accountKindleEmail.value = "kindle@example.com"
    state.openProfileEdit()
    @Expect(state.profileEditOpen.value, true)
    // 预填当前昵称与 Kindle 邮箱
    @Expect(state.profileEditName.value, "liluo")
    @Expect(state.profileEditKindle.value, "kindle@example.com")
    // 空昵称：报错且不关弹窗
    state.profileEditName.value = "   "
    state.saveProfileEdit()
    @Expect(state.profileEditMessage.value, "昵称不能为空")
    @Expect(state.profileEditOpen.value, true)
    // 没改动：提示"没有改动"（不会发请求）
    state.profileEditName.value = "liluo"
    state.profileEditKindle.value = "kindle@example.com"
    state.saveProfileEdit()
    @Expect(state.profileEditMessage.value, "没有改动")
    state.closeProfileEdit()
    @Expect(state.profileEditOpen.value, false)
}

@Test
func profileEditRequiresLogin(): Unit {
    let state = AppState(persist: false)
    state.openProfileEdit()
    // 未登录：弹窗不打开
    @Expect(state.profileEditOpen.value, false)
}

/* -------------------------------------------------- 年份筛选 */

@Test
func parseSearchYearRejectsInvalid(): Unit {
    @Expect(parseSearchYear("").isNone(), true)
    @Expect(parseSearchYear("   ").isNone(), true)
    @Expect(parseSearchYear("20").isNone(), true)
    @Expect(parseSearchYear("2020 ").isSome(), true)
    @Expect(parseSearchYear("abcd").isNone(), true)
    @Expect(parseSearchYear("0999").isNone(), true)
    @Expect(parseSearchYear("99").isNone(), true)
    match (parseSearchYear("2020")) {
        case Some(value) => @Expect(value, 2020)
        case None => @Expect(false, true)
    }
}

@Test
func normalizeSearchYearsSwapsReversedRange(): Unit {
    let (from, to) = normalizeSearchYears("2023", "2019")
    @Expect(from, 2019)
    @Expect(to, 2023)
    let (onlyFrom, onlyTo) = normalizeSearchYears("2020", "")
    @Expect(onlyFrom, 2020)
    @Expect(onlyTo, 0)
    let (badFrom, badTo) = normalizeSearchYears("abc", "99999")
    @Expect(badFrom, 0)
    @Expect(badTo, 0)
}

@Test
func searchYearFilterSummaryIncludesRange(): Unit {
    let state = AppState(persist: false)
    state.setSearchYearTexts("2020", "2023")
    let summary = state.searchFilterSummary()
    @Expect(summary.contains("2020–2023"), true)
}

/* -------------------------------------------------- UI 缩放快捷键 */

@Test
func zoomShortcutsClampAtBounds(): Unit {
    let state = AppState(persist: false)
    @Expect(state.uiScaleIndex(), 0)
    // 已经是 100%，再缩小还是 100%
    state.zoomOutUi()
    @Expect(state.uiScaleIndex(), 0)
    state.zoomInUi()
    @Expect(state.uiScaleIndex(), 1)
    state.zoomInUi()
    @Expect(state.uiScaleIndex(), 2)
    // 最大档再放大不越界
    state.zoomInUi()
    @Expect(state.uiScaleIndex(), 2)
    state.resetUiZoom()
    @Expect(state.uiScaleIndex(), 0)
}

/* -------------------------------------------------- 数字千分位 */

@Test
func formatCountAddsThousandsSeparators(): Unit {
    @Expect(formatCount(0), "0")
    @Expect(formatCount(-5), "0")
    @Expect(formatCount(7), "7")
    @Expect(formatCount(999), "999")
    @Expect(formatCount(1000), "1,000")
    @Expect(formatCount(12345), "12,345")
    @Expect(formatCount(1234567), "1,234,567")
}

@Test
func searchTotalShownAfterSearch(): Unit {
    let state = AppState(persist: false)
    state.searchTotal.value = 12345
    state.results.value = ArrayList<BookCell>()
    state.results.value.add(BookCell(1, "h", "t", "a", "", ""))
    // 搜索页头部文案由 UI 拼装，这里只验证状态与格式化函数的组合结果
    @Expect(formatCount(state.searchTotal.value), "12,345")
}

/* -------------------------------------------------- 全局下载进度 */

@Test
func yearFilterCountsAsActiveFilter(): Unit {
    let state = AppState(persist: false)
    @Expect(state.hasActiveSearchFilters(), false)
    // 只设年份也算"有筛选"（第 64 轮加年份时漏了这个判断）
    state.setSearchYearTexts("2010", "2020")
    @Expect(state.hasActiveSearchFilters(), true)
    // 清除筛选要连年份一起清
    state.clearSearchFilters()
    @Expect(state.hasActiveSearchFilters(), false)
    @Expect(state.searchYearFromText.value, "")
    @Expect(state.searchYearToText.value, "")
    @Expect(state.searchFilterSummary().contains("年"), false)
}

/* -------------------------------------------------- 账号维度数据清理 */

@Test
func clearAccountScopedDataClearsEverything(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    state.accountName.value = "liluo"
    state.accountId.value = "43928338"
    state.accountKindleEmail.value = "kindle@example.com"
    state.quotaKnown.value = true
    state.quotaToday.value = 3
    state.quotaLimit.value = 10
    state.favorites.value.add(BookCell(1, "h", "t", "a", "", ""))
    state.favoritesNextPage.value = 2
    state.serverDownloads.value.add(BookCell(2, "h2", "t2", "a", "", ""))
    state.serverDownloadsNextPage.value = 3
    state.profileEditOpen.value = true
    state.accountNoteOpen.value = true
    state.clearAccountScopedData()
    @Expect(state.loggedIn.value, false)
    @Expect(state.accountName.value, "")
    @Expect(state.accountId.value, "")
    @Expect(state.accountKindleEmail.value, "")
    @Expect(state.quotaKnown.value, false)
    @Expect(state.quotaToday.value, 0)
    @Expect(state.favorites.value.isEmpty(), true)
    @Expect(state.favoritesNextPage.value, 0)
    // 网站下载记录也必须清（第 60 轮漏过这一项）
    @Expect(state.serverDownloads.value.isEmpty(), true)
    @Expect(state.serverDownloadsNextPage.value, 0)
    // 预填旧账号数据的弹窗要关掉
    @Expect(state.profileEditOpen.value, false)
    @Expect(state.accountNoteOpen.value, false)
}

@Test
func clearAccountScopedDataClearsFavoritesTotal(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    state.favoritesTotal.value = 37
    state.favorites.value.add(BookCell(1, "h", "t", "a", "", ""))
    state.clearAccountScopedData()
    @Expect(state.favoritesTotal.value, 0)
    @Expect(state.favorites.value.isEmpty(), true)
}

@Test
func favoritesCountLabelShowsTotal(): Unit {
    // 只加载了一页但知道总数：要把总数和已加载都显示出来
    @Expect(favoritesCountLabel(false, 103, 20, 20), "共 103 本收藏（已加载 20）")
    // 全部加载完：只显示总数
    @Expect(favoritesCountLabel(false, 12, 12, 12), "12 本收藏")
    // 不知道总数（接口没给）：退回已加载数
    @Expect(favoritesCountLabel(false, 0, 7, 7), "7 本收藏")
    // 筛选态
    @Expect(favoritesCountLabel(true, 103, 20, 3), "共 103 本收藏 · 筛选后 3 本")
}

@Test
func accountStatusBadgeForCases(): Unit {
    @Expect(accountStatusBadgeFor(true, true), "Premium · 已验证")
    @Expect(accountStatusBadgeFor(true, false), "Premium · 未验证邮箱")
    @Expect(accountStatusBadgeFor(false, false), "未验证邮箱")
    // 普通账号且已验证：不显示徽标
    @Expect(accountStatusBadgeFor(false, true), "")
}

@Test
func clearAccountScopedDataClearsPremium(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    state.accountPremium.value = true
    state.accountConfirmed.value = true
    state.clearAccountScopedData()
    @Expect(state.accountPremium.value, false)
    @Expect(state.accountConfirmed.value, false)
    @Expect(state.accountStatusBadge(), "")
}

/* -------------------------------------------------- 清空下载记录确认 */

@Test
func clearRecordsConfirmFlow(): Unit {
    let state = AppState(persist: false)
    let done = DownloadItem("t1", "已完成")
    done.status = DL_COMPLETED
    done.fileName = "a.epub"
    done.savePath = "C:\\tmp\\a.epub"
    let running = DownloadItem("t2", "进行中")
    running.status = DL_RUNNING
    state.downloadItems.value = ArrayList<DownloadItem>()
    state.downloadItems.value.add(done)
    state.downloadItems.value.add(running)
    // 没有已结束记录时不该弹确认
    @Expect(state.clearRecordsConfirmOpen.value, false)
    state.askClearFinishedDownloads()
    @Expect(state.clearRecordsConfirmOpen.value, true)
    // 取消：什么都不变
    state.cancelClearFinishedDownloads()
    @Expect(state.clearRecordsConfirmOpen.value, false)
    @Expect(state.downloadItems.value.size, 2)
    // 确认：只留进行中的
    state.askClearFinishedDownloads()
    state.confirmClearFinishedDownloads()
    @Expect(state.clearRecordsConfirmOpen.value, false)
    @Expect(state.downloadItems.value.size, 1)
    @Expect(state.downloadItems.value[0].taskId, "t2")
}

@Test
func removeAccountConfirmFlow(): Unit {
    let state = AppState(persist: false)
    state.accounts.value = ArrayList<AccountEntry>()
    state.accounts.value.add(AccountEntry("a@b.c", "liluo", "43928338", "key1", "zh", true))
    state.accounts.value.add(AccountEntry("", "second", "111", "key2", "zh", false))
    // ask first: nothing removed yet
    state.askRemoveAccount("111")
    @Expect(state.pendingRemoveAccountId.value, "111")
    @Expect(state.pendingRemoveAccountLabel(), "second")
    @Expect(state.accounts.value.size, 2)
    // cancel keeps everything
    state.cancelRemoveAccount()
    @Expect(state.pendingRemoveAccountId.value, "")
    @Expect(state.accounts.value.size, 2)
    // confirm removes it (not the current account -> no logout/network)
    state.askRemoveAccount("111")
    state.confirmRemoveAccount()
    @Expect(state.accounts.value.size, 1)
    @Expect(state.pendingRemoveAccountId.value, "")
    @Expect(state.pendingRemoveAccountLabel(), "")
}

@Test
func badgeHiddenUntilProfileLoaded(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    // 资料还没拉到时 confirmed 默认 false，但不能显示"未验证邮箱"
    @Expect(state.accountStatusBadge(), "")
    state.accountProfileKnown.value = true
    @Expect(state.accountStatusBadge(), "未验证邮箱")
    state.accountConfirmed.value = true
    @Expect(state.accountStatusBadge(), "")
    // 退出后一律不显示
    state.clearAccountScopedData()
    @Expect(state.accountStatusBadge(), "")
}

@Test
func favoriteToggleUpdatesBadgesImmediately(): Unit {
    let state = AppState(persist: false)
    @Expect(state.isFavoriteBook(42), false)
    // 收藏后星标应立即生效（不用等收藏页重新加载）
    state.applyFavoriteToggleToBadges(42, true)
    @Expect(state.isFavoriteBook(42), true)
    // 取消收藏后立即消失
    state.applyFavoriteToggleToBadges(42, false)
    @Expect(state.isFavoriteBook(42), false)
    // 非法 id 不影响
    state.applyFavoriteToggleToBadges(0, true)
    @Expect(state.isFavoriteBook(0), false)
}

@Test
func noteDownloadUsedQuotaClamps(): Unit {
    let state = AppState(persist: false)
    // 配额未知：不动
    state.noteDownloadUsedQuota()
    @Expect(state.quotaToday.value, 0)
    state.quotaKnown.value = true
    state.quotaLimit.value = 2
    state.quotaToday.value = 0
    state.noteDownloadUsedQuota()
    @Expect(state.quotaToday.value, 1)
    state.noteDownloadUsedQuota()
    @Expect(state.quotaToday.value, 2)
    // 超出上限也不越界显示
    state.noteDownloadUsedQuota()
    @Expect(state.quotaToday.value, 2)
}

@Test
func clearAccountScopedDataClearsBooklists(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    state.booklists.value.add(BooklistCell(1, "mine list", "owner", "desc", 3, 10, 2,
        ArrayList<String>()))
    state.booklistsNextPage.value = 2
    state.booklistOpen.value = true
    state.booklistBooks.value.add(BookCell(9, "h", "t", "a", "", ""))
    state.clearAccountScopedData()
    // 书单页状态也一起清：换号后不能还留着上一个会话的书单/详情
    @Expect(state.booklists.value.isEmpty(), true)
    @Expect(state.booklistOpen.value, false)
    @Expect(state.booklistBooks.value.isEmpty(), true)
}

@Test
func clearAccountScopedDataClearsFavoriteBadges(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    state.applyFavoriteToggleToBadges(42, true)
    @Expect(state.isFavoriteBook(42), true)
    state.clearAccountScopedData()
    // 星标集合是账号维度：换号后不能还带上一个账号的星
    @Expect(state.isFavoriteBook(42), false)
}

@Test
func canSendToKindleRules(): Unit {
    // 未登录：不行
    @Expect(canSendToKindleFor(false, "kindle@example.com"), false)
    // 登录但没绑定 Kindle 邮箱：不行
    @Expect(canSendToKindleFor(true, ""), false)
    @Expect(canSendToKindleFor(true, "   "), false)
    // 登录且绑定：可以
    @Expect(canSendToKindleFor(true, "kindle@example.com"), true)
    // 状态方法一致
    let state = AppState(persist: false)
    state.loggedIn.value = true
    @Expect(state.canSendToKindle(), false)
    state.accountKindleEmail.value = "kindle@example.com"
    @Expect(state.canSendToKindle(), true)
    // 未绑定直接调用只提示、不崩溃
    state.accountKindleEmail.value = ""
    state.sendCurrentBookToKindle()
    @Expect(state.sendToKindleBusy.value, false)
}

@Test
func searchOrderLabelSaysPublishYear(): Unit {
    let state = AppState(persist: false)
    // order=year 是按出版年份排序，文案不能写成"最新上传"（用户会误解）
    state.setSearchOrder(1)
    @Expect(state.searchOrder.value, "year")
    let summary = state.searchFilterSummary()
    @Expect(summary.contains("按出版年"), true)
    @Expect(summary.contains("最新上传"), false)
}

@Test
func kindleMenuItemOnlyWhenBound(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    // 未绑定：菜单里没有「发送到 Kindle」
    var labels: ArrayList<String> = ArrayList<String>()
    for (item in state.downloadMenuItems()) {
        labels.add(item.label)
    }
    @Expect(labels.contains("发送到 Kindle"), false)
    // 绑定后：菜单里有
    state.accountKindleEmail.value = "kindle@example.com"
    labels = ArrayList<String>()
    for (item in state.downloadMenuItems()) {
        labels.add(item.label)
    }
    @Expect(labels.contains("发送到 Kindle"), true)
}

/* -------------------------------------------------- 站点地址归一化 */

@Test
func siteUrlNormalizationCases(): Unit {
    // 没写协议：补 https://
    @Expect(normalizeSiteUrl("zh.z-lib.gs"), "https://zh.z-lib.gs")
    // 多余空白 / 末尾斜杠
    @Expect(normalizeSiteUrl("  http://b.com/  "), "http://b.com")
    @Expect(normalizeSiteUrl("https://a.com//"), "https://a.com")
    // 误填了 eapi 路径：去掉
    @Expect(normalizeSiteUrl("https://a.com/eapi"), "https://a.com")
    // 空串原样返回
    @Expect(normalizeSiteUrl(""), "")
    @Expect(normalizeSiteUrl("   "), "")
}

@Test
func displayAndOfficialSiteHelpers(): Unit {
    // 展示统一带尾部斜杠
    @Expect(displaySiteUrl("zh.z-lib.gs"), "https://zh.z-lib.gs/")
    @Expect(displaySiteUrl(""), "")
    // 官方地址（带不带斜杠都算）
    @Expect(isOfficialSiteUrl(OFFICIAL_SITES[0]), true)
    @Expect(isOfficialSiteUrl(OFFICIAL_SITES[0] + "/"), true)
    @Expect(isOfficialSiteUrl("https://example.invalid"), false)
    @Expect(isOfficialSiteUrl(""), false)
}

/* -------------------------------------------------- HTML 片段转纯文本 */

@Test
func plainTextStripsTagsAndEntities(): Unit {
    @Expect(plainText("<p>Hello <b>world</b></p>"), "Hello world")
    @Expect(plainText("A &amp; B"), "A & B")
    @Expect(plainText("&lt;tag&gt;"), "<tag>")
    @Expect(plainText("&quot;q&quot;"), "\"q\"")
    @Expect(plainText("it&#39;s"), "it's")
    @Expect(plainText("a&nbsp;b"), "a b")
    // 未知实体原样保留（不要悄悄吞掉）
    @Expect(plainText("x &weird; y"), "x &weird; y")
    // 未闭合实体：原样输出
    @Expect(plainText("x &amp"), "x &amp")
    // 纯文本不受影响
    @Expect(plainText("普通中文"), "普通中文")
}

/* -------------------------------------------------- 字节格式化 */

@Test
func formatBytesCases(): Unit {
    @Expect(formatBytes(0), "0 B")
    @Expect(formatBytes(1023), "1023 B")
    @Expect(formatBytes(1024), "1 KB")
    @Expect(formatBytes(1024 * 1024), "1.00 MB")
    @Expect(formatBytes(1024 * 1024 * 3 / 2), "1.50 MB")
    @Expect(formatBytes(1024 * 1024 * 1024), "1.00 GB")
    // 小数部分以 0 开头：必须补零（曾显示成 1.5 MB）
    @Expect(formatBytes(1_101_005), "1.05 MB")
}

/* -------------------------------------------------- 搜索历史包含判断 */

@Test
func hasSearchKeywordExactMatch(): Unit {
    let history = ArrayList<String>()
    history.add("三体")
    history.add("活着")
    @Expect(hasSearchKeyword(history, "三体"), true)
    // 只认完全相等（不做前缀/包含匹配）
    @Expect(hasSearchKeyword(history, "三"), false)
    @Expect(hasSearchKeyword(history, ""), false)
    let empty = ArrayList<String>()
    @Expect(hasSearchKeyword(empty, "三体"), false)
}

/* -------------------------------------------------- 封面 URL 归一化 */

@Test
func normalizeCoverUrlCases(): Unit {
    let site = "https://zh.example"
    // 空 / 占位图：返回空串（走默认封面）
    @Expect(normalizeCoverUrl("", site), "")
    @Expect(normalizeCoverUrl("https://x/cover-not-exists.jpg", site), "")
    // 协议相对：补 https:
    @Expect(normalizeCoverUrl("//cdn.example/a.jpg", site), "https://cdn.example/a.jpg")
    // 站点相对：拼站点前缀
    @Expect(normalizeCoverUrl("/covers/a.jpg", site), "https://zh.example/covers/a.jpg")
    // 绝对地址原样返回
    @Expect(normalizeCoverUrl("https://cdn.example/a.jpg", site), "https://cdn.example/a.jpg")
    // 「网站下载记录」接口的封面缺了 collection 段（/collections//<hash>.jpg）：
    // 补成真实封面路径里的 genesis，否则 CDN 直接 404、整页全是占位图。
    @Expect(normalizeCoverUrl(
        "https://cdn.example/covers299/collections//abc.jpg", site),
        "https://cdn.example/covers299/collections/genesis/abc.jpg")
}

/* -------------------------------------------------- 主机名 / 日志字节 */

@Test
func urlHostAndLogBytes(): Unit {
    @Expect(urlHost("https://zh.example/path?q=1"), "zh.example")
    @Expect(urlHost("http://a.b"), "a.b")
    // 没有协议头：返回 "?"（诊断信息里用来提示"地址不合法"）
    @Expect(urlHost("zh.example"), "?")
    @Expect(logBytes(0), "0B")
    @Expect(logBytes(1023), "1023B")
    @Expect(logBytes(1024), "1KB")
    @Expect(logBytes(1024 * 1024), "1.0MB")
    @Expect(logBytes(1024 * 1024 * 3 / 2), "1.5MB")
}

/* -------------------------------------------------- 下载错误文案精简 */

@Test
func shortDownloadErrorCases(): Unit {
    @Expect(shortDownloadError("下载失败：网络连接中断"), "网络连接中断")
    @Expect(shortDownloadError("下载失败: 网络连接中断"), "网络连接中断")
    // 只保留第一行
    @Expect(shortDownloadError("磁盘已满\n第二行细节"), "磁盘已满")
    // 超过 40 个字符要截断并加省略号
    var long = ""
    var i: Int64 = 0
    while (i < 60) {
        long += "字"
        i += 1
    }
    let shortened = shortDownloadError(long)
    @Expect(Int64(shortened.toRuneArray().size), 41)
    @Expect(shortened.endsWith("…"), true)
}

/* -------------------------------------------------- 收藏筛选 / 下载记录去重 */

@Test
func favoriteFilterIsCaseInsensitive(): Unit {
    let cell = BookCell(1, "h", "The Three-Body Problem", "Cixin Liu", "", "")
    @Expect(favoriteMatchesFilter(cell, ""), true)
    @Expect(favoriteMatchesFilter(cell, "   "), true)
    @Expect(favoriteMatchesFilter(cell, "three-body"), true)
    @Expect(favoriteMatchesFilter(cell, "CIXIN"), true)
    @Expect(favoriteMatchesFilter(cell, "不存在"), false)
}

@Test
func upsertDownloadRecordDedupesAndCaps(): Unit {
    let a = DownloadRecord()
    a.taskId = "a"
    a.savePath = "C:/d/a.epub"
    let b = DownloadRecord()
    b.taskId = "b"
    b.savePath = "C:/d/b.epub"
    let existing = ArrayList<DownloadRecord>()
    existing.add(a)
    existing.add(b)
    // 新记录放最前；同 taskId 的旧记录被替换掉
    let byId = DownloadRecord()
    byId.taskId = "b"
    byId.savePath = "C:/d/b2.epub"
    let merged = upsertDownloadRecord(existing, byId)
    @Expect(merged.size, 2)
    @Expect(merged[0].taskId, "b")
    @Expect(merged[1].taskId, "a")
    // 同保存路径的旧记录也被替换掉（重试用新 taskId 重下同一文件）
    let byPath = DownloadRecord()
    byPath.taskId = "z"
    byPath.savePath = "C:/d/a.epub"
    let merged2 = upsertDownloadRecord(existing, byPath)
    @Expect(merged2.size, 2)
    @Expect(merged2[0].taskId, "z")
    // cap 生效
    let capped = upsertDownloadRecord(existing, byId, cap: 1)
    @Expect(capped.size, 1)
    // cap < 1 时按 1 处理（至少留下刚写入的那条）
    let tiny = upsertDownloadRecord(existing, byId, cap: 0)
    @Expect(tiny.size, 1)
    @Expect(tiny[0].taskId, "b")
}


/* -------------------------------------------------- 首页离线缓存 */

@Test
func popularCacheRoundTrip(): Unit {
    // 和 downloadsFileRoundTrip 一样用仓库内 target 目录，测试后不删也行
    let path = Path("target").join("test-popular-cache.json").toString()
    let cells = ArrayList<BookCell>()
    cells.add(BookCell(1, "h1", "三体", "刘慈欣", "https://x/1.jpg", "epub · 1 MB"))
    cells.add(BookCell(2, "", "活着", "余华", "", ""))
    writePopularCacheTo(path, cells, "https://zh.example")
    let cache = readPopularCacheFrom(path)
    @Expect(cache.siteUrl, "https://zh.example")
    @Expect(cache.cells.size, 2)
    let back = cellsFromPopularCache(cache)
    @Expect(back.size, 2)
    @Expect(back[0].title, "三体")
    @Expect(back[0].author, "刘慈欣")
    @Expect(back[0].hash, "h1")
    @Expect(back[1].id, 2)
    @Expect(back[1].cover, "")
}

@Test
func popularCacheRules(): Unit {
    // 站点一致且有条目才可用
    @Expect(canUsePopularCache("https://a", "https://a", 3), true)
    @Expect(canUsePopularCache(" https://a ", "https://a", 3), true)
    // 换站：不能用旧站书墙
    @Expect(canUsePopularCache("https://a", "https://b", 3), false)
    // 空缓存 / 空站点
    @Expect(canUsePopularCache("https://a", "https://a", 0), false)
    @Expect(canUsePopularCache("", "https://a", 3), false)
    @Expect(canUsePopularCache("https://a", "", 3), false)
}

@Test
func emptyCacheIsNotWritten(): Unit {
    let path = Path("target").join("test-popular-empty.json").toString()
    // 空列表不能覆盖已有缓存：这里在空目录验证"根本不写文件"
    writePopularCacheTo(path, ArrayList<BookCell>(), "https://a")
    @Expect(exists(Path(path)), false)
    @Expect(readPopularCacheFrom(path).cells.size, 0)
}

@Test
func warmFavoritesPopulatesBadges(): Unit {
    // 与"启动预热收藏"同一条链路：收藏列表落进 favorites 后重建 favoriteIds，
    // 卡片星标（isFavoriteBook）才为真。这里直接驱动 rebuild 路径验证。
    let state = AppState(persist: false)
    @Expect(state.isFavoriteBook(42), false)
    state.favorites.value.add(BookCell(42, "h", "已收藏的书", "作者", "", ""))
    state.rebuildFavoritesForTest()
    @Expect(state.isFavoriteBook(42), true)
    @Expect(state.favoritesTotal.value, 0)
}

@Test
func listTimeoutPredicate(): Unit {
    // 同一次请求且仍在转：触发
    @Expect(shouldFireListTimeout(7, 7, true), true)
    // 已经加载完（loading=false）：不触发
    @Expect(shouldFireListTimeout(7, 7, false), false)
    // 被新请求/换号取代（generation 变了）：不触发
    @Expect(shouldFireListTimeout(7, 8, true), false)
}

/* -------------------------------------------------- 搜索历史键盘选择 */

@Test
func searchHistoryKeyboardSelection(): Unit {
    let state = AppState(persist: false)
    state.searchHistory.value.add("三体")
    state.searchHistory.value.add("活着")
    state.searchHistory.value.add("围城")
    // 打开面板时没有选中项
    @Expect(state.searchHistoryIndex.value, -1)
    // 下：从"未选中"进第 0 项
    state.moveSearchHistorySelection(1)
    @Expect(state.searchHistoryIndex.value, 0)
    state.moveSearchHistorySelection(1)
    @Expect(state.searchHistoryIndex.value, 1)
    // 到底后环绕回第 0 项
    state.moveSearchHistorySelection(1)
    state.moveSearchHistorySelection(1)
    @Expect(state.searchHistoryIndex.value, 0)
    // 上：环绕到最后一项
    state.moveSearchHistorySelection(-1)
    @Expect(state.searchHistoryIndex.value, 2)
    // 未选中时按上：选最后一项
    state.searchHistoryIndex.value = -1
    state.moveSearchHistorySelection(-1)
    @Expect(state.searchHistoryIndex.value, 2)
    // 空历史：保持未选中
    let empty = AppState(persist: false)
    empty.moveSearchHistorySelection(1)
    @Expect(empty.searchHistoryIndex.value, -1)
    @Expect(empty.activateSearchHistorySelection(), false)
}

@Test
func historyPanelKeyboardSearches(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let state = AppState(persist: false)
    state.searchHistory.value.add("三体")
    state.searchHistory.value.add("活着")
    state.searchHistoryOpen.value = true
    let panel = SearchHistoryPanel(state, {=> state.searchHistoryOpen.value = false})
    ctx.viewportWidth = 800.0
    ctx.viewportHeight = 600.0
    panel.layout(ctx, Rect(0.0, 0.0, 800.0, 600.0))
    // ↓ 选中第 0 项，Enter 搜索
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.Down, false))
    @Expect(state.searchHistoryIndex.value, 0)
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.Enter, false))
    @Expect(state.searchText.value, "三体")
    @Expect(state.searchHistoryOpen.value, false)
}

@Test
func historyPanelKeyboardDeleteAndJump(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let state = AppState(persist: false)
    state.searchHistory.value.add("三体")
    state.searchHistory.value.add("活着")
    state.searchHistory.value.add("围城")
    state.searchHistoryOpen.value = true
    let panel = SearchHistoryPanel(state, {=> state.searchHistoryOpen.value = false})
    ctx.viewportWidth = 800.0
    ctx.viewportHeight = 600.0
    panel.layout(ctx, Rect(0.0, 0.0, 800.0, 600.0))
    // End → 最后一项；Home → 第一项
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.End, false))
    @Expect(state.searchHistoryIndex.value, 2)
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.Home, false))
    @Expect(state.searchHistoryIndex.value, 0)
    // Delete 删掉选中项「三体」，面板保持打开、选中项夹回 0
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.Delete, false))
    @Expect(state.searchHistory.value.size, 2)
    @Expect(state.searchHistory.value[0], "活着")
    @Expect(state.searchHistoryOpen.value, true)
    @Expect(state.searchHistoryIndex.value, 0)
    // 未选中时 Delete 不删
    state.searchHistoryIndex.value = -1
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.Delete, false))
    @Expect(state.searchHistory.value.size, 2)
    // 空列表：Home/End 保持未选中
    state.searchHistory.value = ArrayList<String>()
    let _ = panel.handle(ctx, UiEvent.KeyDown(Key.End, false))
    @Expect(state.searchHistoryIndex.value, -1)
}

@Test
func shortcutHelpListsHistoryKeys(): Unit {
    let rows = shortcutEntries()
    var keys: ArrayList<String> = ArrayList<String>()
    for (row in rows) {
        keys.add(row.keys)
    }
    // Ctrl+H 与面板内键盘操作都要在帮助里写出来（否则用户发现不了）
    @Expect(keys.contains("Ctrl + H"), true)
    @Expect(keys.contains("↑ / ↓ / Home / End"), true)
    @Expect(keys.contains("Enter / Delete"), true)
    // 有帮助面板里的每一项都必须有非空说明
    for (row in rows) {
        @Expect(row.action.isEmpty(), false)
    }
}

@Test
func ctrlHOpensHistoryPanel(): Unit {
    // Ctrl 掩码：SDL_KMOD_LCTRL = 0x0040（chui 的 SDL_KMOD_* 是 internal，测试里用原值）
    let ctrlMask: UInt16 = 0x0040
    let ctx = UiContext(Renderer.headless(), Theme.light())
    // 没有历史：不打开面板，只提示
    let emptyState = AppState(persist: false)
    let emptyShortcut = GlobalShortcuts(emptyState)
    let handled = ctx.withEventModifiers(ctrlMask, {=>
        emptyShortcut.handle(ctx, UiEvent.KeyDown(Key.Letter(72), false))
    })
    @Expect(handled, true)
    @Expect(emptyState.searchHistoryOpen.value, false)
    @Expect(emptyState.toastText.value.isEmpty(), false)
    // 有历史：Ctrl+H 打开面板
    let state = AppState(persist: false)
    state.searchHistory.value.add("三体")
    let shortcut = GlobalShortcuts(state)
    let opened = ctx.withEventModifiers(ctrlMask, {=>
        shortcut.handle(ctx, UiEvent.KeyDown(Key.Letter(72), false))
    })
    @Expect(opened, true)
    @Expect(state.searchHistoryOpen.value, true)
    // 不带 Ctrl 的 H 不劫持（否则搜索框里打不出 h）
    let plain = shortcut.handle(ctx, UiEvent.KeyDown(Key.Letter(72), false))
    @Expect(plain, false)
}

@Test
func mouseBackClosesTopLayer(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    // 详情页打开时，鼠标后退键（RawCode(4)）应该关详情
    let state = AppState(persist: false)
    state.detailOpen.value = true
    let shortcut = GlobalShortcuts(state)
    let handled = shortcut.handle(ctx,
        UiEvent.MouseDown(MouseButton.RawCode(4), 10.0, 10.0))
    @Expect(handled, true)
    @Expect(state.detailOpen.value, false)
    // 前进键（X2=5）不该被当成后退
    let forward = shortcut.handle(ctx,
        UiEvent.MouseDown(MouseButton.RawCode(5), 10.0, 10.0))
    @Expect(forward, false)
    // 键盘 AC_BACK（RawScancode 270）等价 Esc
    let state2 = AppState(persist: false)
    state2.searchHistoryOpen.value = true
    state2.searchHistory.value.add("三体")
    let shortcut2 = GlobalShortcuts(state2)
    let backKey = shortcut2.handle(ctx, UiEvent.KeyDown(Key.RawScancode(270), false))
    @Expect(backKey, true)
    @Expect(state2.searchHistoryOpen.value, false)
}

@Test
func downloadLogRotationRules(): Unit {
    @Expect(shouldRotateDownloadLog(0), false)
    @Expect(shouldRotateDownloadLog(DOWNLOAD_LOG_MAX_BYTES), false)
    @Expect(shouldRotateDownloadLog(DOWNLOAD_LOG_MAX_BYTES + 1), true)
    // 不存在的文件按 0 处理
    @Expect(fileSizeOrZero(Path("target").join("no-such-download-log.log").toString()), 0)
}

@Test
func downloadsJsonToleratesLegacyFields(): Unit {
    // 旧版本写过 finishedAt（现在已删除）：CJson 必须忽略未知字段，不能把整份历史丢掉
    let path = Path("target").join("test-downloads-legacy.json").toString()
    let legacy = """
{
  "records": [
    {
      "taskId": "1-1",
      "title": "旧记录",
      "status": "已完成",
      "totalBytes": 10,
      "downloadedBytes": 10,
      "finishedAt": 1700000000000
    }
  ]
}
"""
    File.writeTo(Path(path), legacy.toArray())
    let loaded = readDownloadsFile(path)
    @Expect(loaded.records.size, 1)
    @Expect(loaded.records[0].taskId, "1-1")
    @Expect(loaded.records[0].totalBytes, 10)
}

@Test
func descScrollThumbGeometry(): Unit {
    // 内容没超出：不画（height = 0）
    @Expect(descScrollThumb(100.0, 100.0, 0.0).height, 0.0)
    @Expect(descScrollThumb(100.0, 50.0, 0.0).height, 0.0)
    // 超出：滑块高度按比例（100*100/300 = 33.3）
    let mid = descScrollThumb(100.0, 300.0, 100.0)
    @Expect(mid.height > 30.0 && mid.height < 35.0, true)
    // 顶部：y=0；底部：y + height == viewHeight（贴底）
    @Expect(descScrollThumb(100.0, 300.0, 0.0).y, 0.0)
    let bottom = descScrollThumb(100.0, 300.0, 200.0)
    @Expect(bottom.y + bottom.height > 99.0, true)
    @Expect(bottom.y + bottom.height < 101.0, true)
    // 极端超长内容：滑块不小于最小高度
    let huge = descScrollThumb(100.0, 100000.0, 0.0)
    @Expect(huge.height >= 20.0, true)
    // 偏移越界也夹回（不会把滑块画出去）
    let over = descScrollThumb(100.0, 300.0, 9999.0)
    @Expect(over.y + over.height <= 101.0, true)
}

@Test
func sectionRetryClearsErrors(): Unit {
    let state = AppState(persist: false)
    state.detailId.value = 123
    state.commentsError.value = "加载评论失败：500"
    state.detailRelatedError.value = "相关书籍加载失败"
    // 重试会先清错误、再重新走加载：没有客户端时给「客户端未就绪」，
    // 而不是转回"还没有评论"（那会让用户以为评论真的没了）
    state.retryComments()
    @Expect(state.commentsError.value, "站点未连接，请检查网络后重试")
    @Expect(state.comments.value.isEmpty(), true)
    state.retryRelated()
    // 没有客户端时重试会重新走加载并给出"站点未连接，请检查网络后重试"，关键是旧错误已被清掉、列表已清空
    @Expect(state.detailRelatedError.value.contains("站点未连接，请检查网络后重试"), true)
    @Expect(state.detailRelated.value.isEmpty(), true)
    // 没有打开详情时重试是空操作
    let empty = AppState(persist: false)
    empty.commentsError.value = "x"
    empty.retryComments()
    @Expect(empty.commentsError.value, "x")
}

@Test
func retryDetailDoesNotPushRoute(): Unit {
    let state = AppState(persist: false)
    state.detailOpen.value = true
    state.detailId.value = 4242
    state.detailHash.value = "abc"
    state.detailTitle.value = "测试书"
    state.detailError.value = "加载详情失败：500"
    let before = state.nav.size()
    // 没有客户端：重试会重新走加载并报"站点未连接，请检查网络后重试"，关键是错误已被重新计算
    state.retryDetail()
    @Expect(state.detailError.value.contains("站点未连接，请检查网络后重试"), true)
    @Expect(state.detailLoading.value, false)
    // 原地重试不能压栈（否则按几次重试就要按几次返回）
    @Expect(state.nav.size(), before)
    // 没有 id 时是空操作
    let empty = AppState(persist: false)
    empty.detailError.value = "x"
    empty.retryDetail()
    @Expect(empty.detailError.value, "x")
}

/* -------------------------------------------------- 评论分批揭示 */

@Test
func commentsRevealInBatches(): Unit {
    let state = AppState(persist: false)
    var index: Int64 = 0
    while (index < 45) {
        state.comments.value.add(CommentCell(index, -1, "user${index}", "1年前",
            "comment ${index}", 0, false, false))
        index += 1
    }
    state.commentsVisible.value = 20
    // 滚到底先揭示已加载的：每次 +20，超出则夹到总数
    state.showMoreComments()
    @Expect(state.commentsVisible.value, 40)
    state.showMoreComments()
    @Expect(state.commentsVisible.value, 45)
    // 已经全部揭示、且没有下一页（nextOffset=0）：再多触发也是空操作
    state.showMoreComments()
    @Expect(state.commentsVisible.value, 45)
    @Expect(state.commentsLoading.value, false)
    // nextOffset > 0 时才会真的发请求（没有客户端时不崩、不置 loading）
    state.commentsNextOffset.value = 45
    state.loadMoreComments()
    @Expect(state.commentsLoading.value, false)
}

/* -------------------------------------------------- 全局快捷键真实派发 */

@Test
func globalShortcutsDispatch(): Unit {
    // Ctrl 掩码：SDL_KMOD_LCTRL = 0x0040
    let ctrlMask: UInt16 = 0x0040
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let state = AppState(persist: false)
    let shortcuts = GlobalShortcuts(state)
    // Ctrl+F：聚焦标题栏搜索框
    let focusHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.Letter(70), false))
    })
    @Expect(focusHandled, true)
    @Expect(ctx.hasFocus(SEARCH_FOCUS_ID), true)
    // Ctrl+K：开关快捷键面板
    let helpHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.Letter(75), false))
    })
    @Expect(helpHandled, true)
    @Expect(state.shortcutHelpOpen.value, true)
    // Ctrl+1..6：切页签（Ctrl+1 -> 0，Ctrl+6 -> 5）
    let tabHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.Digit(52), false))
    })
    @Expect(tabHandled, true)
    @Expect(state.tab.value, 3)
    // Ctrl+0：缩放复位
    state.uiScale.value = 1.5
    let resetHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.Digit(48), false))
    })
    @Expect(resetHandled, true)
    @Expect(state.uiScale.value, 1.0)
    // Ctrl+= / Ctrl+-：放大缩小（= 是 RawScancode 46，- 是 45）
    let zoomInHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.RawScancode(46), false))
    })
    @Expect(zoomInHandled, true)
    @Expect(state.uiScale.value > 1.0, true)
    let zoomOutHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.RawScancode(45), false))
    })
    @Expect(zoomOutHandled, true)
    // Ctrl+R：重新加载当前页（没有客户端时 reloadPopular 会置 loading 等就绪）
    state.loading.value = false
    let reloadHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.Letter(82), false))
    })
    @Expect(reloadHandled, true)
    @Expect(state.loading.value, true)
    // 不带 Ctrl 的字母键不劫持（输入框里要能打字）
    let plainLetter = shortcuts.handle(ctx, UiEvent.KeyDown(Key.Letter(70), false))
    @Expect(plainLetter, false)
    // 重复按键（按住不放）不重复触发
    let repeatHandled = ctx.withEventModifiers(ctrlMask, {=>
        shortcuts.handle(ctx, UiEvent.KeyDown(Key.Letter(75), true))
    })
    @Expect(repeatHandled, false)
}

@Test
func probeRunMarksGeometrySkip(): Unit {
    // 单测进程里 applyDebugProbes 不会跑，但标记函数可以单独验证
    @Expect(probeRunActive, false)
    markProbeRunActive()
    @Expect(probeRunActive, true)
}

@Test
func configWriteGuardRules(): Unit {
    // 正常用户：写
    @Expect(shouldSkipConfigWrite(false, false), false)
    @Expect(shouldSkipConfigWrite(false, true), false)
    // 探针运行：默认跳过（不污染用户配置）
    @Expect(shouldSkipConfigWrite(true, false), true)
    // 持久化验收显式允许：写
    @Expect(shouldSkipConfigWrite(true, true), false)
}

@Test
func debugLogRotationRules(): Unit {
    @Expect(shouldRotateDebugLog(0), false)
    @Expect(shouldRotateDebugLog(1024), false)
    @Expect(shouldRotateDebugLog(DEBUG_LOG_MAX_BYTES), false)
    @Expect(shouldRotateDebugLog(DEBUG_LOG_MAX_BYTES + 1), true)
    // 诊断信息里要能看到日志路径和体积
    let state = AppState(persist: false)
    let text = state.diagnosticsText()
    @Expect(text.contains("日志："), true)
    @Expect(text.contains("seline_read_debug.log"), true)
    @Expect(text.contains("日志：${debugLogPath()}（"), true)
}

@Test
func clipboardRetryBackoffAndFallback(): Unit {
    let state = AppState(persist: false)
    // 退避是递增的（100/200/300…），不是固定 100ms
    @Expect(clipboardRetryDelayMs(5), 100)
    @Expect(clipboardRetryDelayMs(4), 200)
    @Expect(clipboardRetryDelayMs(1), 500)
    // 兜底文件路径在 TEMP 下、文件名固定
    let path = state.diagnosticsFallbackPath()
    @Expect(path.endsWith("seline_read_diagnostics.txt"), true)
    // 兜底写入可用（真写文件再读回再删）
    File.writeTo(Path(path), "diagnostics fallback test".toArray())
    let read = String.fromUtf8(File.readFrom(Path(path)))
    @Expect(read, "diagnostics fallback test")
    remove(Path(path))
}

@Test
func parseScrollStepsSplitsValues(): Unit {
    let steps = parseScrollSteps("9000,15000, 3000")
    @Expect(steps.size, 3)
    @Expect(steps[0], 9000.0)
    @Expect(steps[1], 15000.0)
    @Expect(steps[2], 3000.0)
    // 空串 / 垃圾值被忽略
    @Expect(parseScrollSteps("").size, 0)
    @Expect(parseScrollSteps("abc,").size, 0)
}

@Test
func searchTimeoutWatchdog(): Unit {
    let state = AppState(persist: false)
    // 首屏：还在 loading 且代次一致 -> 停转圈 + 给可见错误
    state.searchHasMore.value = true
    state.forceSearchTimeoutForShot()
    @Expect(state.loading.value, false)
    @Expect(state.searchHasMore.value, false)
    @Expect(state.error.value.contains("搜索超时"), true)
    // 代次不一致（期间换了关键词）：不碰新搜索的状态
    let fresh = AppState(persist: false)
    fresh.loading.value = true
    fresh.handleSearchTimeout(99)
    @Expect(fresh.loading.value, true)
    @Expect(fresh.error.value, "")
    // 超时后又晚到结果：成功路径要清掉那条"搜索超时"，不能一边显示结果一边报错
    state.clearSearchError()
    @Expect(state.error.value, "")
    // 加载更多超时：关掉"还有更多"，避免滚到底反复请求
    let more = AppState(persist: false)
    more.searchLoadingMore.value = true
    more.searchHasMore.value = true
    more.handleSearchMoreTimeout(0)
    @Expect(more.searchLoadingMore.value, false)
    @Expect(more.searchHasMore.value, false)
}

@Test
func sectionTimeoutWatchdog(): Unit {
    // 评论：还在转圈 + 代次一致 -> 停转圈 + 给错误
    let state = AppState(persist: false)
    state.commentsLoading.value = true
    state.handleSectionTimeout("comments", 0)
    @Expect(state.commentsLoading.value, false)
    @Expect(state.commentsError.value.contains("超时"), true)
    // 代次不一致（换了书）：不碰新书的状态
    let stale = AppState(persist: false)
    stale.commentsLoading.value = true
    stale.handleSectionTimeout("comments", 99)
    @Expect(stale.commentsLoading.value, true)
    @Expect(stale.commentsError.value, "")
    // 相关书籍
    let related = AppState(persist: false)
    related.detailRelatedLoading.value = true
    related.handleSectionTimeout("related", 0)
    @Expect(related.detailRelatedLoading.value, false)
    @Expect(related.detailRelatedError.value.contains("超时"), true)
    // 书单详情
    let booklist = AppState(persist: false)
    booklist.booklistOpen.value = true
    booklist.booklistLoading.value = true
    booklist.handleSectionTimeout("booklist", 0)
    @Expect(booklist.booklistLoading.value, false)
    @Expect(booklist.booklistError.value.contains("超时"), true)
    // 网站下载记录
    let downloads = AppState(persist: false)
    downloads.serverDownloadsLoading.value = true
    downloads.handleSectionTimeout("serverDownloads", 0)
    @Expect(downloads.serverDownloadsLoading.value, false)
    @Expect(downloads.serverDownloadsError.value.contains("超时"), true)
    // 详情：没打开详情页时不动（避免误伤别的页面）
    let closed = AppState(persist: false)
    closed.detailLoading.value = true
    closed.handleSectionTimeout("detail", 0)
    @Expect(closed.detailLoading.value, true)
    // 未知 kind：空操作不崩
    closed.handleSectionTimeout("unknown", 0)
}

@Test
func downloadDirScanHelpers(): Unit {
    @Expect(isBookFileName("三体.epub"), true)
    @Expect(isBookFileName("三体.EPUB"), true)
    @Expect(isBookFileName("paper.pdf"), true)
    @Expect(isBookFileName("cover.png"), false)
    @Expect(isBookFileName("README"), false)
    @Expect(isBookFileName(".epub"), false)
    @Expect(titleFromBookFileName("三体.epub"), "三体")
    @Expect(titleFromBookFileName("蛤蟆先生 (z-library.sk, 1lib.sk, z-lib.sk).epub"),
        "蛤蟆先生")
    @Expect(titleFromBookFileName("围城（出版七十周年纪念）.epub"), "围城（出版七十周年纪念）")
    let dir = Path("target").join("scan-test-dir")
    // 目录可能在上一次测试里已存在：Cangjie 的 create(recursive) 对已存在目录会抛
    try {
        Directory.create(dir, recursive: true)
    } catch (_: Exception) {
        ()
    }
    File.writeTo(dir.join("b.epub"), "abc".toArray())
    File.writeTo(dir.join("a.PDF"), "ab".toArray())
    File.writeTo(dir.join("ignore.png"), "x".toArray())
    let known = ArrayList<String>()
    known.add(dir.join("b.epub").toString())
    let found = localDownloadItemsFromDir(dir.toString(), known)
    @Expect(found.size, 1)
    @Expect(found[0].title, "a")
    @Expect(found[0].status, DL_COMPLETED)
    @Expect(found[0].totalBytes, 2)
    @Expect(found[0].savePath.endsWith("a.PDF"), true)
    @Expect(localDownloadItemsFromDir(
        Path("target").join("no-such-dir-xyz").toString(), ArrayList<String>()).size, 0)
}

@Test
func corruptConfigFilesArePreserved(): Unit {
    let dir = Path("target").join("corrupt-test")
    try {
        Directory.create(dir, recursive: true)
    } catch (_: Exception) {
        ()
    }
    // 1) 备份助手：内容原样、第二次换编号
    let raw = dir.join("sample.json").toString()
    // 上一次测试可能留下备份：先清掉，否则编号从 .corrupt-1 开始
    for (suffix in ["", "-1", "-2", "-3"]) {
        try {
            remove(Path("${raw}.corrupt${suffix}"))
        } catch (_: Exception) {
            ()
        }
    }
    File.writeTo(Path(raw), "{ this is not valid json".toArray())
    let first = preserveCorruptFile(raw)
    @Expect(first.endsWith(".corrupt"), true)
    @Expect(String.fromUtf8(File.readFrom(Path(first))), "{ this is not valid json")
    // 同一次运行里同一个文件只留一份（启动会读两次 config，否则会出现 .corrupt-1 重复副本）
    @Expect(preserveCorruptFile(raw), "")
    // 目标文件已经有 .corrupt 时（上一次运行留的），编号往后顺延
    let raw2 = dir.join("sample2.json").toString()
    for (suffix in ["", "-1", "-2", "-3"]) {
        try {
            remove(Path("${raw2}.corrupt${suffix}"))
        } catch (_: Exception) {
            ()
        }
    }
    File.writeTo(Path("${raw2}.corrupt"), "old".toArray())
    File.writeTo(Path(raw2), "broken2".toArray())
    @Expect(preserveCorruptFile(raw2).endsWith(".corrupt-1"), true)
    // 2) 真实 loader：损坏的 config.json 回退默认值，同时留备份（不会被下次保存吞掉）
    let cfgPath = dir.join("config.json").toString()
    for (suffix in ["", "-1", "-2"]) {
        try {
            remove(Path("${cfgPath}.corrupt${suffix}"))
        } catch (_: Exception) {
            ()
        }
    }
    File.writeTo(Path(cfgPath), "not json at all".toArray())
    let cfg = readAppConfig(cfgPath)
    @Expect(cfg.display.theme, "dark")  // 默认值
    @Expect(exists(Path("${cfgPath}.corrupt")), true)
    @Expect(String.fromUtf8(File.readFrom(Path("${cfgPath}.corrupt"))), "not json at all")
    // 3) 损坏的 accounts.json / downloads.json 同样留备份
    let accPath = dir.join("accounts.json").toString()
    for (suffix in ["", "-1", "-2"]) {
        try {
            remove(Path("${accPath}.corrupt${suffix}"))
        } catch (_: Exception) {
            ()
        }
    }
    File.writeTo(Path(accPath), "{\"accounts\": 42}".toArray())
    let acc = readAccountsConfig(accPath)
    @Expect(acc.accounts.isEmpty(), true)
    @Expect(exists(Path("${accPath}.corrupt")), true)
    let dlPath = dir.join("downloads.json").toString()
    for (suffix in ["", "-1", "-2"]) {
        try {
            remove(Path("${dlPath}.corrupt${suffix}"))
        } catch (_: Exception) {
            ()
        }
    }
    File.writeTo(Path(dlPath), "{\"records\": \"oops\"}".toArray())
    let dl = readDownloadsFile(dlPath)
    @Expect(dl.records.isEmpty(), true)
    @Expect(exists(Path("${dlPath}.corrupt")), true)
    // 文件不存在时备份助手不编造备份
    @Expect(preserveCorruptFile(dir.join("nope.json").toString()), "")
}

@Test
func applyDownloadScanResultMerges(): Unit {
    let state = AppState(persist: false)
    state.downloadScanBusy.value = true
    // 空结果：只清 busy，不动列表
    state.applyDownloadScanResult(ArrayList<DownloadItem>(), "D:/books")
    @Expect(state.downloadScanBusy.value, false)
    @Expect(state.downloadItems.value.isEmpty(), true)
    // 非空：追加进列表、清 busy
    let found = ArrayList<DownloadItem>()
    let item = DownloadItem("local:a.epub", "a")
    item.status = DL_COMPLETED
    item.savePath = "D:/books/a.epub"
    found.add(item)
    state.downloadScanBusy.value = true
    state.applyDownloadScanResult(found, "D:/books")
    @Expect(state.downloadScanBusy.value, false)
    @Expect(state.downloadItems.value.size, 1)
    @Expect(state.downloadItems.value[0].title, "a")
}

@Test
func autoScanDecisionRules(): Unit {
    // 历史为空 + 设了目录 + 还没扫过 -> 扫
    @Expect(shouldAutoScanDownloads(0, "D:/books", false), true)
    // 有历史就不自动扫（不能每次启动都去读目录）
    @Expect(shouldAutoScanDownloads(1, "D:/books", false), false)
    // 没设目录
    @Expect(shouldAutoScanDownloads(0, "", false), false)
    // 本次运行已经扫过
    @Expect(shouldAutoScanDownloads(0, "D:/books", true), false)
}

@Test
func probeEnvMarksOnlyWhenSet(): Unit {
    // 没设置：返回默认值、不标记
    probeUsedInThisRun = false
    @Expect(probeEnv("SELINE_READ_NO_SUCH_PROBE_ENV_XYZ"), "")
    @Expect(probeEnv("SELINE_READ_NO_SUCH_PROBE_ENV_XYZ", fallback: "40"), "40")
    @Expect(probeUsedInThisRun, false)
    // 说明：std.env 只有 getVariable（没有 setVariable），所以"设置了探针"的分支
    // 只能靠真机环境变量验证（见 README「验收开关」的运行方式），这里只锁未设置的行为。
}

@Test
func siteRefreshPrecheck(): Unit {
    // 可以执行
    @Expect(siteRefreshBlockReason(false, true, false).isNone(), true)
    // 官方地址不支持
    let official = siteRefreshBlockReason(true, true, false)
    @Expect(official.isSome(), true)
    @Expect(official.getOrThrow().contains("官方地址"), true)
    // 没种子站
    let noSeed = siteRefreshBlockReason(false, false, false)
    @Expect(noSeed.isSome(), true)
    @Expect(noSeed.getOrThrow().contains("种子站"), true)
    // 正在刷新：防重复点
    let busy = siteRefreshBlockReason(false, true, true)
    @Expect(busy.isSome(), true)
    @Expect(busy.getOrThrow().contains("正在刷新"), true)
    // 官方地址上点刷新：直接给提示、不建客户端、不进后台（单测不碰网络）
    let state = AppState(persist: false)
    state.activeSite.value = OFFICIAL_SITES[0]
    state.refreshSiteNow()
    @Expect(state.siteRefreshBusy.value, false)
    @Expect(state.toastText.value.contains("官方地址"), true)
}

@Test
func partialDownloadDirHelpers(): Unit {
    // 目录名判定：只认 .tmp 结尾（大小写不敏感），普通文件/空串不算
    @Expect(isPartialDownloadDirName("book.epub.tmp"), true)
    @Expect(isPartialDownloadDirName("BOOK.EPUB.TMP"), true)
    @Expect(isPartialDownloadDirName("book.epub"), false)
    @Expect(isPartialDownloadDirName(""), false)

    let dir = Path("target").join("partial-test")
    try {
        Directory.create(dir, recursive: true)
    } catch (_: Exception) {
        ()
    }
    // 清掉上一次跑的残留
    for (path in partialDownloadDirsFrom(dir.toString())) {
        removePartialDownloadDir(path)
    }
    let realFile = dir.join("real.epub").toString()
    try {
        remove(Path(realFile))
    } catch (_: Exception) {
        ()
    }
    // a.epub.tmp/state.json = 10 字节；b.epub.tmp/part=10 + b.epub.tmp/sub/more=2
    let a = dir.join("a.epub.tmp")
    try {
        Directory.create(a, recursive: true)
    } catch (_: Exception) {
        ()
    }
    File.writeTo(a.join("state.json"), "0123456789".toArray())
    let b = dir.join("b.epub.tmp")
    try {
        Directory.create(b.join("sub"), recursive: true)
    } catch (_: Exception) {
        ()
    }
    File.writeTo(b.join("part.bin"), "0123456789".toArray())
    File.writeTo(b.join("sub").join("more"), "01".toArray())
    // 正常文件（不是 .tmp）：不能算进"未完成下载"，清理时也不能删
    File.writeTo(Path(realFile), "abc".toArray())

    @Expect(partialDownloadDirsFrom(dir.toString()).size, 2)
    let (count, bytes) = partialDownloadSummary(dir.toString())
    @Expect(count, 2)
    @Expect(bytes, 22)
    // 空目录/不存在的目录：不抛错
    @Expect(partialDownloadDirsFrom("").size, 0)
    @Expect(partialDownloadDirsFrom("target/not-exists-dir").size, 0)
    let (zeroCount, zeroBytes) = partialDownloadSummary("")
    @Expect(zeroCount, 0)
    @Expect(zeroBytes, 0)

    // 清理：删掉 2 个续存点，正常文件保留
    let (removed, failed) = removeAllPartialDownloads(dir.toString())
    @Expect(removed, 2)
    @Expect(failed, 0)
    @Expect(partialDownloadDirsFrom(dir.toString()).size, 0)
    @Expect(exists(Path(realFile)), true)
    @Expect(removePartialDownloadDir(""), false)
}

@Test
func partialDownloadCleanFlow(): Unit {
    @Expect(shouldScanPartialDownloads(false, false), true)
    @Expect(shouldScanPartialDownloads(true, false), false)
    @Expect(shouldScanPartialDownloads(false, true), false)

    let state = AppState(persist: false)
    // 没有半成品时点「清理」：不应该弹框
    state.askCleanPartialDownloads()
    @Expect(state.partialCleanConfirmOpen.value, false)
    // 有半成品：弹框 → 可以取消
    state.partialDownloadCount.value = 3
    state.partialDownloadBytes.value = 2048
    state.askCleanPartialDownloads()
    @Expect(state.partialCleanConfirmOpen.value, true)
    state.cancelCleanPartialDownloads()
    @Expect(state.partialCleanConfirmOpen.value, false)
    // 再弹再确认：弹框立刻关（删除在后台线程，单测不等线程结束）
    state.askCleanPartialDownloads()
    state.confirmCleanPartialDownloads()
    @Expect(state.partialCleanConfirmOpen.value, false)
}

@Test
func downloadRetryLabelByStatus(): Unit {
    // 已停止：有 .tmp 续存点，重试是从断点继续 → 不能写"重新下载"
    @Expect(downloadRetryLabel(DL_STOPPED), "继续下载")
    // 失败：多数没有续存点（链接都没拿到），叫"重试"更准
    @Expect(downloadRetryLabel(DL_FAILED), "重试")
    // 已完成：确实是重新下一份
    @Expect(downloadRetryLabel(DL_COMPLETED), "重新下载")
    // 下载中/未知状态兜底
    @Expect(downloadRetryLabel(DL_RUNNING), "重试")
}

@Test
func detailDownloadedStateLabel(): Unit {
    let state = AppState(persist: false)
    // 没下载过：显示「下载」
    state.detailId.value = 4242
    @Expect(state.completedDownloadForBook(4242).isNone(), true)
    @Expect(state.detailDownloadStateLabel(), "下载")

    // 有一条「进行中」的记录：不算已下载
    let running = DownloadItem("4242-1", "进行中的书", bookId: 4242, hash: "h1")
    running.status = DL_RUNNING
    state.downloadItems.value.add(running)
    @Expect(state.completedDownloadForBook(4242).isNone(), true)
    @Expect(state.detailDownloadStateLabel(), "下载")

    // 完成 → 「已下载」
    running.status = DL_COMPLETED
    @Expect(state.completedDownloadForBook(4242).isSome(), true)
    @Expect(state.detailDownloadStateLabel(), "已下载")

    // 别的书不受影响
    @Expect(state.completedDownloadForBook(9999).isNone(), true)

    // 正在重新下载同一本：优先显示「下载中…」
    state.downloading.value = true
    @Expect(state.detailDownloadStateLabel(), "下载中…")
    state.downloading.value = false
    @Expect(state.detailDownloadStateLabel(), "已下载")

    // 下载过两本（同一本重下过）：取最新那条（后加入的）
    let again = DownloadItem("4242-2", "重下的书", bookId: 4242, hash: "h2")
    again.status = DL_COMPLETED
    state.downloadItems.value.add(again)
    match (state.completedDownloadForBook(4242)) {
        case Some(item) => @Expect(item.taskId, "4242-2")
        case None => @Fail("应能找到最新的完成记录")
    }
}

@Test
func partialScanInvalidationOnDownloadChange(): Unit {
    let state = AppState(persist: false)
    // 扫过一次：数字 + done
    state.applyPartialDownloadSummary(2, 4096)
    @Expect(state.partialDownloadScanDone.value, true)
    @Expect(state.partialDownloadCount.value, 2)
    @Expect(state.partialDownloadBytes.value, 4096)
    // 下载状态变化（完成/失败/停止）→ 标记需要重扫
    state.invalidatePartialDownloadScan()
    @Expect(state.partialDownloadScanDone.value, false)
    // 旧数字先留着（不清零），等下次进设置页重扫覆盖，避免页面"闪 0"
    @Expect(state.partialDownloadCount.value, 2)
    // 重扫结果覆盖并恢复 done
    state.applyPartialDownloadSummary(0, 0)
    @Expect(state.partialDownloadScanDone.value, true)
    @Expect(state.partialDownloadCount.value, 0)
    @Expect(state.partialDownloadBytes.value, 0)
}

@Test
func clientNotReadyShowsErrorNotEmpty(): Unit {
    let state = AppState(persist: false)
    // 没客户端（断网/启动期）：评论不能假装"还没有评论"
    state.detailId.value = 111
    state.commentsError.value = ""
    state.loadComments(true)
    @Expect(state.commentsError.value, "站点未连接，请检查网络后重试")
    @Expect(state.commentsLoading.value, false)
    @Expect(state.comments.value.isEmpty(), true)
    // 重试时清掉错误再重新判断（仍然没客户端 → 还是错误态，不会变回"还没有评论"）
    state.retryComments()
    @Expect(state.commentsError.value, "站点未连接，请检查网络后重试")
    // 网站下载记录：未登录 → 明确提示登录；已登录但客户端没就绪 → 提示客户端未就绪
    state.loggedIn.value = false
    state.serverDownloadsError.value = ""
    state.loadServerDownloads()
    @Expect(state.serverDownloadsError.value, "登录后查看网站下载记录")
    state.loggedIn.value = true
    state.serverDownloadsError.value = ""
    state.loadServerDownloads()
    @Expect(state.serverDownloadsError.value, "站点未连接，请检查网络后重试")
}

@Test
func resizeCursorLoopGivesUpRules(): Unit {
    // 偶发失败（窗口还没就绪）不该退出：下一轮恢复后继续工作
    @Expect(resizeCursorLoopGivesUp(1), false)
    @Expect(resizeCursorLoopGivesUp(3), false)
    @Expect(resizeCursorLoopGivesUp(100), false)
    // 连续失败太多次（窗口销毁/句柄不可用）才放弃，避免空转
    @Expect(resizeCursorLoopGivesUp(101), true)
    @Expect(resizeCursorLoopGivesUp(101, maxFailures: 50), true)
    @Expect(resizeCursorLoopGivesUp(50, maxFailures: 50), false)
}

@Test
func downloadLogPathIsStable(): Unit {
    // 设置页「下载日志 → 打开/复制路径」依赖这个路径：位置和文件名都不能飘
    let path = downloadLogPath()
    @Expect(path.endsWith("download-log.log"), true)
    @Expect(path.contains(".seline-app"), true)
    @Expect(path.contains("SelineRead"), true)
    // 纯函数：连调两次必须一致（不要带时间戳/随机数）
    @Expect(downloadLogPath(), path)
}

@Test
func favoritesEmptyStateNeedsClientReady(): Unit {
    // 正常空态：客户端就绪 + 加载完 + 没错误 → 显示「还没有收藏」
    @Expect(favoritesShowsEmptyState(false, 0, false, true, false), true)
    // 断网/启动期（客户端未就绪）：只显示骨架，不能同时冒出「还没有收藏」
    @Expect(favoritesShowsEmptyState(false, 0, false, false, false), false)
    // 有错误：走错误卡片
    @Expect(favoritesShowsEmptyState(false, 0, true, true, false), false)
    // 加载中 / 强制骨架：骨架态
    @Expect(favoritesShowsEmptyState(true, 0, false, true, false), false)
    @Expect(favoritesShowsEmptyState(false, 0, false, true, true), false)
    // 有收藏：正常网格
    @Expect(favoritesShowsEmptyState(false, 3, false, true, false), false)
}

@Test
func loadMoreSearchOfflineGivesToast(): Unit {
    let state = AppState(persist: false)
    state.lastKeyword.value = "三体"
    state.searchHasMore.value = true
    state.searchLoadingMore.value = false
    state.toastText.value = ""
    state.loadMoreSearch()
    // 没有客户端：不进入"正在加载更多"，而是明确提示站点未连接
    @Expect(state.searchLoadingMore.value, false)
    @Expect(state.toastText.value.contains("站点未连接"), true)
    // 关键词为空时仍然静默（没搜索过就没有"更多"）
    let empty = AppState(persist: false)
    empty.searchHasMore.value = true
    empty.toastText.value = ""
    empty.loadMoreSearch()
    @Expect(empty.toastText.value, "")
}

@Test
func imageWorkerWaitTimedOutRules(): Unit {
    // 还没到截止时间：继续等
    @Expect(imageWorkerWaitTimedOut(0, 2000), false)
    @Expect(imageWorkerWaitTimedOut(1980, 2000), false)
    // 到点/超过：放弃等待（关窗口后进程退不掉比少等 worker 更糟）
    @Expect(imageWorkerWaitTimedOut(2000, 2000), true)
    @Expect(imageWorkerWaitTimedOut(4000, 2000), true)
}

@Test
func commentWrapCacheKeyBuckets(): Unit {
    // 同一评论、同宽度桶 → 同一 key（命中缓存）
    @Expect(commentWrapCacheKey(7, "body", 400.0, 18.0),
        commentWrapCacheKey(7, "body", 403.0, 18.0))
    // 不同评论 / 正文与父评论 / 不同字号 → 不同 key
    @Expect(commentWrapCacheKey(7, "body", 400.0, 18.0) !=
        commentWrapCacheKey(8, "body", 400.0, 18.0), true)
    @Expect(commentWrapCacheKey(7, "body", 400.0, 18.0) !=
        commentWrapCacheKey(7, "parent", 400.0, 18.0), true)
    @Expect(commentWrapCacheKey(7, "body", 400.0, 18.0) !=
        commentWrapCacheKey(7, "body", 400.0, 20.0), true)
    // 宽度跨桶 → 不同 key（缩放/换窗口宽度会重新折行）
    @Expect(commentWrapCacheKey(7, "body", 400.0, 18.0) !=
        commentWrapCacheKey(7, "body", 424.0, 18.0), true)
}

@Test
func serverDownloadsWaitsForClientReady(): Unit {
    let state = AppState(persist: false)
    state.loggedIn.value = true
    // 客户端未就绪：ensure 只排队，不写「站点未连接」，也不进 loading
    state.ensureServerDownloadsLoaded()
    @Expect(state.serverDownloadsError.value, "")
    @Expect(state.serverDownloadsLoading.value, false)
    // 直接点「刷新」时仍然立刻给出明确错误（用户主动操作要有反馈）
    state.loadServerDownloads()
    @Expect(state.serverDownloadsError.value, "站点未连接，请检查网络后重试")
}

@Test
func offlineErrorRecoveryRules(): Unit {
    // 只有"连不上站点"类错误才该被自动清掉重试
    @Expect(isTransientOfflineError("站点未连接，请检查网络后重试"), true)
    // 业务错误 / 空串 / 超时错误都别乱动（超时可能是站点真慢，交给用户重试）
    @Expect(isTransientOfflineError("加载评论失败：服务器错误（500）"), false)
    @Expect(isTransientOfflineError("加载评论超时（15 秒无响应）"), false)
    @Expect(isTransientOfflineError(""), false)
    @Expect(isTransientOfflineError("没有找到匹配的书"), false)

    // 没有客户端时 recover 什么都不做（不能把错误清空后又不拉数据，页面会空着）
    let state = AppState(persist: false)
    state.error.value = "站点未连接，请检查网络后重试"
    state.favoritesError.value = "站点未连接，请检查网络后重试"
    state.recoverFromOfflineErrors()
    @Expect(state.error.value, "站点未连接，请检查网络后重试")
    @Expect(state.favoritesError.value, "站点未连接，请检查网络后重试")
}

@Test
func siteAndAccountSwitchesClearScopedState(): Unit {
    // ---- 换站：站点维度的派生列表/星标/网站下载记录都要清 ----
    let siteState = AppState(persist: false)
    siteState.favorites.value.add(BookCell(1, "h1", "旧站的书", "作者", "", ""))
    // visibleFavorites() 读的是 favoritesSorted：用 rebuildFavoritesForTest() 走真实重算路径
    siteState.rebuildFavoritesForTest()
    siteState.favoritesTotal.value = 99
    siteState.markFavoriteForTest(1)
    siteState.serverDownloads.value.add(BookCell(2, "h2", "旧站下载记录", "作者", "", ""))
    siteState.enterFavoritesSelectMode()
    siteState.toggleFavoriteSelected(1)
    @Expect(siteState.isFavoriteSelected(1), true)
    siteState.reloadContentForSiteChange()
    @Expect(siteState.favorites.value.isEmpty(), true)
    @Expect(siteState.visibleFavorites().isEmpty(), true)
    @Expect(siteState.favoritesTotal.value, 0)
    @Expect(siteState.isFavoriteBook(1), false)
    @Expect(siteState.serverDownloads.value.isEmpty(), true)
    @Expect(siteState.favoritesSelectMode.value, false)

    // ---- 换账号/登出：详情收藏态 + 收藏多选要清 ----
    let accState = AppState(persist: false)
    accState.detailId.value = 42
    accState.detailSaved.value = true
    accState.enterFavoritesSelectMode()
    accState.toggleFavoriteSelected(7)
    accState.clearAccountScopedData()
    @Expect(accState.detailSaved.value, false)
    @Expect(accState.favoritesSelectMode.value, false)
    @Expect(accState.isFavoriteSelected(7), false)
    @Expect(accState.loggedIn.value, false)
}

@Test
func coverTextureEvictionPolicy(): Unit {
    // 闲置判定：最后使用帧早于 cutoff 才淘汰
    @Expect(shouldEvictCoverTexture(0, 100), true)
    @Expect(shouldEvictCoverTexture(99, 100), true)
    @Expect(shouldEvictCoverTexture(100, 100), false)
    @Expect(shouldEvictCoverTexture(101, 100), false)
    // cutoff = now - idleFrames
    @Expect(coverTextureEvictionCutoff(1000), 400)
    @Expect(coverTextureEvictionCutoff(1000, idleFrames: 100), 900)
    @Expect(coverTextureEvictionCutoff(50, idleFrames: 600), -550)
    // 默认上限是个合理的正数（160 张 ≈ 50~80MB）
    @Expect(COVER_TEXTURE_CAP > 0, true)
    @Expect(COVER_TEXTURE_IDLE_FRAMES > 0, true)
}

@Test
func decodedImageAndQueueCaps(): Unit {
    // 上限判定：等于上限不算超（避免刚好 32 张就白丢一张）
    @Expect(decodedImagesOverCap(0), false)
    @Expect(decodedImagesOverCap(DECODED_IMAGE_CAP), false)
    @Expect(decodedImagesOverCap(DECODED_IMAGE_CAP + 1), true)
    @Expect(decodedImagesOverCap(5, cap: 4), true)
    // 常量本身要合理（正数、队列比并发大）
    @Expect(DECODED_IMAGE_CAP > 0, true)
    @Expect(IMAGE_QUEUE_CAP > IMAGE_FETCH_LIMIT, true)
}

@Test
func textCacheCaps(): Unit {
    // 简介折行缓存：等于上限不超
    @Expect(descriptionCacheOverCap(0), false)
    @Expect(descriptionCacheOverCap(WRAPPED_DESCRIPTION_CAP), false)
    @Expect(descriptionCacheOverCap(WRAPPED_DESCRIPTION_CAP + 1), true)
    @Expect(descriptionCacheOverCap(10, cap: 9), true)
    // 文本测量队列：同上
    @Expect(pendingTextMeasureOverCap(0), false)
    @Expect(pendingTextMeasureOverCap(PENDING_TEXT_MEASURE_CAP), false)
    @Expect(pendingTextMeasureOverCap(PENDING_TEXT_MEASURE_CAP + 1), true)
    @Expect(pendingTextMeasureOverCap(3, cap: 2), true)
    // 常量要合理（正数、别小到一屏就溢出）
    @Expect(WRAPPED_DESCRIPTION_CAP >= 128, true)
    @Expect(PENDING_TEXT_MEASURE_CAP >= 128, true)
}



@Test
func coverCacheStatsAsyncNotPerFrame(): Unit {
    // 统计缓存：没统计过时读数 0、摘要显示"尚未统计"（不能显示假的 0 张）
    let state = AppState(persist: false)
    @Expect(state.coverCacheCount(), 0)
    @Expect(state.coverCacheBytes(), 0)
    @Expect(state.coverCacheSummaryLabel(), "尚未统计")
    // 触发一次统计（没有 store 时直接判定 known，不 spawn 线程）
    state.ensureCoverCacheStats()
    state.ensureCoverCacheStats()
    @Expect(state.coverCacheCount(), 0)
    // 清理缓存后统计要失效（下次进页面重新扫）
    state.clearCoverCache()
    @Expect(state.coverCacheSummaryLabel(), "尚未统计")
}

@Test
func downloadTaskMapLifecycle(): Unit {
    // downloadTasks 只增不减会让每个 DownloadTask（含 HttpPool + 回调闭包）常驻；
    // 这里用公开路径检查"结束后会被摘掉"
    let state = AppState(persist: false)
    // 没有客户端时 startDownload 直接失败，不会建任务对象 —— 正好验证不泄漏
    let taskId = state.startDownload(1, "h", "书", cover: "")
    state.stopDownload(taskId)
    @Expect(state.activeDownloadTaskCount(), 0)
    // 删除记录也不该留下任务
    state.removeDownloadItem(taskId)
    @Expect(state.activeDownloadTaskCount(), 0)
}

@Test
func downloadListTrimsToCap(): Unit {
    // 10 条已结束 + 2 条进行中，上限 5 → 只保留 5 条，且 2 条进行中一定在
    let items = ArrayList<DownloadItem>()
    for (i in 0..10) {
        let done = DownloadItem("done-${i}", "旧书 ${i}", bookId: Int64(i), hash: "h")
        done.status = DL_COMPLETED
        items.add(done)
    }
    let running = DownloadItem("run-1", "在下", bookId: 99, hash: "h")
    running.status = DL_RUNNING
    items.add(running)
    let pending = DownloadItem("run-2", "排队", bookId: 100, hash: "h")
    pending.status = DL_PENDING
    items.add(pending)
    let kept = trimDownloadItems(items, cap: 5)
    @Expect(kept.size, 5)
    var active = 0
    for (item in kept) {
        if (item.active()) {
            active += 1
        }
    }
    @Expect(active, 2)
    // 保留的是"最新的已结束记录"（旧的最先被丢）
    @Expect(kept[kept.size - 1].taskId, "run-2")
    @Expect(kept[kept.size - 2].taskId, "run-1")
    // 不超过上限时原样返回
    let small = ArrayList<DownloadItem>()
    small.add(DownloadItem("a", "A"))
    @Expect(trimDownloadItems(small).size, 1)
    // 进行中比上限还多时：全部保留（宁可超一点，也不能丢掉正在下的任务）
    let manyActive = ArrayList<DownloadItem>()
    for (i in 0..8) {
        let t = DownloadItem("a-${i}", "在下的书")
        t.status = DL_RUNNING
        manyActive.add(t)
    }
    @Expect(trimDownloadItems(manyActive, cap: 5).size, 8)
}

@Test
func closedErrorIsNotDeveloperJargon(): Unit {
    // 换站/登出会关掉旧客户端，在途请求会拿到 Closed 错误 —— 文案不能是给开发者看的
    let text = friendlyErrorMessage(ZlibError.closed())
    @Expect(text.contains("客户端"), false)
    @Expect(text.contains("Zlib"), false)
    @Expect(text, "连接已重置，请重试一次")
    // 其它错误文案保持不变（避免顺手改坏）
    @Expect(friendlyErrorMessage(ZlibError.notLoggedIn("/x")), "需要登录后才能访问")
}

@Test
func downloadRowErrorStaysOneLine(): Unit {
    // 引擎会给出这种长消息：行里要变成一行短提示（完整内容在下载日志里）
    let raw = "下载失败: HTTP 522（不可重试）：<!DOCTYPE html><html><head><title>522</title></head>"
    let shown = shortDownloadError(raw)
    @Expect(shown.contains("DOCTYPE"), false)
    @Expect(shown.contains("下载失败:"), false)
    @Expect(shown.size <= 42, true)
    // 取下载链接失败（换站/登出把旧客户端关了）时，行里不该出现开发者术语
    let closedText = friendlyErrorMessage(ZlibError.closed())
    @Expect(closedText.contains("Zlib"), false)
}

@Test
func settingsSectionIconsExist(): Unit {
    // 图标名写错时 `drawGlyph` 会静默不画，界面上只剩一个空色块（"关于/诊断" 的
    // "info"、"快捷键" 的 "keyboard" 都踩过）。这里把应用用到的图标名钉住。
    let names = [
        "moon", "about", "list", "maximize", "folder", "download", "grid", "trash",
        "warn", "bolt", "cloud", "globe", "link", "refresh", "check", "close",
        "star", "star-o", "star_fill", "search", "person_fill", "doc", "folder-open",
        "list_book", "list_book_fill", "history", "settings", "home", "home_fill",
        "chevron_down_fill", "chevron_left", "chevron_right", "arrow_left", "play",
        "pause", "stop", "edit", "eye", "file", "tag", "undo", "plus", "power",
    ]
    for (name in names) {
        @Expect(hasGlyph(name), true)
    }
}

@Test
func cjkLineBreakRules(): Unit {
    // 行首禁则标点识别（Rune 没有字符串构造，用单字符取首个 rune）
    let comma = "，".toRuneArray()[0]
    let period = "。".toRuneArray()[0]
    let closeParen = "）".toRuneArray()[0]
    let han = "字".toRuneArray()[0]
    let ascii = "a".toRuneArray()[0]
    let openParen = "（".toRuneArray()[0]
    let bookQuote = "《".toRuneArray()[0]
    @Expect(isNoLineStartRune(comma), true)
    @Expect(isNoLineStartRune(period), true)
    @Expect(isNoLineStartRune(closeParen), true)
    @Expect(isNoLineStartRune(han), false)
    @Expect(isNoLineStartRune(ascii), false)
    // 行尾禁则（开括号）
    @Expect(isNoLineEndRune(openParen), true)
    @Expect(isNoLineEndRune(bookQuote), true)
    @Expect(isNoLineEndRune(han), false)

    // 断点后是逗号 → 往前挪一格，让逗号留在上一行
    let runes: Array<Rune> = "下载目录，不会被删除".toRuneArray()
    // 若"刚好塞得下"到 index 5（下一个字符是"录"），不该动
    @Expect(cjkAdjustedBreak(runes, 0, 5), 5)
    // 下一个字符是"、"或"，" → 收缩
    let text2: Array<Rune> = "目录，不会".toRuneArray()
    @Expect(cjkAdjustedBreak(text2, 0, 2), 1)   // runes[2] == "，"
    // 行尾是开括号 → 也收缩（开括号带到下一行）
    let text3: Array<Rune> = "他说（其实）".toRuneArray()
    @Expect(cjkAdjustedBreak(text3, 0, 3), 2)   // runes[2] == "（"
    // 不会收缩到 start 之前（必须能向前推进）
    let text4: Array<Rune> = "，，，，".toRuneArray()
    @Expect(cjkAdjustedBreak(text4, 0, 1), 1)
}

@Test
func downloadEtaTextCases(): Unit {
    // 未知（没有总大小 / 没有速度）→ 空串，调用方就不显示这一段
    @Expect(downloadEtaText(0, 100), "")
    @Expect(downloadEtaText(100, 0), "")
    @Expect(downloadEtaText(-1, 100), "")
    // 快到了
    @Expect(downloadEtaText(100, 51200), "剩余不到 5 秒")
    // 秒级
    @Expect(downloadEtaText(512000, 102400), "剩余 5 秒")
    @Expect(downloadEtaText(59 * 1024, 1024), "剩余 59 秒")
    // 分钟级（向上取整）
    @Expect(downloadEtaText(60 * 1024, 1024), "剩余 1 分")
    @Expect(downloadEtaText(90 * 1024, 1024), "剩余 2 分")
    @Expect(downloadEtaText(59 * 60 * 1024, 1024), "剩余 59 分")
    // 小时级
    @Expect(downloadEtaText(60 * 60 * 1024, 1024), "剩余 1 小时")
    @Expect(downloadEtaText(3 * 3600 * 1024, 1024), "剩余 3 小时")
}

@Test
func downloadRowShowsEtaWhileRunning(): Unit {
    let item = DownloadItem("1-1", "书", bookId: 1, hash: "h")
    item.status = DL_RUNNING
    item.totalBytes = 2 * 1024 * 1024
    item.downloadedBytes = 1024 * 1024
    item.speedText = "512 KB/s"
    item.speedBytes = 512 * 1024
    // 1MB 剩余 / 512KB/s ≈ 2 秒
    @Expect(item.progressText().contains("剩余"), true)
    @Expect(item.progressText().contains("512 KB/s"), true)
    // 已结束的记录不显示速度和剩余时间
    item.status = DL_COMPLETED
    item.speedText = ""
    item.speedBytes = 0
    @Expect(item.progressText().contains("剩余"), false)
}

@Test
func downloadRowNeverOverlapsTitle(): Unit {
    // 宽行：进度文字靠右，不会压到标题/状态
    let wide = downloadRowProgressX(0.0, 200.0, 50.0, 800.0, 240.0)
    @Expect(wide, 560.0)
    // 窄行：放不下 → -1（调用方不画），而不是画到标题左边
    let narrow = downloadRowProgressX(0.0, 60.0, 50.0, 185.0, 250.0)
    @Expect(narrow, -1.0)
    // 刚好放得下
    let ok = downloadRowProgressX(0.0, 60.0, 50.0, 300.0, 100.0)
    @Expect(ok, 200.0)
    // 空进度文字
    @Expect(downloadRowProgressX(0.0, 10.0, 10.0, 100.0, 0.0), -1.0)
}

@Test
func downloadPercentTextCases(): Unit {
    let item = DownloadItem("1-1", "书", bookId: 1, hash: "h")
    @Expect(item.percentText(), "")            // 总量未知
    item.totalBytes = 1000
    item.downloadedBytes = 450
    @Expect(item.percentText(), "45%")
    item.downloadedBytes = 0
    @Expect(item.percentText(), "0%")
}

@Test
func booklistMetaDegradesGracefully(): Unit {
    let cell = BooklistCell(1, "书单", "作者", "描述",
        214, 34847, 0, ArrayList<String>())
    let variants = booklistMetaVariants(cell)
    @Expect(variants.size, 3)
    @Expect(variants[0], "214 本 · 浏览 34847 · 收藏 0")
    @Expect(variants[1], "214 本 · 浏览 34847")
    @Expect(variants[2], "214 本")
    // 逐级变短（宽度单调不增）
    @Expect(variants[0].size > variants[1].size, true)
    @Expect(variants[1].size > variants[2].size, true)
}





@Test
func downloadWindowRangeClampsOverscroll(): Unit {
    let pitch: Float32 = 120.0
    let viewport: Float32 = 900.0
    // 正常位置：第一行会被前一行占位吃掉 1 行（预留上一行）
    let normal = downloadWindowRange(240.0, pitch, viewport, 63)
    @Expect(normal[0], Int64(1))
    @Expect(normal[1] > normal[0], true)
    // 滚过头（用户滚到底还继续滚滚轮）→ 夹到真实最大滚动位置：
    // 63 行 * 120 = 7560 内容高、视口 900 → maxScroll=6660 → first=54，能看到尾部
    let over = downloadWindowRange(99999.0, pitch, viewport, 63)
    @Expect(over[0], Int64(54))
    @Expect(over[1], Int64(63))
    // 行数很少（内容比视口还矮）时滚过头：只能停在 0，全部行都要建
    let fewRows = downloadWindowRange(99999.0, pitch, viewport, 3)
    @Expect(fewRows[0], Int64(0))
    @Expect(fewRows[1], Int64(3))
    // 列表从很多条清到 10 条、滚动量还停在旧位置：不能只建最后一行
    let shrunk = downloadWindowRange(5000.0, pitch, viewport, 10)
    @Expect(shrunk[0], Int64(1))
    @Expect(shrunk[1], Int64(10))
    // 空列表：返回空区间，不能炸
    let empty = downloadWindowRange(500.0, pitch, viewport, 0)
    @Expect(empty[0], Int64(0))
    @Expect(empty[1], Int64(0))
    // 负滚动（顶部回弹）夹到 0
    let negative = downloadWindowRange(-300.0, pitch, viewport, 10)
    @Expect(negative[0], Int64(0))
}

@Test
func commentAuthorWidthLimitLeavesRoomForMeta(): Unit {
    // 正常卡片：右侧 400、起点 40、日期 60、赞 40 → 400-40-(10+60+10+40) = 240
    @Expect(commentAuthorWidthLimit(400.0, 40.0, 60.0, 40.0), 240.0)
    // 没有赞：少预留 50
    @Expect(commentAuthorWidthLimit(400.0, 40.0, 60.0, 0.0), 290.0)
    // 极窄：至少保留 48px，不能变成负数（负数会让 fittedText 直接返回空）
    @Expect(commentAuthorWidthLimit(120.0, 40.0, 60.0, 40.0), 48.0)
}

@Test
func displaySafeTextStripsSupplementaryPlane(): Unit {
    // 普通中文/ASCII/全角标点（BMP 内）原样保留
    @Expect(displaySafeText("普通中文 abc"), "普通中文 abc")
    @Expect(displaySafeText("《三体》· 全三册"), "《三体》· 全三册")
    @Expect(displaySafeText(""), "")
    // emoji 在补充平面（UTF-8 4 字节），字体没有字形 → 必须去掉，否则画成豆腐块
    @Expect(displaySafeText("🌱书单🍀"), "书单")
    @Expect(displaySafeText("🔥热门🔥"), "热门")
}

@Test
func cardTextIsNeverBudgetedWhileScrolling(): Unit {
    // 回归：用户要求"滚动时书名不能消失"，所以滚动帧里卡片文字必须全部放行，
    // 不能被首绘预算（默认 2 张/帧）挡掉。
    let state = AppState()
    state.homeScroll.value = 120.0
    state.beginFrameTextBudget()
    @Expect(state.isFastScrolling(), true)
    var i: Int64 = 0
    while (i < 64) {
        @Expect(state.grantCardText("scroll-test|${i}"), true)
        i += 1
    }
    // 停下（滚动位置不变 → 位移 0）：没画过的新卡片重新受预算限制，
    // 避免首屏/换页时一帧首绘几十段文字造成半秒卡顿。
    state.beginFrameTextBudget()
    @Expect(state.isFastScrolling(), false)
    var allowed: Int64 = 0
    var j: Int64 = 0
    while (j < 10) {
        if (state.grantCardText("still-test|${j}")) {
            allowed += 1
        }
        j += 1
    }
    @Expect(allowed <= 3, true)
}

@Test
func downloadsSourceSwitchResetsScroll(): Unit {
    // 下载页「本地下载 / 网站下载」分段：切换后滚动位置回顶部，
    // 避免两个列表的滚动量互相干扰（网站列表可能比本地短很多）。
    let state = AppState()
    state.downloadsScroll.value = 640.0
    state.setDownloadsSource(1)
    @Expect(state.downloadsSource.value, Int64(1))
    @Expect(state.downloadsScroll.value, Float32(0.0))
    // 再点同一个分段不重复重置（避免本来就在顶部也写一遍 State）
    state.downloadsScroll.value = 120.0
    state.setDownloadsSource(1)
    @Expect(state.downloadsScroll.value, Float32(120.0))
    state.setDownloadsSource(0)
    @Expect(state.downloadsSource.value, Int64(0))
}

@Test
func descOffsetFollowsWheelDirection(): Unit {
    // chui 滚轮：向下滚 wheelY 为负，简介偏移应该增加（内容向上走）。
    // 用户实测"简介滚动反了"：之前是 offset + wheelY，方向正好相反。
    @Expect(descOffsetAfterWheel(0.0, -1.0, 1000.0), 48.0)
    @Expect(descOffsetAfterWheel(0.0, 1.0, 1000.0), 0.0)
    @Expect(descOffsetAfterWheel(100.0, -1.0, 1000.0), 148.0)
    @Expect(descOffsetAfterWheel(100.0, 1.0, 1000.0), 52.0)
    // 夹到 [0, limit]
    @Expect(descOffsetAfterWheel(990.0, -1.0, 1000.0), 1000.0)
    @Expect(descOffsetAfterWheel(10.0, 1.0, 1000.0), 0.0)
}

@Test
func settingsTabSwitchResetsScroll(): Unit {
    let state = AppState(persist: false)
    state.settingsTab.value = 0
    state.settingsScroll.value = 320.0
    state.selectSettingsTab(1)
    @Expect(state.settingsTab.value, 1)
    // 三个分页高度不同：沿用旧滚动量会把新分页顶部切掉（用户截图为证）
    @Expect(state.settingsScroll.value, 0.0)
    // 点同一个分页不动滚动位置
    state.settingsScroll.value = 120.0
    state.selectSettingsTab(1)
    @Expect(state.settingsScroll.value, 120.0)
}

@Test
func dialogClickGuardConsumesOnlyPanelArea(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let guard = DialogClickGuard()
    guard.layout(ctx, Rect(100.0, 100.0, 300.0, 200.0))
    // 面板内（标题/说明/内边距）的空白点击：吞掉，不能传给遮罩关闭弹窗
    @Expect(guard.handle(ctx, UiEvent.MouseDown(MouseButton.Left, 250.0, 200.0)), true)
    @Expect(guard.handle(ctx, UiEvent.MouseUp(MouseButton.Left, 250.0, 200.0)), true)
    // 面板外：放行，遮罩仍能点空白关闭
    @Expect(guard.handle(ctx, UiEvent.MouseDown(MouseButton.Left, 50.0, 50.0)), false)
    @Expect(guard.handle(ctx, UiEvent.MouseUp(MouseButton.Left, 50.0, 50.0)), false)
}

@Test
func folderPickerListsNavigatesAndConfirms(): Unit {    let root = Path("target").join("test-folder-picker").toString()
    Directory.create(Path(root).join("A"), recursive: true)
    Directory.create(Path(root).join("B"), recursive: true)
    let state = AppState(persist: false)
    state.downloadDir.value = root
    state.openFolderPicker()
    @Expect(state.folderPickerOpen.value, true)
    @Expect(state.folderPickerPath.value, root)
    @Expect(state.folderPickerDirs.value.size >= 2, true)
    // 进入 A，再回上一级
    let a = Path(root).join("A").toString()
    state.folderPickerGo(a)
    @Expect(state.folderPickerPath.value, a)
    state.folderPickerParent()
    @Expect(state.folderPickerPath.value, root)
    // 确认当前目录：关闭选择器并写进下载目录
    state.confirmFolderPicker()
    @Expect(state.folderPickerOpen.value, false)
    @Expect(state.downloadDir.value, root)
    // Esc 也能关
    state.folderPickerOpen.value = true
    @Expect(state.handleEscapeShortcut(), true)
    @Expect(state.folderPickerOpen.value, false)
    remove(Path(root), recursive: true)
}

@Test
func textFieldBlurFiresOnceOnFocusLoss(): Unit {
    let ctx = UiContext(Renderer.headless(), Theme.light())
    let hits = ArrayList<Int64>()
    let field = SelineTextField("seed.example", {_ => ()},
        onBlur: Some({=> hits.add(1)}), focusId: "test-seed-blur")
    field.layout(ctx, Rect(0.0, 0.0, 200.0, 38.0))
    ctx.focus("test-seed-blur")
    field.draw(ctx)
    @Expect(hits.size, 0)
    // 焦点被清掉：下一次 draw 触发一次 onBlur
    ctx.clearFocus()
    field.draw(ctx)
    @Expect(hits.size, 1)
    // 不会重复弹 toast
    field.draw(ctx)
    @Expect(hits.size, 1)
}

@Test
func railWheelForwardsToActivePage(): Unit {
    let state = AppState(persist: false)
    state.tab.value = 2
    state.booklistsScroll.value = 0.0
    state.nudgeActivePageScroll(110.0)
    @Expect(state.booklistsScroll.value, 110.0)
    // 到顶不会变成负数
    state.nudgeActivePageScroll(-500.0)
    @Expect(state.booklistsScroll.value, 0.0)
}

@Test
func contextMenuWheelOffsetClampsAtBothEnds(): Unit {
    // 内容 510、可见 300 → 最多滚 210；一格 51
    @Expect(contextMenuWheelOffset(0.0, -1.0, 510.0, 300.0), 51.0)
    @Expect(contextMenuWheelOffset(0.0, -99.0, 510.0, 300.0), 210.0)
    @Expect(contextMenuWheelOffset(100.0, 1.0, 510.0, 300.0), 49.0)
    @Expect(contextMenuWheelOffset(0.0, 1.0, 510.0, 300.0), 0.0)
    // 内容不够高：怎么滚都是 0
    @Expect(contextMenuWheelOffset(0.0, -1.0, 200.0, 300.0), 0.0)
}

@Test
func downloadMenuHasOnlyDownloadFormats(): Unit {
    // 网页打开/复制链接已从下载菜单移除：格式一多会把下面两项顶到窗口外
    let state = AppState(persist: false)
    let labels = ArrayList<String>()
    for (item in state.downloadMenuItems()) {
        labels.add(item.label)
    }
    @Expect(labels.contains("在网页打开"), false)
    @Expect(labels.contains("复制链接"), false)
}


@Test
func systemProxyParsersCoverAllDesktopPlatforms(): Unit {
    let win = "    ProxyEnable    REG_DWORD    0x1\n" +
        "    ProxyServer    REG_SZ    127.0.0.1:7897\n"
    @Expect(parseSystemProxyRegistry(win).https, "http://127.0.0.1:7897")
    let mac = "<dictionary> {\n" +
        "  HTTPEnable : 1\n  HTTPProxy : 127.0.0.1\n  HTTPPort : 7890\n" +
        "  HTTPSEnable : 1\n  HTTPSProxy : 127.0.0.1\n  HTTPSPort : 7891\n}\n"
    @Expect(parseScutilProxy(mac).http, "http://127.0.0.1:7890")
    @Expect(parseScutilProxy(mac).https, "http://127.0.0.1:7891")
    let gnome = parseGnomeProxy("'manual'", "127.0.0.1", "8080", "", "", true)
    @Expect(gnome.http, "http://127.0.0.1:8080")
    @Expect(gnome.https, "http://127.0.0.1:8080")
}
@Test
func systemCaStoreIsReadable(): Unit {
    // 默认 TLS 应能从操作系统证书库读到根证书；读不到会退回 stdx 默认 CA。
    @Expect(systemTrustCaCount() > 50, true)
}
