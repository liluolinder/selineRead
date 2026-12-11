/**
 * 首页内容模式：当前展示的是推荐列表还是搜索结果。
 *
 * 与 `HomeLayoutType` 的区别：这里决定「数据从哪来」，
 * 布局形式由 `HomeLayoutType` 决定，两者互不影响。
 */
export enum HomePageMode {
  Recommend, Search
}

/**
 * 首页列表的布局形式。
 *
 * - `WaterFlow`：瀑布流，列宽不固定
 * - `List`：单列列表，封面与文字横向排布
 * - `CoverWall`：封面墙，网格等宽排列
 */
export enum HomeLayoutType {
  WaterFlow, List, CoverWall
}
