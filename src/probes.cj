/*
 * 探针/诊断代码集中在这里。
 *
 * `applyDebugProbes` 用 `@When[debug]` 包着：`cjpm build`（release）里这段
 * 不参与编译，`SELINE_READ_*` / 自测开关等界面验收入口只存在于 `cjpm build -g`。
 * release 版留一个空实现，调用点不需要额外的条件编译。
 *
 * `PerfStats` 是 `--perf` 的帧耗时统计，同样只服务开发期测量。
 */
package seline_read

import std.collection.ArrayList
import std.convert.*
import std.env.getVariable
// 扫描下载目录的验收探针要临时造文件
import std.fs.{Directory, File, Path}
import chui.*
import seline_ui.*
import zlibraryAPI4CJ.*
/**
 * 读一个验收探针的环境变量。
 *
 * 只要任意探针真的被设置过就标记 `probeUsedInThisRun` —— 探针运行不应该写用户
 * config/downloads（见 shouldSkipConfigWrite），但**普通 debug 运行（一个探针都没设）必须照常持久化**。
 * 之前的实现是在 applyDebugProbes 开头无条件 markProbeRunActive()，结果 debug 构建
 * 永远不写配置（实测：debug 下自动登记完 1 个文件，downloads.json 还是空的）。
 */
var probeUsedInThisRun = false

/** 读探针环境变量；非空即认为"这是探针运行"。 */
func probeEnv(name: String, fallback!: String = ""): String {
    let value = getVariable(name) ?? ""
    if (!value.isEmpty()) {
        probeUsedInThisRun = true
    }
    if (value.isEmpty()) {
        return fallback
    }
    value
}

/**
 * `--perf` 的帧耗时统计。
 *
 * **必须跳过启动帧**：建窗口/首帧布局/字体光栅化会有几帧 300~900ms，
 * 混进平均值会把 17ms 的页面算成 37ms（实测：同一页面走 PERF avg 是 37ms，
 * 而逐帧 `F` 行算中位数是 17ms）。之前很多轮的性能结论都被这个假象带偏过。
 */
class PerfStats {
    let enabled: Bool
    /** 前多少帧算"启动期"、不计入统计。 */
    let warmupFrames: Int64 = 30
    /** 已收到的帧数（含被跳过的启动帧）。 */
    var seen: Int64 = 0
    var frames: Int64 = 0
    var totalMs: Float64 = 0.0
    var maxMs: Float64 = 0.0
    var slowFrames: Int64 = 0

    init(enabled: Bool) {
        this.enabled = enabled
    }

    func onFrame(deltaMs: Float32): Unit {
        if (!enabled) {
            return
        }
        seen += 1
        if (seen <= warmupFrames) {
            return
        }
        frames += 1
        totalMs += Float64(deltaMs)
        let value = Float64(deltaMs)
        if (value > maxMs) {
            maxMs = value
        }
        if (deltaMs > 33.0) {
            slowFrames += 1
        }
        if (frames % 30 == 0) {
            writeDebugLog("PERF frame=${frames} avg=${Int64(totalMs / Float64(frames))}ms " +
                "max=${Int64(maxMs)}ms slow=${slowFrames} warmupSkipped=${warmupFrames}")
        }
    }

    func summary(): Unit {
        if (enabled && frames > 0) {
            writeDebugLog("PERF FINAL frames=${frames} avg=${Int64(totalMs / Float64(frames))}ms " +
                "max=${Int64(maxMs)}ms slow=${slowFrames} warmupSkipped=${warmupFrames}")
        }
    }
}
/**
 * 启动期的验收/诊断探针：`--shot`、`SELINE_READ_*` 环境变量、自测开关等。
 *
 * 用 `@When[debug]` 包起来：`cjpm build`（release）里整段不参与编译，
 * 只有 `cjpm build -g`（debug）才包含，release 产物里搜不到这些环境变量名。
 */
