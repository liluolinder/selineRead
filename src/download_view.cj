/*
 * 下载页的排序 / 筛选（纯逻辑，可单测）。
 *
 * 下载记录是可变对象（下载线程原地更新进度），列表 UI 每帧都要重排；
 * 这里只生成"按当前排序/筛选排好的快照"，不改动原列表。
 *
 * 条数上限是 `DOWNLOAD_HISTORY_CAP`（200），所以用插入排序就够 —— 不引入
 * 排序器/比较器对象，逻辑一眼能看懂，也方便单测。
 */
package seline_read

import std.collection.ArrayList

/** 排序模式（下标即 `downloadSort` 的取值）。 */
let DOWNLOAD_SORT_LABELS: Array<String> = ["最近添加", "按状态", "按名称"]

/** 筛选模式标签：0 = 全部 / 1 = 进行中 / 2 = 已结束。 */
let DOWNLOAD_FILTER_LABELS: Array<String> = ["全部", "进行中", "已结束"]

/** 状态排序权重：进行中的排最前，然后已完成 / 失败 / 已停止。 */
func downloadStatusRank(item: DownloadItem): Int64 {
    if (item.status == DL_RUNNING || item.status == DL_PENDING) {
        return 0
    }
    if (item.status == DL_COMPLETED) {
        return 1
    }
    if (item.status == DL_FAILED) {
        return 2
    }
    3
}

/** 当前筛选是否接受这条记录。 */
func downloadFilterAccepts(item: DownloadItem, filterIndex: Int64): Bool {
    if (filterIndex == 1) {
        return item.active()
    }
    if (filterIndex == 2) {
        return !item.active()
    }
    true
}

/**
 * 按排序 + 筛选生成展示列表。
 *
 * "最近添加"直接倒序遍历（原列表是插入顺序：旧 → 新），无需比较；
 * 其它模式用插入排序，同权重保持原顺序（稳定）。
 */
func downloadViewItems(items: ArrayList<DownloadItem>, sortIndex: Int64,
    filterIndex: Int64): ArrayList<DownloadItem> {
    let result = ArrayList<DownloadItem>()
    if (sortIndex == 0) {
        var index = items.size - 1
        while (index >= 0) {
            let item = items[index]
            if (downloadFilterAccepts(item, filterIndex)) {
                result.add(item)
            }
            index -= 1
        }
        return result
    }
    for (item in items) {
        if (!downloadFilterAccepts(item, filterIndex)) {
            continue
        }
        var position = result.size
        while (position > 0 && downloadViewComesBefore(item, result[position - 1], sortIndex)) {
            position -= 1
        }
        result.add(item, at: position)
    }
    result
}

/** `left` 是否应排在 `right` 前面（仅「按状态」「按名称」两种模式用）。 */
func downloadViewComesBefore(left: DownloadItem, right: DownloadItem, sortIndex: Int64): Bool {
    if (sortIndex == 1) {
        return downloadStatusRank(left) < downloadStatusRank(right)
    }
    if (sortIndex == 2) {
        return left.title < right.title
    }
    false
}