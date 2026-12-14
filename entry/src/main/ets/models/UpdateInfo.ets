/**
 * 一条版本更新记录，用于「版本信息」页的更新历史列表。
 *
 * 三个数组都是可选的：某个版本可能只修 bug，没有新增功能。
 */
export interface UpdateInfo {
  /** 版本号，如 `1.2.2.8`。 */
  version: string
  /** 发布日期，如 `2026/9/20`。 */
  date: string
  /** 该版本的补充说明（更新预告、重构说明之类）。 */
  description?: string
  /** 新增功能。 */
  addNewFunArray?: string[]
  /** 修复的问题。 */
  fixBugsArray?: string[]
  /** 体验优化。 */
  optimizeArray?: string[]
}
