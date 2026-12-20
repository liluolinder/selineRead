export declare class WebDavUserArk {
    username: string
    password: string
    constructor (username: string, password: string)
}

export declare class WebDavStartupResultArk {
    success: boolean
    phase: string
    scheme: string
    host: string
    port: number
    message: string
    failureStage: string
    failureCode: string
    igniteErrorCode: string
    hint: string
    addresses: Array<string>
    urls: Array<string>
    address: string
    url: string
    constructor (success: boolean, phase: string, scheme: string, host: string, port: number, message: string, failureStage: string, failureCode: string, igniteErrorCode: string, hint: string)
}

export declare class WebDavRuntimeErrorArk {
    message: string
    phase: string
    host: string
    port: number
    failureStage: string
    failureCode: string
    igniteErrorCode: string
    hint: string
    constructor (message: string, phase: string, host: string, port: number, failureStage: string, failureCode: string, igniteErrorCode: string, hint: string)
}

export declare class WebdavServerArk {
    setOnStartUpCallback(callback: (funcArg0: WebDavStartupResultArk) => void): WebdavServerArk
    setRuntimeErrorCallback(callback: (funcArg0: WebDavRuntimeErrorArk) => void): void
    start(): void
    shutdown(): void
    constructor (rootPath: string, host: string, port: number, users: Array<WebDavUserArk>, enableAuth: boolean)
}

