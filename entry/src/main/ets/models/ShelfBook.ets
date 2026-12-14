/**
 * 书架上的一本书。
 */
export interface ShelfBook {
  /** 本地文件完整路径。 */
  path: string
  /** 书名，优先取下载记录里的，没有就用文件名。 */
  title: string
  /** 作者，下载记录里可能没有。 */
  author: string
  /** 封面，没有下载记录时为空。 */
  cover?: ResourceStr
}
