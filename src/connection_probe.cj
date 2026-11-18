/*
 * 「连接测试」的结果文案（纯函数，可单测）。
 *
 * 网络设置里让用户点一下就能知道「当前这个站到底通不通」，
 * 而不是等首屏骨架转半天再猜。
 */
package seline_read

import zlibraryAPI4CJ.core.*

/**
 * 把探测结果翻译成人话（`site` 暂时没用到：失败时不写长 URL，见函数内注释）。
 *
 * - status=0：DNS/TLS/连接超时都归为「无响应」
 * - 200/503（维护页）/有 3xx 跳转：算连得上
 * - 其它状态码：站点有响应，但状态异常（可能是反爬/网关错误）
 */
func connectionTestSummary(probe: ZlibProbe, site: String): String {
    // 文案要短：这一行是「标题 + 说明 + 按钮」的单行布局，长 URL 会把按钮挤出卡片
    //（手机 390 实测过）。站点本身在分区标题和上面的地址列表里已经有了。
    if (probe.status == 0) {
        return "连接失败：无响应（DNS / TLS / 超时）"
    }
    if (probe.reachable) {
        if (!probe.location.isEmpty()) {
            return "连接正常（HTTP ${probe.status} → ${displaySiteUrl(probe.location)}）"
        }
        return "连接正常（HTTP ${probe.status}）"
    }
    "站点有响应但状态异常（HTTP ${probe.status}）"
}
