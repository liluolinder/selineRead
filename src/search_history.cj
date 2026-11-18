/*
 * 搜索历史 / 最近搜索（纯逻辑层）。
 *
 * 为什么单独一个文件：去重、截断、删除这些都是纯函数，可以直接单测，不用起窗口、
 * 不碰网络；`AppState` 只负责把它们接到 `State` 和磁盘上。
 */
package seline_read

import std.collection.ArrayList

/** 搜索历史最多保留的条数。 */
let SEARCH_HISTORY_CAP: Int64 = 10

/** 列表里是否已有某个关键词（避免依赖集合 API 细节）。 */
func hasSearchKeyword(history: ArrayList<String>, keyword: String): Bool {
    for (item in history) {
        if (item == keyword) {
            return true
        }
    }
    false
}

/**
 * 记一次关键词：去重、最近的在最前、超过 `cap` 截断。
 *
 * 传空关键词时只做"截断拷贝"，调用方不用先判空（输入框里可能只有空格）。
 */
func pushSearchHistory(history: ArrayList<String>, keyword: String,
    cap!: Int64 = SEARCH_HISTORY_CAP): ArrayList<String> {
    let limit = if (cap < 1) {
        1
    } else {
        cap
    }
    let text = keyword.trimAscii()
    let result = ArrayList<String>()
    if (!text.isEmpty()) {
        result.add(text)
    }
    for (item in history) {
        if (result.size >= limit) {
            break
        }
        let value = item.trimAscii()
        if (!value.isEmpty() && !hasSearchKeyword(result, value)) {
            result.add(value)
        }
    }
    result
}

/** 删除一条关键词（返回新列表；值语义，不改参数）。 */
func removeSearchHistory(history: ArrayList<String>, keyword: String): ArrayList<String> {
    let text = keyword.trimAscii()
    let result = ArrayList<String>()
    for (item in history) {
        if (item != text) {
            result.add(item)
        }
    }
    result
}