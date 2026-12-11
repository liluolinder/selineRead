import { BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { HomeLayoutType, HomePageMode } from "../models/HomeTypes"

@ObservedV2
export class HomeVM{
  @Trace searchWord:string = ""
  @Trace searchIsInForce:boolean = false
  @Trace pageMode:HomePageMode = HomePageMode.Recommend
  @Trace layoutType:HomeLayoutType = HomeLayoutType.WaterFlow



  @Trace rcmdBookArray: BasicDataSource<BookInfoBriefArk> =
    new BasicDataSource<BookInfoBriefArk>()

  searchBook(value:string){
    this.pageMode = HomePageMode.Search
  }

}

export const homeVM = new HomeVM()