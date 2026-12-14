import { IndexTabMode } from "../models/IndexTabMode"

@ObservedV2
class ConfigVM{
  //主页Tab的模式 仅宽屏可用
  @Trace indexTabMode:IndexTabMode = IndexTabMode.SideBar
}

export const configVM = new ConfigVM()