/*
 * Seline Read 的启动编排。
 *
 * 关键顺序（与 seline_bili 一致，也是框架的硬要求）：
 *   attachHiddenConsole → 阻塞式初始化 → 在原生线程上建窗口 → 跑帧循环
 *
 * 「阻塞式初始化」必须**在建窗口之前**完成：窗口会记下创建它的原生线程，
 * 之后拒绝别的线程轮询；而阻塞调用会让运行时把当前线程挪走。
 */
package seline_read

import std.convert.*
import std.env.getVariable
import std.runtime.{getGCCount, getGCTime, setGCThreshold}
import std.fs.{Path, exists}
import chui.*
import seline_ui.*
import seline_read.platform.*


/** 普通窗口态的圆角（最大化时框架会保留，后续可跟随窗口状态归零）。 */
let WINDOW_CORNER_RADIUS: Float32 = 12.0

/**
 * 启动参数解析结果。
 *
 * 单独建类型而不是三个局部变量：UI 闭包要捕获这些值，
 * 而仓颉不允许逃逸闭包捕获 `var`。
 */
class LaunchOptions {
    let shotPath: String
    let initialTab: Int64
    let searchKeyword: String
    let railOpen: Bool
    let login: Bool
    let downloadTarget: String
    let bookTarget: String
    let settleFrames: UInt64
    let booklistAutoOpen: Bool
    let openDownloadMenu: Bool
    let perf: Bool
    let gpuDriver: String
    let noVsync: Bool
    let zoom: Float32
    /** `--zoom=` 是否显式给出（否则用设置里存的值）。 */
    let zoomExplicit: Bool
    let plainWindow: Bool
    let blank: Bool
    /** 帧率上限（0 = 跟随 vsync / 不限）。 */
    let pacingFps: Int64
    /** 窗口初始逻辑尺寸（`--window=390x844` 验收手机视图）。 */
    let windowWidth: Int64
    let windowHeight: Int64
    /** 是否显式传了 `--window=WxH`（验收/测试用：不读也不写记住的窗口几何）。 */
    let windowExplicit: Bool

    init(shotPath: String, initialTab: Int64, searchKeyword: String, railOpen: Bool,
        login: Bool, downloadTarget: String, bookTarget: String, settleFrames: UInt64,
        booklistAutoOpen: Bool, openDownloadMenu: Bool, perf: Bool, gpuDriver: String,
        noVsync: Bool, zoom: Float32, zoomExplicit: Bool, plainWindow: Bool, blank: Bool,
        pacingFps: Int64,
        windowWidth: Int64, windowHeight: Int64, windowExplicit: Bool) {
        this.shotPath = shotPath
        this.initialTab = initialTab
        this.searchKeyword = searchKeyword
        this.railOpen = railOpen
        this.login = login
        this.downloadTarget = downloadTarget
        this.bookTarget = bookTarget
        this.settleFrames = settleFrames
        this.booklistAutoOpen = booklistAutoOpen
        this.openDownloadMenu = openDownloadMenu
        this.perf = perf
        this.gpuDriver = gpuDriver
        this.noVsync = noVsync
        this.zoom = zoom
        this.zoomExplicit = zoomExplicit
        this.plainWindow = plainWindow
        this.blank = blank
        this.pacingFps = pacingFps
        this.windowWidth = windowWidth
        this.windowHeight = windowHeight
        this.windowExplicit = windowExplicit
    }
}

