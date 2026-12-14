import { winVM } from "./window"

@ObservedV2
class IndexVM{
  @Trace tabsHeight:number = 56
  @Trace tabIndex:number = 0
  @Trace tabController:TabsController = new TabsController()
  @Trace pathStack:NavPathStack = new NavPathStack()
}

export const indexVM = new IndexVM()