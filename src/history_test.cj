/*
 * 搜索历史 / 下载历史的纯逻辑与序列化回归测试。
 *
 * 这些函数不碰窗口、不联网，所以直接单测；`AppState` 那一层只做接线。
 */
package seline_read

import std.collection.ArrayList
import std.fs.Path
import std.unittest.*
import std.unittest.testmacro.*

/* -------------------------------------------------- 搜索历史 */

@Test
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
    let state = AppState()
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
    let state = AppState()
    // 没有任何浮层/二级页/搜索态：Esc 不消费，避免"按了没反应还吃键"
    @Expect(state.handleEscapeShortcut(), false)
}

@Test
func escapeExitsSearchMode(): Unit {
    let state = AppState()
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
