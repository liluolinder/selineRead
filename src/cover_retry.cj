/*
 * 封面下载失败的重试策略（纯逻辑，方便单测）。
 *
 * 之前是"失败一次就永久占位图"：CDN 偶尔抖一下，那张封面就再也回不来了
 * （README 里作为已知限制写着）。这里改成有限次退避重试：
 * 第 1 次失败等约 2s 再试，第 2 次等约 4s，3 次仍失败才放弃。
 */
package seline_read

/** 最多尝试次数（含首次）。 */
let COVER_RETRY_LIMIT: Int64 = 3

/** 一次重试间隔（帧数，60fps 下约 2 秒）。 */
let COVER_RETRY_BASE_FRAMES: Int64 = 120

/**
 * 第 `attempt` 次失败后，隔多少帧再重试。
 *
 * 退避：1 次 → 120 帧、2 次 → 240 帧；次数越大等得越久，避免死磕 CDN。
 */
func coverRetryDelayFrames(attempt: Int64): Int64 {
    let safeAttempt = if (attempt < 1) {
        1
    } else {
        attempt
    }
    safeAttempt * COVER_RETRY_BASE_FRAMES
}

/** 失败次数到上限就放弃（永久画占位图）。 */
func coverRetryGaveUp(attempt: Int64): Bool {
    attempt >= COVER_RETRY_LIMIT
}
