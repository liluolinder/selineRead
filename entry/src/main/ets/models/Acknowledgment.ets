/**
 * 一位致谢对象，用于「鸣谢」页。
 *
 * 头像 / 各种主页链接都是可选的：没有头像时页面用名字首字兜底，
 * 没有的链接就不出对应的入口。
 */
export interface Acknowledgment {
  /** 昵称。 */
  name: string
  /** 一句话介绍，比如「前端开发」「提供应用图标」。 */
  info: string
  /** 头像。可以是网络地址，也可以是本地资源。 */
  avatar?: ResourceStr
  /** B 站 UID。 */
  bilibili?: string
  /** 他/她的应用名，配合 `appBundle` 跳到应用市场。 */
  appInfo?: string
  /** 应用包名。 */
  appBundle?: string
  /** GitCode 主页路径。 */
  gitcodeHome?: string
  /** GitHub 用户名。 */
  githubHome?: string
  /** 没有对应链接的小标签，比如「ICON绘制」。 */
  barrier?: string
}

/** 致谢分组，比如「主要开发人员」「贡献者」。 */
export interface AcknowledgmentGroup {
  name: string
  list: Acknowledgment[]
}

/**
 * 「鸣谢」页展开后的一行。
 *
 * 分组标题和人物混在同一个列表里渲染，动画才能按整页顺序统一错峰；
 * 分成两层 `ForEach` 的话，后一个分组的条目会拿不到动画。
 */
export interface AcknowledgmentRow {
  /** true 为分组标题行，false 为人物行。 */
  isHeader: boolean
  /** 标题行时是分组名，人物行为空串。 */
  title: string
  /** 人物行的数据。 */
  item?: Acknowledgment
}