/** 解析验收开关（不影响正常使用）。 */
func parseLaunchOptions(args: Array<String>): LaunchOptions {
    var shotPath = ""
    // -1 = 没指定；0 是合法值（首页）。不能用 0 当哨兵，否则 `--tab=0` 会被当成
    // "没指定"，启动逻辑就分不清"显式首页"和"默认首页"（截图矩阵踩过）。
    var initialTab: Int64 = -1
    var keyword = ""
    var railOpen = false
    var login = false
    var downloadTarget = ""
    var bookTarget = ""
    var settleFrames: UInt64 = UInt64(720)
    var booklistAutoOpen = false
    var openDownloadMenu = false
    var perf = false
    var gpuDriver = ""
    var noVsync = false
    var zoom: Float32 = 1.0
    var zoomExplicit = false
    var plainWindow = false
    var blank = false
    var pacingFps: Int64 = 0  // 0 = 默认 60fps；-1 = device(vsync)；>0 = 指定 fps
    // 窗口初始尺寸（手机视图验收：`--window=390x844`）
    var windowWidth: Int64 = 1280
    var windowHeight: Int64 = 820
    var windowExplicit = false
    for (arg in args) {
        // 验收用：把渲染器后备缓冲导出成 PNG，拍完自动关窗
        if (arg.startsWith("--shot=")) {
            shotPath = arg[7..]
        }
        if (arg.startsWith("--tab=")) {
            let parsed = Int64.parse(arg[6..])
            // 越界的页签会被 setRootTab 悄悄夹回首页（实测 --tab=8 截图白跑一次）：
            // 这里直接告警并忽略，日志里能看出是参数写错了而不是程序坏了
            if (parsed < 0 || parsed > TAB_ACCOUNT) {
                writeDebugLog("ignore --tab=${parsed}: only 0..${TAB_ACCOUNT} are valid")
                initialTab = -1
            } else {
                initialTab = parsed
            }
        }
        // 验收用：启动后直接执行一次搜索
        if (arg.startsWith("--search=")) {
            keyword = arg[9..]
        }
        // 验收用：启动即展开侧栏
        if (arg == "--rail") {
            railOpen = true
        }
        // 验收：用 ZLIB_TEST_EMAIL / ZLIB_TEST_PASSWORD 自动登录
        if (arg == "--login") {
            login = true
        }
        // 验收：`--download=<id>|<hash>` 直接走下载路径
        if (arg.startsWith("--download=")) {
            downloadTarget = arg[11..]
        }
        // 验收：`--book=<id>|<hash>` 直接打开详情页
        if (arg.startsWith("--book=")) {
            bookTarget = arg[7..]
        }
        // 验收：截图前等待的帧数（网络/解码慢时可加大）
        if (arg.startsWith("--settle=")) {
            settleFrames = UInt64.parse(arg[9..])
        }
        // 验收：书单列表第一次加载成功后自动打开第一份
        if (arg == "--bl-open") {
            booklistAutoOpen = true
        }
        // 验收：直接展开下载版本菜单（配合 --book=）
        if (arg == "--dl-menu") {
            openDownloadMenu = true
        }
        // 验收：打印帧耗时统计（HOME/DETAIL 卡顿排查）
        if (arg == "--perf") {
            perf = true
        }
        // 验收：强制 SDL 渲染驱动（direct3d11 / direct3d12 / vulkan / software）
        if (arg.startsWith("--gpu=")) {
            gpuDriver = arg[6..]
        }
        // 验收：帧率上限（例：--pacing=60）。用于对比"高帧率但显示抖动"的情况
        if (arg.startsWith("--pacing=")) {
            let value = Int64.parse(arg.replace("--pacing=", ""))
            // "--pacing=0" 表示回到 device（跟随 vsync），其余正数表示指定帧率
            pacingFps = if (value == 0) { -1 } else { value }
        }
        // 验收：关闭 vsync（测真实渲染耗时 / 滚动跟手）
        if (arg == "--novsync") {
            noVsync = true
        }
        // 验收：UI 缩放（影响后备像素量，用于诊断渲染成本）
        if (arg.startsWith("--zoom=")) {
            zoom = Float32.parse(arg[7..])
            zoomExplicit = true
        }
        // 诊断：退化为系统边框普通窗口（排查无边框/圆角软合成成本）
        if (arg == "--plain-window") {
            plainWindow = true
        }
        // 诊断：只画一个空根节点，测渲染地板
        if (arg == "--blank") {
            blank = true
        }
        // `--window=390x844`：按逻辑像素建窗口（验收手机视图 / 响应式断点）
        if (arg.startsWith("--window=")) {
            let parts = arg.replace("--window=", "").split("x")
            if (parts.size >= 2) {
                windowWidth = Int64.parse(parts[0])
                windowHeight = Int64.parse(parts[1])
                windowExplicit = true
            }
        }
    }
    LaunchOptions(shotPath, initialTab, keyword, railOpen, login, downloadTarget, bookTarget,
        settleFrames, booklistAutoOpen, openDownloadMenu, perf, gpuDriver, noVsync, zoom,
        zoomExplicit, plainWindow, blank,
        pacingFps, windowWidth, windowHeight, windowExplicit)
}

