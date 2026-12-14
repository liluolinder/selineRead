/**
 * 一个开源项目条目，用于「开源项目引用」页。
 */
export interface OpenSourceProject {
  /** 项目名。 */
  projectName: string
  /** 仓库地址，点击条目时用系统浏览器打开。 */
  url: string
  /** 开源协议，如 `MulanPSL2`、`Apache-2.0`、`MIT`。 */
  license: string
}
