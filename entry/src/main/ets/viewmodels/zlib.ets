import { Zlib } from "libohos_app_cangjie_entry.zlibrary.so";

@ObservedV2
export class ZlibVM {
  private instance: Zlib | undefined = undefined

  /**
   * 懒创建客户端：第一次用到才构造，模块加载时不会带着客户端的初始化逻辑。
   */
  get client(): Zlib {
    if (this.instance === undefined) {
      this.instance = new Zlib("https://zh.bookroom.lifestyle", "https://zh.test101.ru/")
      this.instance.addListen((old, now)=>{
        console.log(`meow:旧的${old}， 新:${now}`)
      })
      this.instance.login("3268931779@qq.com","XMHliluo3344520",()=>{})
    }
    return this.instance
  }
}

export const zlibVM = new ZlibVM()
