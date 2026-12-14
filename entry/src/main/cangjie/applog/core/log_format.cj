/**
 * 日志格式化的公共部分：时间戳渲染。
 *
 * 抽成独立类是因为 [SelineLog] 与后续可能新增的日志通道都要拼同一种时间格式，
 * 精度、时区、补零规则必须一致，否则几条日志混在一起看不懂。
 */
package ohos_app_cangjie_entry.applog.core
import std.time.*

/** 时间戳渲染工具。 */
public class LogFormat {
    private init() {}

    /** 当前本地时间，格式 `2026-12-11 22:41:27.753`（毫秒精度）。 */
    public static func timeNow(): String {
        time(DateTime.now())
    }

    /** 把 [DateTime] 渲染成 `2026-12-11 22:41:27.753`。 */
    public static func time(value: DateTime): String {
        let pad = { v: Int64, width: Int64 =>
            var text = v.toString()
            while (text.size < width) {
                text = "0" + text
            }
            text
        }
        // month 是 enum Month，用 toInteger() 取月序（1..12）
        let month = value.month.toInteger()
        "${pad(value.year, 4)}-${pad(month, 2)}-${pad(value.dayOfMonth, 2)} " +
            "${pad(value.hour, 2)}:${pad(value.minute, 2)}:${pad(value.second, 2)}." +
            "${pad(value.nanosecond / 1_000_000, 3)}"
    }
}