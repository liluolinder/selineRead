/*
 * 删除文件的纯辅助（可单测）。
 *
 * 删下载文件是"不可恢复"操作：调用方必须先弹确认框；这里只负责文件系统那一步，
 * 失败不抛异常（文件本来就不存在也算正常情况 —— 记录要一并清掉）。
 */
package seline_read

import std.fs.{Path, exists, remove}

/**
 * 尽力删除一个文件：存在才删，删成功返回 true。
 *
 * 返回 false 不代表出错：文件早已被用户手动删掉时，调用方仍然应该移除下载记录。
 */
func deleteFileQuietly(path: String): Bool {
    if (path.isEmpty() || !exists(Path(path))) {
        return false
    }
    try {
        remove(Path(path))
        true
    } catch (_: Exception) {
        false
    }
}
