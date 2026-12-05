/*
 * 搜索页（一级页面）。
 *
 * 搜索请求由标题栏输入框的回车触发（AppState.submitSearch），结果放在
 * `results` 里；这个页面只负责把状态画出来。
 */
package seline_read

import chui.*
import seline_ui.*

/** 搜索结果（不再占用独立页签，显示在「热门」页签内）。 */
func searchPage(state: AppState): Unit {
    // 出错也放在滚动容器里：搜索页在任何状态下都能正常滚动。
    let failedOnEmpty = !state.error.value.isEmpty() && !state.loading.value
    VStack(spacing: vp(0.0)) {
        pageScrollView(scrollState: state.searchScroll) {
            VStack(spacing: vp(SELINE_SPACE_MD)) {
                // 筛选条常驻：加载中也能改条件；改完立刻用当前关键词重搜
                searchFilterBar(state)
                if (failedOnEmpty) {
                    VStack(spacing: vp(0.0)) {
                        errorStateCard("搜索失败", state.error.value,
                            retry: Some({=> state.submitSearch()}), busy: state.loading.value)
                    }.padding(0.0, 72.0, 0.0, 0.0)
                } else if (state.loading.value || state.forceSkeleton.value) {
                    bookSkeletonGrid(count: 12)
                } else {
                    bookGrid(state, state.results.value)
                    if (state.results.value.isEmpty()) {
                        // 有筛选时先提示"可能是筛掉了"，并给一键清除；否则才是关键词问题
                        if (state.hasActiveSearchFilters()) {
                            emptyBlock("tune", "没有符合筛选的书",
                                "当前筛选：${state.searchFilterSummary()}；清除后再试一次",
                                actionLabel: "清除筛选",
                                onAction: Some({=> state.clearSearchFilters()}),
                                actionGlyph: "close")
                        } else {
                            emptyBlock("search", "没有找到匹配的书",
                                "换个关键词，或检查站点状态")
                        }
                    } else if (state.searchHasMore.value || state.searchLoadingMore.value) {
                        // 滚到底自动取下一页（之前只加载第一页，往下滚没有内容）
                        LoadMoreNotice(trigger: {=>
                            if (state.searchHasMore.value && !state.searchLoadingMore.value &&
                                !state.loading.value) {
                                // 首屏没铺满窗口时的自动补页同样要提示
                                state.showToastNow("正在加载更多…", kind: ToastKind.Info)
                                state.loadMoreSearch()
                            }
                        })
                    }
                }
            }.padding(PAGE_PAD, SELINE_SPACE_MD, PAGE_PAD, 32.0)
        }
    }.fillWidth().fillHeight()
}

/**
 * 搜索结果上方的筛选条：排序 / 语言 / 格式。
 *
 * 平时只占一行摘要（"默认排序 · 全部语言 · 全部格式"），点「筛选」才展开三个
 * 分段控件 —— 结果页不要常年被三行控件占掉屏幕。改任何一项都会用当前关键词
 * 立即重搜（`setSearchXxx` 里调 `submitSearch`）。
 */
func searchFilterBar(state: AppState): Unit {
    let theme = selineTheme()
    VStack(spacing: vp(SELINE_SPACE_SM)) {
        HStack(spacing: vp(SELINE_SPACE_SM)) {
            SelineButton(if (state.searchFilterOpen.value) { "收起筛选" } else { "筛选" },
                {=> state.toggleSearchFilter()}, glyph: "tune",
                kind: SelineButtonKind.Ghost, compact: true)
            Label(state.searchFilterSummary()).fontSize(theme.fontCaption).muted()
            // 有筛选时给个出口：不必等到 0 结果才发现"自己被条件筛掉了"
            if (state.hasActiveSearchFilters()) {
                SelineButton("清除筛选", {=> state.clearSearchFilters()}, glyph: "close",
                    kind: SelineButtonKind.Ghost, compact: true)
            }
            Spacer()
            // 手机上筛选摘要可能很长，这一行再放计数会被挤出屏幕（截图发现）
            if (!state.results.value.isEmpty()) {
                if (isMobileLayout()) {
                    // 手机只显示总数（"共 1,234 条"），已加载数在网格里一目了然
                    if (state.searchTotal.value > 0) {
                        Label("共 ${formatCount(state.searchTotal.value)} 条")
                            .fontSize(theme.fontCaption).muted()
                    }
                } else {
                    Label(if (state.searchTotal.value > 0) {
                        "共 ${formatCount(state.searchTotal.value)} 条 · 已加载 ${state.results.value.size} 本"
                    } else {
                        "已加载 ${state.results.value.size} 本"
                    }).fontSize(theme.fontCaption).muted()
                }
            }
        }.hug().fillWidth()
        if (state.searchFilterOpen.value) {
            SelineSegmented(["默认排序", "按出版年", "最热门"], state.searchOrderIndex(),
                {index => state.setSearchOrder(index)}, stretch: true, minSegment: 64.0)
                .fillWidth()
            SelineSegmented(["全部语言", "中文", "英语", "德语", "法语"],
                state.searchLanguageIndex(),
                {index => state.setSearchLanguage(index)}, stretch: true, minSegment: 56.0)
                .fillWidth()
            SelineSegmented(["全部格式", "EPUB", "PDF", "MOBI", "AZW3"],
                state.searchExtensionIndex(),
                {index => state.setSearchExtension(index)}, stretch: true, minSegment: 56.0)
                .fillWidth()
            // 年份范围：接口支持 yearFrom/yearTo，4 位数字、填反自动交换、非法当没填
            HStack(spacing: vp(SELINE_SPACE_SM)) {
                Label("出版年份").fontSize(theme.fontCaption).muted()
                SelineTextField(state.searchYearFromText.value,
                    {text => state.setSearchYearTexts(text, state.searchYearToText.value)},
                    placeholder: "从", height: 32.0, width: 84.0)
                Label("—").fontSize(theme.fontCaption).muted()
                SelineTextField(state.searchYearToText.value,
                    {text => state.setSearchYearTexts(state.searchYearFromText.value, text)},
                    placeholder: "到", height: 32.0, width: 84.0)
                Spacer()
            }.hug().fillWidth()
        }
    }.hug().fillWidth()
}
