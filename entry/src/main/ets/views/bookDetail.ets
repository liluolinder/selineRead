import { BookCommentArk, BookFormatArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { winVM } from "../viewmodels/window"
import { SegmentButtonV2Items, SymbolGlyphModifier, TabSegmentButtonV2, uiMaterial } from '@kit.ArkUI';
import { BookDetailVM } from "../viewmodels/bookDetail";
import { BookDetailSkeleton } from "../components/BookDetailSkeleton";
import { WaterFlowLayout } from "../components/WaterFlowLayout";
import { zlibVM } from "../viewmodels/zlib";

@Builder
function BookDetailBuilder() {
  BookDetail()
}

@ComponentV2
export struct BookDetail {
  /** 页面状态与分页逻辑都放在 VM 里，组件只负责渲染。 */
  @Local bookDetailVM: BookDetailVM = new BookDetailVM()

  /** 宽屏两个页签集合：宽屏时简介移到左侧与封面并排，所以少一个页签。 */
  bookInfoSegButtonItem: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.book_detail_tab_basic') },
    { text: $r('app.string.book_detail_tab_intro') },
    { text: $r('app.string.book_detail_tab_comments') },
    { text: $r('app.string.book_detail_tab_related') },
  ]);

  bookInfoSegButtonItemWide: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.book_detail_tab_basic') },
    { text: $r('app.string.book_detail_tab_comments') },
    { text: $r('app.string.book_detail_tab_related') },
  ]);

  /** 宽屏断点：封面与简介左右布局，页签少一个「简介」。 */
  private isWide(): boolean {
    return winVM.windowWidth >= 840
  }

  /** 当前页签集合（宽屏 3 个 / 窄屏 4 个）。 */
  private segItems(): SegmentButtonV2Items {
    return this.isWide() ? this.bookInfoSegButtonItemWide : this.bookInfoSegButtonItem
  }

  /**
   * 把宽窄屏状态同步给 VM。
   *
   * 页签下标与语义页签的映射放在 VM 里（`selectedIndex` 双向绑定只能在 VM 侧监听），
   * 页面这里只负责在布局变化时通知一次。
   */
  private syncWide() {
    this.bookDetailVM.setWide(this.isWide())
  }

  private yearText(): string {
    return this.bookDetailVM.bookInfo.year > 0 ? `${this.bookDetailVM.bookInfo.year}` : ""
  }

  private extensionText(): string {
    const ext = this.bookDetailVM.bookInfo.extension
    return ext.length > 0 ? ext.toUpperCase() : ""
  }

  private languageText(): string {
    const lang = this.bookDetailVM.bookInfo.language
    return lang.length > 0 ? lang.toUpperCase() : ""
  }

  private infoColumns(): number {
    const w = winVM.windowWidth
    if (w >= 600) {
      return 2
    }
    return 1
  }

  /**
   * 基本信息表的全部条目；值为空时用占位符，保持行列对齐。
   *
   * 值是 `Resource | string`：空值走资源占位符，其余是服务端返回的纯文本。
   */
  private infoEntries(): Array<[Resource, Resource | string]> {
    const rows: Array<[Resource, Resource | string]> = []
    const dash = (v: string): Resource | string => v.length > 0 ? v : $r('app.string.book_detail_placeholder')
    rows.push([$r('app.string.book_detail_isbn'), dash(this.bookDetailVM.bookInfo.identifier)])
    rows.push([$r('app.string.book_detail_publisher'), dash(this.bookDetailVM.bookInfo.publisher)])
    rows.push([$r('app.string.book_detail_year'), dash(this.yearText())])
    rows.push([$r('app.string.book_detail_language'), dash(this.bookDetailVM.bookInfo.language)])
    rows.push([$r('app.string.book_detail_pages'),
      this.bookDetailVM.bookInfo.pages > 0 ? `${this.bookDetailVM.bookInfo.pages}` :
        $r('app.string.book_detail_placeholder')])
    rows.push([$r('app.string.book_detail_edition'), dash(this.bookDetailVM.bookInfo.edition)])
    rows.push([$r('app.string.book_detail_series'), dash(this.bookDetailVM.bookInfo.series)])
    rows.push([$r('app.string.book_detail_format'), dash(this.extensionText())])
    rows.push([$r('app.string.book_detail_filesize'), dash(this.bookDetailVM.bookInfo.sizeText())])
    rows.push([$r('app.string.book_detail_author'), dash(this.bookDetailVM.bookInfo.author)])
    return rows
  }

  /** 把条目按列数切成若干列，保证左列先排满、行数均衡。 */
  private infoRowsByColumn(col: number): Array<[Resource, Resource | string]> {
    const all = this.infoEntries()
    const columns = this.infoColumns()
    const perColumn = Math.ceil(all.length / columns)
    const result: Array<[Resource, Resource | string]> = []
    const start = col * perColumn
    for (let i = start; i < start + perColumn && i < all.length; i++) {
      result.push(all[i])
    }
    return result
  }

  @Builder
  infoItem(label: Resource, value: Resource | string) {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(13)
        .opacity(0.5)
        .width(64)
      Text(value)
        .fontSize(13)
        .opacity(0.9)
        .layoutWeight(1)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  infoColumn(index: number) {
    Column({ space: 12 }) {
      ForEach(this.infoRowsByColumn(index), (item: [Resource, Resource | string]) => {
        this.infoItem(item[0], item[1])
      }, (item: [Resource, Resource | string]) => `${index}-${item[1]}`)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  /** 生成 `[0, 1, … count-1]`，供 ForEach 渲染列。 */
  private columnIndexes(): Array<number> {
    const result: Array<number> = []
    for (let i = 0; i < this.infoColumns(); i++) {
      result.push(i)
    }
    return result
  }

  @Builder
  basicInfoBlock() {
    Column({ space: 14 }) {
      Text($r('app.string.book_detail_section_info'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Row({ space: 0 }) {
        ForEach(this.columnIndexes(), (col: number) => {
          this.infoColumn(col)
        }, (col: number) => `${col}-${this.infoColumns()}`)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({
      left: 14,
      right: 14,
      top: 14,
      bottom: 16
    })
  }

  /** 封面图。宽屏大图、窄屏小图。 */
  @Builder
  coverImage() {
    Image(this.bookDetailVM.bookInfo.cover)
      .alt($r('app.media.default_cover'))
      .width(this.isWide() ? 160 : 84)
      .height(this.isWide() ? 240 : 126)
      .borderRadius(10)
      .objectFit(ImageFit.Cover)
      .autoResize(true)
      .draggable(false)
      .clip(true)
  }

  /** 书名 / 作者 / 元信息。窄屏标题最多两行，避免撑高头部。 */
  @Builder
  titleMetaBlock() {
    Column({ space: 8 }) {
      Text(this.bookDetailVM.bookInfo.title)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .lineHeight(24)
        .maxLines(this.isWide() ? 3 : 2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (this.bookDetailVM.bookInfo.author.length > 0) {
        Text(this.bookDetailVM.bookInfo.author)
          .fontSize(13)
          .opacity(0.65)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      // 语言 / 年份 / 格式 / 大小 依次排开，只为有值的项留位
      Row({ space: 6 }) {
        if (this.languageText().length > 0) {
          Text(this.languageText())
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .padding({
              left: 6,
              right: 6,
              top: 2,
              bottom: 2
            })
            .borderRadius(5)
            .backgroundColor($r("sys.color.comp_background_gray"))
            .opacity(0.75)
        }
        if (this.yearText().length > 0) {
          Text(this.yearText())
            .fontSize(11)
            .opacity(0.5)
        }
        if (this.extensionText().length > 0) {
          Text(this.extensionText())
            .fontSize(11)
            .opacity(0.5)
        }
        if (this.bookDetailVM.bookInfo.sizeText().length > 0) {
          Text(this.bookDetailVM.bookInfo.sizeText())
            .fontSize(11)
            .opacity(0.5)
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 宽屏左栏的封面 + 文字：上下排列，封面居中。
   * 窄屏头部走 [headerBlock] 的左右布局，不复用这里。
   */
  @Builder
  bookSummaryBlock() {
    Column({ space: 12 }) {
      this.coverImage()
      this.titleMetaBlock()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  /**
   * 宽屏左栏：封面居中 + 书名信息 + 简介，整栏可滚动。
   *
   * padding 挂在 `Scroll` 上，滚动条才会贴在卡片内边、随滚动区域走，
   * 而不是跑到卡片外面。
   */
  @Builder
  wideInfoBlock() {
    Scroll() {
      Column({ space: 12 }) {
        this.bookSummaryBlock()

        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor($r("sys.color.comp_background_gray"))

        this.introBlock()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width(300)
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    // padding 挂在 Scroll 上，滚动条贴着内容区走
    .padding(14)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
    .clip(true)
  }

  /** 窄屏头部：封面与文字左右排布。 */
  /** 窄屏头部：封面居左、书名与元信息居右，左右排布。 */
  @Builder
  headerBlock() {
    Row({ space: 14 }) {
      this.coverImage()

      Column() {
        this.titleMetaBlock()
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(VerticalAlign.Top)
    .padding(12)
    .borderRadius(20)
    .backgroundColor($r("sys.color.comp_background_list_card"))
  }

  /** 页签条 + 分隔线。单独抽出来，宽屏时固定在顶部不随内容滚动。 */
  @Builder
  segTabs() {
    Column({ space: 10 }) {
      TabSegmentButtonV2({
        items: this.segItems(),
        // selectedIndex 是双向绑定，必须传变量（VM 里的 @Trace 字段）
        selectedIndex: this.bookDetailVM.segIndex!!,
        enableStateAnimation: true
      })

      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor($r("sys.color.comp_background_gray"))
    }
    .width('100%')
    .systemMaterial(new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      interactive: true,
      lightEffect: { color: undefined },
    }))
  }

  /** 页签内容，宽窄屏共用。 */
  @Builder
  tabContent() {
    Column() {
      if (this.bookDetailVM.bookInfoIndex == 0) {
        this.basicInfoBlock()
      } else if (this.bookDetailVM.bookInfoIndex == 1) {
        // 宽屏时简介已在左栏，这里不重复渲染
        if (!this.isWide()) {
          this.introBlock()
        }
      } else if (this.bookDetailVM.bookInfoIndex == 2) {
        this.commentsBlock()
      } else {
        this.similarBlock()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  introBlock() {
    Column({ space: 10 }) {
      // 简介正文：给足行高与宽度，否则长段中文会贴边、行距过密
      if (this.bookDetailVM.bookInfo.plainDescription().length > 0) {
        Text(this.bookDetailVM.bookInfo.plainDescription())
          .fontSize(14)
          .lineHeight(23)
          .opacity(0.85)
          .width('100%')
      } else {
        this.emptyBlock($r('app.string.book_detail_empty_intro'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: 4 })
  }

  @Builder
  emptyBlock(text: Resource) {
    Column() {
      Text(text)
        .fontSize(13)
        .opacity(0.45)
    }
    .width('100%')
    .padding({ top: 40, bottom: 40 })
    .justifyContent(FlexAlign.Center)
  }


  /** 单条评论：头像 + 昵称/时间 + 正文 + 点赞数。 */
  @Builder
  commentItem(comment: BookCommentArk) {
    Row({ space: 10 }) {
      Image(comment.user.avatar)
        .alt($r('app.media.default_cover'))
        .width(36)
        .height(36)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .clip(true)

      Column({ space: 5 }) {
        Row({ space: 8 }) {
          Text(comment.user.name)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (comment.user.isAdmin) {
            Text($r('app.string.book_detail_comment_admin'))
              .fontSize(9)
              .opacity(0.5)
          }

          Text(comment.timeText())
            .fontSize(11)
            .opacity(0.4)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(comment.text)
          .fontSize(13)
          .lineHeight(20)
          .opacity(0.8)
          .width('100%')

        if (comment.likes > 0) {
          Row({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.hand_thumbsup'))
              .fontSize(11)
              .fontColor([$r("sys.color.font_secondary")])
            Text(`${comment.likes}`)
              .fontSize(11)
              .opacity(0.45)
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  commentsBlock() {
    if (this.bookDetailVM.commentsDisabled) {
      this.emptyBlock($r('app.string.book_detail_comments_disabled'))
    } else if (!this.bookDetailVM.commentLoadedOnce && this.bookDetailVM.commentLoading) {
      this.emptyBlock($r('app.string.book_detail_loading'))
    } else if (this.bookDetailVM.commentError.length > 0) {
      this.emptyBlock($r('app.string.book_detail_comments_failed'))
    } else if (this.bookDetailVM.commendArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_empty_comments'))
    } else {
      Column({ space: 0 }) {
        ForEach(this.bookDetailVM.commendArray.dataArray, (comment: BookCommentArk) => {
          this.commentItem(comment)
        }, (comment: BookCommentArk) => `${comment.id}`)

        if (this.bookDetailVM.commentLoading) {
          Text($r('app.string.book_detail_loading'))
            .fontSize(12)
            .opacity(0.4)
            .width('100%')
            .padding({ top: 12, bottom: 12 })
        } else if (!this.bookDetailVM.commentHasMore) {
          Text($r('app.string.book_detail_comments_end'))
            .fontSize(11)
            .opacity(0.35)
            .width('100%')
            .padding({ top: 12, bottom: 12 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  /** 相关书籍：直接复用首页的瀑布流布局，但不要首页那套安全区留白。 */
  @Builder
  similarBlock() {
    if (this.bookDetailVM.similarLoading && this.bookDetailVM.similarArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_loading'))
    } else if (this.bookDetailVM.similarError.length > 0 && this.bookDetailVM.similarArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_similar_failed'))
    } else if (this.bookDetailVM.similarArray.totalCount() == 0) {
      this.emptyBlock($r('app.string.book_detail_empty_related'))
    } else {
      WaterFlowLayout({
        data: this.bookDetailVM.similarArray,
        contentStartOffset: 16,
        contentEndOffset: Math.max(16, winVM.bottomRectHeight),
        horizontalPadding: 16
      })
        .width('100%')
        .backgroundColor($r('sys.color.comp_background_gray'))
        .borderRadius(30)
    }
  }

  /**
   * 下载格式菜单。
   *
   * 第一行永远来自 `getBookDetailInfo`（详情那本），其余来自
   * `getBookDownloadFormats`。
   */
  @Builder
  downloadFormatsMenu() {
    Menu() {
      MenuItem({
        content: this.extensionText(),
        labelInfo: this.bookDetailVM.bookInfo.sizeText()
      }).onClick(()=>{
        zlibVM.client.getDownloadUrlByBook(this.bookDetailVM.bookInfo,(downloadInfo)=>{
          console.log(`meow:书名${downloadInfo.fileName}， 下载链接:${downloadInfo.downloadLink}`)
        },(error)=>{
          console.log(`meow:${error}`)
        })
      })

      ForEach(this.bookDetailVM.downloadFormats, (item: BookFormatArk) => {
        MenuItem({
          content: item.extension,
          labelInfo: item.sizeText
        })
      }, (item: BookFormatArk) => `${item.id}-${item.hash}`)
    }
  }

  @Builder
  navigationMenus() {
    Row({ space: 10 }) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.heart'))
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

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.download'))
          .fontSize(24)
          .fontColor([$r('sys.color.font_secondary')])
      }
      .bindMenu(this.downloadFormatsMenu())
      .onClick(() => {
        // 展开菜单时才去拉格式列表，避免进详情页就多打一个接口
        this.bookDetailVM.ensureDownloadFormats()
      })
      .size({ width: 40, height: 40 })
      .backgroundColor($r('sys.color.button_background_color_transparent'))
      .systemMaterial(new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        interactive: true,
        lightEffect: { color: undefined },
      }))
      .useEffect(true)

    }.justifyContent(FlexAlign.Center)
    .margin({ right: 16 })
    .height(56)
  }


  build() {
    NavDestination() {
      // 详情还没回来时显示骨架屏；加载完（成功或失败）再切换真实布局
      if (this.bookDetailVM.detailLoading && !this.bookDetailVM.detailLoadedOnce) {
        BookDetailSkeleton()
          .width('100%')
          .height('100%')
      } else if (this.isWide()) {
        // 宽屏：左侧封面 + 简介（自身可滚动），右侧页签固定在顶、只有内容滚动
        Row({ space: 12 }) {
          this.wideInfoBlock()

          Row() {
            Column({ space: 10 }) {
              // 页签固定在顶部，不随内容滚动
              Row() {
                this.segTabs()
              }.padding({ left: 16, right: 16 })

              if (this.bookDetailVM.bookInfoIndex == 3) {
                // 相关书籍：WaterFlowLayout 自带 List，再套 Scroll 会双层滚动导致内容被截断
                Row() {
                  this.similarBlock()
                }
                .layoutWeight(1)
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .padding({ left: 16, right: 16, bottom: 16 })
              } else {
                Scroll() {
                  this.tabContent()
                }
                .layoutWeight(1)
                .width('100%')
                .align(Alignment.Top)
                .scrollBar(BarState.Auto)
                .edgeEffect(EdgeEffect.Spring)
                // 滚到底继续翻页；loadComments 内部已做防重入，重复触发是安全的
                .onReachEnd(() => {
                  if (this.bookDetailVM.bookInfoIndex == 2) {
                    this.bookDetailVM.loadComments()
                  }
                })
                // padding 挂在 Scroll 上，滚动条贴着内容区走
                .padding({ left: 16, right: 16, bottom: 16 })
              }
            }
            .layoutWeight(1)
            .height('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 16 })
            .borderRadius(20)
            .backgroundColor($r("sys.color.comp_background_list_card"))
            .clip(true)
          }
          .layoutWeight(1)
          .height('100%')
          // 卡片与窗口右边缘的间距
          .padding({ right: 16 })
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, bottom: 16 })
      } else {
        // 窄屏：头部 + 页签内容纵向排布。
        // 相关书籍内部是 WaterFlowLayout 的 List，靠 nestedScroll 与外层 List 联动，
        // 不拆分支也能正常滚动（详见 WaterFlowLayout 的 nestedScroll 配置）。
        List({ space: 12 }) {
          ListItem() {
            this.headerBlock()
          }

          ListItem() {
            Column({ space: 10 }) {
              this.segTabs()
              this.tabContent()
            }
            .padding(16)
            .width('100%')
            .borderRadius(20)
            .backgroundColor($r("sys.color.comp_background_list_card"))
            .clip(true)
          }
        }
        .height('100%')
        .width('100%')
        .padding({ left: 16, right: 16 })
        .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        // 滚到底继续翻页；loadComments 内部已做防重入，重复触发是安全的
        .onReachEnd(() => {
          if (this.bookDetailVM.bookInfoIndex == 2) {
            this.bookDetailVM.loadComments()
          }
        })
      }
    }
    .title(this.bookDetailVM.bookInfo.title, {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .menus(this.navigationMenus())
    .backgroundColor($r("sys.color.comp_background_gray"))
    // 窗口宽度变化会切换宽窄屏布局，页签集合随之变化，这里把下标重新对齐
    .onAreaChange((_, __) => {
      this.syncWide()
    })
    .onReady((navCtx) => {
      let bookBriefInfo = navCtx.pathInfo.param as BookInfoBriefArk
      this.bookDetailVM.loadDetail(bookBriefInfo)
    })
  }
}
