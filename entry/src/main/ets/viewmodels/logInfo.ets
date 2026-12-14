import { BasicDataSource } from "../models/BasicDataSource"

@ObservedV2
export class LogInfo{
  @Trace level:string = ""
  @Trace message:string = ""

  public constructor(level:string, message:string) {
    this.level = level
    this.message = message
  }
}

@ObservedV2
export class LogVM{
  @Trace logs:BasicDataSource<LogInfo> = new BasicDataSource<LogInfo>()
}
export const logVM = new LogVM()