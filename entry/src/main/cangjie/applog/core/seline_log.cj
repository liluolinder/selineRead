/**
 * 应用自己的日志器：实现 `stdx.log.Logger`，输出到可配置的 `OutputStream`。
 *
 * 与 `zlibraryAPI4CJ` 的 `ZlibLogger` 是**同一套设计**：都是 `Logger` 子类、
 * 都有静态的 `sink`（`OutputStream`）与 `configure`（段开关）。所以接入方式
 * 完全一致——想写文件就给两边的 `sink` 各塞一个 `File`：
 *
 * ```cangjie
 * let file = File(Path("logs/app.log"), OpenMode.Append)
 * SelineLog.sink = file          // 应用自己的日志
 * ZlibLogger.sink = file         // zlibrary 的日志（另一个库，各自配置）
 * ```
 *
 * 与 `ZlibLogger` 的区别只在「谁用」：`SelineLog` 是应用层日志，
 * `ZlibLogger` 属于 zlibraryAPI4CJ 库，两者的级别与格式开关互不影响。
 *
 * ## 输出格式
 *
 * ```text
 * [时间][库名字][模块][级别] 消息 key="value"
 * ```
 *
 * 每一段可用 [SelineLog.configure] 关掉。
 */
package ohos_app_cangjie_entry.applog.core

import std.io.OutputStream
import std.time.*
import stdx.log.*
import ohos.ark_interop_macro.*
import ohos.ark_interop.*

/** 段位定义：每一位对应格式里的一段。 */
let FIELD_TIME: UInt8 = 1

let FIELD_LIBRARY: UInt8 = 2

let FIELD_MODULE: UInt8 = 4

let FIELD_LEVEL: UInt8 = 8

class AttrTextWriter <: LogWriter & ToString {
    private let sb = StringBuilder()

    init() {}

    public func writeBool(v: Bool): Unit {
        sb.append(v)
    }

    public func writeInt(v: Int64): Unit {
        sb.append(v)
    }

    public func writeFloat(v: Float64): Unit {
        sb.append(v)
    }

    public func writeString(v: String): Unit {
        sb.append(v)
    }

    public func writeNone(): Unit {
        sb.append("none")
    }

    public func writeDateTime(v: DateTime): Unit {
        sb.append(v.toString())
    }

    public func writeDuration(v: Duration): Unit {
        sb.append(v.toString())
    }

    public func writeException(v: Exception): Unit {
        sb.append(v.message)
    }

    public func writeKey(v: String): Unit {
        sb.append(v)
    }

    public func writeValue(v: LogValue): Unit {
        v.writeTo(this)
    }

    public func startArray(): Unit {
        sb.append("[")
    }

    public func endArray(): Unit {
        sb.append("]")
    }

    public func startObject(): Unit {
        sb.append("{")
    }

    public func endObject(): Unit {
        sb.append("}")
    }

    public func writeSeparator(): Unit {
        sb.append(" ")
    }

    public func writeTypeName(name: String): Unit {
        sb.append(name)
    }

    public func toString(): String {
        sb.toString()
    }
}

/**
 * 本应用的 logger 实现。
 *
 * 静态部分是全局配置（`sink` / `level` / `configure`），[forModule] 按模块取实例；
 * 实例实现 `Logger` 协议，因此可以直接喂给任何接受 `Logger` 的 API。
 */

public class SelineLog <: Logger {

    /** 库名字，固定 `seline`（格式的 `[库名]` 段）。 */
    private static let LIB_NAME: String = "APP"

    /** 日志的落点。默认空流（丢弃）。 */
    private static var currentSink: OutputStream = AppLogStream()

    /** 级别过滤。默认 INFO（接上落点就有输出）。 */
    private static var currentLevel: LogLevel = LogLevel.INFO

    /** 显示哪些段。默认全显示。 */
    private static var currentFields: UInt8 = 15

    /** 模块名（格式的 `[模块]` 段）。 */
    private var moduleValue: String

    /** 实例级别；`withAttrs` 派生时沿用。 */
    private var levelValue: LogLevel

    /**
     * 取默认模块（`app`）的实例。
     *
     * 一般用 [forModule] 直接拿带模块名的 logger。
     */
    public init() {
        this.moduleValue = "app"
        this.levelValue = LogLevel.INFO
    }

    private init(module: String, level: LogLevel) {
        this.moduleValue = module
        this.levelValue = level
    }

    // ---------- 全局配置 ----------

