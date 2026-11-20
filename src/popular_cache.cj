/*
 * 首页书墙的本地缓存（`popular_cache.json`）。
 *
 * 站点经常连不上（实测过多次整站超时）。首页是打开应用第一眼看到的东西，
 * 站点挂了就只剩一张错误卡片。这里在**成功**加载后把精简列表落盘，
 * 下次失败时先显示上次的书墙（封面图本身在图片缓存里，多半也还在），
 * 底部/诊断里提示"离线缓存"。
 *
 * 只缓存精简字段（id/hash/标题/作者/封面/meta）：`BookCell.info` 是完整详情，
 * 体积大且会随站点更新，缓存它没意义。
 */
package seline_read

// 宏生成的 fromJsonValue/toJsonValue 会引用 HashMap，两个集合都要导入。
import std.collection.{ArrayList, HashMap}
import std.fs.{Directory, File, Path, exists}
import std.time.*
import stdx.encoding.json.*
import CJson.*
import CJson.jsonmacro.*

/** 缓存里的一本书（`BookCell` 的可序列化投影）。 */
@JsonSerializable
public class CachedBookCell {
    public var id: Int64 = 0
    public var hash: String = ""
    public var title: String = ""
    public var author: String = ""
    public var cover: String = ""
    public var meta: String = ""
}

/** `popular_cache.json` 的根结构。 */
@JsonSerializable
public class PopularCacheFile {
    /** 写入时间（人类可读字符串，只在日志/诊断里用）。 */
    public var savedAt: String = ""
    /** 写入时的站点地址：换站后不能拿旧站的书墙冒充新站。 */
    public var siteUrl: String = ""
    public var cells: ArrayList<CachedBookCell> = ArrayList<CachedBookCell>()
}

/** 首页缓存最多存多少本（文件别无限长；首页一屏 12 本，60 本足够翻几屏）。 */
let POPULAR_CACHE_MAX: Int64 = 60

/** 缓存文件路径。 */
func popularCachePath(): String {
    appDataDir().join("popular_cache.json").toString()
}

/**
 * 是否可以用缓存顶上（纯函数）。
 *
 * 站点必须一致（换站后旧站的书墙会点出错误链接），且至少有一本书；
 * 站点地址为空（旧版本缓存）也不认。
 */
func canUsePopularCache(cacheSite: String, activeSite: String, count: Int64): Bool {
    if (count <= 0) {
        return false
    }
    if (cacheSite.trimAscii().isEmpty() || activeSite.trimAscii().isEmpty()) {
        return false
    }
    cacheSite.trimAscii() == activeSite.trimAscii()
}

/** `BookCell` → 可序列化投影。 */
func cachedCellOf(cell: BookCell): CachedBookCell {
    let cached = CachedBookCell()
    cached.id = cell.id
    cached.hash = cell.hash
    cached.title = cell.title
    cached.author = cell.author
    cached.cover = cell.cover
    cached.meta = cell.meta
    cached
}

/** 缓存里的书 → 网格项。 */
func cellsFromPopularCache(cache: PopularCacheFile): ArrayList<BookCell> {
    let cells = ArrayList<BookCell>()
    for (item in cache.cells) {
        cells.add(BookCell(item.id, item.hash, item.title, item.author, item.cover,
            item.meta))
    }
    cells
}

/** 读首页缓存；文件缺失/损坏返回空结构（不抛异常）。 */
func readPopularCacheFrom(path: String): PopularCacheFile {
    if (!exists(Path(path))) {
        return PopularCacheFile()
    }
    let text = try {
        String.fromUtf8(File.readFrom(Path(path))).trimAscii()
    } catch (_: Exception) {
        ""
    }
    if (text.isEmpty()) {
        return PopularCacheFile()
    }
    if (!text.startsWith("{")) {
        preserveCorruptFile(path)
        writeDebugLog("popular_cache.json not json; ignored")
        return PopularCacheFile()
    }
    try {
        PopularCacheFile.fromJson(text)
    } catch (_: Exception) {
        preserveCorruptFile(path)
        writeDebugLog("popular_cache.json unreadable; ignored")
        PopularCacheFile()
    }
}

/**
 * 写首页缓存（最多 `POPULAR_CACHE_MAX` 本）。
 *
 * 空列表不写：站点刚起来时列表可能还空着，别用空缓存覆盖掉上一次的好数据。
 */
func writePopularCacheTo(path: String, cells: ArrayList<BookCell>, siteUrl: String): Unit {
    if (cells.isEmpty() || siteUrl.trimAscii().isEmpty()) {
        return
    }
    let file = PopularCacheFile()
    file.savedAt = DateTime.now().toString()
    file.siteUrl = siteUrl.trimAscii()
    var index: Int64 = 0
    for (cell in cells) {
        if (index >= POPULAR_CACHE_MAX) {
            break
        }
        file.cells.add(cachedCellOf(cell))
        index += 1
    }
    try {
        let target = Path(path)
        if (!exists(target.parent)) {
            Directory.create(target.parent, recursive: true)
        }
        let text = JsonValue.fromStr(file.toJson()).asObject().toJsonString() + "\n"
        File.writeTo(target, text.toArray())
    } catch (failure: Exception) {
        writeDebugLog("popular_cache.json write failed: ${failure.message}")
    }
}
