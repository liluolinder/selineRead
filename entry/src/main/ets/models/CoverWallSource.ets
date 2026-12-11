import { BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "./BasicDataSource"

/**
 * 封面墙的数据源：每本只需要「封面图 + 书名 + 作者」。
 */
export interface CoverWallSource {
  totalCount(): number
  getCover(index: number): ResourceStr
  getTitle(index: number): string
  getAuthor(index: number): string
}

/** 把推荐流 / 搜索结果的数据源转成封面墙能用的样子。 */
export class BookBriefWallSource implements CoverWallSource {
  private readonly books: BasicDataSource<BookInfoBriefArk>

  constructor(books: BasicDataSource<BookInfoBriefArk>) {
    this.books = books
  }

  totalCount(): number {
    return this.books.totalCount()
  }

  getCover(index: number): ResourceStr {
    return this.books.getData(index).cover
  }

  getTitle(index: number): string {
    return this.books.getData(index).title
  }

  getAuthor(index: number): string {
    return this.books.getData(index).author
  }
}
