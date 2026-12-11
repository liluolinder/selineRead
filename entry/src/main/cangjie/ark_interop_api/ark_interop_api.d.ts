export declare class Zlib {
    addListen(returnFunc: (funcArg0: string, funcArg1: string) => void): void
    getPopularBooks(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getBookDetailInfo(book: BookInfoBriefArk, returnFunc: (funcArg0: BookInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookComments(bookId: number, offset: number, returnFunc: (funcArg0: BookCommentsPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDownloadFormats(book: BookInfoBriefArk, returnFunc: (funcArg0: Array<BookFormatArk>) => void, errFunc: (funcArg0: string) => void): void
    getSimilarBook(book: BookInfoArk, returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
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

export declare interface CustomLib {
    BookFormatArk: {new (): BookFormatArk}
    BookInfoArk: {new (): BookInfoArk}
    BookInfoBriefArk: {new (): BookInfoBriefArk}
    CommentUserArk: {new (): CommentUserArk}
    BookCommentArk: {new (): BookCommentArk}
    BookCommentsPageArk: {new (): BookCommentsPageArk}
    Zlib: {new (baseUrl: string, seedUrl: string): Zlib}
}