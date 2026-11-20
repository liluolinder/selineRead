/*
 * 下载记录持久化（`~/.seline-app/SelineRead/downloads.json`）。
 *
 * 之前下载列表只活在本次会话里：关掉程序就"全没了"，已下载的文件也找不到入口。
 * 这里把**已结束**的任务（完成/失败/停止）落盘，启动时读回来；进行中的任务不落盘
 * ——它们依赖活着的连接，重启后无从恢复，载入时统一收敛成「已停止」。
 *
 * 单独一个文件而不是塞进 config.json：下载记录变化频繁、条数会涨，和用户设置
 * 不是一类东西；坏了也只丢历史，不影响配置。
 */
package seline_read

// 宏生成的 fromJsonValue/toJsonValue 会引用 HashMap，所以这里两个集合都要导入。
import std.collection.{ArrayList, HashMap}
import std.fs.{Directory, File, Path, exists}
import std.sort.sort
// CJson 宏生成的 fromJsonValue / toJsonValue 直接用 JsonValue / JsonObject 等类型。
import stdx.encoding.json.*
import CJson.*
import CJson.jsonmacro.*

/** 下载记录最多保留条数（防止历史无限增长）。 */
let DOWNLOAD_HISTORY_CAP: Int64 = 200

/** 扫描下载目录时认作电子书的扩展名（小写）。 */
let BOOK_FILE_EXTENSIONS: Array<String> = ["epub", "pdf", "mobi", "azw3", "azw", "fb2", "djvu",
    "txt", "cbz", "cbr"]

/** 文件名的小写扩展名（不含点）；没有扩展名返回空串。 */
func fileExtensionOf(name: String): String {
    match (name.lastIndexOf(".")) {
        case Some(at) =>
            if (at <= 0 || at + 1 >= name.size) {
                ""
            } else {
                name[(at + 1)..].toAsciiLower()
            }
        case None => ""
    }
}

/** 文件名是否像电子书（按扩展名判断）。 */
func isBookFileName(name: String): Bool {
    let ext = fileExtensionOf(name)
    if (ext.isEmpty()) {
        return false
    }
    for (candidate in BOOK_FILE_EXTENSIONS) {
        if (candidate == ext) {
            return true
        }
    }
    false
}

/**
 * 从文件名生成标题：去扩展名，再去掉站点追加的后缀。
 *
 * 站点下载的文件名长这样：`蛤蟆先生… (z-library.sk, 1lib.sk, z-lib.sk).epub`，
 * 标题只留前半段；普通的 `（全三册）` 这种括号不动。
 */
func titleFromBookFileName(name: String): String {
    var base = name
    match (name.lastIndexOf(".")) {
        case Some(at) =>
            if (at > 0) {
                base = name[..at]
            }
        case None => ()
    }
    for (marker in [" (z-library", " (1lib", " (z-lib"]) {
        match (base.indexOf(marker)) {
            case Some(at) =>
                if (at > 0) {
                    base = base[..at]
                }
            case None => ()
        }
    }
    base.trimAscii()
}

/** 路径判重用的键（Windows 大小写不敏感）。 */
func downloadPathKey(path: String): String {
    path.replace("\\", "/").toAsciiLower()
}

/**
 * 扫描下载目录：返回"目录里有、记录里没有"的下载条目（按路径判重）。
 *
 * 用途：`downloads.json` 被删/换机器/文件是别的程序下载的时，下载页能通过
 * 「扫描下载目录」把这些文件重新登记出来（只是登记，不改文件）。
 */
func localDownloadItemsFromDir(dir: String, knownPaths: ArrayList<String>): ArrayList<DownloadItem> {
    let items = ArrayList<DownloadItem>()
    if (dir.isEmpty()) {
        return items
    }
    let dirPath = Path(dir)
    if (!exists(dirPath)) {
        return items
    }
    let known = HashMap<String, Bool>()
    for (path in knownPaths) {
        if (!path.isEmpty()) {
            known[downloadPathKey(path)] = true
        }
    }
    let found = ArrayList<DownloadItem>()
    let infos = try {
        Directory.readFrom(dirPath)
    } catch (_: Exception) {
        return items
    }
    for (info in infos) {
        if (info.isDirectory() || !isBookFileName(info.name)) {
            continue
        }
        let full = dirPath.join(info.name).toString()
        if (known.contains(downloadPathKey(full))) {
            continue
        }
        let item = DownloadItem("local:${info.name}", titleFromBookFileName(info.name))
        item.fileName = info.name
        item.savePath = full
        item.status = DL_COMPLETED
        item.totalBytes = info.size
        item.downloadedBytes = info.size
        found.add(item)
    }
    // 目录顺序不保证：按标题排一下，导入后的顺序稳定
    sort(found, key: {item => item.title.toAsciiLower()}, stable: true)
    for (item in found) {
        items.add(item)
    }
    items
}