/**
 * 压测用帧追踪计数器（闭包不能捕获 var，用对象字段）。
 *
 * `SELINE_READ_FRAME_TRACE=1` + `--perf` 时，每帧往调试日志写一行
 * `F <帧号> <帧间隔ms>`，`scripts/stress_pages.ps1` 读它算 p95/p99。
 */
class FrameTraceState {
    var tick: Int64 = 0
}

/** 帧耗时统计（`--perf` 时启用）：用于证明/回归性能优化。 */


/** UI 线程异常结束（启动失败或中途崩溃）：用于给进程一个非 0 退出码。 */
var uiThreadFailed = false

main(args: Array<String>): Int64 {
    let options = parseLaunchOptions(args)
    // GC 阈值放宽到 1GB。
    //
    // 实测（同一版本重复 3 轮，取中位数，`--perf` 逐帧统计）：
    //   默认阈值：>100ms 的卡顿帧 8 个，最坏帧 789ms
    //   1GB 阈值：>100ms 的卡顿帧 4 个，最坏帧 349ms，内存 471→488MB（几乎不变）
    // 剩余的大帧是 GC 停顿（都落在绘制相里，构建/布局都只有 0.2/0.5ms），
    // 放宽阈值让它少触发、单次也更容易被摊平。
    setGCThreshold(1073741824)
    // 第一件事：挂隐藏控制台，让将来可能的子进程有得继承，不闪黑框
    attachHiddenConsole()

    let state = AppState()
    diagSessionStart()
    // 下载日志：早一点打开（顺便把下载用的 HTTP 超时设置好在共享客户端之前）
    ensureDownloadLog()
    state.prepareImageStore()
    // 启动第一步：只读本地配置/账号（**不做任何网络**），窗口立刻能出来
    writeDebugLog("bootstrap: begin")
    try {
        state.bootstrapLocal()
    } catch (failure: Exception) {
        writeDebugLog("bootstrap failed: ${failure.message}")
        state.error.value = "初始化失败：${failure.message}"
    }
    writeDebugLog("bootstrap: local done")
    if (options.initialTab >= 0) {
        state.setRootTab(options.initialTab)
    } else {
        // 不恢复上次页签：用户要求每次启动都从首页开始。
        // （`--tab=` 仍然生效，截图/验收要走指定页签时用它。）
        state.setRootTab(TAB_HOME)
    }
    writeDebugLog("startup: popular=${state.popular.value.size} tab=${state.tab.value}")

    // 之后全部跑在专用原生线程上
    runUiOnNativeThread({=>
        try {
        // 可选：强制渲染驱动（默认让 SDL 自选；本机疑似落到 software 渲染）
        var hintSettings: Array<SdlHintSetting> = []
        if (!options.gpuDriver.isEmpty()) {
            hintSettings = [SdlHintSetting(SdlHint.CustomHint("SDL_RENDER_DRIVER"),
                options.gpuDriver)]
            writeDebugLog("render driver hint: ${options.gpuDriver}")
        }
        // 字体：JetBrains Mono（拉丁/数字）+ HarmonyOS Sans SC（中文回退）
        registerSelineFonts()
        // 第二层兜底：emoji（真实书单名常见）。注册成功就不必在显示层删字符。
        let emojiFallback = installEmojiFallbackFont()
        setDisplayFallbackFontInstalled(emojiFallback)
        writeDebugLog("emoji fallback font: ${emojiFallback}")
        let app = DesktopApp(
            windowSpecFor(options),
            theme: selineChuiTheme(),

            hints: hintSettings,
            // 验收用：`--shot=<path>` 由框架在 present 之后从渲染器后备缓冲读回像素，
            // 与窗口是否在前台、有没有被遮挡无关；拍完自动关窗。
            // 帧节奏：默认锁 60fps。
            // 实测本机 vsync 不生效（present 只耗时 0.6ms，循环会飙到 80~240fps）：
            //   device  : avg 12.3ms p95 16 **max 32ms（偶发双倍间隔 = 肉眼可见的顿一下）** CPU 102%
            //   Fixed60 : avg 17.3ms p95 18 **max 18ms（间隔稳定）** CPU 46%
            // 固定 60fps 的帧间隔稳定、CPU 减半，动画不再有"双倍间隔"的抖动。
            // `--pacing=FPS` 覆盖；`--pacing=0` 回到 device（跟随 vsync）。
            framePacing: if (options.pacingFps > 0) {
                Some(FramePacing.Fixed(UInt32(options.pacingFps)))
            } else if (options.pacingFps == 0) {
                Some(FramePacing.Fixed(UInt32(60)))
            } else {
                Option<FramePacing>.None
            },
            capture: if (options.shotPath.isEmpty()) {
                Option<DesktopCaptureRequest>.None
            } else {
                Some(DesktopCaptureRequest(options.shotPath, settleFrames: options.settleFrames))
            }
        )
        // 最小尺寸放到"手机档"：窗口拖窄到 720 以下会自动切手机布局
        //（左侧竖排页签换成底部悬浮胶囊），所以不能再锁 900 宽。
        app.setMinimumSize(Int32(MIN_WINDOW_WIDTH), Int32(MIN_WINDOW_HEIGHT))
        // 任务栏/窗口图标：从 assets/SR.png 读入 PNG Surface
        let iconPath = state.iconPath()
        if (!iconPath.isEmpty()) {
            try {
                app.setWindowIcon(SdlSurface.loadPng(iconPath))
                writeDebugLog("window icon: ${iconPath}")
            } catch (failure: Exception) {
                writeDebugLog("window icon failed: ${failure.message}")
            }
        } else {
            writeDebugLog("window icon: asset missing")
        }
        state.attach(app)
        // 下载历史为空但目录里有书：app 就绪后自动登记一次（postToUi 需要 app）
        state.autoScanDownloadDirOnce()

        // 窗口摆到主显示器可用区域正中（以前由系统默认放在右下角）
        centerWindowOnDisplay(app, options)
        applySavedWindowState(app, options)
        startResizeCursorLoop(state)
        // 启动第二步：窗口已经能显示，网络（建客户端/首屏）放到后台补
        state.startBackgroundBootstrap()
        // 启动期验收/诊断探针（仅 debug 构建编译进去）
        applyDebugProbes(state, options, app)

        writeDebugLog("window ready")
        // 压测探针：`--perf` 时逐帧记录帧间隔（scripts/stress_pages.ps1 用）
        let frameTrace = options.perf
        let traceState = FrameTraceState()
        let perf = PerfStats(options.perf)

        app.run {
            // FrameHandler 必须在根部且每帧都跑：侧栏弹簧只在帧回调里推进。
            // 缺了这层，点「展开侧栏」永远不会动。
            // 只在「侧栏动画中 / 验收截图 / perf」时持续请求帧：
            // 静态页面交给 chui 的脏帧机制，避免空转重绘整棵树（首页 100 张卡
            // 每帧重绘会直接吃满 CPU）。
            FrameHandler(onFrame: {info =>
                traceState.tick += 1
                // 比 30ms 轮询更及时：用户拖完窗口立刻关闭也不会漏掉
                windowGeometry.capture(app, SELINE_WINDOW.width, SELINE_WINDOW.height)
                // 最大化时窗口贴屏幕边缘：圆角会露出一圈桌面底色，这里跟着状态归零/恢复
                syncWindowCornerRadius(app)
                // 手动测试诊断：慢帧逐帧记录 + 每秒心跳（见 src/diag.cj）
                diagFrame(state, traceState.tick, Float32(info.deltaMs))
                if (frameTrace) {
                    // 顺带记 GC 计数/耗时：慢帧到底是不是 GC 造成的，这行能直接算出来
                    writeDebugLog("F ${traceState.tick} ${info.deltaMs} gcc=${getGCCount()} " +
                        "gct=${getGCTime()}")
                }
                state.lastFrameDeltaMs = Float32(info.deltaMs)
                state.beginFrameTextureBudget()
                state.beginFrameTextBudget()
                railAdvance(state, Float32(info.deltaMs))
                perf.onFrame(Float32(info.deltaMs))
            }, keepsAlive: {=>
                railAnimating(state) || options.perf || !options.shotPath.isEmpty()
            }) {
                // 主题过渡：这一帧按目标主题构建（构建期抓到的颜色才会跟着揭示走）
                state.prepareThemeBuild()
                if (options.blank) {
                    VStack { }.fillWidth().fillHeight()
                } else {
                    appShell(state)
                }
            }
        }
        writeDebugLog("window closed")
        // 先记窗口几何再关：下次启动恢复大小/位置/最大化
        saveWindowGeometry(app, options)
        perf.summary()
        state.shutdown()
        // 直接结束进程，不走「main 返回 → Cangjie 运行时线程收尾」这条路径：
        // 退出时仍有 spawn 出去的后台线程存活，运行时回收线程时会在
        // libcangjie-runtime 的 CJ_CJThreadFree 里踩到已释放内存
        // （0xc0000374 / 0xc0000005，PageHeap 抓包已确认）。
        // 窗口/纹理/渲染器已由 chui 在 window.close() 之前释放。
        terminateSelf(0)
        } catch (failure: Exception) {
            writeDebugLog("ui thread failed: ${failure.message}")
            uiThreadFailed = true
        }
    })
    // UI 线程异常返回非 0：否则"启动失败/中途崩"和"用户正常关窗"从外部看一模一样
    if (uiThreadFailed) {
        return 1
    }
    0
}

