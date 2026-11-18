/*
 * 后台初始化卡住时的提示文案（纯函数，可单测）。
 */
package seline_read

/**
 * 站点连不上/初始化超时的提示：已经有错误就保留原文，否则给一条可操作的提示。
 *
 * 断网实测：客户端初始化可能挂到远超预期（DNS/TLS 卡住时 HEAD 探测的 5 秒超时
 * 都没生效），页面永远停在骨架。这里把"到底出了什么事、该怎么办"说清楚。
 */
func bootstrapStalledMessage(existing: String): String {
    if (!existing.isEmpty()) {
        return existing
    }
    "连接站点超时（20 秒无响应）：请检查网络，或到 设置 → 网络设置 换一个站点后重试"
}
