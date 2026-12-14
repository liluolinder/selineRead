/**
 * ArkTS 互操作层：给 ArkTS 提供日志入口。
 *
 * 独立成一个包（`ohos_app_cangjie_entry.selinelog`）的理由：`@Interop[ArkTS]`
 * 生成的模块导出以**包**为单位，放在别的业务包里会跟那个包的其它互操作类
 * 绑在一起发布；独立成包后，ArkTS 只需要 import 这一个 `.so`，
 * 不受 zlibrary 业务代码增删的影响。
 *
 * 为什么不直接 `@Interop` 标在 `SelineLog` 上：互操作有三条硬约束
 * （不支持静态成员、一个类只能有一个构造函数、不支持参数默认值），压在
 * `Logger` 实现上会让日志逻辑没法按仓颉的习惯写。这里只做转译。
 *
 * ArkTS 侧用法：
 *
 * ```ts
 * import { LinderLog } from "libohos_app_cangjie_entry.selinelog.so";
 *
 * const log = new LinderLog("SearchPage");
 * log.info("页面进入");
 * ```
 */
package ohos_app_cangjie_entry.applog

import stdx.log.*
import ohos.ark_interop_advance.*
import ohos.ark_interop_macro.*
import ohos_app_cangjie_entry.applog.core.*
import ohos_app_cangjie_entry.run2JS

/**
 * ArkTS 可用的日志器。
 *
 * 每个实例带一个模块名（`new LinderLog("SearchPage")` → 输出里的 `[SearchPage]`），
 * 渲染与落点都交给 [SelineLog]，因此和仓颉侧共用同一份 `sink` 与级别配置。
 */
@Interop[ArkTS]
public class LinderLog {
    /** 模块名，写进日志格式的 `[模块]` 段。 */
    private let module: String

    /** 转交给 [SelineLog] 的实际写入器。 */
    private let writer: Logger

    /**
     * @param module 模块名（如 `SearchPage`），用于在日志里区分来源
     */
    public init(module: String) {
        this.module = module
        this.writer = SelineLog.forModule(module)
    }

    /** 写一条 INFO 日志。 */
    public func info(message: String): Unit {
        writer.info(message)
    }

    /** 写一条 WARN 日志。 */
    public func warn(message: String): Unit {
        writer.warn(message)
    }

    /** 写一条 ERROR 日志。 */
    public func error(message: String): Unit {
        writer.error(message)
    }

    /** 写一条 DEBUG 日志。 */
    public func debug(message: String): Unit {
        writer.debug(message)
    }

    /** 模块名（供 ArkTS 回读）。 */
    public func moduleName(): String {
        module
    }
}

@Interop[ArkTS]
public func setLogCallback(callBack: (String, String) -> Unit): Unit {
    AppLogStream.callBackToArkTS = {
        a, b => run2JS {
            callBack(a, b)
        }
    }
}
