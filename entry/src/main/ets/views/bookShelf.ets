import { Want, wantConstant } from "@kit.AbilityKit"
import { fileIo, fileUri } from "@kit.CoreFileKit"
import { LinderLog } from "libohos_app_cangjie_entry.applog.so"
import { ShelfBook } from "../models/ShelfBook"
import { XContext } from "../tools/XContext"
import { DownloadModel, downloadVM } from "../viewmodels/download"
import { winVM } from "../viewmodels/window"
import { SegmentButtonV2Items, TabSegmentButtonV2 } from "@kit.ArkUI"
import { XAnimation } from "../tools/AnimationManager"

/** 书架认得的电子书后缀。 */
const BOOK_SUFFIX: string[] = ['epub', 'pdf', 'mobi', 'azw3', 'azw', 'fb2', 'txt', 'djvu',
  'cbz', 'cbr', 'rtf', 'lit', 'pdb', 'chm', 'html', 'htm']

const log = new LinderLog("BookShelf")

/**
 * 书架：扫下载目录里的实际文件，而不是只信下载记录。
 *
 * 只看数据库的话，用户手动删了文件、或者把书挪走了，卡片还会赖在书架上；
 * 反过来只看目录的话，又拿不到封面和作者。所以两边结合：
 * 目录决定「有哪些书」，下载记录只负责补封面 / 作者 / 正确书名。
 */
@ComponentV2
export struct BookShelf {
  @Local books: ShelfBook[] = []

  /** 最近一次扫描的目录。 */
  @Local scannedDir: string = ''

  /** 扫不到书时的原因，显示在空态里方便排查。 */
  @Local diagnostic: string = ''