/** 窗口规格：默认无边框 + 透明圆角（自绘标题栏）；`--plain-window` 用系统边框做诊断。 */
/**
 * 把窗口默认尺寸收敛到「显示器可用区域」内（逻辑像素）。
 *
 * 高分屏（如 150%/200% 缩放）下 1280x820 的逻辑尺寸会换算成超过屏幕物理尺寸的
 * 窗口，底部/右侧被裁掉；这里按 `可用物理尺寸 / DPI 缩放` 算出可用逻辑尺寸，
 * 留 6% 边距后取较小值。查不到显示器信息时退回原尺寸。
 */
func fitWindowToDisplay(width: Float32, height: Float32): (Float32, Float32) {
    try {
        let info = primaryDisplayInfo()
        let scale = if (info.geometry.contentScale > Float32(0.1)) {
            info.geometry.contentScale
        } else {
            Float32(1.0)
        }
        let usableW = info.geometry.usableBounds.w / scale
        let usableH = info.geometry.usableBounds.h / scale
        if (usableW <= Float32(1.0) || usableH <= Float32(1.0)) {
            return (width, height)
        }
        let margin: Float32 = Float32(0.94)
        var fitW = width
        var fitH = height
        let maxW = usableW * margin
        let maxH = usableH * margin
        if (fitW > maxW) {
            fitW = maxW
        }
        if (fitH > maxH) {
            fitH = maxH
        }
        writeDebugLog("window fit: usable=${usableW}x${usableH} logical -> ${fitW}x${fitH}")
        (fitW, fitH)
    } catch (_: Exception) {
        (width, height)
    }
}
/** 把窗口摆到主显示器可用区域的正中（坐标是物理像素）。 */
func centerWindowOnDisplay(app: DesktopApp, options: LaunchOptions): Unit {
    try {
        // 上次的位置还在（且当时不是最大化）：直接还原，别把用户摆好的窗口挪走
        let saved = readWindowSettings()
        // 上次是最大化：不用摆位置（applySavedWindowState 会直接最大化）
        if (!options.windowExplicit && saved.maximized) {
            return
        }
        if (!options.windowExplicit && saved.hasPosition && !saved.maximized) {
            app.setWindowPosition(Int32(saved.x), Int32(saved.y))
            writeDebugLog("window position restored: (${saved.x}, ${saved.y})")
            return
        }
        let info = primaryDisplayInfo()
        let scale = if (info.geometry.contentScale > Float32(0.1)) {
            info.geometry.contentScale
        } else {
            Float32(1.0)
        }
        let (logicalW, logicalH) = if (options.plainWindow) {
            fitWindowToDisplay(1200.0, 780.0)
        } else {
            fitWindowToDisplay(1280.0, 820.0)
        }
        let windowW = Float32(Int32(logicalW)) * scale
        let windowH = Float32(Int32(logicalH)) * scale
        let area = info.geometry.usableBounds
        let x = Int32(area.x + (area.w - windowW) * Float32(0.5))
        let y = Int32(area.y + (area.h - windowH) * Float32(0.5))
        app.setWindowPosition(x, y)
        writeDebugLog("window centered: (${x}, ${y}) window=${windowW}x${windowH} area=${area.w}x${area.h}")
    } catch (_: Exception) {
        ()
    }
}

