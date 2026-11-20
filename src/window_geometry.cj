/*
 * 窗口几何的"最后已知值"记录器。
 *
 * 为什么需要：退出时要保存窗口大小/位置，但那时窗口已经销毁、SDL 视频子系统也关了，
 * `app.windowPosition()` / `windowFlags()` 会直接抛
 * "SDL_GetWindowPosition failed: Video subsystem has not been initialized"（实测）。
 * 所以每帧（以及光标轮询线程里）先把几何抄下来，退出时只读这份快照。
 */
package seline_read

import chui.*

class WindowGeometryTracker {
    var width: Int64 = 0
    var height: Int64 = 0
    var x: Int64 = 0
    var y: Int64 = 0
    var maximized: Bool = false
    /** 是否至少成功抄到过一次（没抄到就别覆盖用户配置）。 */
    var valid: Bool = false

    /** 抄一次（失败就保留上一次的值：窗口销毁过程中调用是正常情况）。 */
    func capture(app: DesktopApp, logicalWidth: Float32, logicalHeight: Float32): Unit {
        if (logicalWidth < 1.0 || logicalHeight < 1.0) {
            return
        }
        try {
            let position = app.windowPosition()
            let flags = app.windowFlags()
            this.width = Int64(logicalWidth)
            this.height = Int64(logicalHeight)
            this.x = Int64(position.x)
            this.y = Int64(position.y)
            this.maximized = flags.maximized
            this.valid = true
        } catch (_: Exception) {
            ()  // 窗口销毁中/视频子系统已关：保留上一次的有效快照
        }
    }
}

/** 全局唯一快照（帧回调和退出逻辑共享）。 */
let windowGeometry = WindowGeometryTracker()

/**
 * 本次是不是"验收探针"运行（任意 SELINE_READ_* 开关生效）。
 *
 * 探针会改主题/缩放/假数据，退出时如果照常保存窗口几何，就会把用户的窗口大小写坏
 * （实测：为了截图临时跑一次，用户下次启动窗口就变了）。标记之后退出时跳过几何保存。
 */
var probeRunActive = false

/** 探针运行是否允许写用户 config（默认不允许；持久化验收显式开）。 */
var probeConfigWritesAllowed = false

/** 探针入口调用一次（debug 构建才编译进去）。 */
func markProbeRunActive(): Unit {
    probeRunActive = true
}

/** 持久化验收探针用：允许在探针运行里写 config（`SELINE_READ_ALLOW_CONFIG_WRITE=1`）。 */
func allowProbeConfigWrites(): Unit {
    probeConfigWritesAllowed = true
}

/** 这次写盘是否应该跳过（探针运行 + 没显式允许）。纯函数，便于单测。 */
func shouldSkipConfigWrite(probeRun: Bool, writesAllowed: Bool): Bool {
    probeRun && !writesAllowed
}