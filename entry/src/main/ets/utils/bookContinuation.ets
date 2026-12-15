import { Want } from '@kit.AbilityKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { BookInfoBriefArk, ReadlistArk } from 'libohos_app_cangjie_entry.zlibrary.so'
import { continuation } from '../tools/Continuation'
import { indexVM } from '../viewmodels'
import { BookInfoParam } from '../models/BookInfoParam'
import { BookShareType } from './bookShare'

/** 书籍详情接续数据：id/hash 必填，title/author/cover 用于目标端首屏即时展示 */
export interface BookContinuationBook {
  id: number
  hash: string
  title?: string
  author?: string
  cover?: string
}

/** 书单详情接续数据：书单没有按 id 拉详情接口，title/description 必须随迁移数据携带 */
export interface BookContinuationReadlist {
  id: number
  title: string
  description: string
  /** 书单 hash（从书单 link 提取），目标端获取书单书籍时必须携带 */
  hash?: string
  /** 书单书籍数量，用于目标端首屏信息栏展示 */
  booksCount?: number
}

/** 从 want.parameters 解析出的接续业务数据 */
export interface BookContinuationPayload {
  type: BookShareType
  id: number
  hash?: string
  title?: string
  author?: string
  cover?: string
  description?: string
  booksCount?: number
}

/**
 * SelineRead 专属接续二次封装。
 *
 * 底层注册 / 开关系统接续能力在 tools/Continuation.ets（通用，可给其它项目复用）；
 * 这里只负责本项目的书籍 / 书单迁移字段组装、从 want 解析以及在目标端打开对应详情页。
 *
 * 数据规则与分享一致：
 * - 书籍：type=book + id + hash（附加本机已加载的 title/author/cover 帮助首屏展示）
 * - 书单：type=booklist + id + title + description
 */
export class BookContinuation {
  private readonly log: LinderLog = new LinderLog('BookContinuation')

  /** 书籍详情加载成功后注册接续；离开页面时调用 unregister(this)。 */
  registerBook(book: BookContinuationBook, owner?: object): void {
    continuation.register(() => this.buildBookPayload(book), owner)
  }

  /** 书单详情加载成功后注册接续；离开页面时调用 unregister(this)。 */
  registerBookList(readlist: BookContinuationReadlist, owner?: object): void {
    continuation.register(() => this.buildBookListPayload(readlist), owner)
  }

  /** 只注销自己注册的接续。 */
  unregister(owner?: object): void {
    continuation.unregister(owner)
  }

  /** 目标端在 onCreate/onNewWant 中判断本次是否为接续拉起并提取数据。 */
  extractFromWant(want: Want): BookContinuationPayload | undefined {
    const params = want.parameters
    if (params === undefined) {
      return undefined
    }
    const typeValue = params['type']
    if (typeValue !== 'book' && typeValue !== 'booklist') {
      return undefined
    }
    const rawId = params['id']
    let id = 0
    if (typeof rawId === 'number') {
      id = rawId
    } else if (typeof rawId === 'string') {
      id = Number(rawId)
    }
    if (!Number.isFinite(id) || id <= 0) {
      return undefined
    }
    if (typeValue === 'booklist') {
      return {
        type: 'booklist',
        id: id,
        hash: this.stringParam(params, 'hash'),
        booksCount: this.numberParam(params, 'booksCount'),
        title: this.stringParam(params, 'title'),
        description: this.stringParam(params, 'description')
      }
    }
    const hash = this.stringParam(params, 'hash')
    if (hash.length === 0) {
      return undefined
    }
    return {
      type: 'book',
      id: id,
      hash: hash,
      title: this.stringParam(params, 'title'),
      author: this.stringParam(params, 'author'),
      cover: this.stringParam(params, 'cover')
    }
  }

  /** 目标端数据与页面初始化完成后，按 type 手动恢复详情页（Navigation 路由）。 */
  restore(payload: BookContinuationPayload): void {
    if (payload.type === 'booklist') {
      const readlist = new ReadlistArk()
      readlist.id = payload.id
      readlist.title = payload.title ?? ''
      readlist.description = payload.description ?? ''
      readlist.hash = payload.hash ?? ''
      readlist.booksCount = payload.booksCount ?? 0
      this.log.info(`接续打开书单 id=${payload.id} 简介长度=${readlist.description.length}`)
      indexVM.pathStack.pushPathByName('BookListDetail', readlist)
      return
    }
    if (payload.hash === undefined || payload.hash.length === 0) {
      this.log.warn(`接续书籍缺少 hash，忽略 id=${payload.id}`)
      return
    }
    const brief = new BookInfoBriefArk()
    brief.id = payload.id
    brief.hash = payload.hash
    brief.title = payload.title ?? ''
    brief.author = payload.author ?? ''
    brief.cover = payload.cover ?? ''
    const param: BookInfoParam = { type: 'brief', data: brief }
    this.log.info(`接续打开书籍 id=${payload.id}`)
    indexVM.pathStack.pushPathByName('BookDetail', param)
  }

  private buildBookPayload(book: BookContinuationBook): Record<string, Object> | undefined {
    if (book.id <= 0 || book.hash.length === 0) {
      return undefined
    }
    const data: Record<string, Object> = {}
    data['type'] = 'book'
    data['id'] = book.id
    data['hash'] = book.hash
    if (book.title !== undefined && book.title.length > 0) {
      data['title'] = book.title
    }
    if (book.author !== undefined && book.author.length > 0) {
      data['author'] = book.author
    }
    if (book.cover !== undefined && book.cover.length > 0) {
      data['cover'] = book.cover
    }
    return data
  }

  private buildBookListPayload(readlist: BookContinuationReadlist): Record<string, Object> | undefined {
    if (readlist.id <= 0) {
      return undefined
    }
    const data: Record<string, Object> = {}
    data['type'] = 'booklist'
    data['id'] = readlist.id
    data['title'] = readlist.title
    data['description'] = readlist.description
    if (readlist.hash !== undefined && readlist.hash.length > 0) {
      data['hash'] = readlist.hash
    }
    if (readlist.booksCount !== undefined && readlist.booksCount > 0) {
      data['booksCount'] = readlist.booksCount
    }
    return data
  }

  private stringParam(params: Record<string, Object>, key: string): string {
    const value = params[key]
    return typeof value === 'string' ? value : ''
  }

  private numberParam(params: Record<string, Object>, key: string): number {
    const value = params[key]
    let parsed = 0
    if (typeof value === 'number') {
      parsed = value
    } else if (typeof value === 'string') {
      parsed = Number(value)
    }
    return Number.isFinite(parsed) && parsed > 0 ? Math.floor(parsed) : 0
  }
}

export const bookContinuation: BookContinuation = new BookContinuation()