  downloadPageSegItem: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.bookshelf_tab_local') },    // 本地
    { text: $r('app.string.bookshelf_tab_account') },  // 账户收藏
  ]);

  aboutToAppear(): void {
    this.refresh()
  }

  /** 后缀是否是可展示的电子书。 */
  private isBookFile(name: string): boolean {
    const dot = name.lastIndexOf('.')
    if (dot < 0 || dot == name.length - 1) {
      return false
    }
    const suffix = name.substring(dot + 1).toLowerCase()
    return BOOK_SUFFIX.includes(suffix)
  }

  /** 去掉后缀、以及下载站加在末尾的 `(Z-Library)`，剩下的当书名。 */
  private nameWithoutSuffix(name: string): string {
    const dot = name.lastIndexOf('.')
    let result = dot < 0 ? name : name.substring(0, dot)
    const suffixIndex = result.toLowerCase().lastIndexOf('(z-library)')
    if (suffixIndex > 0) {
      result = result.substring(0, suffixIndex).trim()
    }
    return result
  }

  /** 从完整路径里取文件名。 */
  private fileNameOf(path: string): string {
    const slash = path.lastIndexOf('/')
    return slash < 0 ? path : path.substring(slash + 1)
  }

  /**
   * 归一化后再比名字。
   *
   * 下载器会把标题里的 `:`、`_`、`()` 这类字符处理掉，所以文件名和库里
   * 存的标题基本不可能逐字相等——统一去掉括号、冒号、下划线、横线、
   * 点号、空格再比，才能对上。
   */
  private normalizeName(text: string): string {
    let result = text.toLowerCase()
    const drop: string[] = ['(', ')', '[', ']', ':', '_', '-', '.', ' ', '\u3000']
    for (const ch of drop) {
      result = result.split(ch).join('')
    }
    return result
  }

  /** 切成小写单词，标点当分隔符；单字符的碎片（如 `a`）丢掉，避免噪音。 */
  private tokenize(text: string): string[] {
    let cleaned = text.toLowerCase()
    const separators: string[] = ['(', ')', '[', ']', ':', '_', '-', '.', ',', '/', '|', '&',
      '，', '。', '：', '（', '）', '、', '\u3000', ' ']
    for (const ch of separators) {
      cleaned = cleaned.split(ch).join(' ')
    }
    const words: string[] = []
    for (const part of cleaned.split(' ')) {
      if (part.length > 1) {
        words.push(part)
      }
    }
    return words
  }

  /**
   * 给一个本地文件找对应的下载记录。
   *
   * 按可靠度从高到低逐层退：
   * 1. 落盘路径完全一致；
   * 2. 文件名里带这本书的 hash；
   * 3. 归一化后互相包含（文件名可能带 `(Z-Library)`、标点被替换）；
   * 4. 词命中：书名超过一半的单词出现在文件名里。
   *
   * 只做 1、3 两层的话，标题被截断、词序变了、或者中间夹了年份之类的
   * 都会漏，所以补了 4。
   */
  private findRecord(path: string, fileName: string): DownloadModel | undefined {
    const list = downloadVM.localEntries
    const target = this.normalizeName(fileName)
    const fileWords = this.tokenize(fileName)

    // 1. 路径精确
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      if (model.filePath.length > 0 && model.filePath === path) {
        return model
      }
    }

    // 2. hash
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      const hash = model.bookInfo.hash
      if (hash.length >= 8 && fileName.toLowerCase().includes(hash.toLowerCase())) {
        return model
      }
    }

    // 3. 归一化互含
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      const title = this.normalizeName(model.bookInfo.title)
      if (title.length == 0) {
        continue
      }
      if (target.includes(title) || title.includes(target)) {
        return model
      }
    }

    // 4. 词命中：书名过半的词出现在文件名里
    for (let i = 0; i < list.totalCount(); i++) {
      const model: DownloadModel = list.getData(i)
      const titleWords = this.tokenize(model.bookInfo.title)
      if (titleWords.length == 0) {
        continue
      }
      let hit = 0
      for (const word of titleWords) {
        if (fileWords.includes(word)) {
          hit++
        }
      }
      if (hit >= 2 && hit * 2 >= titleWords.length) {
        return model
      }
    }
    return undefined
  }

  /** 扫下载目录，重建书架；扫不到书时把原因留在页面上。 */
  private async refresh(): Promise<void> {
    let dir = ''
    try {
      dir = await XContext.getDownloadFolderPath()
    } catch (error) {
      this.books = []
      this.diagnostic = `取不到下载目录：${error}`
      return
    }
    this.scannedDir = dir

    let names: string[] = []
    try {
      names = fileIo.listFileSync(dir)
    } catch (error) {
      this.books = []
      this.diagnostic = `读不了目录：${dir}（${error}）`
      return
    }

    this.books = this.pickBooks(dir, names)
    this.diagnostic = this.books.length > 0 ? '' : `目录里没有找到电子书：${dir}（共 ${names.length} 个文件）`
  }

  /** 从目录列表里挑出电子书，并用下载记录补元数据。 */
  private pickBooks(dir: string, names: string[]): ShelfBook[] {
    const result: ShelfBook[] = []
    for (const name of names) {
      if (!this.isBookFile(name)) {
        continue
      }
      const path = dir.endsWith('/') ? dir + name : dir + '/' + name
      const record = this.findRecord(path, name)
      if (record === undefined) {
        // 记下来方便对：哪个文件没匹配上、库里前几条标题长什么样
        const titles: string[] = []
        const total = downloadVM.localEntries.totalCount()
        for (let i = 0; i < Math.min(5, total); i++) {
          titles.push(downloadVM.localEntries.getData(i).bookInfo.title)
        }
        log.warn(`未匹配到下载记录: ${name} | 候选 ${total} 条: ${titles.join(' / ')}`)
      }
      const book: ShelfBook = {
        path: path,
        title: record !== undefined && record.bookInfo.title.length > 0
          ? record.bookInfo.title : this.nameWithoutSuffix(name),
        author: record !== undefined ? record.bookInfo.author : '',
        cover: record !== undefined ? record.bookInfo.cover : undefined
      }
      result.push(book)
    }
    return result
  }

  /**
   * 用第三方应用打开本地文件。
   *
   * 传 `bundleName` 就指定应用，不传则交给系统选。
   * 带上读写授权，否则对方拿到 URI 也读不了。
   */
  private openWith(book: ShelfBook, bundleName?: string): void {
    const want: Want = {
      action: 'ohos.want.action.viewData',
      uri: fileUri.getUriFromPath(book.path),
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION |
        wantConstant.Flags.FLAG_AUTH_WRITE_URI_PERMISSION
    }
    if (bundleName !== undefined) {
      want.bundleName = bundleName
    }
    XContext.getAbilityContext().startAbility(want).catch(() => {
      XContext.toast('没有可以打开这本书的应用')
    })
  }

  /** 删除：先确认，再删文件，最后把下载记录和列表一起清掉。 */
  private deleteBook(book: ShelfBook): void {
    XContext.openTextDialog({
      title: '删除',
      message: `确定删除《${book.title}》？文件会从本机移除。`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: $r('sys.color.warning'),
        action: () => {
          try {
            fileIo.unlinkSync(book.path)
          } catch (error) {
          }
          const record = this.findRecord(book.path, this.fileNameOf(book.path))
          if (record !== undefined) {
            downloadVM.removeEntry(record)
          }
          this.refresh()
        }
      }
    })
  }

  /** 长按 / 右键菜单。 */
  @Builder
  bookMenu(book: ShelfBook) {
    Menu() {
      MenuItem({ content: '打开' })
        .onClick(() => {
          this.openWith(book)
        })

      MenuItem({ content: '用格物阅读打开' })
        .onClick(() => {
          this.openWith(book, 'com.hm.ultimate.reader')
        })

      MenuItem({ content: '用华为阅读打开' })
        .onClick(() => {
          this.openWith(book, 'com.huawei.hmsapp.books')
        })

      MenuItem({ content: '删除' })
        .contentFontColor($r('sys.color.warning'))
        .onClick(() => {
          this.deleteBook(book)
        })
    }
  }

  /** 列表行：封面 + 书名 / 作者 / 文件名。 */
  @Builder
  bookRow(book: ShelfBook) {
    Row({ space: 12 }) {
      Image(book.cover ?? $r('app.media.default_cover'))
        .alt($r('app.media.default_cover'))
        .width(48)
        .aspectRatio(2 / 3)
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .borderRadius(8)
        .clip(true)

      Column({ space: 6 }) {
        Text(book.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(book.author)
          .fontSize(12)
          .opacity(0.55)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(this.fileNameOf(book.path))
          .fontSize(11)
          .opacity(0.35)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)
    }
    .width('100%')
    .padding(12)
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .onClick(() => {
      this.openWith(book)
    })
  }

  @Builder
  emptyBlock() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.book'))
        .fontSize(32)
        .fontColor([$r('sys.color.font_secondary')])
        .opacity(0.5)

      Text('书架还是空的，去下载几本书吧')
        .fontSize(14)
        .opacity(0.5)

      if (this.diagnostic.length > 0) {
        Text(this.diagnostic)
          .fontSize(11)
          .opacity(0.35)
          .textAlign(TextAlign.Center)
          .padding({ left: 32, right: 32 })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack({alignContent:Alignment.Top}){

      Row(){
        TabSegmentButtonV2({
          items:  this.downloadPageSegItem,
          selectedIndex: 0,
          enableStateAnimation: true
        })
      }.justifyContent(FlexAlign.End)
      .width('100%')
      .padding({ top: Math.max(winVM.topRectHeight, 16), left: 16, right: 16 })
      .transition(XAnimation.getAnimation('up'))
      .zIndex(2)

      Column() {
        if (this.books.length == 0) {
          this.emptyBlock()
        } else {
          List({ space: 10 }) {
            ForEach(this.books, (book: ShelfBook) => {
              ListItem() {
                this.bookRow(book)
              }
              .bindContextMenu(this.bookMenu(book), ResponseType.RightClick)
              .bindContextMenu(this.bookMenu(book), ResponseType.LongPress)
            }, (book: ShelfBook) => book.path)
          }
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16 })
          .contentStartOffset(Math.max(winVM.topRectHeight, 16) + 64)
          .contentEndOffset(Math.max(winVM.bottomRectHeight, 16) + 64)
        }
      }
      .size({width:"100%", height:'100%'})
    } .backgroundColor($r('sys.color.comp_background_gray'))
    .size({width:"100%", height:'100%'})
  }
}
