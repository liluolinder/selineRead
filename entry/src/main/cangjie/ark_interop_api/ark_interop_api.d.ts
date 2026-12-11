export declare class Zlib {
    addListen(returnFunc: (funcArg0: string, funcArg1: string) => void): void
    login(email: string, password: string, errFunc: (funcArg0: string) => void): void
    getPopularBooks(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    searchBook(param: SearchParam, returnFunc: (funcArg0: BookPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDetailInfo(book: BookInfoBriefArk, returnFunc: (funcArg0: BookInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookComments(bookId: number, offset: number, returnFunc: (funcArg0: BookCommentsPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDownloadFormats(book: BookInfoBriefArk, returnFunc: (funcArg0: Array<BookFormatArk>) => void, errFunc: (funcArg0: string) => void): void
    getSimilarBook(book: BookInfoArk, returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getDownloadUrlByBook(book: BookInfoArk, returnFunc: (funcArg0: DownloadInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookList(param: BookListParam, returnFunc: (funcArg0: BooklistPageArk) => void, errFunc: (funcArg0: string) => void): void
}

export declare class PaginationArk {
    limit: number
    current: number
    totalItems: number
    totalPages: number
    hasMore: boolean
}

export declare class BookPageArk {
    books: Array<BookInfoArk>
    pagination: PaginationArk
}

export declare class SearchParam {
    searchWord: string
    yearFrom: number | undefined
    yearTo: number | undefined
    languages: Array<string>
    extensions: Array<string>
    order: string | undefined
    page: number
    limit: number
}

export declare class DownloadInfoArk {
    downloadLink: string
    description: string | undefined
    author: string | undefined
    extension: string
    allowDownload: boolean
    available: boolean
    fileName: string
}

export declare class BookCommentsPageArk {
    comments: Array<BookCommentArk>
    commentsDisabled: boolean
    nextOffset: number
    offset: number
    size: number
    isEmpty(): boolean
}

export declare class BookCommentArk {
    id: number
    objectType: string
    objectId: number
    parentId: number
    userId: number
    text: string
    date: string
    dateRelative: string
    user: CommentUserArk
    likes: number
    liked: boolean
    isReply(): boolean
    timeText(): string
}

export declare class CommentUserArk {
    name: string
    avatar: string
    cover: string
    hash: string
    isPremium: boolean
    isCurrentUser: boolean
    isAdmin: boolean
}

export declare class ReadlistPreviewBookArk {
    id: number
    title: string
    author: string
    cover: string
    coverUrl: string
    link: string
    language: string
    identifier: string
}

export declare class ReadlistArk {
    id: number
    userId: number
    title: string
    description: string
    languages: string
    publicReadlist: boolean
    adult: boolean
    editorsChoice: boolean
    viewsCount: number
    booksCount: number
    favoritesCount: number
    commentsCount: number
    color: number
    date: string
    dateUpdated: string
    link: string
}

export declare class BooklistPageArk {
    readlists: Array<ReadlistArk>
    nextPage: number
    previewBoks(readlistId: number): Array<ReadlistPreviewBookArk>
}

export declare class BookListParam {
    page: number
    order: string
    searchQuery: string
}

export declare class BookInfoBriefArk {
    id: number
    isbn: string
    url: string
    title: string
    author: string
    cover: string
    coverData: string
    hash: string
}

export declare class BookInfoArk {
    id: number
    contentType: string
    title: string
    author: string
    volume: string
    year: number
    edition: string
    publisher: string
    identifier: string
    language: string
    pages: number
    series: string
    cover: string
    termsHash: string
    active: number
    deleted: number
    filesize: number
    filesizeString: string
    extension: string
    md5: string
    sha256: string
    href: string
    hash: string
    kindleAvailable: boolean
    sendToEmailAvailable: boolean
    interestScore: string
    qualityScore: string
    description: string
    dl: string
    readOnlineUrl: string
    isUserSavedBook: boolean
    dateSaved: string
    readOnlineAvailable: boolean
    sizeText(): string
    downloadable(): boolean
    webpage(baseUrl: string): string
    plainDescription(): string
}

export declare class BookFormatArk {
    id: number
    hash: string
    extension: string
    filesize: number
    filesizeString: string
    sizeText: string
}

export declare class LinderLog {
    info(message: string): void
    warn(message: string): void
    error(message: string): void
    debug(message: string): void
    moduleName(): string
}

export declare interface CustomLib {
    LinderLog: {new (module: string): LinderLog}
    BookFormatArk: {new (): BookFormatArk}
    BookInfoArk: {new (): BookInfoArk}
    BookInfoBriefArk: {new (): BookInfoBriefArk}
    BookListParam: {new (): BookListParam}
    BooklistPageArk: {new (): BooklistPageArk}
    ReadlistArk: {new (): ReadlistArk}
    ReadlistPreviewBookArk: {new (): ReadlistPreviewBookArk}
    CommentUserArk: {new (): CommentUserArk}
    BookCommentArk: {new (): BookCommentArk}
    BookCommentsPageArk: {new (): BookCommentsPageArk}
    DownloadInfoArk: {new (): DownloadInfoArk}
    SearchParam: {new (): SearchParam}
    BookPageArk: {new (): BookPageArk}
    PaginationArk: {new (): PaginationArk}
    Zlib: {new (baseUrl: string, seedUrl: string): Zlib}
}