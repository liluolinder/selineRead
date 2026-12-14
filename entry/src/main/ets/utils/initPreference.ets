import { XPreferencesManager } from "../tools/XPreferences";
import { homeVM } from "../viewmodels/home";
import { bookShelfVM } from "../viewmodels/bookshelf";
import { downloadVM } from "../viewmodels/download";
import { LayoutType } from "../models/HomeTypes";
import { configVM } from "../viewmodels/config";
import { zlibVM } from "../viewmodels/zlib";

export function initPreference(){
  const homeLayout = XPreferencesManager.getPreferencesValue("SelineRead","HomeLayoutType",0) as number
  // 封面墙依赖运行时切横屏 + 隐藏底栏，重启后不会保留；落成列表流，避免竖屏黑屏
  homeVM.layoutType = homeLayout === LayoutType.CoverWall ? LayoutType.List : homeLayout
  bookShelfVM.layoutType = XPreferencesManager.getPreferencesValue("SelineRead","ShelfLayoutType",0) as number
  downloadVM.layoutType = XPreferencesManager.getPreferencesValue("SelineRead","DownloadLayoutType",0) as number

  // ---------- 显示设置 ----------
  const colorModeIndex = XPreferencesManager.getPreferencesValue("SelineRead", "ColorMode", 0) as number
  configVM.appliedColorModeIndex = colorModeIndex
  configVM.colorModeIndex = colorModeIndex
  // 读到深浅色模式就立即应用（此时 EntryAbility 已注入 context）
  configVM.applyColorMode()
  const languageIndex = XPreferencesManager.getPreferencesValue("SelineRead", "Language", 0) as number
  configVM.appliedLanguageIndex = languageIndex
  configVM.languageIndex = languageIndex

  // ---------- 下载设置 ----------
  configVM.downloadNotify = XPreferencesManager.getPreferencesValue("SelineRead", "DownloadNotify", true) as boolean
  configVM.shareAfterDownload =
    XPreferencesManager.getPreferencesValue("SelineRead", "ShareAfterDownload", false) as boolean
  configVM.notificationAsked =
    XPreferencesManager.getPreferencesValue("SelineRead", "NotificationAsked", false) as boolean

  // ---------- Zlib 设置 ----------
  zlibVM.seedUrl = XPreferencesManager.getPreferencesValue("SelineRead", "ZlibSeedUrl", "https://zh.test101.ru/") as string
  zlibVM.selectedSite = XPreferencesManager.getPreferencesValue("SelineRead", "ZlibCustomSite", "") as string

  // 首次启动把其余默认值也落成首选项（已有值则原样写回）
  XPreferencesManager.putPreferencesValue("SelineRead", "Language", languageIndex)
  XPreferencesManager.putPreferencesValue("SelineRead", "DownloadNotify", configVM.downloadNotify)
  XPreferencesManager.putPreferencesValue("SelineRead", "ShareAfterDownload", configVM.shareAfterDownload)
  XPreferencesManager.putPreferencesValue("SelineRead", "NotificationAsked", configVM.notificationAsked)
  XPreferencesManager.putPreferencesValue("SelineRead", "ZlibSeedUrl", zlibVM.seedUrl)
}
