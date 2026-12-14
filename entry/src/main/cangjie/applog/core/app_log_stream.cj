/**
 * 把 `OutputStream` 形式的日志接到 HarmonyOS 的 `AppLog`。
 *
 * 为什么需要它：`zlibraryAPI4CJ` / `LinderHttp` 这类底层库，以及本应用的
 * [SelineLog]，落点都是 `OutputStream`（字节流），而平台日志入口是 `AppLog`。
 * 本类就是两者之间的适配器：按行拆分并转发。
 *
 * ```cangjie
 * ZlibLogger.sink = AppLogStream()   // 底层库的日志进 hilog
 * SelineLog.sink = AppLogStream()    // 应用自己的日志也进 hilog
 * ```
 *
 * 想改成写文件，把 `sink` 换成 `File` 即可——这正是统一用 `OutputStream` 的好处。
 */
package ohos_app_cangjie_entry.applog.core

import std.io.OutputStream
import kit.UIKit.AppLog

/**
 * 把写入的字节按行拆开，逐行交给 `AppLog`。
 *
 * 级别取自行内已渲染好的 `[级别]` 段（底层库自己写的），据此选择
 * `AppLog.info` / `warn` / `error` / `debug` / `fatal`。
 */
public class AppLogStream <: OutputStream {
    public static var callBackToArkTS: (String, String) -> Unit = {_, _=>}

    public init() {}

    public func write(buffer: Array<Byte>): Unit {
        if (buffer.isEmpty()) {
            return
        }
        let text = String.fromUtf8(buffer)
        for (line in text.split("\n")) {
            let trimmed = line.trimAscii()
            if (!trimmed.isEmpty()) {
                emit(trimmed)
            }
        }
    }

    public func flush(): Unit {
        ()
    }

    private func emit(line: String): Unit {
        if (containsLevel(line, "FATAL")) {
            AppLogStream.callBackToArkTS("FATAL", line)
            AppLog.fatal(line)
        } else if (containsLevel(line, "ERROR")) {
            AppLogStream.callBackToArkTS("ERROR", line)
            AppLog.error(line)
        } else if (containsLevel(line, "WARN")) {
            AppLogStream.callBackToArkTS("WARN", line)
            AppLog.warn(line)
        } else if (containsLevel(line, "DEBUG") || containsLevel(line, "TRACE")) {
            AppLogStream.callBackToArkTS("DEBUG", line)
            AppLog.debug(line)
        } else {
            AppLogStream.callBackToArkTS("INFO", line)
            AppLog.info(line)
        }
    }

    /** `][LEVEL]` 或 `][LEVEL ]`（右补空格）都算命中。 */
    private func containsLevel(line: String, name: String): Bool {
        line.contains("][${name}]") || line.contains("][${name} ]")
    }
}
