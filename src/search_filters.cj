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

/** 排序取值：空串 = 服务端默认排序。 */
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