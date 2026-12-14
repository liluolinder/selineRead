export enum DownloadStatus  {
  /** 已创建，尚未开始。 */
  Pending,
  /** 正在探测服务器。 */
  Checking,
  /** 正在传输。 */
  Downloading,
  /** 数据已下齐，正在落成最终文件。 */
  Merging,
  /** 已暂停，可续存。 */
  Paused,
  /** 已完成。 */
  Completed,
  /** 失败，原因见 `failureReason`。 */
  Failed,
  /** 已取消。 */
  Cancelled

}

/** 把底层返回的状态字符串转成枚举；不认识的一律当 `Pending`。 */
export function toDownloadStatus(raw: string): DownloadStatus {
  switch (raw) {
    case "Checking": return DownloadStatus.Checking
    case "Downloading": return DownloadStatus.Downloading
    case "Merging": return DownloadStatus.Merging
    case "Paused": return DownloadStatus.Paused
    case "Completed": return DownloadStatus.Completed
    case "Failed": return DownloadStatus.Failed
    case "Cancelled": return DownloadStatus.Cancelled
    default: return DownloadStatus.Pending
  }
}