/** 一条下载记录（`downloads.json` 的列表项）。 */
@JsonSerializable
public class DownloadRecord {
    public var taskId: String = ""
    public var bookId: Int64 = 0
    public var hash: String = ""
    public var title: String = ""
    public var cover: String = ""
    public var fileName: String = ""
    /** 实际落盘路径；空串表示还没算出来（失败在取链接阶段）。 */
    public var savePath: String = ""
    public var status: String = ""
    public var totalBytes: Int64 = 0
    public var downloadedBytes: Int64 = 0
}

/** 下载历史文件（`downloads.json`）。 */
@JsonSerializable
public class DownloadsFile {
    public var records: ArrayList<DownloadRecord> = ArrayList<DownloadRecord>()
}

/** 下载历史文件路径。 */
func downloadsJsonPath(): String {
    appDataDir().join("downloads.json").toString()
}

/** 读下载历史；文件缺失/损坏返回空表（不抛异常）。 */
func readDownloadsFile(path: String): DownloadsFile {
    if (!exists(Path(path))) {
        return DownloadsFile()
    }
    let text = try {
        String.fromUtf8(File.readFrom(Path(path))).trimAscii()
    } catch (_: Exception) {
        ""
    }
    if (text.isEmpty()) {
        return DownloadsFile()
    }
    if (!text.startsWith("{")) {
        preserveCorruptFile(path)
        writeDebugLog("downloads.json not json; ignored")
        return DownloadsFile()
    }
    try {
        DownloadsFile.fromJson(text)
    } catch (_: Exception) {
        preserveCorruptFile(path)
        writeDebugLog("downloads.json unreadable; ignored")
        DownloadsFile()
    }
}

/** 写下载历史（2 空格缩进，方便人看和排查）。 */
func writeDownloadsFile(path: String, file: DownloadsFile): Unit {
    try {
        let target = Path(path)
        if (!exists(target.parent)) {
            Directory.create(target.parent, recursive: true)
        }
        let text = JsonValue.fromStr(file.toJson()).asObject().toJsonString() + "\n"
        File.writeTo(target, text.toArray())
    } catch (failure: Exception) {
        writeDebugLog("downloads.json write failed: ${failure.message}")
    }
}

/** 记录是否该落盘：进行中的任务落盘没有意义（重启后无法续传）。 */
func downloadRecordIsFinal(status: String): Bool {
    status != DL_PENDING && status != DL_RUNNING
}

/** 载入时把"进行中"收敛成「已停止」：上次会话中断了。 */
func sanitizeLoadedDownloadStatus(status: String): String {
    if (status == DL_COMPLETED || status == DL_FAILED || status == DL_STOPPED) {
        status
    } else {
        DL_STOPPED
    }
}

/**
 * 插入/更新一条记录：同 `taskId` 或同 `savePath` 的旧记录被替换，
 * 新记录放最前，超过 `cap` 截断。
 */
func upsertDownloadRecord(records: ArrayList<DownloadRecord>, record: DownloadRecord,
    cap!: Int64 = DOWNLOAD_HISTORY_CAP): ArrayList<DownloadRecord> {
    let limit = if (cap < 1) {
        1
    } else {
        cap
    }
    let result = ArrayList<DownloadRecord>()
    result.add(record)
    for (item in records) {
        if (result.size >= limit) {
            break
        }
        let duplicate = item.taskId == record.taskId ||
            (!item.savePath.isEmpty() && item.savePath == record.savePath)
        if (!duplicate) {
            result.add(item)
        }
    }
    result
}