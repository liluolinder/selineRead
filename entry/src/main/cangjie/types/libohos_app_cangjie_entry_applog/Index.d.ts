export declare class LinderLog {
    info(message: string): void
    warn(message: string): void
    error(message: string): void
    debug(message: string): void
    moduleName(): string
    constructor (module: string)
}


export declare function setLogCallback(callBack: (funcArg0: string, funcArg1: string) => void): void
