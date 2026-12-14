/**
 * 书单页内容模式：当前展示的是全部书单还是搜索结果。
 *
 * 与 `HomePageMode` 是同一个思路 —— 决定「数据从哪来」，两种模式各存一份数据，
 * 来回切换时不互相清空。
 */
export enum BookListPageMode {
  All, Search
}

/**
 * 一个排序选项：服务端字符串 + 界面文案。
 *
 * 两者绑在一起，避免「文案数组」和「取值数组」各写一份、顺序对不上。
 */
export class BookListOrderOption {
  /** 传给服务端的原始值（`popular` / `date_created` ...）。 */
  readonly value: string

  /** 下拉菜单里展示的文案。 */
  readonly label: Resource

  constructor(value: string, label: Resource) {
    this.value = value
    this.label = label
  }
}
