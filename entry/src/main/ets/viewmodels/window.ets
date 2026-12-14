import { window } from "@kit.ArkUI"

@ObservedV2
class WindowsVM {
  @Trace bottomRectHeight: number = 0
  @Trace topRectHeight: number = 0
  @Trace leftRectHeight: number = 0
  @Trace rightRectHeight: number = 0
  @Trace windowWidth: number = 0
  @Trace windowHeight: number = 0
  @Trace windowState: window.WindowStatusType = window.WindowStatusType.UNDEFINED
  @Trace pcMode: boolean = false
  @Trace DecorHeight: number = 50

  isWide(): boolean {
    return this.windowWidth >= 600
  }

}

export const winVM = new WindowsVM()