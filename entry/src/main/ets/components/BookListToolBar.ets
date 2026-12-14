import { BookListOrderOption } from "../models/BookListTypes"
import { XAnimation } from "../tools/AnimationManager"
import { bookListVM } from "../viewmodels/booklist"
import { winVM } from "../viewmodels/window"
import { uiMaterial } from "@kit.ArkUI"

@ComponentV2
export struct BookListToolBar {

  private orderOptions: SelectOption[] = bookListVM.orderOption.map(
    (item: BookListOrderOption): SelectOption => {
      const option: SelectOption = { value: item.label }
      return option
    })

  build() {
    Row({ space: 10 }) {
      Select(this.orderOptions)
        .selected(bookListVM.orderIndex)
        .value(this.orderOptions[bookListVM.orderIndex].value)
        .font({ size: 14 })
        .optionFont({ size: 14 })
        .selectedOptionFont({ size: 14, weight: FontWeight.Medium })
        .optionWidth(140)
        .height(40)
        .backgroundColor($r('sys.color.button_background_color_transparent'))
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          interactive: true,
          lightEffect: { color: undefined },
        }))
        .useEffect(true)
        .visibility(bookListVM.searchIsInForce? Visibility.None : Visibility.Visible)
        .onSelect((index: number) => {
          bookListVM.changeOrder(index)
        })

      Search({ value: bookListVM.searchWord })
        .searchButton(bookListVM.searchIsInForce? $r('app.string.search') : undefined)
        .focusable(bookListVM.searchIsInForce)
        .enableKeyboardOnFocus(true)
        .height(40)
        .onTouch(() => {
          bookListVM.searchIsInForce = true
        })
        .onChange((value: string) => {
          bookListVM.searchWord = value
          if (value === '' && bookListVM.isSearching) {
            bookListVM.startSearch('')
          }
        })
        .onSubmit((value: string) => {
          bookListVM.startSearch(value)
          bookListVM.searchIsInForce = false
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
