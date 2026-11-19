/*
 * 搜索筛选（排序 / 语言 / 格式）的取值表与下标换算。
 *
 * 纯逻辑：value ↔ 分段控件下标互转（可单测）；UI 只负责摆控件。
 * 取值依据 `zlibraryAPI4CJ` 的 `SearchApi` 文档：
 * - `languages[]` 用英文语言名（chinese / english / german / french …）；
 * - `extensions[]` 用扩展名（epub / pdf / mobi / azw3 …）；
 * - `order` 原样透传，社区已知 `year`（按出版年）与 `popular`（按热度）。
 *
 * 空串统一表示"不过滤/默认"，所以每张表第 0 项都是空串。
 */
package seline_read

import std.convert.*

/**
 * 排序取值：空串 = 服务端默认排序。
 *
 * `year` 是**按出版年份**排序（不是"最近上传"——最近上传是另一个接口 `/book/recently`，
 * 不可分页、也不能和搜索条件组合，所以这里不放它）。
 */
let SEARCH_ORDER_VALUES: Array<String> = ["", "year", "popular"]

/** 语言过滤取值：空串 = 全部语言。 */
let SEARCH_LANGUAGE_VALUES: Array<String> = ["", "chinese", "english", "german", "french"]

/** 格式过滤取值：空串 = 全部格式。 */
let SEARCH_EXTENSION_VALUES: Array<String> = ["", "epub", "pdf", "mobi", "azw3"]

/** 在取值表里找 `value` 的下标；找不到回退 0（不过滤），保证控件永远有选中项。 */
func searchFilterIndex(values: Array<String>, value: String): Int64 {
    var index: Int64 = 0
    for (item in values) {
        if (item == value) {
            return index
        }
        index += 1
    }
    0
}

/** 取下标对应的值；越界回退空串（防御手改配置/越界点击）。 */
func searchFilterValue(values: Array<String>, index: Int64): String {
    if (index < 0 || index >= Int64(values.size)) {
        return ""
    }
    values[index]
}
/** 年份筛选的合法区间（超出就当没填，避免把 0 或 99999 当筛选条件发给服务端）。 */
let SEARCH_YEAR_MIN: Int64 = 1000
let SEARCH_YEAR_MAX: Int64 = 2200

/**
 * 把用户输入的年份文本解析成筛选值：空串/非法/越界都返回 `None`（= 不过滤）。
 *
 * 用 `Int64.parse` 会抛异常，所以这里只接受纯数字串，并且长度限制为 4 位。
 */
func parseSearchYear(text: String): Option<Int64> {
    let value = text.trimAscii()
    if (value.isEmpty() || value.size != 4) {
        return None
    }
    for (ch in value.toRuneArray()) {
        if (ch < Rune(0x30) || ch > Rune(0x39)) {
            return None
        }
    }
    let year = Int64.parse(value)
    if (year < SEARCH_YEAR_MIN || year > SEARCH_YEAR_MAX) {
        return None
    }
    Some(year)
}

/**
 * 归一化年份区间：两端都填了就保证 `from <= to`（填反了自动交换）。
 *
 * 返回 `(from, to)`，0 表示该端不过滤。
 */
func normalizeSearchYears(fromText: String, toText: String): (Int64, Int64) {
    let from = match (parseSearchYear(fromText)) {
        case Some(value) => value
        case None => 0
    }
    let to = match (parseSearchYear(toText)) {
        case Some(value) => value
        case None => 0
    }
    if (from > 0 && to > 0 && from > to) {
        return (to, from)
    }
    (from, to)
}
