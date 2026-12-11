import {
  BooklistPageArk,
  BookListParam,
  ReadlistArk,
  ReadlistPreviewBookArk
} from "libohos_app_cangjie_entry.zlibrary.so";
import { zlibVM } from "../viewmodels/zlib";

@ComponentV2
export struct BookList {
  @Local bookList: BooklistPageArk = new BooklistPageArk()

  aboutToAppear(): void {
    let param = new BookListParam()
    zlibVM.client.getBookList(param, (bookList) => {
      this.bookList = bookList
    }, (err) => {
      console.error(`meow:${err}`)
    })
  }

  build() {
    List({space:10}) {
      ForEach(this.bookList.readlists, (readList: ReadlistArk, idx: number) => {
        ListItem() {
          Scroll() {
            Row({ space: 10 }) {
              ForEach(this.bookList.previewBoks(readList.id), (books: ReadlistPreviewBookArk, idx2: number) => {
                Column({space:5}){
                  Image(books.coverUrl)
                    .aspectRatio(2 / 3)
                  Text(books.title)
                }.onClick(()=>{
                  console.log(`meow:${books.coverUrl}`)
                })
              })
            }.size({ width: '100%', height: '100%' })
          }.size({ width: '100%', height: '100%' })
          .scrollable(ScrollDirection.Horizontal)
        }.size({ width: '100%', height: 80 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
      })
    }.height('100%')
    .width('100%')
    .padding({ left: 16, right: 16 })
    .backgroundColor($r('sys.color.comp_background_gray'))
  }
}