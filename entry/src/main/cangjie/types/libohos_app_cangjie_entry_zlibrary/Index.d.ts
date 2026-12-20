export declare class Zlib {
    addListen(returnFunc: (funcArg0: string, funcArg1: string) => void): void
    login(email: string, password: string, returnFunc: (funcArg0: ZlibUserArk) => void, errFunc: (funcArg0: string) => void): void
    changeAccount(account: ZlibCredentialArk): void
    clearAccount(): void
    changeCustomUrl(newUrl: string): void
    changeSeedUrl(newUrl: string): void
    getProfile(returnFunc: (funcArg0: ZlibUserArk) => void, errFunc: (funcArg0: string) => void): void
    getUserSaved(page: number, returnFunc: (funcArg0: BookPageArk) => void, errFunc: (funcArg0: string) => void): void
    saveBook(bookId: number, returnFunc: () => void, errFunc: (funcArg0: string) => void): void
    unsaveBook(bookId: number, returnFunc: () => void, errFunc: (funcArg0: string) => void): void
    getPopularBooks(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getUserRecommendBook(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    searchBook(param: SearchParam, returnFunc: (funcArg0: BookPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDetailInfo(book: BookInfoBriefArk, returnFunc: (funcArg0: BookInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookComments(bookId: number, offset: number, returnFunc: (funcArg0: BookCommentsPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDownloadFormats(book: BookInfoBriefArk, returnFunc: (funcArg0: Array<BookFormatArk>) => void, errFunc: (funcArg0: string) => void): void
    getSimilarBook(book: BookInfoArk, returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getDownloadUrlByBook(book: BookInfoArk, returnFunc: (funcArg0: DownloadInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getDownloadUrlByID(id: number, hash: string, returnFunc: (funcArg0: DownloadInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookList(param: BookListParam, returnFunc: (funcArg0: BooklistPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookListBooks(readlistId: number, hash: string, page: number, returnFunc: (funcArg0: Array<BookInfoArk>) => void, errFunc: (funcArg0: string) => void): void
    getAccountDownloadHistory(returnFunc: (funcArg0: BookPageArk) => void, page: number, errFunc: (funcArg0: string) => void): void
    constructor (baseUrl: string, seedUrl: string)
}

export declare class ZlibCredentialArk {
    userId: string
    userKey: string
    constructor (userId: string, userKey: string)
}

export declare class ZlibUserArk {
    id: number
    email: string
    name: string
    kindleEmail: string | undefined
    remixUserKey: string
    downloadsToday: number
    downloadsLimit: number
    confirmed: boolean
    isPremium: boolean
    downloadsLeft: number
    constructor ()
}

export declare class PaginationArk {
    limit: number
    current: number
    totalItems: number
    totalPages: number
    hasMore: boolean
    constructor ()
}

export declare class BookPageArk {
    books: Array<BookInfoArk>
    pagination: PaginationArk
    constructor ()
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
    constructor ()
}

export declare class DownloadInfoArk {
    downloadLink: string
    description: string | undefined
    author: string | undefined
    extension: string
    allowDownload: boolean
    available: boolean
    fileName: string
    constructor ()
}

export declare class BookCommentsPageArk {
    comments: Array<BookCommentArk>
    commentsDisabled: boolean
    nextOffset: number
    offset: number
    size: number
    isEmpty(): boolean
    constructor ()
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
    constructor ()
}

export declare class CommentUserArk {
    name: string
    avatar: string
    cover: string
    hash: string
    isPremium: boolean
    isCurrentUser: boolean
    isAdmin: boolean
    constructor ()
}

export declare class ReadlistPreviewBookArk {
    id: number
    title: string
    author: string
    coverUrl: string
    link: string
    constructor ()
}

export declare class ReadlistArk {
    id: number
    userId: number
    title: string
    description: string
    author: string
    authorProfile: string
    authorAvatar: string
    publicReadlist: boolean
    editorsChoice: boolean
    viewsCount: number
    booksCount: number
    commentsCount: number
    color: number
    link: string
    hash: string
    constructor ()
}

export declare class BooklistPageArk {
    readlists: Array<ReadlistArk>
    nextPage: number
    previewBoks(readlistId: number): Array<ReadlistPreviewBookArk>
    constructor ()
}

export declare class BookListParam {
    page: number
    order: string
    searchQuery: string
    constructor ()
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
    toCJ(): void
    constructor ()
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
    constructor ()
}

export declare class BookFormatArk {
    id: number
    hash: string
    extension: string
    filesize: number
    filesizeString: string
    sizeText: string
    constructor ()
}

