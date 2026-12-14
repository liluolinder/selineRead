/**
 * 搜索历史条目。
 *
 * 主页搜索历史持久化在 HomeSearchHistory 表，书单搜索历史持久化在 BookListSearchHistory 表。
 * value 相同的条目只保留一条，再次搜索/点击时更新 time 并重新排到最前面。
 */
@ObservedV2
export class SearchHistoryItem {
  @Trace value: string = ''
  @Trace time: number = 0

  constructor(value: string = '', time: number = 0) {
    this.value = value
    this.time = time
  }
}
