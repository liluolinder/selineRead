/*
 * 收藏页排序（纯逻辑，可单测）。
 *
 * 收藏接口按"最近收藏在前"返回；用户想按书名/作者浏览时本地排序即可（不需要额外请求）。
 * 排序结果缓存到 State（见 AppState.rebuildFavoritesSorted）：列表可能有几百条，
 * 每帧重排会很浪费。
 */
package seline_read

import std.collection.ArrayList
import std.sort.sort

/** 排序模式（下标即 `favoritesSort` 的取值）。 */
let FAVORITES_SORT_LABELS: Array<String> = ["最近收藏", "按书名", "按作者"]

/**
 * 一条收藏是否命中本地筛选（书名 / 作者，忽略大小写）。
 *
 * 空筛选 = 全都要。收藏是本地已有的数据，筛选不必再发请求。
 */
func favoriteMatchesFilter(cell: BookCell, filter: String): Bool {
    let needle = filter.trimAscii().toAsciiLower()
    if (needle.isEmpty()) {
        return true
    }
    cell.title.toAsciiLower().contains(needle) || cell.author.toAsciiLower().contains(needle)
}

/**
 * 按模式生成排好序的新列表（不改动入参）。
 *
 * - 0 最近收藏：保持接口顺序（服务端就是最近在前）
 * - 1 按书名：忽略大小写
 * - 2 按作者：作者相同再按书名，避免同一作者的书顺序随机
 *
 * `filter` 非空时先按书名/作者过滤，再排序。
 */
func sortedFavorites(items: ArrayList<BookCell>, mode: Int64,
    filter!: String = ""): ArrayList<BookCell> {
    let copy = ArrayList<BookCell>()
    for (cell in items) {
        if (favoriteMatchesFilter(cell, filter)) {
            copy.add(cell)
        }
    }
    if (mode == 1) {
        sort(copy, key: {cell => cell.title.toAsciiLower()}, stable: true)
    } else if (mode == 2) {
        sort(copy, key: {cell => "${cell.author.toAsciiLower()}|${cell.title.toAsciiLower()}"},
            stable: true)
    }
    copy
}