/** 最大化时的圆角：贴屏幕边缘，圆角会露出一圈桌面底色，所以归零。 */
func cornerRadiusFor(maximized: Bool): Float32 {
    if (maximized) {
        0.0
    } else {
        WINDOW_CORNER_RADIUS
    }
}

/** 上次应用的圆角状态（None = 还没应用过）。 */
private var lastCornerMaximized: Option<Bool> = None

/** 最大化/还原切换时同步窗口圆角（每帧调用，只在变化时真正下发）。 */
func syncWindowCornerRadius(app: DesktopApp): Unit {
    let live = windowGeometry
    if (!live.valid) {
        return
    }
    let maximized = live.maximized
    let changed = match (lastCornerMaximized) {
        case Some(previous) => previous != maximized
        case None => true
    }
    if (!changed) {
        return
    }
    lastCornerMaximized = Some(maximized)
    let radius = cornerRadiusFor(maximized)
    try {
        let _ = app.setWindowCornerRadius(radius)
        writeDebugLog("window corner radius -> ${radius} maximized=${maximized}")
    } catch (failure: Exception) {
        writeDebugLog("window corner radius failed: ${failure.message}")
    }
}

/** 上次退出时是最大化：启动后恢复最大化。 */
func applySavedWindowState(app: DesktopApp, options: LaunchOptions): Unit {
    if (options.windowExplicit || options.plainWindow) {
        return
    }
    let saved = readWindowSettings()
    if (saved.maximized) {
        try {
            app.toggleMaximizeWindow()
            writeDebugLog("window maximized (restored)")
        } catch (failure: Exception) {
            // 恢复最大化失败不该拖垮整个启动流程（外层 catch 会直接结束 UI 线程）
            writeDebugLog("window maximize failed: ${failure.message}")
        }
    }
}

