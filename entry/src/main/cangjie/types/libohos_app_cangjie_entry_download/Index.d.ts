export declare class DownloadTaskArk {
    setProgressCallback(callback: (funcArg0: DownloadProgressArk) => void): DownloadTaskArk
    setErrorCallback(callback: (funcArg0: string) => void): DownloadTaskArk
    setStartCallback(callback: () => void): DownloadTaskArk
    setPauseCallback(callback: () => void): DownloadTaskArk
    setResumeCallback(callback: () => void): DownloadTaskArk
    setCancelCallback(callback: () => void): DownloadTaskArk
    setRetryCallback(callback: (funcArg0: number, funcArg1: number) => void): DownloadTaskArk
    setCompleteCallback(callback: (funcArg0: string) => void): DownloadTaskArk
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
    constructor (config: DownloadConfigArk)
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
    constructor ()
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
    constructor ()
}


export declare function initDownloadLog(): void
