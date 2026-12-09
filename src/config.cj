/*
 * JSON 配置（`config.json` / `accounts.json`）。
 *
 * 序列化统一交给 CJson 的 `@JsonSerializable`：加字段只改类，不用手写
 * `JsonObject` 拼装/逐字段读取；读写共用同一份结构，坏文件或缺失字段按默认值回退。
 *
 * 不做旧格式兼容：字段就是下面定义的这些，多余字段忽略、缺失字段用默认值。
 */
package seline_read

import std.collection.{ArrayList, HashMap}
import std.fs.{Directory, File, Path, exists}
// `stdx.encoding.json` 不是给手写解析用的：CJson 宏生成的 `fromJsonValue` / `toJsonValue`
// 直接用 `JsonValue` / `JsonObject` / `JsonString` 等类型，宏展开后需要它们在作用域里。
import stdx.encoding.json.*
import CJson.*
import CJson.jsonmacro.*

// ---------------------------------------------------------------------------
// 配置按设置页的分类分组，JSON 也一样分层（不是把所有字段平铺在一层）。
// 加字段时先想清楚它属于哪一类，再加到对应的子结构里。
// ---------------------------------------------------------------------------

/** 显示设置（`config.json` → `display`）。 */
@JsonSerializable
public class DisplaySettings {
    /** `dark` / `light`。 */
    public var theme: String = "dark"
    /** 上次停留的一级页签（0 热门 / 1 收藏 / 2 书单 / 3 下载 / 4 设置 / 5 账号）。 */
    public var lastTab: Int64 = 0
    /** 界面缩放（1.0 = 100%；1.25 / 1.5 给高分屏或视力不佳用）。 */
    public var uiScale: Float64 = 1.0
    /**
     * 收藏页排序下标（0 最近收藏 / 1 按书名 / 2 按作者）。
     *
     * 排序是"用户挑过的视图偏好"，不记住的话每次重启都要重选一遍。
     */
    public var favoritesSort: Int64 = 0
}

/** 应用版本（和 cjpm.toml 的 `version` 保持一致；设置页「关于」显示它）。 */
let APP_VERSION: String = "1.0.0"

/** 一级页签数量（恢复上次页签时用来夹取值）。 */
let ROOT_TAB_COUNT: Int64 = 6

/**
 * 把配置里读到的页签号夹到合法范围。
 *
 * 手改配置/旧版本残留都可能给出越界值，直接 setRootTab 会落进不存在的页面。
 */
/**
 * 把配置里的下标夹回合法范围（`0 ..< count`）。
 *
 * 手改配置、旧版本残留、数组变长变短都可能越界；越界一律回到 0（默认排序/筛选）。
 */
func clampIndex(value: Int64, count: Int64): Int64 {
    if (value >= 0 && value < count) {
        value
    } else {
        0
    }
}

func validTabIndex(value: Int64): Int64 {
    if (value >= 0 && value < ROOT_TAB_COUNT) {
        value
    } else {
        0
    }
}

/** 下载设置（`config.json` → `download`）。 */
@JsonSerializable
public class DownloadSettings {
    /** 下载目录绝对路径；空串表示用默认目录。 */
    public var dir: String = ""
    /**
     * 每个站点同时进行的下载数（1..16）；0 = 用库默认值（16）。
     *
     * 站点慢/被限流时调小能明显减少超时，正常情况保持默认即可。
     */
    public var concurrency: Int64 = 0
    /** 下载页排序下标（0 最近添加 / 1 按状态 / 2 按名称）。 */
    public var sort: Int64 = 0
    /** 下载页状态筛选下标（0 全部 / 1 进行中 / 2 已结束）。 */
    public var filter: Int64 = 0
}

/** 搜索设置（`config.json` → `search`）。 */
@JsonSerializable
public class SearchSettings {
    /** 最近搜索关键词（最近在前，最多 10 条）。 */
    public var history: ArrayList<String> = ArrayList<String>()
    /** 排序（空串 = 服务端默认，`year` 按出版年，`popular` 按热度）。 */
    public var order: String = ""
    /** 语言过滤（空串 = 全部，如 `chinese` / `english`）。 */
    public var language: String = ""
    /** 格式过滤（空串 = 全部，如 `epub` / `pdf`）。 */
    public var extension: String = ""
    /** 出版年份下限（0 = 不过滤；接口 `/book/search` 的 yearFrom）。 */
    public var yearFrom: Int64 = 0
    /** 出版年份上限（0 = 不过滤）。 */
    public var yearTo: Int64 = 0
}

/** 网络设置（`config.json` → `network`）。 */
@JsonSerializable
public class NetworkSettings {
    /** 当前选中的站点（官方地址或自定义站点）。 */
    public var activeSite: String = ""
    /** 自定义站点（数组，可增删）。 */
    public var customSites: ArrayList<String> = ArrayList<String>()
    /** 种子站（单值，仅对自定义站点生效）。 */
    public var seedSite: String = ""
}

/**
 * 应用配置（`~/.seline-app/SelineRead/config.json`）。
 *
 * ```json
 * {
 *   "display":  { "theme": "dark" },
 *   "download": { "dir": "C:\\Users\\me\\Downloads\\SelineRead" },
 *   "network":  { "activeSite": "https://zh.z-library.sk",
 *                 "customSites": ["https://example.com"],
 *                 "seedSite": "https://zh.eva101.ru" }
 * }
 * ```
 */
/**
 * 窗口几何（config.json → window）。
 *
 * 目的是"记住上次的窗口大小/位置/最大化状态"：不记的话每次启动都回到
 * 1280x820 居中，把它拖到副屏/拉大的人每次都要重来一遍。
 */