/**
 * 退出时把窗口几何写回 config.json。
 *
 * 截图/验收运行（`--shot` / `--window=` / `--plain-window`）不写：否则测试用的
 * 390x844 之类的尺寸会被记住，污染用户下次启动。
 *
 * 最大化时**不覆盖**尺寸/位置：记的是"还原后"的几何；否则下次从最大化还原会得到
 * 一个铺满屏幕的怪窗口。
 */
func saveWindowGeometry(app: DesktopApp, options: LaunchOptions): Unit {
    if (!options.shotPath.isEmpty() || options.windowExplicit || options.plainWindow) {
        return
    }
    // 验收探针运行不是"用户正常使用"：别把临时窗口大小/位置写给用户
    if (probeRunActive) {
        writeDebugLog("window geometry skipped: probe run")
        return
    }
    try {
        // 窗口已经关掉、SDL 视频子系统已释放：只能读每帧抄下来的快照
        let live = windowGeometry
        if (!live.valid) {
            writeDebugLog("window geometry skipped: no captured geometry")
            return
        }
        let previous = readWindowSettings()
        let settings = WindowSettings()
        if (live.maximized) {
            settings.width = previous.width
            settings.height = previous.height
            settings.x = previous.x
            settings.y = previous.y
            settings.hasPosition = previous.hasPosition
        } else {
            settings.width = live.width
            settings.height = live.height
            settings.x = live.x
            settings.y = live.y
            settings.hasPosition = true
        }
        settings.maximized = live.maximized
        writeWindowSettings(settings)
        writeDebugLog("window geometry saved: ${settings.width}x${settings.height} " +
            "at (${settings.x}, ${settings.y}) max=${settings.maximized}")
    } catch (failure: Exception) {
        writeDebugLog("window geometry save failed: ${failure.message}")
    }
}