@When[debug]
func applyDebugProbes(state: AppState, options: LaunchOptions, app: DesktopApp): Unit {
    // 探针是否真的被设置过在函数末尾判断（probeEnv 会置 probeUsedInThisRun）：
    // 不能在这里无条件标记，否则 debug 构建连正常使用的配置都不落盘
    // 持久化验收（主题/缩放/并发等要落盘的探针）显式放行 config 写入
    if ((probeEnv("SELINE_READ_ALLOW_CONFIG_WRITE")) == "1") {
        allowProbeConfigWrites()
    }
        if ((probeEnv("SELINE_READ_SKELETON")) == "1") {
            state.forceSkeleton.value = true
        }
        // 验收：启动即为浅色（并可选触发一次辐射切换）
        if ((probeEnv("SELINE_READ_LIGHT")) == "1") {
            state.darkMode.value = false
            setSelineTheme(SelineTheme.light())
            app.setTheme(selineChuiTheme())
        }
        let themeMs = probeEnv("SELINE_READ_TOGGLE_THEME_MS")
        if (!themeMs.isEmpty()) {
            let _ = spawn {=>
                sleep(Int64.parse(themeMs) * Duration.millisecond)
                state.postThemeToggleForTest()
            }
        }
        if (options.booklistAutoOpen) {
            state.setAutoOpenFirstBooklist()
        }
        if (options.railOpen) {
            state.railExpanded.value = true
            state.railZonesOpen.value = true
        }
        // 验收开关必须在 attach 之后：后台结果靠 `postToUi` 回投，
        // 窗口没建好时那条通道会直接丢弃。
        // 验收开关：--search= 或环境变量 SELINE_READ_SEARCH（中文参数在子系统下可能传不进来）
        let envKeyword = probeEnv("SELINE_READ_SEARCH")
        if (!options.searchKeyword.isEmpty() || !envKeyword.isEmpty()) {
            let keyword = if (!options.searchKeyword.isEmpty()) {
                options.searchKeyword
            } else {
                envKeyword
            }
            state.searchText.value = keyword
            state.submitSearch()
            // 验收：延迟 500ms 再搜 B，验证 A 的迟到结果会被丢弃
            let clearMs = probeEnv("SELINE_READ_CLEAR_SEARCH_MS")
            if (!clearMs.isEmpty()) {
                state.scheduleClearSearchForTest(Int64.parse(clearMs))
            }
            let raceB = probeEnv("SELINE_READ_SEARCH_RACE_B")
            if (!raceB.isEmpty()) {
                let delayMs = Int64.parse(probeEnv("SELINE_READ_SEARCH_RACE_DELAY_MS", fallback: "500"))
                state.scheduleSearchForTest(raceB, delayMs)
            }
        }
        if (options.login) {
            // 用 probeEnv：这两项会触发真实登录请求，同样属于"探针运行"
            let email = probeEnv("ZLIB_TEST_EMAIL")
            let password = probeEnv("ZLIB_TEST_PASSWORD")
            if (!email.isEmpty() && !password.isEmpty()) {
                state.loginEmail.value = email
                state.loginPassword.value = password
                state.submitLogin()
            } else {
                writeDebugLog("--login: ZLIB_TEST_EMAIL/PASSWORD not set")
            }
        }
        if (options.openDownloadMenu) {
            state.openDownloadMenu()
        }
        let openMenuMs = probeEnv("SELINE_READ_OPEN_DL_MENU_AFTER_MS")
        if (!openMenuMs.isEmpty()) {
            state.scheduleOpenDownloadMenuForTest(Int64.parse(openMenuMs))
        }
        if ((probeEnv("SELINE_READ_KINDLE_MENU")) == "1") {
        // screenshot: bind a kindle email, open a detail and open the download menu
        let _ = spawn {=>
            sleep(4000 * Duration.millisecond)
            app.postToUi({=>
                state.loggedIn.value = true
                state.accountKindleEmail.value = "kindle@example.com"
                state.openPopularForTest(0)
            })
            sleep(2500 * Duration.millisecond)
            app.postToUi({=> state.openDownloadMenu() })
        }
    }
    if ((probeEnv("SELINE_READ_AUTO_DOWNLOAD")) == "1") {
        // 端到端下载验收（会消耗账号 1 次下载额度）：打开热门第一本书的详情，等详情+格式
        // 就绪后触发下载，然后日志/落盘/downnloads.json/配额都由既有代码路径写
        // 时间要够：首屏书墙实测 ~6s；详情接口有时要十几秒才能回来。
        // 打开详情后每 3 秒试一次下载，只在"详情已就绪 + 还没下过"时触发（避免重复任务）。
        let _ = spawn {=>
            sleep(10000 * Duration.millisecond)
            app.postToUi({=> state.openPopularForTest(0) })
            var attempt: Int64 = 0
            while (attempt < 12) {
                sleep(3000 * Duration.millisecond)
                app.postToUi({=>
                    if (!state.detailLoading.value && state.detailId.value > 0 &&
                        !state.detailHash.value.isEmpty() &&
                        state.downloadItems.value.isEmpty()) {
                        state.downloadBook()
                    }
                })
                attempt += 1
            }
        }
    }
    if ((probeEnv("SELINE_READ_KINDLE_BUTTON")) == "1") {
        // screenshot: pretend a Kindle email is bound, then open a book detail
        // KINDLE_SECTION：详情打开后再切分段（DETAIL_SECTION 探针 2.5s 就切了，会被 openBook 覆盖）
        let kindleSectionEnv = probeEnv("SELINE_READ_KINDLE_SECTION")
        let _ = spawn {=>
            sleep(4000 * Duration.millisecond)
            app.postToUi({=>
                state.loggedIn.value = true
                state.accountKindleEmail.value = "kindle@example.com"
                state.openPopularForTest(0)
            })
            if (!kindleSectionEnv.isEmpty()) {
                sleep(7000 * Duration.millisecond)
                app.postToUi({=>
                    state.selectDetailSection(Int64.parse(kindleSectionEnv))
                })
            }
        }
    }
    let popularIndexEnv = probeEnv("SELINE_READ_OPEN_POPULAR_INDEX")
        if (!popularIndexEnv.isEmpty()) {
            let index = Int64.parse(popularIndexEnv)
            state.whenClientReady({=> state.openPopularForTest(index) })
        }
        // 验收用：延时展开/收起侧栏（动画观测）
        let railToggleMs = probeEnv("SELINE_READ_RAIL_TOGGLE_MS")
        if (!railToggleMs.isEmpty()) {
            state.scheduleRailToggleForTest(Int64.parse(railToggleMs))
        }
        let searchIndexEnv = probeEnv("SELINE_READ_OPEN_SEARCH_INDEX")
        if (!searchIndexEnv.isEmpty()) {
            state.openSearchResultForTest(Int64.parse(searchIndexEnv))
        }
        let favIndexEnv = probeEnv("SELINE_READ_OPEN_FAVORITE_INDEX")
        if (!favIndexEnv.isEmpty()) {
            state.openFavoriteForTest(Int64.parse(favIndexEnv))
        }
        let fakeDetailEnv = probeEnv("SELINE_READ_FAKE_DETAIL")
        if (!fakeDetailEnv.isEmpty()) {
            // 验收：<id>|<hash>|<title>，不联网直接渲染详情页（站点不可达时也能验 UI）
            let parts = fakeDetailEnv.split("|")
            if (parts.size >= 3) {
                let fakeId = Int64.tryParse(parts[0]) ?? 0
                if (fakeId > 0) {
                    let _ = spawn {=>
                        sleep(1500 * Duration.millisecond)
                        app.postToUi({=> state.openFakeDetailForTest(fakeId, parts[1], parts[2]) })
                    }
                }
            }
        }
        let dlFormatCount = probeEnv("SELINE_READ_DL_FORMAT_COUNT")
        if (!dlFormatCount.isEmpty()) {
            // 验收：造 N 个下载格式，验证长菜单限高 + 菜单内部滚动
            let count = Int64.parse(dlFormatCount)
            let formats = ArrayList<BookFormat>()
            for (index in 0..count) {
                let format = BookFormat()
                format.id = 900000 + index
                format.hash = "fmt${index}"
                format.extension = if (index % 3 == 0) { "epub" } else if (index % 3 == 1) { "azw3" } else { "pdf" }
                format.filesizeString = "${index + 1}.5 MB"
                formats.add(format)
            }
            let _ = spawn {=>
                sleep(2300 * Duration.millisecond)
                app.postToUi({=>
                    state.detailFormats.value = formats
                    state.scheduleOpenDownloadMenuForTest(900)
                })
            }
        }
        if (!options.bookTarget.isEmpty()) {
            let parts = options.bookTarget.split("|")
            if (parts.size >= 2) {
                let bookId = Int64.tryParse(parts[0]) ?? 0
                if (bookId > 0) {
                    // 启动时客户端还没建好（bootstrap 在后台），直接 openBook 会被静默丢掉：
                    // 排队等就绪再开，否则 `--book=` 截图会停在首页（踩过）。
                    state.whenClientReady({=> state.openBookById(bookId, parts[1])})
                }
            }
        }
        if ((probeEnv("SELINE_READ_FAKE_LOGGED_IN")) == "1") {
            state.loggedIn.value = true
            writeDebugLog("test: fake logged in")
        }
        let clickDownloadMs = probeEnv("SELINE_READ_CLICK_DOWNLOAD_MS")
        if (!clickDownloadMs.isEmpty()) {
            state.scheduleClickDownloadForTest(Int64.parse(clickDownloadMs))
        }
        let downloadBookMs = probeEnv("SELINE_READ_DOWNLOAD_BOOK_MS")
        if (!downloadBookMs.isEmpty()) {
            state.scheduleDownloadBookForTest(Int64.parse(downloadBookMs))
        }
        // 验收用：SELINE_READ_TOAST_TEST=info|success|error，启动后弹一条对应语义的 toast
        let toastTest = probeEnv("SELINE_READ_TOAST_TEST")
        if (!toastTest.isEmpty()) {
            let (text, kind) = match (toastTest) {
                case "success" => ("已加入下载队列（5731855-1）", ToastKind.Success)
                case "error" => ("收藏失败：网络连接不可用", ToastKind.Error)
                case _ => ("正在获取中，请稍后", ToastKind.Info)
            }
            state.startToastLoopForTest(text, kind: kind)
        }
        let favoriteMs = probeEnv("SELINE_READ_FAVORITE_MS")
        if (!favoriteMs.isEmpty()) {
            state.scheduleToggleFavoriteForTest(Int64.parse(favoriteMs))
        }
        let favorite2Ms = probeEnv("SELINE_READ_FAVORITE2_MS")
        if (!favorite2Ms.isEmpty()) {
            state.scheduleToggleFavoriteForTest(Int64.parse(favorite2Ms))
        }
        if ((probeEnv("SELINE_READ_TEST_DL_TWICE")) == "1") {
            // 验收：未登录连点两次下载，应该弹两次 toast
            state.downloadBook()
            state.downloadBook()
        }
        if ((probeEnv("SELINE_READ_TEST_DL")) == "1") {
            state.runDownloadSelfTest()
        }
        let fakeAccounts = probeEnv("SELINE_READ_FAKE_ACCOUNTS")
        if (!fakeAccounts.isEmpty()) {
            state.forceFakeAccountsForShot(fakeAccounts == "dialog")
        }
        let forceErrorsMode = probeEnv("SELINE_READ_FORCE_ERRORS")
        if (!forceErrorsMode.isEmpty()) {
            state.forceErrorStatesForShot(forceErrorsMode)
        }
        if ((probeEnv("SELINE_READ_TEST_MOCK_RACE")) == "1") {
            state.runMockRaceSelfTest()
        }
        if ((probeEnv("SELINE_READ_FAKE_SEARCH")) == "1") {
            state.forceFakeSearchForShot()
            // 只塞 results 不够：页面按 lastKeyword 分流，不标关键词会继续显示首页书墙
            state.markFakeSearchPageForShot("fake")
        }
        if ((probeEnv("SELINE_READ_TEST_STALE")) == "1") {
            state.runStalePayloadSelfTest()
            state.runSearchPagingOfflineTest()
        }
        if ((probeEnv("SELINE_READ_TEST_RACE")) == "1") {
            state.runDetailRaceSelfTest()
        }
        let searchPagingKeyword = probeEnv("SELINE_READ_TEST_SEARCH_PAGING")
        if (!searchPagingKeyword.isEmpty()) {
            state.runSearchPagingSelfTest(searchPagingKeyword)
        }
        if ((probeEnv("SELINE_READ_TEST_NAV")) == "1") {
            state.runNavStackSelfTest()
        }
        let settingsTabEnv = probeEnv("SELINE_READ_SETTINGS_TAB")
        if (!settingsTabEnv.isEmpty()) {
            state.selectSettingsTab(Int64.parse(settingsTabEnv))
        }
        // 验收：各页面滚动位置（截图用）
        let detailScrollEnv = probeEnv("SELINE_READ_DETAIL_SCROLL")
        if (!detailScrollEnv.isEmpty()) {
            state.detailScroll.value = Float32.parse(detailScrollEnv)
        }
        let scrollAfterEnv = probeEnv("SELINE_READ_SCROLL_AFTER_MS")
        let scrollValueEnv = probeEnv("SELINE_READ_DETAIL_SCROLL", fallback: "0")
        if (!scrollAfterEnv.isEmpty()) {
            let delayMs = Int64.parse(scrollAfterEnv)
            let value = Float32.parse(scrollValueEnv)
            let _ = spawn {=>
                sleep(delayMs * Duration.millisecond)
                state.postDetailScrollForTest(value)
            }
        }
        let searchScrollEnv = probeEnv("SELINE_READ_SEARCH_SCROLL")
        if (!scrollAfterEnv.isEmpty() && !searchScrollEnv.isEmpty()) {
            // 支持 "9000,15000" 连续滚多次：搜索结果分页要滚到底才触发，
            // 一次滚动只能触发一页（内容变高后要再滚一次才知道有没有下一页）
            let delayMs = Int64.parse(scrollAfterEnv)
            let steps = parseScrollSteps(searchScrollEnv)
            let _ = spawn {=>
                sleep(delayMs * Duration.millisecond)
                for (step in steps) {
                    state.postScrollForTest(state.searchScroll, step)
                    sleep(1200 * Duration.millisecond)
                }
            }
        }
        let homeScrollEnv = probeEnv("SELINE_READ_HOME_SCROLL")
        if (!homeScrollEnv.isEmpty()) {
            state.homeScroll.value = Float32.parse(homeScrollEnv)
        }
        let openRelatedMs = probeEnv("SELINE_READ_OPEN_RELATED_MS")
        if (!openRelatedMs.isEmpty()) {
            state.scheduleOpenFirstRelatedForTest(Int64.parse(openRelatedMs))
        }
        let backMs = probeEnv("SELINE_READ_BACK_MS")
        if (!backMs.isEmpty()) {
            state.scheduleCloseDetailForTest(Int64.parse(backMs))
        }
        // 验收：简介滚动偏移（验证固定高度内的滚动）
        let descOffset = probeEnv("SELINE_READ_DESC_OFFSET")
        if (!descOffset.isEmpty()) {
            state.detailDescriptionOffset.value = Float32.parse(descOffset)
        }
        // 验收：直接切到详情页某个分段（0 信息 / 1 评论 / 2 相关）
        let detailSectionEnv = probeEnv("SELINE_READ_DETAIL_SECTION")
        if (!detailSectionEnv.isEmpty()) {
            // 延迟切：openBook resets section to 0, so switching at startup is overwritten
            state.postDetailSectionForTest(Int64.parse(detailSectionEnv))
        }
        // 验收：手机详情页分段（0 信息 / 1 简介 / 2 评论 / 3 相关）
        // 延迟到详情数据加载完之后再切：`openBook` 会重置分段状态，
        // 启动期立刻切会被覆盖回 0（实测）。
        let mobileSectionEnv = probeEnv("SELINE_READ_MOBILE_DETAIL_SECTION")
        if (!mobileSectionEnv.isEmpty()) {
            state.postMobileDetailSectionForTest(Int64.parse(mobileSectionEnv))
        }
        if (!options.downloadTarget.isEmpty()) {
            let parts = options.downloadTarget.split("|")
            if (parts.size >= 2) {
                let bookId = Int64.tryParse(parts[0]) ?? 0
                if (bookId > 0) {
                    if (options.login) {
                        state.setAutoDownload(bookId, parts[1])
                    } else {
                        state.downloadById(bookId, parts[1])
                    }
                }
            }
        }
    // 验收：搜索历史（种入 + 打开面板；截图用，不写盘）
    let seedHistory = probeEnv("SELINE_READ_SEARCH_HISTORY_SEED")
    if (!seedHistory.isEmpty()) {
        state.seedSearchHistoryForTest(seedHistory)
    }
    if ((probeEnv("SELINE_READ_HISTORY_SELECT")) == "1") {
        // screenshot: open the search-history panel with a keyboard selection highlight
        let _ = spawn {=>
            sleep(2500 * Duration.millisecond)
            app.postToUi({=>
                state.seedSearchHistoryForTest("三体,活着,围城")
                state.openSearchHistory()
                state.moveSearchHistorySelection(1)
            })
        }
    }
    if ((probeEnv("SELINE_READ_OPEN_SEARCH_HISTORY")) == "1") {
        state.openSearchHistoryForTest()
    }
    let noteProbe = probeEnv("SELINE_READ_ACCOUNT_NOTE")
    if (!noteProbe.isEmpty()) {
        // 验收：种假账号（默认两个），可选打开备注对话框；
        // SELINE_READ_ACCOUNT_SEED_COUNT 控制条数（账号页滚动压测要撑高）
        let accountSeedCount = Int64.parse(
            probeEnv("SELINE_READ_ACCOUNT_SEED_COUNT", fallback: "2"))
        state.seedAccountsForTest(count: accountSeedCount)
        state.loggedIn.value = true
        state.accountId.value = "51234001"
        state.setRootTab(TAB_ACCOUNT)
        if (noteProbe == "open") {
            let _ = spawn {=>
                sleep(1200 * Duration.millisecond)
                app.postToUi({=> state.openAccountNoteDialog("33445566") })
            }
        }
    }
    if ((probeEnv("SELINE_READ_SCROLL_TOP")) == "1") {
        // 验收：收藏页 24 本 + 滚到 600 → 右下角应出现「回到顶部」按钮
        state.seedFavoritesForTest(count: 24)
        state.setRootTab(1)
        state.favoritesScroll.value = 600.0
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("scrolltop: before=${state.activeScrollOffset()} " +
                    "threshold=${SCROLL_TOP_THRESHOLD}")
            })
        }
    }
    if ((probeEnv("SELINE_READ_MAXIMIZE")) == "1") {
        // 验收：1.2s 最大化（圆角应归零）→ 3.2s 还原（圆角应恢复 12）
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=>
                app.toggleMaximizeWindow()
                writeDebugLog("probe: maximized")
            })
            sleep(2000 * Duration.millisecond)
            app.postToUi({=>
                app.toggleMaximizeWindow()
                writeDebugLog("probe: restored")
            })
        }
    }
    let uiScaleEnv = probeEnv("SELINE_READ_UI_SCALE")
    if (!uiScaleEnv.isEmpty()) {
        // 验收：设置界面缩放（立即 setWindowScaling + 落盘）
        let wanted = Float64.parse(uiScaleEnv)
        let _ = spawn {=>
            sleep(1000 * Duration.millisecond)
            app.postToUi({=>
                // 按值反查档位下标
                if (wanted >= 1.45) {
                    state.setUiScaleIndex(2)
                } else if (wanted >= 1.2) {
                    state.setUiScaleIndex(1)
                } else {
                    state.setUiScaleIndex(0)
                }
            })
        }
    }
    let badgeUnsaveEnv = probeEnv("SELINE_READ_BADGE_UNSAVE")
    if (!badgeUnsaveEnv.isEmpty()) {
        // 视觉验证：把某本书从"已收藏 id"集合里移除，看卡片星标是否立刻消失
        let _ = spawn {=>
            sleep(1500 * Duration.millisecond)
            app.postToUi({=>
                state.applyFavoriteToggleToBadges(Int64.parse(badgeUnsaveEnv), false)
                writeDebugLog("badge unsave: id=${badgeUnsaveEnv}")
            })
        }
    }
    if ((probeEnv("SELINE_READ_SAVED_BADGE")) == "1") {
        // 验收「已收藏」星标：收藏 24 本（id 9100..9123），搜索结果用同一批 id → 全部带星
        state.seedFavoritesForTest(count: 24)
        state.forceFakeSearchForShot(count: 20, idsFrom: 9100)
        state.markFakeSearchPageForShot("三体")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "downloads") {
        // 下载页滚动压测：需要先种足够多记录（SELINE_READ_DOWNLOADS_SEED=63）
        state.setRootTab(3)
        let steps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(steps, target: "downloads")
    }
    let detailOnlyProbe = probeEnv("SELINE_READ_DETAIL_ONLY")
    if (!detailOnlyProbe.isEmpty()) {
        // 验收：只打开假详情、不滚动（量"详情页本身每帧成本"）
        let paras = Int64.parse(probeEnv("SELINE_READ_DETAIL_DESC_PARAS", fallback: "0"))
        let comments = Int64.parse(detailOnlyProbe)
        state.seedDetailWithCommentsForTest(count: comments, descriptionParagraphs: paras)
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "account") {
        // 账号页滚动压测：账号卡片（网站下载记录已移到下载页）
        state.setRootTab(TAB_ACCOUNT)
        let accountSteps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(accountSteps, target: "account")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "booklistdetail") {
        // 书单详情滚动压测（种子书单详情）
        // 默认 7 本撑不满一屏 → 滚不动（measure_pages 的自检会报 NOT SCROLLED）；
        // 用 SELINE_READ_BOOKLIST_BOOKS 调到能滚起来的数量
        let bldBooks = Int64.parse(probeEnv("SELINE_READ_BOOKLIST_BOOKS", fallback: "7"))
        state.seedBooklistDetailForTest(count: bldBooks)
        let bldSteps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(bldSteps, target: "booklistdetail")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "home") {
        // 显式点名首页（平时不指定 target 时默认就是首页）
        let homeSteps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(homeSteps, target: "home")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "booklistslive") {
        // 真实书单页滚动：不种假数据（33 份书单、每张卡 3 个真实封面），等数据到了再滚
        state.setRootTab(TAB_BOOKLISTS)
        let liveSteps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        let liveDelay = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF_DELAY_MS",
            fallback: "5000"))
        state.startScrollPerfForTest(liveSteps, target: "booklists", delayMs: liveDelay)
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "settings") {
        // 设置页滚动压测（行多且每行带按钮）：之前没覆盖过，实测切页时 30ms/帧
        state.setRootTab(TAB_SETTINGS)
        let settingsTabEnv = probeEnv("SELINE_READ_SETTINGS_TAB")
        if (!settingsTabEnv.isEmpty()) {
            state.selectSettingsTab(Int64.parse(settingsTabEnv))
        }
        let settingsSteps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(settingsSteps, target: "settings")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "detail") {
        // 详情页滚动压测：40 条评论把页面撑高，配合 --perf 看帧时间
        // 简介段数可用 SELINE_READ_DETAIL_DESC_PARAS 控制（0 = 短简介，用来分离排版成本）
        let descParas = Int64.parse(probeEnv("SELINE_READ_DETAIL_DESC_PARAS", fallback: "0"))
        let commentCount = Int64.parse(probeEnv("SELINE_READ_DETAIL_COMMENTS", fallback: "20"))
        state.seedDetailWithCommentsForTest(count: commentCount,
            descriptionParagraphs: descParas)
        let steps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(steps, target: "detail")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "search") {
        // 搜索结果页滚动压测：默认 60 条假结果（必须比视口高，否则滚动被正常夹住）；
        // SELINE_READ_FAKE_COUNT 可加大量（测虚拟化：500 条时帧时间应基本不变）
        let fakeCount = Int64.parse(probeEnv("SELINE_READ_FAKE_COUNT", fallback: "60"))
        state.forceFakeSearchForShot(count: fakeCount)
        state.markFakeSearchPageForShot("三体")
        let steps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(steps, target: "search")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "booklists") {
        // 书单页滚动压测：默认 40 张卡（每张 3 个封面 + 标题/作者/简介）
        let blCount = Int64.parse(probeEnv("SELINE_READ_BOOKLISTS_COUNT", fallback: "40"))
        state.seedBooklistsForTest(count: blCount)
        state.setRootTab(TAB_BOOKLISTS)
        let blSteps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(blSteps, target: "booklists")
    }
    if ((probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) == "favorites") {
        // 收藏页滚动压测：24 张卡（要比视口高才有得滚），配合 --perf 看帧时间
        state.seedFavoritesForTest(count: 24)
        state.setRootTab(1)
        let steps = Int64.parse(probeEnv("SELINE_READ_SCROLL_PERF", fallback: "180"))
        state.startScrollPerfForTest(steps, target: "favorites")
    }
    let scrollPerf = probeEnv("SELINE_READ_SCROLL_PERF")
    // 指定了 TARGET 时跳过首页压测：两个滚动循环同时跑会互相叠加帧负载，测出来的不是单页数据
    let hasScrollTarget = !(probeEnv("SELINE_READ_SCROLL_PERF_TARGET")).isEmpty()
    if (!scrollPerf.isEmpty() && !hasScrollTarget) {
        let steps = if (scrollPerf == "1") {
            180
        } else {
            Int64.parse(scrollPerf)
        }
        state.startScrollPerfForTest(steps)
    }
    // 验收：直接驱动 Esc / 刷新逻辑（真实的键→widget 派发由外部 OS 级按键测试覆盖，
    // DesktopApp 不暴露合成键盘事件的公开 API，见 README「验收开关」说明）。
    let shortcutTest = probeEnv("SELINE_READ_SHORTCUT_TEST")
    if (!shortcutTest.isEmpty()) {
        let _ = spawn {=>
            sleep(2500 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("shortcut: test='${shortcutTest}' before detail=${state.detailOpen.value} " +
                    "search='${state.lastKeyword.value}' tab=${state.tab.value}")
                if (shortcutTest == "escape") {
                    let handled = state.handleEscapeShortcut()
                    writeDebugLog("shortcut: esc handled=${handled} after detail=${state.detailOpen.value} " +
                        "search='${state.lastKeyword.value}'")
                } else if (shortcutTest == "reload") {
                    state.reloadCurrentPage()
                    writeDebugLog("shortcut: reload done tab=${state.tab.value}")
                }
            })
        }
    }
    if ((probeEnv("SELINE_READ_COPY_BOOK_LINK")) == "1") {
        // 验证卡片「复制链接」真的写进剪贴板（PowerShell Get-Clipboard 可查）
        state.forceFakeSearchForShot()
        state.markFakeSearchPageForShot("三体")
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=> state.copyBookLink(state.results.value[0]) })
        }
    }
    let booklistSearchEnv = probeEnv("SELINE_READ_BOOKLIST_SEARCH")
    if (!booklistSearchEnv.isEmpty()) {
        // Real-network check: search booklists through the title-bar search box
        // (submitSearch routes to booklists when the booklists tab is active).
        let _ = spawn {=>
            sleep(5000 * Duration.millisecond)
            app.postToUi({=>
                state.setRootTab(TAB_BOOKLISTS)
                state.searchText.value = booklistSearchEnv
                state.submitSearch()
                writeDebugLog("booklist search submitted: '${booklistSearchEnv}'")
            })
        }
    }

    let booklistQueryEnv = probeEnv("SELINE_READ_BOOKLIST_QUERY")
    if (!booklistQueryEnv.isEmpty()) {
        // 验收：书单页带搜索词（假书单 + 工具条上的"书单搜索：…"提示）
        state.booklistQuery.value = booklistQueryEnv
        state.searchText.value = booklistQueryEnv
        state.seedBooklistsForTest()
    }
    if ((probeEnv("SELINE_READ_BOOKLIST_DETAIL")) == "1") {
        // 验收：离线打开一份假书单详情（截「在网页打开」入口用）
        state.seedBooklistDetailForTest()
    }
    if ((probeEnv("SELINE_READ_SCROLL_RESTORE")) == "1") {
        // 验收：列表滚动位置在「进详情 → 返回」「切页签再回来」两次跳转后是否还保持
        // 24 本：内容必须比视口高，否则滚动位置会被正常地夹到 0（量不出东西）
        state.seedFavoritesForTest(count: 24)
        state.setRootTab(1)
        state.favoritesScroll.value = 200.0
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("scrollrestore: A after enter scroll=" +
                    "${state.favoritesScroll.value} tab=${state.tab.value}")
                if (!state.favorites.value.isEmpty()) {
                    state.openBook(state.favorites.value[0])
                }
            })
            sleep(900 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("scrollrestore: B in detail open=${state.detailOpen.value} " +
                    "scroll=${state.favoritesScroll.value}")
                state.closeDetail()
            })
            sleep(600 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("scrollrestore: C after back scroll=" +
                    "${state.favoritesScroll.value} tab=${state.tab.value} " +
                    "detail=${state.detailOpen.value}")
            })
            sleep(600 * Duration.millisecond)
            app.postToUi({=> state.setRootTab(0) })
            sleep(400 * Duration.millisecond)
            app.postToUi({=> state.setRootTab(1) })
            sleep(800 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("scrollrestore: D after tab round-trip scroll=" +
                    "${state.favoritesScroll.value}")
            })
        }
    }
    if ((probeEnv("SELINE_READ_FAVORITES_SELECT")) == "1") {
        // 验收：收藏页多选模式（离线种子），并选中前两本
        state.seedFavoritesForTest()
        state.enterFavoritesSelectMode()
        if (state.favorites.value.size >= 2) {
            state.toggleFavoriteSelected(state.favorites.value[0].id)
            state.toggleFavoriteSelected(state.favorites.value[1].id)
        }
    }
    let downloadQueryEnv = probeEnv("SELINE_READ_DOWNLOAD_QUERY")
    if (!downloadQueryEnv.isEmpty()) {
        // 验收：下载页按书名过滤（配合 SELINE_READ_DOWNLOADS_SEED）
        state.downloadQuery.value = downloadQueryEnv
    }
    let concurrencyEnv = probeEnv("SELINE_READ_DOWNLOAD_CONCURRENCY")
    if (!concurrencyEnv.isEmpty()) {
        // 验收：设置并发档位（会写 config.json，也会调库的 setMaxConnectionsPerHost）
        let wanted = Int64.parse(concurrencyEnv)
        let _ = spawn {=>
            sleep(900 * Duration.millisecond)
            app.postToUi({=> state.setDownloadConcurrency(wanted) })
        }
    }
    if ((probeEnv("SELINE_READ_ASK_CLEAN_PARTIAL")) == "1") {
        // 截图用：在 %TEMP% 造两个 .tmp 续存点，把下载目录临时指过去，只弹确认框（不确认）。
        // 不要写进用户真实下载目录 —— 探针不该留垃圾（SELINE_READ_DELETABLE_DOWNLOAD 踩过）。
        let probeRoot = Path(getVariable("TEMP") ?? ".").join("seline-partial-probe").toString()
        let _ = spawn {=>
            sleep(1500 * Duration.millisecond)
            try {
                Directory.create(Path(probeRoot), recursive: true)
                Directory.create(Path(probeRoot).join("测试书一.epub.tmp"), recursive: true)
                Directory.create(Path(probeRoot).join("测试书二.pdf.tmp"), recursive: true)
                File.writeTo(Path(probeRoot).join("测试书一.epub.tmp").join("state.json"),
                    "{}".toArray())
                File.writeTo(Path(probeRoot).join("测试书二.pdf.tmp").join("part.bin"),
                    "0123456789".toArray())
            } catch (_: Exception) {
                ()
            }
            app.postToUi({=>
                state.downloadDir.value = probeRoot
                state.setRootTab(TAB_SETTINGS)
                state.selectSettingsTab(1)
                state.ensurePartialDownloadsScanned()
                writeDebugLog("ask clean partial probe: downloadDir=${probeRoot}")
            })
            sleep(2500 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("ask clean partial probe: count=${state.partialDownloadCount.value} " +
                    "bytes=${state.partialDownloadBytes.value}")
                state.askCleanPartialDownloads()
            })
        }
    }
    if ((probeEnv("SELINE_READ_CLEAN_PARTIAL_DOWNLOADS")) == "1") {
        // 验收：启动 8s 后点一次「清理未完成下载」（含确认），验证 .tmp 续存点真的被删
        let _ = spawn {=>
            sleep(8000 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("clean partial probe: ask (count=${state.partialDownloadCount.value})")
                state.askCleanPartialDownloads()
                writeDebugLog("clean partial probe: confirm (open=${state.partialCleanConfirmOpen.value})")
                state.confirmCleanPartialDownloads()
            })
        }
    }
    if ((probeEnv("SELINE_READ_TEST_OFFLINE_RECOVERY")) == "1") {
        // 验收「连接恢复后自动重试」：先造 4 个分区的「站点未连接」错误，
        // 3 秒后走一遍恢复路径，日志里应看到错误被清空 + 各分区重新加载
        let _ = spawn {=>
            sleep(2500 * Duration.millisecond)
            app.postToUi({=>
                state.seedOfflineErrorsForTest()
                writeDebugLog("offline recovery test: before=${state.offlineErrorSectionCount()}")
            })
            sleep(3000 * Duration.millisecond)
            app.postToUi({=>
                state.recoverFromOfflineErrors()
                writeDebugLog("offline recovery test: after=${state.offlineErrorSectionCount()}")
            })
        }
    }
    let retireEnv = probeEnv("SELINE_READ_CLIENT_RETIRE_MS")
    if (!retireEnv.isEmpty()) {
        // 验收：把"旧客户端延迟关闭"调短，几秒内就能验证到点真的关了
        state.clientRetireDelayMs = Int64.parse(retireEnv)
        writeDebugLog("client retire delay override: ${state.clientRetireDelayMs}ms")
    }
    let coverCapEnv = probeEnv("SELINE_READ_COVER_CAP")
    if (!coverCapEnv.isEmpty()) {
        // 验收：把封面纹理缓存上限调小，快速验证 LRU 淘汰（真实场景要翻几百本才到 160）
        state.coverTextureCap = Int64.parse(coverCapEnv)
        writeDebugLog("cover cap override: ${state.coverTextureCap}")
    }
    let themeToggleEnv = probeEnv("SELINE_READ_THEME_TOGGLE_MS")
    if (!themeToggleEnv.isEmpty()) {
        // 验收：延时切主题（验径向过渡动画期间的帧耗时）
        let delay = Int64.parse(themeToggleEnv)
        let _ = spawn {=>
            sleep(delay * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("theme toggle probe: begin")
                state.toggleTheme(200.0, 200.0)
            })
        }
    }
    let cycleTabsEnv = probeEnv("SELINE_READ_CYCLE_TABS")
    if (!cycleTabsEnv.isEmpty()) {
        // 验收：每 900ms 切一次一级页签（验切页那一帧的成本 + 是否有持续抖动）
        let rounds = Int64.parse(cycleTabsEnv)
        let _ = spawn {=>
            sleep(5000 * Duration.millisecond)
            var round: Int64 = 0
            while (round < rounds) {
                let tabIndex = round % 6
                app.postToUi({=>
                    writeDebugLog("cycle tabs: -> ${tabIndex}")
                    state.tabSelectFromRail(tabIndex)
                })
                sleep(900 * Duration.millisecond)
                round += 1
            }
            app.postToUi({=> writeDebugLog("cycle tabs: done ${rounds} rounds") })
        }
    }
    if ((probeEnv("SELINE_READ_REFRESH_SITE")) == "1") {
        // 验收：启动后点一次「重新拉取站点」（原来这个网络调用在 UI 线程上，会卡住整帧）
        let _ = spawn {=>
            sleep(9000 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("refresh site probe: begin")
                state.refreshSiteNow()
                writeDebugLog("refresh site probe: returned")
            })
        }
    }
    let switchSiteEnv = probeEnv("SELINE_READ_SWITCH_SITE")
    if (!switchSiteEnv.isEmpty()) {
        // 验收：启动后换站（等价于网络设置里点某个镜像），验证 bootstrap 重建 + 列表重载
        let _ = spawn {=>
            sleep(8000 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("switch site probe: from=${state.activeSite.value} to=${switchSiteEnv}")
                state.selectActiveSite(switchSiteEnv)
            })
        }
    }
    if ((probeEnv("SELINE_READ_TEST_CONNECTION")) == "1") {
        // 验收：启动后自动跑一次连接测试（结果写在设置页 + 日志）
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=> state.testSiteConnection() })
        }
    }
    let settingsScrollEnv = probeEnv("SELINE_READ_SETTINGS_SCROLL")
    if (!settingsScrollEnv.isEmpty()) {
        // 验收：设置页滚到指定位置（截图看下半部分的小节；越界会自动夹到最大值）
        let target = Float32.parse(settingsScrollEnv)
        // 设两次：900ms 时内容可能还没排版完（max 偏小被夹住），1.8s 再设一次取最终 max
        let _ = spawn {=>
            sleep(900 * Duration.millisecond)
            app.postToUi({=> state.settingsScroll.value = target })
            sleep(900 * Duration.millisecond)
            app.postToUi({=> state.settingsScroll.value = target })
        }
    }
    let cycleDetailEnv = probeEnv("SELINE_READ_CYCLE_DETAIL")
    if (!cycleDetailEnv.isEmpty()) {
        // 泄漏验收：反复「打开详情 → 等一会儿 → 关闭」，外部采样内存看是否单调增长
        let cycles = Int64.parse(cycleDetailEnv)
        let cycleMs = Int64.parse(probeEnv("SELINE_READ_CYCLE_MS", fallback: "900"))
        let _ = spawn {=>
            sleep(6000 * Duration.millisecond)
            var i: Int64 = 0
            while (i < cycles) {
                // 注意：闭包里不能捕获上面的可变循环变量 i（仓颉会报
                // "lambda capturing mutable variables needs to be called directly"）
                let openOne = {=>
                    if (!state.popular.value.isEmpty()) {
                        state.openPopularForTest(0)
                    }
                }
                app.postToUi(openOne)
                sleep(cycleMs * Duration.millisecond)
                app.postToUi({=> state.closeDetail() })
                sleep(300 * Duration.millisecond)
                i += 1
            }
            app.postToUi({=> writeDebugLog("cycle detail: done ${cycles} cycles") })
        }
    }
    if ((probeEnv("SELINE_READ_SCAN_DIR_SHOT")) == "1") {
        // 截图用：造一个临时下载目录（2 个电子书 + 1 张图），扫描登记后停在下载页
        // SELINE_READ_SCAN_DIR=已有目录 时直接扫那个目录（压测大目录用）
        let overrideDir = probeEnv("SELINE_READ_SCAN_DIR")
        let scanDir = if (!overrideDir.isEmpty()) {
            Path(overrideDir)
        } else {
            Path(getVariable("TEMP") ?? ".").join("seline-scan-probe")
        }
        let _ = spawn {=>
            sleep(2000 * Duration.millisecond)
            if (overrideDir.isEmpty()) {
                try {
                    Directory.create(scanDir, recursive: true)
                    File.writeTo(scanDir.join("三体全集 (z-library.sk, 1lib.sk, z-lib.sk).epub"),
                        "fake-epub-1".toArray())
                    File.writeTo(scanDir.join("人类简史.pdf"), "fake-pdf".toArray())
                    File.writeTo(scanDir.join("cover.png"), "not-a-book".toArray())
                } catch (_: Exception) {
                    ()
                }
            }
            app.postToUi({=>
                state.downloadDir.value = scanDir.toString()
                state.setRootTab(TAB_DOWNLOADS)
                state.scanDownloadDirForLocalFiles()
                writeDebugLog("scan dir shot: items=${state.downloadItems.value.size}")
            })
        }
    }
    if ((probeEnv("SELINE_READ_SEARCH_TIMEOUT_SHOT")) == "1") {
        // 截图用：模拟"搜索 15s 没回来"（看门狗触发后的页面：骨架停 + 红色超时提示）
        let _ = spawn {=>
            sleep(6000 * Duration.millisecond)
            app.postToUi({=>
                state.searchText.value = "三体"
                state.lastKeyword.value = "三体"
                state.forceSearchTimeoutForShot()
                writeDebugLog("search timeout shot: error='${state.error.value}'")
            })
        }
    }
    if ((probeEnv("SELINE_READ_COPY_DIAG")) == "1") {
        // 验证「复制诊断信息」真的写进了系统剪贴板（PowerShell Get-Clipboard 可查）
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=> state.copyDiagnostics() })
        }
    }
    let bookMenuProbe = probeEnv("SELINE_READ_BOOK_MENU")
    if (bookMenuProbe == "1") {
        // 用假搜索结果摆出卡片，再在卡片上弹右键菜单（断网可跑）
        state.forceFakeSearchForShot()
        state.markFakeSearchPageForShot("三体")
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=> state.openBookMenuForTest(0, 560.0, 300.0) })
        }
    }
    let fakeSearchMode = probeEnv("SELINE_READ_FAKE_SEARCH_PAGE")
    if (fakeSearchMode == "1") {
        // 离线截图搜索结果页（筛选条 + 假书卡），不依赖网络
        state.forceFakeSearchForShot()
        state.markFakeSearchPageForShot("三体")
    } else if (fakeSearchMode == "empty") {
        // 离线截图「0 结果」空态（配合 SELINE_READ_SEARCH_FILTERS 看"清除筛选"入口）
        state.forceFakeSearchForShot(empty: true)
        state.markFakeSearchPageForShot("三体")
    }
    if ((probeEnv("SELINE_READ_SHORTCUT_HELP")) == "1") {
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=> state.toggleShortcutHelp() })
        }
    }
    if ((probeEnv("SELINE_READ_DELETABLE_DOWNLOAD")) == "1") {
        state.seedDeletableDownloadForTest()
    }
    if ((probeEnv("SELINE_READ_ASK_DELETE")) == "1") {
        // 延迟到窗口建好：直接展开"删除下载文件"确认框（截图/验收用）
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=> state.askDeleteDownloadedFile("9999-1") })
        }
    }
    if ((probeEnv("SELINE_READ_CLIENT_STALL_TEST")) == "1") {
        state.markClientStalledForTest()
    }
    // 验收：书单排序（popular / newest）
    let openBooklistEnv = probeEnv("SELINE_READ_OPEN_BOOKLIST_INDEX")
    if (!openBooklistEnv.isEmpty()) {
        // Real-network check: booklists are lazy-loaded; wait long enough then open index n.
        // (A polling loop needs a mutable counter, which escaping closures cannot capture.)
        let targetIndex = Int64.parse(openBooklistEnv)
        state.setRootTab(TAB_BOOKLISTS)
        let _ = spawn {=>
            sleep(6000 * Duration.millisecond)
            app.postToUi({=>
                if (Int64(state.booklists.value.size) > targetIndex) {
                    let cell = state.booklists.value[targetIndex]
                    state.openBooklist(cell)
                    writeDebugLog("open real booklist: index=${targetIndex} title=${cell.title}")
                } else {
                    writeDebugLog("open real booklist: index=${targetIndex} " +
                        "but only ${state.booklists.value.size} loaded")
                }
            })
            let moreMs = probeEnv("SELINE_READ_BOOKLIST_MORE_MS")
            if (!moreMs.isEmpty()) {
                sleep(Int64.parse(moreMs) * Duration.millisecond)
                app.postToUi({=>
                    writeDebugLog("booklist more: before books=${state.booklistBooks.value.size} " +
                        "next=${state.booklistNextPage.value}")
                    state.loadMoreBooklistBooks()
                })
                sleep(4000 * Duration.millisecond)
                app.postToUi({=>
                    writeDebugLog("booklist more: after books=${state.booklistBooks.value.size} " +
                        "next=${state.booklistNextPage.value}")
                })
            }
        }
    }
    let booklistOrderEnv = probeEnv("SELINE_READ_BOOKLIST_ORDER")
    if (!booklistOrderEnv.isEmpty()) {
        state.seedBooklistOrderForTest(booklistOrderEnv)
    }
    // 验收：搜索筛选（种入 + 展开面板；配合 SELINE_READ_SEARCH 看搜索结果页）
    let searchFilters = probeEnv("SELINE_READ_SEARCH_FILTERS")
    if (!searchFilters.isEmpty()) {
        let parts = searchFilters.split("|")
        state.seedSearchFiltersForTest(searchFilters)
        // 格式：order|lang|ext|yearFrom|yearTo
        if (parts.size >= 4) {
            state.setSearchYearTexts(parts[3], if (parts.size >= 5) { parts[4] } else { "" })
        }
    }
    let searchAuthorEnv = probeEnv("SELINE_READ_SEARCH_AUTHOR")
    if (!searchAuthorEnv.isEmpty()) {
        // Real-network check: same path the clickable author link uses
        let _ = spawn {=>
            sleep(4000 * Duration.millisecond)
            app.postToUi({=> state.searchByAuthor(searchAuthorEnv) })
        }
    }

    let homeSearchEnv = probeEnv("SELINE_READ_HOME_SEARCH")
    if (!homeSearchEnv.isEmpty()) {
        // Real-network check: the title-bar search is context aware (booklists tab searches
        // booklists). Force the home tab first, then search books with the active filters.
        let kw = homeSearchEnv
        let _ = spawn {=>
            sleep(4000 * Duration.millisecond)
            app.postToUi({=>
                state.setRootTab(TAB_HOME)
                state.searchText.value = kw
                state.submitSearch()
                writeDebugLog("home search submitted: '${kw}'")
            })
        }
    }

    if ((probeEnv("SELINE_READ_OPEN_SEARCH_FILTER")) == "1") {
        state.openSearchFilterForTest()
    }
    let favoritesFilter = probeEnv("SELINE_READ_FAVORITES_FILTER")
    if (!favoritesFilter.isEmpty()) {
        state.setFavoritesFilter(favoritesFilter)
    }
    let downloadUrlEnv = probeEnv("SELINE_READ_DOWNLOAD_URL")
    if (!downloadUrlEnv.isEmpty()) {
        // 验收：用本地 Range 服务器跑**应用层下载**（不耗站点配额）。
        // 一条：<url>|<文件名>；多条用分号分隔，用来验并发下载。
        //   SELINE_READ_DOWNLOAD_DIR      下载目录（指向 TEMP）
        //   SELINE_READ_DOWNLOAD_STOP_MS  N 毫秒后停止
        //   SELINE_READ_DOWNLOAD_STOP_INDEX 要停哪个下标（"0" 或 "0,1"；默认 0）
        let dirEnv = probeEnv("SELINE_READ_DOWNLOAD_DIR")
        if (!dirEnv.isEmpty()) {
            state.downloadDir.value = dirEnv
        }
        let entries = downloadUrlEnv.split(";")
        var valid = true
        for (entry in entries) {
            if (entry.split("|").size < 2) {
                valid = false
            }
        }
        if (!valid) {
            writeDebugLog("SELINE_READ_DOWNLOAD_URL 格式应为 <url>|<文件名>（多条用 ; 分隔）")
        } else {
            let stopEnv = probeEnv("SELINE_READ_DOWNLOAD_STOP_MS")
            let stopIndexEnv = probeEnv("SELINE_READ_DOWNLOAD_STOP_INDEX")
            let _ = spawn {=>
                sleep(1500 * Duration.millisecond)
                app.postToUi({=>
                    // 整个"启动 + 定时停止"都在 UI 线程内建：避免跨线程捕获可变变量
                    let ids = ArrayList<String>()
                    for (entry in entries) {
                        let parts = entry.trimAscii().split("|")
                        ids.add(state.startDownloadFromUrlForTest(parts[0].trimAscii(),
                            parts[1].trimAscii()))
                    }
                    if (!stopEnv.isEmpty()) {
                        let indexes = if (stopIndexEnv.isEmpty()) { "0" } else { stopIndexEnv }
                        for (rawIndex in indexes.split(",")) {
                            let index = Int64.parse(rawIndex)
                            if (index >= 0 && index < Int64(ids.size)) {
                                let stopId = ids[index]
                                let _ = spawn {=>
                                    sleep(Int64.parse(stopEnv) * Duration.millisecond)
                                    app.postToUi({=> state.stopDownload(stopId) })
                                }
                            }
                        }
                    }
                })
            }
        }
    }
    if ((probeEnv("SELINE_READ_BOOKLIST_DETAIL_LONG")) == "1") {
        // 边界验收：超长书单名/作者/描述的书单详情
        let _ = spawn {=>
            sleep(2000 * Duration.millisecond)
            app.postToUi({=> state.openLongBooklistDetailForTest() })
        }
    }
    if ((probeEnv("SELINE_READ_COMMENTS_LONG")) == "1") {
        // 边界验收：超长评论作者名 / 正文
        let _ = spawn {=>
            sleep(2000 * Duration.millisecond)
            app.postToUi({=> state.seedLongCommentsForTest() })
        }
    }
    if ((probeEnv("SELINE_READ_DETAIL_LONG")) == "1") {
        // 边界验收：极长书名/作者/简介的详情页
        let _ = spawn {=>
            sleep(2000 * Duration.millisecond)
            app.postToUi({=> state.openLongDetailForTest() })
        }
    }
    if ((probeEnv("SELINE_READ_LONG_TEXT")) == "1") {
        // 边界验收：极长标题/作者/描述，验证截断与换行
        state.seedLongTextForTest()
    }
    let blCountEnv = probeEnv("SELINE_READ_BOOKLISTS_COUNT")
    if (!blCountEnv.isEmpty() && (probeEnv("SELINE_READ_SCROLL_PERF_TARGET")) != "booklists") {
        // 独立生效：截图/审计只给条数不给滚动目标时也要能种出书单
        let blOnly = Int64.parse(blCountEnv)
        state.seedBooklistsForTest(count: blOnly)
        state.setRootTab(TAB_BOOKLISTS)
    }
    if ((probeEnv("SELINE_READ_SEED_AUDIT")) == "1") {
        // 验收：早/晚各记一次种子数据快照，检查有没有被异步加载覆盖
        let _ = spawn {=>
            sleep(2500 * Duration.millisecond)
            app.postToUi({=> state.logSeedAuditForTest("early") })
            sleep(6000 * Duration.millisecond)
            app.postToUi({=> state.logSeedAuditForTest("late") })
        }
    }
    if ((probeEnv("SELINE_READ_DOWNLOAD_STATES")) == "1") {
        // 验收：下载页所有状态并排（下载中/未知大小/0 字节/已停止/失败/长错误/完成/等待）
        state.seedDownloadStatesForTest()
    }
    if ((probeEnv("SELINE_READ_EMPTY_DATA")) == "1") {
        // 边界验收：0 条下载 / 0 个收藏 / 0 份书单，验证空态文案
        state.seedEmptyDataForTest()
    }
    let serverDlSeedEnv = probeEnv("SELINE_READ_SERVER_DOWNLOADS_SEED")
    if (!serverDlSeedEnv.isEmpty()) {
        // 验收：下载页「网站下载记录」种假数据（离线、稳定）。
        // 放在 EMPTY_DATA 之后：要能先清空本地下载、再单独种网站记录，
        // 验证"本地为空但网站有记录"的下载页分支。
        state.seedServerDownloadsForTest(count: Int64.parse(serverDlSeedEnv))
    }
    if ((probeEnv("SELINE_READ_FAVORITES_SEED")) == "1") {
        // 条数可调：默认 6 条在 1280 宽下只有 1 行，撑不满一屏 → 滚不动
        let seedCount = Int64.parse(probeEnv("SELINE_READ_FAVORITES_SEED_COUNT", fallback: "6"))
        state.seedFavoritesForTest(count: seedCount)
    }
    // 验收：下载历史（种入三条不同状态；persist=1 再落盘验证读回）
    if ((probeEnv("SELINE_READ_SMOKE_TOUR")) == "1") {
        state.runSmokeTourForTest()
    }
    if ((probeEnv("SELINE_READ_LOGIN_DIALOG")) == "1") {
        // 截图/验收：打开登录弹窗（不提交）
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=>
                state.openLoginDialog()
                writeDebugLog("probe: login dialog open=${state.loginDialogOpen.value}")
            })
        }
    }
    if ((probeEnv("SELINE_READ_PICK_FOLDER")) == "1") {
        // 验证原生目录选择框：打开下载设置并点「选择…」
        let _ = spawn {=>
            sleep(1200 * Duration.millisecond)
            app.postToUi({=>
                state.setRootTab(TAB_SETTINGS)
                state.selectSettingsTab(1)
                state.openFolderPicker()
                writeDebugLog("probe: folder picker requested")
            })
        }
    }
    if ((probeEnv("SELINE_READ_PROFILE_EDIT")) == "1") {
        // Screenshot check: account page with the profile-edit dialog open
        writeDebugLog("probe: profile edit requested")
        let _ = spawn {=>
            sleep(6000 * Duration.millisecond)
            app.postToUi({=>
                writeDebugLog("probe: profile edit posted, loggedIn=${state.loggedIn.value} " +
                    "name='${state.accountName.value}'")
                state.setRootTab(TAB_ACCOUNT)
                state.openProfileEdit()
                writeDebugLog("probe: profile edit open=${state.profileEditOpen.value} " +
                    "tab=${state.tab.value}")
            })
        }
    }

    if ((probeEnv("SELINE_READ_SERVER_DOWNLOADS")) == "1") {
        // Real-network check: server-side download history on the account page
        let _ = spawn {=>
            sleep(3500 * Duration.millisecond)
            app.postToUi({=>
                state.setRootTab(TAB_ACCOUNT)
                state.loadServerDownloads()
            })
        }
    }

    let forceTabEnv = probeEnv("SELINE_READ_FORCE_TAB")
    if (!forceTabEnv.isEmpty()) {
        // 截图用：可靠地停在某个页签（`--tab=` 走启动参数，这里用于探针中途切换）。
        // 延迟到窗口就绪后再设，避免和启动流程的页签初始化抢跑。
        let _ = spawn {=>
            sleep(800 * Duration.millisecond)
            app.postToUi({=> state.setRootTab(Int64.parse(forceTabEnv)) })
        }
    }
    let prefsEnv = probeEnv("SELINE_READ_VIEW_PREFS")
    if (!prefsEnv.isEmpty()) {
        if (prefsEnv == "set") {
            // 改视图偏好（会写 config.json）→ 重启后应保持
            state.cycleFavoritesSort()
            state.setDownloadFilter(2)
            state.cycleDownloadSort()
        }
        writeDebugLog("view prefs: favoritesSort=${state.favoritesSort.value} " +
            "downloadSort=${state.downloadSort.value} " +
            "downloadFilter=${state.downloadFilter.value}")
    }
    let dlSourceEnv = probeEnv("SELINE_READ_DOWNLOADS_SOURCE")
    if (!dlSourceEnv.isEmpty()) {
        // 截图/验收用：下载页分段切到「本地下载」(0) / 「网站下载」(1)
        state.setDownloadsSource(Int64.parse(dlSourceEnv))
    }
    let dlScrollEnv = probeEnv("SELINE_READ_DOWNLOAD_SCROLL")
    if (!dlScrollEnv.isEmpty()) {
        // 截图用：把下载列表滚到指定位置（验证窗口化后占位高度正确、没有空洞/错位）
        state.downloadsScroll.value = Float32.parse(dlScrollEnv)
    }
    let dlFilterEnv = probeEnv("SELINE_READ_DOWNLOAD_FILTER")
    if (!dlFilterEnv.isEmpty()) {
        // 诊断：下载页状态筛选（0 全部 / 1 进行中 / 2 已结束）
        state.downloadFilter.value = Int64.parse(dlFilterEnv)
    }
    if ((probeEnv("SELINE_READ_REMOVE_ACCOUNT")) == "1") {
        // screenshot only: open the delete-account confirmation (never confirm it)
        let _ = spawn {=>
            sleep(2000 * Duration.millisecond)
            app.postToUi({=>
                state.setRootTab(TAB_ACCOUNT)
                if (!state.accounts.value.isEmpty()) {
                    state.askRemoveAccount(state.accounts.value[0].userId)
                }
            })
        }
    }
    if ((probeEnv("SELINE_READ_CLEAR_RECORDS")) == "1") {
        // 截图用：种入下载记录并打开「清空记录」确认框
        state.seedDownloadHistoryForTest(extraCount: 6)
        state.setRootTab(TAB_DOWNLOADS)
        let _ = spawn {=>
            sleep(1500 * Duration.millisecond)
            app.postToUi({=> state.askClearFinishedDownloads() })
        }
    }
    let badgeEnv = probeEnv("SELINE_READ_ACCOUNT_BADGE")
    if (!badgeEnv.isEmpty()) {
        // 截图用：强制账号状态徽标（真实账号是普通已验证用户，平时不显示徽标）
        let _ = spawn {=>
            sleep(2500 * Duration.millisecond)
            app.postToUi({=>
                state.setRootTab(TAB_ACCOUNT)
                if (badgeEnv == "premium") {
                    state.accountPremium.value = true
                    state.accountConfirmed.value = true
                } else if (badgeEnv == "unconfirmed") {
                    state.accountPremium.value = false
                    state.accountConfirmed.value = false
                }
                writeDebugLog("account badge forced: '${state.accountStatusBadge()}'")
            })
        }
    }
    let downloadsSeedEnv = probeEnv("SELINE_READ_DOWNLOADS_SEED")
    if (!downloadsSeedEnv.isEmpty() && downloadsSeedEnv != "1") {
        // 验收：种入指定条数（压测下载页很多记录时的帧成本）
        state.seedDownloadHistoryForTest(extraCount: Int64.parse(downloadsSeedEnv))
    }
    if (downloadsSeedEnv == "1") {
        state.seedDownloadHistoryForTest()
    }
    if ((probeEnv("SELINE_READ_DOWNLOADS_PERSIST")) == "1") {
        state.persistDownloadsForTest()
    }
    // 只有真的设置过探针才算"探针运行"：普通 debug 运行要照常持久化配置/下载历史
    if (probeUsedInThisRun) {
        markProbeRunActive()
    }
}

/** release 构建里的空实现：调用点无需条件编译。 */
@When[!debug]
func applyDebugProbes(_: AppState, _: LaunchOptions, _: DesktopApp): Unit {}
