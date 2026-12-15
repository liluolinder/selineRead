import { LayoutType, HomePageMode } from "../models/HomeTypes"
import { XAnimation } from "../tools/AnimationManager"
import { homeVM } from "../viewmodels/home"
import { uiMaterial, window } from "@kit.ArkUI"
import { winVM } from "../viewmodels/window"
import { indexVM } from "../viewmodels"
import WindowsUtil from "../tools/WindowsUtil"
import { XPreferencesManager } from "../tools/XPreferences"
import { LayoutSwitchButton } from "./LayoutSwitchButton"

@ComponentV2
export struct HomeToolBar {
  build() {
    Row({ space: 10 }) {
      LayoutSwitchButton({
        layoutType: homeVM.layoutType,
        allowCoverWall: false,
        onLayoutChange: (type: LayoutType) => {
          XAnimation.runWithAnimation(() => {
            // 封面墙要横屏，其它布局回竖屏
            WindowsUtil.setPreferredOrientation(type != LayoutType.CoverWall
              ? window.Orientation.UNSPECIFIED
              : window.Orientation.AUTO_ROTATION_LANDSCAPE)
            homeVM.layoutType = type
            // 封面墙只在本次运行内生效（依赖横屏），不写入首选项，避免下次启动黑屏
            if (type != LayoutType.CoverWall) {
              XPreferencesManager.putPreferencesValue("SelineRead", "HomeLayoutType", type)
            }
          })
          setTimeout(() => {
            // 横屏墙要隐藏底部 tab，腾出整屏
            indexVM.tabsHeight = type != LayoutType.CoverWall ? 56 : 0
          }, 0)
        }
      })
      .visibility(homeVM.searchIsInForce ? Visibility.None : Visibility.Visible)

      Search({ value: homeVM.searchWord })
        .searchButton(homeVM.searchIsInForce ? $r('app.string.search') : undefined)
        .focusable(homeVM.searchIsInForce)
        .enableKeyboardOnFocus(homeVM.pageMode == HomePageMode.Search)
        .onTouch(() => {
          homeVM.searchIsInForce = true
        })
        .onChange((value)=>{
           homeVM.searchWord = value
          if (value == '') {
            XAnimation.runWithAnimation(()=>{
              homeVM.pageMode = HomePageMode.Recommend
            })
          }
        })
        .onSubmit((value) => {
          if (value == '') {
            XAnimation.runWithAnimation(()=>{
              homeVM.pageMode = HomePageMode.Recommend
            })
          }else {
            homeVM.startSearch(value)
          }
          XAnimation.runWithAnimation(() => {
            homeVM.searchIsInForce = false
          })
        })
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          interactive: true,
          lightEffect: { color: undefined },
        }))
        .useEffect(true)
        .layoutWeight(1)
    }
    .justifyContent(FlexAlign.End)
    .width('100%')
    .padding({ top: Math.max(winVM.topRectHeight, 16), left: 16, right: 16 })
    .transition(XAnimation.getAnimation('up'))
    .zIndex(2)
  }
}