@JsonSerializable
public class WindowSettings {
    /** 逻辑尺寸；0 表示还没保存过（用默认尺寸并居中）。 */
    public var width: Int64 = 0
    public var height: Int64 = 0
    /** 左上角（物理像素）；`hasPosition` 为 false 时忽略（首次启动居中）。 */
    public var x: Int64 = 0
    public var y: Int64 = 0
    public var hasPosition: Bool = false
    public var maximized: Bool = false
}

@JsonSerializable
public class AppConfig {
    public var display: DisplaySettings = DisplaySettings()
    public var download: DownloadSettings = DownloadSettings()
    public var network: NetworkSettings = NetworkSettings()
    public var search: SearchSettings = SearchSettings()
    public var window: WindowSettings = WindowSettings()
}

/**
 * 把已保存的窗口几何带进"新写的配置"里。
 *
 * `saveUserConfig()` 是按当前 state 重新拼一份 `AppConfig()` 写盘，如果不管
 * `window` 段，那么用户改主题/换站点/改搜索筛选时都会把窗口记忆冲成默认值
 * （实现窗口记忆那一轮真的踩到了：改一次设置，窗口大小就白记了）。
 */
func carryWindowSettings(existing: AppConfig, next: AppConfig): Unit {
    next.window = existing.window
}

/** config.json 的完整路径（跨文件共用，避免每个文件各拼一份）。 */
func configFilePath(): String {
    appDataDir().join("config.json").toString()
}

/** 读窗口几何（没有配置文件/字段缺失时返回默认值 = 不恢复）。 */
func readWindowSettings(): WindowSettings {
    readAppConfig(configFilePath()).window
}

/** 写窗口几何（读-改-写，保留 config.json 里的其它分组）。 */
func writeWindowSettings(settings: WindowSettings): Unit {
    let config = readAppConfig(configFilePath())
    config.window = settings
    writeAppConfig(configFilePath(), config)
}

/** 已保存账号（`accounts.json` 的列表项）。 */
@JsonSerializable
public class AccountConfig {
    public var email: String = ""
    public var name: String = ""
    public var userId: String = ""
    public var userKey: String = ""
    public var language: String = ""
    /** 是否默认账号（JSON 字段名沿用 `default`）。 */
    @JsonName["default"]
    public var isDefault: Bool = false
    /** 账号备注（"工作号"/"小号"之类）：邮箱和 uid 都认不出人，多账号时靠它区分。 */
    public var note: String = ""
}

/** 账号文件（`~/.seline-app/SelineRead/accounts.json`）。 */
@JsonSerializable
public class AccountsConfig {
    public var accounts: ArrayList<AccountConfig> = ArrayList<AccountConfig>()
}

/** 读文本文件（不存在/读失败返回空串）。 */
private func readTextFile(path: Path): String {
    if (!exists(path)) {
        return ""
    }
    try {
        String.fromUtf8(File.readFrom(path))
    } catch (_: Exception) {
        ""
    }
}

/** 写文本文件（自动建父目录）。 */
private func writeTextFile(path: Path, text: String): Unit {
    try {
        if (!exists(path.parent)) {
            Directory.create(path.parent, recursive: true)
        }
        File.writeTo(path, text.toArray())
    } catch (failure: Exception) {
        writeDebugLog("write ${path} failed: ${failure.message}")
    }
}

/**
 * 序列化成"给人看"的 JSON 文本。
 *
 * 不需要自己写缩进器：stdx 的 `JsonObject.toJsonString()` 本身就是 2 空格缩进的多行格式
 * （`JsonValue.toString()` / CJson 的 `toJson()` 才是紧凑单行）。
 */
private func toPrettyJson(text: String): String {
    JsonValue.fromStr(text).asObject().toJsonString() + "\n"
}
/** 读应用配置；文件缺失或损坏给默认值。 */
func readAppConfig(path: String): AppConfig {
    let text = readTextFile(Path(path)).trimAscii()
    if (text.isEmpty()) {
        return AppConfig()
    }
    if (!text.startsWith("{")) {
        // 不像 JSON（被写坏/被别的程序覆盖）：留备份再回退默认
        preserveCorruptFile(path)
        writeDebugLog("config.json not json; using defaults")
        return AppConfig()
    }
    try {
        AppConfig.fromJson(text)
    } catch (_: Exception) {
        // 先留一份原始字节：否则下一次 saveUserConfig 会把用户配置直接覆盖掉
        preserveCorruptFile(path)
        writeDebugLog("config.json unreadable; using defaults")
        AppConfig()
    }
}

/** 写应用配置。 */
func writeAppConfig(path: String, config: AppConfig): Unit {
    try {
        writeTextFile(Path(path), toPrettyJson(config.toJson()))
    } catch (failure: Exception) {
        writeDebugLog("config.json serialize failed: ${failure.message}")
    }
}

/** 读账号文件；文件缺失或损坏给空表。 */
func readAccountsConfig(path: String): AccountsConfig {
    let text = readTextFile(Path(path)).trimAscii()
    if (text.isEmpty()) {
        return AccountsConfig()
    }
    if (!text.startsWith("{")) {
        preserveCorruptFile(path)
        writeDebugLog("accounts.json not json; ignored")
        return AccountsConfig()
    }
    try {
        AccountsConfig.fromJson(text)
    } catch (_: Exception) {
        // 账号文件坏了最要命（用户得重新登录）：留一份再回退空表
        preserveCorruptFile(path)
        writeDebugLog("accounts.json unreadable; ignored")
        AccountsConfig()
    }
}

/** 写账号文件。 */
func writeAccountsConfig(path: String, config: AccountsConfig): Unit {
    try {
        writeTextFile(Path(path), toPrettyJson(config.toJson()))
    } catch (failure: Exception) {
        writeDebugLog("accounts.json serialize failed: ${failure.message}")
    }
}

