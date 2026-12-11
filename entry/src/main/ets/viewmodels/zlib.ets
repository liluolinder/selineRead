import { Zlib } from "libohos_app_cangjie_entry.zlibrary.so";

@ObservedV2
export class ZlibVM {
  client:Zlib = new Zlib("https://zh.test101.ru/", "https://zh.test101.ru/")
}

export const zlibVM = new ZlibVM()