func windowSpecFor(options: LaunchOptions): WindowSpec {
    if (options.plainWindow) {
        let (plainW, plainH) = fitWindowToDisplay(1200.0, 780.0)
        return WindowSpec("Seline Read", Int32(plainW), Int32(plainH), resizable: true,
            frameless: false, decorated: true, transparent: false, cornerRadius: 0.0,
            scaling: Some(WindowScaleSettings(followSystem: true, zoom: 1.0)),
            supersample: 1, vsync: true)
    }
    // 上次退出时的窗口尺寸（`--window=` 显式指定时以命令行为准）
    let saved = readWindowSettings()
    var wantW = Float32(options.windowWidth)
    var wantH = Float32(options.windowHeight)
    if (!options.windowExplicit && saved.width > 0 && saved.height > 0) {
        wantW = Float32(saved.width)
        wantH = Float32(saved.height)
    }
    // 缩放：命令行 `--zoom=` 优先，否则用设置里存的值（0 或缺省按 100%）
    var zoom = options.zoom
    if (!options.zoomExplicit) {
        let savedZoom = readAppConfig(configFilePath()).display.uiScale
        if (savedZoom >= 1.0 && savedZoom <= 2.0) {
            zoom = Float32(savedZoom)
        }
    }
    writeDebugLog("window zoom: ${zoom}")
    let (fitW, fitH) = fitWindowToDisplay(wantW, wantH)
    WindowSpec("Seline Read", Int32(fitW), Int32(fitH),
        // 自绘标题栏：系统不能再画一条
        frameless: true,
        cornerRadius: WINDOW_CORNER_RADIUS,
        scaling: Some(WindowScaleSettings(followSystem: true, zoom: zoom)),
        supersample: 1,
        vsync: !options.noVsync)
}
/**
 * 找一份覆盖较广的 CJK 字体做回退（缺字时自动用它补）。
 *
 * 顺序：`SELINE_READ_FALLBACK_FONT` → 程序旁 `assets/fonts/` → Windows 自带字体。
 * 找不到返回 None（保持框架默认行为，不影响启动）。
 */
