/**
 * 用户自定义的 Z-Library 站点。
 *
 * 列表持久化在数据库表 ZlibCustomSite 里（id 自增），
 * 首选项只存当前选中的那一个地址。
 */
@ObservedV2
export class ZlibCustomSite {
  /** 自增主键 */
  @Trace id: number = 0
  /** 站点地址 */
  @Trace address: string = ''

  constructor(id: number = 0, address: string = '') {
    this.id = id
    this.address = address
  }
}