    /**
     * 日志落点。默认接到 `AppLog`（hilog），所以不配置也能在 `hdc hilog` 看到；
     * 想写文件就给一个 `File`，想关掉就给 [NullOutputStream]。
     *
     * **所有权归调用方**：库不关闭它、也不替它缓冲。
     *
     * ```cangjie
     * import std.fs.{File, OpenMode, Path, exists, Directory}
     *
     * let directory = Path("logs")
     * if (!exists(directory)) {
     *     Directory.create(directory, recursive: true)   // 目录要先建
     * }
     * SelineLog.sink = File(directory.join("app.log"), OpenMode.Append)
     * ```
     */
    public static mut prop sink: OutputStream {
        get() {
            currentSink
        }
        set(value) {
            currentSink = value
        }
    }

    /**
     * 全局级别：读就是当前级别，写就是开关。
     *
     * 之所以叫 `defaultLevel` 而不是 `level`：`Logger` 已经定义了同名的实例属性
     * `level`，仓颉不允许静态成员与非静态成员同名。新取的实例级别由它初始化。
     */
    public static mut prop defaultLevel: LogLevel {
        get() {
            currentLevel
        }
        set(value) {
            currentLevel = value
        }
    }

    /**
     * 日志当前是否真的会输出（级别未关）。
     *
     * 名字不能叫 `enabled`：`Logger` 基类已有同名成员，静态成员不允许与之重名。
     */
    public static prop logEnabled: Bool {
        get() {
            currentLevel != LogLevel.OFF
        }
    }

    /**
     * 按模块取一个 logger，级别跟随全局 [defaultLevel]。
     *
     * ```cangjie
     * SelineLog.forModule("ui").info("页面加载完成")
     * ```
     */
    public static func forModule(module: String): Logger {
        SelineLog(module, currentLevel)
    }

    /**
     * 配置日志行的四个可选项，全部是具名参数。
     *
     * ```cangjie
     * SelineLog.configure(time: true, library: true, module: true, level: true)  // 全开
     * SelineLog.configure(time: false, library: true, module: true, level: true) // 去掉时间
     * ```
     *
     * 关掉的段连同方括号一起去掉，不会留下空壳。
     */
    public static func configure(time!: Bool, library!: Bool, module!: Bool, level!: Bool): Unit {
        var value: UInt8 = 0
        if (time) {
            value |= FIELD_TIME
        }
        if (library) {
            value |= FIELD_LIBRARY
        }
        if (module) {
            value |= FIELD_MODULE
        }
        if (level) {
            value |= FIELD_LEVEL
        }
        currentFields = value
    }

    // ---------- 实例（Logger 协议） ----------

    /** 模块名。 */
    public func module(): String {
        moduleValue
    }

    public mut prop level: LogLevel {
        get() {
            levelValue
        }
        set(value) {
            levelValue = value
        }
    }

    public func withAttrs(attrs: Array<Attr>): Logger {
        SelineLog(moduleValue, levelValue)
    }

    /** 渲染并写出；`Logger` 的所有便捷方法都汇聚到这里。 */
    public func log(record: LogRecord): Unit {
        if (levelValue == LogLevel.OFF || record.level == LogLevel.OFF || record.level < levelValue) {
            return
        }
        let line = render(record.level, record.message, record.time, record.attrs)
        try {
            currentSink.write(line.toArray())
            currentSink.flush()
        } catch (_: Exception) {
            // 日志故障不能影响业务主流程
            ()
        }
    }

    public func isClosed(): Bool {
        false
    }

    public func close(): Unit {}

    // ---------- 内部 ----------

    /** 拼成 `[时间][库名][模块][级别] 消息 key="value"`，逐段按开关取舍。 */
    private func render(level: LogLevel, message: String, time: DateTime, attrs: Array<Attr>): String {
        let sb = StringBuilder()
        if (shows(FIELD_TIME)) {
            sb.append("[")
            sb.append(LogFormat.time(time))
            sb.append("]")
        }
        if (shows(FIELD_LIBRARY)) {
            sb.append("[")
            sb.append(LIB_NAME)
            sb.append("]")
        }
        if (shows(FIELD_MODULE)) {
            sb.append("[")
            sb.append(moduleValue)
            sb.append("]")
        }
        if (shows(FIELD_LEVEL)) {
            sb.append("[")
            sb.append(level.toString())
            sb.append("]")
        }
        // 前缀段与消息之间留一个空格；前缀全关时消息直接开头
        if (sb.size > 0) {
            sb.append(" ")
        }
        sb.append(message)
        for ((key, value) in attrs) {
            let writer = AttrTextWriter()
            value.writeTo(writer)
            sb.append(" ${key}=\"")
            sb.append(writer.toString())
            sb.append("\"")
        }
        sb.append("\n")
        sb.toString()
    }

    private func shows(field: UInt8): Bool {
        (currentFields & field) != 0
    }
}

