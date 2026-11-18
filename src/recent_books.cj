/*
 * 「最近阅读」的持久化（`~/.seline-app/SelineRead/recents.json`）。
 *
 * 之前打开过的书没有任何痕迹：从搜索点进一本、看完返回，想再打开只能重新搜一遍。
 * 这里把打开过的书按"最近"排序存下来，首页顶部给一条横向书带。
 *
 * 为什么单独一个文件：和下载记录一样，内容变化频繁、条数会涨，跟用户设置
 * （config.json）不是一类东西；坏了只丢历史。
 */
package seline_read

// 宏生成的 fromJsonValue/toJsonValue 会引用 HashMap，所以两个集合都要导入。
import std.collection.{ArrayList, HashMap}
import std.fs.{Directory, File, Path, exists}
import stdx.encoding.json.*
import CJson.*
import CJson.jsonmacro.*

/** 最近阅读最多保留条数（首页横向书带一屏能滑完，再多也没人看）。 */
let RECENTS_CAP: Int64 = 12

/** 一条最近阅读记录（`recents.json` 的列表项）。 */
@JsonSerializable
public class RecentRecord {
    public var id: Int64 = 0
    public var hash: String = ""
    public var title: String = ""
    public var author: String = ""
    public var cover: String = ""
    public var meta: String = ""
}

/** 最近阅读文件（`recents.json`）。 */
@JsonSerializable
public class RecentsFile {
    public var entries: ArrayList<RecentRecord> = ArrayList<RecentRecord>()
}

/** 最近阅读文件路径。 */
func recentsJsonPath(): String {
    appDataDir().join("recents.json").toString()
}

/** 读最近阅读；文件缺失/损坏返回空表（不抛异常）。 */
func readRecentsFile(path: String): RecentsFile {
    if (!exists(Path(path))) {
        return RecentsFile()
    }
    let text = try {
        String.fromUtf8(File.readFrom(Path(path))).trimAscii()
    } catch (_: Exception) {
        ""
    }
    if (text.isEmpty() || !text.startsWith("{")) {
        return RecentsFile()
    }
    try {
        RecentsFile.fromJson(text)
    } catch (_: Exception) {
        writeDebugLog("recents.json unreadable; ignored")
        RecentsFile()
    }
}

/** 写最近阅读（2 空格缩进，方便人看和排查）。 */
func writeRecentsFile(path: String, file: RecentsFile): Unit {
    try {
        let target = Path(path)
        if (!exists(target.parent)) {
            Directory.create(target.parent, recursive: true)
        }
        let text = JsonValue.fromStr(file.toJson()).asObject().toJsonString() + "\n"
        File.writeTo(target, text.toArray())
    } catch (failure: Exception) {
        writeDebugLog("recents.json write failed: ${failure.message}")
    }
}

/**
 * 把一条记录插到最前面（按 `id` 去重）并截断到 `cap` 条。
 *
 * 返回"列表是否真的变了"：没变就不用落盘 —— 反复点开同一本书不该每次都写文件。
 */
func pushRecentRecord(entries: ArrayList<RecentRecord>, record: RecentRecord,
    cap: Int64): Bool {
    var existing: Int64 = -1
    for (index in 0..entries.size) {
        if (entries[index].id == record.id) {
            existing = index
            break
        }
    }
    if (existing == 0) {
        return false
    }
    if (existing > 0) {
        let _ = entries.remove(at: existing)
    }
    entries.add(record, at: 0)
    while (entries.size > cap) {
        let _ = entries.remove(at: entries.size - 1)
    }
    true
}

/** 从最近阅读里移除一本书；返回是否真的删掉了（没找到返回 false）。 */
func removeRecentRecord(entries: ArrayList<RecentRecord>, id: Int64): Bool {
    var index: Int64 = 0
    while (index < Int64(entries.size)) {
        if (entries[index].id == id) {
            let _ = entries.remove(at: index)
            return true
        }
        index += 1
    }
    false
}

/** 持久化记录 → 卡片用的 `BookCell`（渲染复用首页卡片那套封面/文字逻辑）。 */
func recentCells(entries: ArrayList<RecentRecord>): ArrayList<BookCell> {
    let cells = ArrayList<BookCell>()
    for (entry in entries) {
        cells.add(BookCell(entry.id, entry.hash, entry.title, entry.author,
            entry.cover, entry.meta))
    }
    cells
}