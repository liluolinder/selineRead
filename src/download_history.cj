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
// CJson 宏生成的 fromJsonValue / toJsonValue 直接用 JsonValue / JsonObject 等类型。
import stdx.encoding.json.*
import CJson.*
import CJson.jsonmacro.*

/** 下载记录最多保留条数（防止历史无限增长）。 */
let DOWNLOAD_HISTORY_CAP: Int64 = 200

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
    /** 结束时间（Unix 毫秒），列表按它从新到旧展示。 */
    public var finishedAt: Int64 = 0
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
    if (text.isEmpty() || !text.startsWith("{")) {
        return DownloadsFile()
    }
    try {
        DownloadsFile.fromJson(text)
    } catch (_: Exception) {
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