/**
 * 注册 emoji 兜底字体（Windows 自带的 Segoe UI Emoji），返回是否注册成功。
 *
 * 为什么需要：真实 Z-Library 书单名大量带 emoji（🌱🍀🔥…），当前主题字体没有对应字形，
 * SDL_ttf 会画成豆腐块 □。中文字体占 application family，emoji 放到 bundled fallback，
 * 字体链变成 explicit(JetBrains) → application(Harmony) → bundled(emoji) → 系统，
 * 中文字形不会被 emoji 字体抢走。
 */
func installEmojiFallbackFont(): Bool {
    let fontDir = match (getVariable("WINDIR")) {
        case Some(value) => "${value}\\Fonts"
        case None => "C:\\Windows\\Fonts"
    }
    let candidates = ["seguiemj.ttf", "seguisym.ttf"]
    for (name in candidates) {
        let path = "${fontDir}\\${name}"
        if (!exists(Path(path))) {
            continue
        }
        Fonts.register(EMOJI_FALLBACK_FAMILY, path)
        Fonts.registerBundledFallback(path)
        return true
    }
    false
}

/**
 * 注册应用字体：JetBrains Mono 作拉丁/数字主字体，HarmonyOS Sans SC 作中文回退。
 *
 * 主题里 `SelineTheme.fontFamily` 已指定拉丁 family；这里只负责把
 * ttf 注册成该 family，并把中文字体放进 chui 的 bundled fallback 槽。缺文件时保持
 * 系统字体，不影响启动。
 */
func registerSelineFonts(): Unit {
    let fontDirs = [
        "assets/fonts",
        Path("target").join("release").join("bin").join("assets").join("fonts").toString(),
        "target/debug/bin/assets/fonts",
        "../assets/fonts"
    ]
    var latinPath = ""
    for (dir in fontDirs) {
        let path = Path(dir).join("JetBrainsMono-Regular.ttf").toString()
        if (exists(Path(path))) {
            latinPath = path
            break
        }
    }
    if (!latinPath.isEmpty()) {
        Fonts.register(SELINE_FONT_LATIN, latinPath)
        writeDebugLog("font latin: ${latinPath}")
    } else {
        writeDebugLog("font latin: none (fallback to system)")
    }
    // 中文字体必须显式落到「应用 family」：字体链为
    // explicit(JetBrains) → application(Harmony) → bundled(emoji) → system，
    // 这样英文命中 JetBrains，中文一定会先命中 Harmony，而不是掉到系统字体。
    match (resolveFallbackFont()) {
        case Some(path) =>
            Fonts.register(SELINE_FONT_CJK, path)
            Fonts.useApplicationFamily(SELINE_FONT_CJK)
            writeDebugLog("font cjk: ${path}")
        case None => writeDebugLog("font cjk: none (fallback to system)")
    }
}

func resolveFallbackFont(): ?String {
    let custom = customFallbackFont()
    let candidates = [
        custom,
        // 可变字重字体：粗体走文件内真正的 Bold 命名实例，避免静态 Regular 被合成粗体撑粗
        Path("assets").join("fonts").join("HarmonyOS_Sans_SC.ttf").toString(),
        Path("target").join("release").join("bin").join("assets").join("fonts")
            .join("HarmonyOS_Sans_SC.ttf").toString(),
        Path("assets").join("fonts").join("HarmonyOS_Sans_SC_Regular.ttf").toString(),
        Path("target").join("release").join("bin").join("assets").join("fonts")
            .join("HarmonyOS_Sans_SC_Regular.ttf").toString(),
        "C:\\Windows\\Fonts\\HarmonyOS_Sans_SC_Regular.ttf",
        "C:\\Windows\\Fonts\\msyh.ttc",
        "C:\\Windows\\Fonts\\msyhbd.ttc",
        "C:\\Windows\\Fonts\\simhei.ttf",
        "C:\\Windows\\Fonts\\simsun.ttc",
        "C:\\Windows\\Fonts\\Deng.ttf"
    ]
    for (candidate in candidates) {
        if (!candidate.isEmpty() && exists(Path(candidate))) {
            return Some(candidate)
        }
    }
    None<String>
}

