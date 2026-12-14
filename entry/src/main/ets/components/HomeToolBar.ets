import { HomeLayoutType, HomePageMode } from "../models/HomeTypes"
import { XAnimation } from "../tools/AnimationManager"
import { homeVM } from "../viewmodels/home"
import { uiMaterial, window } from "@kit.ArkUI"
import { winVM } from "../viewmodels/window"
import { indexVM } from "../viewmodels"
import WindowsUtil from "../tools/WindowsUtil"

@ComponentV2
export struct HomeToolBar {
  layoutArray: Resource[] = [
    $r('app.string.home_layout_waterfall'),
    $r('app.string.home_layout_list'),
    $r('app.string.home_layout_cover_wall')
  ]

  @Builder
  changeLayoutTypeMenu() {
    Menu() {
      ForEach(this.layoutArray, (value: Resource, idx: number) => {
        MenuItem({ content: value })
          .onClick(() => {
            XAnimation.runWithAnimation(()=>{
              WindowsUtil.setPreferredOrientation(idx != 2?window.Orientation.UNSPECIFIED:window.Orientation.AUTO_ROTATION_LANDSCAPE)
              homeVM.layoutType =
                idx == 0 ? HomeLayoutType.WaterFlow : idx == 1 ? HomeLayoutType.List : HomeLayoutType.CoverWall
            })
            setTimeout(()=>{
              indexVM.tabsHeight = idx != 2 ? 56 : 0
            },0)
          })
      })
    }
  }

  build() {
    Row({ space: 10 }) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.list_bullet_square'))
          .fontSize(24)
          .fontColor([$r('sys.color.font_secondary')])
      }
      .size({ width: 40, height: 40 })
      .backgroundColor($r('sys.color.button_background_color_transparent'))
      .systemMaterial(new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        interactive: true,
        lightEffect: { color: undefined },
      }))
      .useEffect(true)
      .bindMenu(this.changeLayoutTypeMenu())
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