export declare class Zlib {
    addListen(returnFunc: (funcArg0: string, funcArg1: string) => void): void
    login(email: string, password: string, returnFunc: (funcArg0: ZlibUserArk) => void, errFunc: (funcArg0: string) => void): void
    changeAccount(account: ZlibCredentialArk): void
    clearAccount(): void
    changeCustomUrl(newUrl: string): void
    changeSeedUrl(newUrl: string): void
    getProfile(returnFunc: (funcArg0: ZlibUserArk) => void, errFunc: (funcArg0: string) => void): void
    getPopularBooks(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getUserRecommendBook(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    searchBook(param: SearchParam, returnFunc: (funcArg0: BookPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDetailInfo(book: BookInfoBriefArk, returnFunc: (funcArg0: BookInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookComments(bookId: number, offset: number, returnFunc: (funcArg0: BookCommentsPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDownloadFormats(book: BookInfoBriefArk, returnFunc: (funcArg0: Array<BookFormatArk>) => void, errFunc: (funcArg0: string) => void): void
    getSimilarBook(book: BookInfoArk, returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getDownloadUrlByBook(book: BookInfoArk, returnFunc: (funcArg0: DownloadInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookList(param: BookListParam, returnFunc: (funcArg0: BooklistPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookListBooks(readlistId: number, page: number, returnFunc: (funcArg0: Array<BookInfoArk>) => void, errFunc: (funcArg0: string) => void): void
    getAccountDownloadHistory(returnFunc: (funcArg0: BookPageArk) => void, page: number, errFunc: (funcArg0: string) => void): void
}

export declare class ZlibCredentialArk {
    userId: string
    userKey: string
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

export declare class DownloadTaskArk {
    setProgressCallback(callback: (funcArg0: DownloadProgressArk) => void): DownloadTaskArk
    setErrorCallback(callback: (funcArg0: string) => void): DownloadTaskArk
    setStartCallback(callback: () => void): DownloadTaskArk
    setPauseCallback(callback: () => void): DownloadTaskArk
    setResumeCallback(callback: () => void): DownloadTaskArk
    setCancelCallback(callback: () => void): DownloadTaskArk
    setRetryCallback(callback: (funcArg0: number, funcArg1: number) => void): DownloadTaskArk
    setCompleteCallback(callback: () => void): DownloadTaskArk
    setStatusCallback(callback: (funcArg0: string) => void): DownloadTaskArk
    setPendingCallback(callback: () => void): DownloadTaskArk
    setCheckingCallback(callback: () => void): DownloadTaskArk
    setMergingCallback(callback: () => void): DownloadTaskArk
    getStatus(): string
    getDownloadedBytes(): number
    getFailureReason(): string
    getSavePath(): string
    getThreadCount(): number
    getRemoteSize(): number
    isRangeSupported(): boolean
    getProgress(): DownloadProgressArk
    start(): void
    pause(): void
    resume(): void
    cancel(): void
    await(): void
}

export declare class DownloadProgressArk {
    downloadedBytes: number
    totalBytes: number
    speed: number
    threads: number
    progress: number
    formattedSpeed: string
    formattedDownloaded: string
    formattedTotal: string
    etaSeconds(): number
    toString(): string
}

export declare class DownloadConfigArk {
    setUrl(url: string): DownloadConfigArk
    setSavePath(path: string): DownloadConfigArk
    setThreadCount(count: number): DownloadConfigArk
    setReadTimeoutS(timeout: number): DownloadConfigArk
    setReadTimeoutM(timeout: number): DownloadConfigArk
    setReadTimeoutH(timeout: number): DownloadConfigArk
    setWriteTimeoutS(timeout: number): DownloadConfigArk
    setWriteTimeoutM(timeout: number): DownloadConfigArk
    setWriteTimeoutH(timeout: number): DownloadConfigArk
    setBufferSize(size: number): DownloadConfigArk
    setMaxRetries(retries: number): DownloadConfigArk
    addHeader(key: string, value: string): DownloadConfigArk
    setHeaders(headers: Map<string, string>): DownloadConfigArk
    setEnableRange(enable: boolean): DownloadConfigArk
    setProbeBeforeDownload(enabled: boolean): DownloadConfigArk
    setMaxThreads(count: number): DownloadConfigArk
    setMinSegmentSize(size: number): DownloadConfigArk
    setFollowRedirects(enabled: boolean): DownloadConfigArk
    setUserAgent(value: string): DownloadConfigArk
}

export declare class LinderLog {
    info(message: string): void
    warn(message: string): void
    error(message: string): void
    debug(message: string): void
    moduleName(): string
}

export declare class Zlib {
    addListen(returnFunc: (funcArg0: string, funcArg1: string) => void): void
    login(email: string, password: string, returnFunc: (funcArg0: ZlibUserArk) => void, errFunc: (funcArg0: string) => void): void
    changeAccount(account: ZlibCredentialArk): void
    clearAccount(): void
    changeCustomUrl(newUrl: string): void
    changeSeedUrl(newUrl: string): void
    getProfile(returnFunc: (funcArg0: ZlibUserArk) => void, errFunc: (funcArg0: string) => void): void
    getPopularBooks(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getUserRecommendBook(returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    searchBook(param: SearchParam, returnFunc: (funcArg0: BookPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDetailInfo(book: BookInfoBriefArk, returnFunc: (funcArg0: BookInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookComments(bookId: number, offset: number, returnFunc: (funcArg0: BookCommentsPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookDownloadFormats(book: BookInfoBriefArk, returnFunc: (funcArg0: Array<BookFormatArk>) => void, errFunc: (funcArg0: string) => void): void
    getSimilarBook(book: BookInfoArk, returnFunc: (funcArg0: Array<BookInfoBriefArk>) => void, errFunc: (funcArg0: string) => void): void
    getDownloadUrlByBook(book: BookInfoArk, returnFunc: (funcArg0: DownloadInfoArk) => void, errFunc: (funcArg0: string) => void): void
    getBookList(param: BookListParam, returnFunc: (funcArg0: BooklistPageArk) => void, errFunc: (funcArg0: string) => void): void
    getBookListBooks(readlistId: number, page: number, returnFunc: (funcArg0: Array<BookInfoArk>) => void, errFunc: (funcArg0: string) => void): void
    getAccountDownloadHistory(returnFunc: (funcArg0: BookPageArk) => void, page: number, errFunc: (funcArg0: string) => void): void
}

export declare class ZlibCredentialArk {
    userId: string
    userKey: string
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

export declare class DownloadTaskArk {
    setProgressCallback(callback: (funcArg0: DownloadProgressArk) => void): DownloadTaskArk
    setErrorCallback(callback: (funcArg0: string) => void): DownloadTaskArk
    setStartCallback(callback: () => void): DownloadTaskArk
    setPauseCallback(callback: () => void): DownloadTaskArk
    setResumeCallback(callback: () => void): DownloadTaskArk
    setCancelCallback(callback: () => void): DownloadTaskArk
    setRetryCallback(callback: (funcArg0: number, funcArg1: number) => void): DownloadTaskArk
    setCompleteCallback(callback: () => void): DownloadTaskArk
    setStatusCallback(callback: (funcArg0: string) => void): DownloadTaskArk
    setPendingCallback(callback: () => void): DownloadTaskArk
    setCheckingCallback(callback: () => void): DownloadTaskArk
    setMergingCallback(callback: () => void): DownloadTaskArk
    getStatus(): string
    getDownloadedBytes(): number
    getFailureReason(): string
    getSavePath(): string
    getThreadCount(): number
    getRemoteSize(): number
    isRangeSupported(): boolean
    getProgress(): DownloadProgressArk
    start(): void
    pause(): void
    resume(): void
    cancel(): void
    await(): void
}

export declare class DownloadProgressArk {
    downloadedBytes: number
    totalBytes: number
    speed: number
    threads: number
    progress: number
    formattedSpeed: string
    formattedDownloaded: string
    formattedTotal: string
    etaSeconds(): number
    toString(): string
}

export declare class DownloadConfigArk {
    setUrl(url: string): DownloadConfigArk
    setSavePath(path: string): DownloadConfigArk
    setThreadCount(count: number): DownloadConfigArk
    setReadTimeoutS(timeout: number): DownloadConfigArk
    setReadTimeoutM(timeout: number): DownloadConfigArk
    setReadTimeoutH(timeout: number): DownloadConfigArk
    setWriteTimeoutS(timeout: number): DownloadConfigArk
    setWriteTimeoutM(timeout: number): DownloadConfigArk
    setWriteTimeoutH(timeout: number): DownloadConfigArk
    setBufferSize(size: number): DownloadConfigArk
    setMaxRetries(retries: number): DownloadConfigArk
    addHeader(key: string, value: string): DownloadConfigArk
    setHeaders(headers: Map<string, string>): DownloadConfigArk
    setEnableRange(enable: boolean): DownloadConfigArk
    setProbeBeforeDownload(enabled: boolean): DownloadConfigArk
    setMaxThreads(count: number): DownloadConfigArk
    setMinSegmentSize(size: number): DownloadConfigArk
    setFollowRedirects(enabled: boolean): DownloadConfigArk
    setUserAgent(value: string): DownloadConfigArk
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
    setLogCallback(callBack: (funcArg0: string, funcArg1: string) => void): void
    DownloadConfigArk: {new (): DownloadConfigArk}
    initDownloadLog(): void
    DownloadProgressArk: {new (): DownloadProgressArk}
    DownloadTaskArk: {new (config: DownloadConfigArk): DownloadTaskArk}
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
    ZlibUserArk: {new (): ZlibUserArk}
    ZlibCredentialArk: {new (userId: string, userKey: string): ZlibCredentialArk}
    Zlib: {new (baseUrl: string, seedUrl: string): Zlib}
}    LinderLog: {new (module: string): LinderLog}
    setLogCallback(callBack: (funcArg0: string, funcArg1: string) => void): void
    DownloadConfigArk: {new (): DownloadConfigArk}
    initDownloadLog(): void
    DownloadProgressArk: {new (): DownloadProgressArk}
    DownloadTaskArk: {new (config: DownloadConfigArk): DownloadTaskArk}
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
    ZlibUserArk: {new (): ZlibUserArk}
    ZlibCredentialArk: {new (userId: string, userKey: string): ZlibCredentialArk}
    Zlib: {new (baseUrl: string, seedUrl: string): Zlib}
}