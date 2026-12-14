import { BookInfoArk, BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "./BasicDataSource"

export interface BookInfoParam{
  type:"detail"|"brief"
  data:BookInfoBriefArk | BookInfoArk
}