/**
 * 日志的默认落点：什么都不写。
 *
 * 标准库没有现成的空流实现，而这个包需要一个「默认丢弃」的落点——
 * 未接 `sink` 时日志不该意外写到任何地方。
 */
package ohos_app_cangjie_entry.applog.core

import std.io.OutputStream

/**
 * 把写入的字节全部丢弃。
 *
 * 只有「丢掉」这一个语义，正是「默认不记」需要的东西，也免得为了一个开关
 * 去引一个文件或控制台句柄。
 */
class NullOutputStream <: OutputStream {
    init() {}

    public func write(buffer: Array<Byte>): Unit {
        /* 丢掉。 */
        let _ = buffer
    }

    public func flush(): Unit {
        ()
    }
}
