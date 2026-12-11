@ObservedV2
export class IndexVM{
  @Trace tabsHeight:number = 56
  @Trace pathStack:NavPathStack = new NavPathStack()
}

export const indexVM = new IndexVM()