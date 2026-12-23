import { bundleManager } from '@kit.AbilityKit'
import { UpdateInfo } from '../models/UpdateInfo'
import { XPreferencesManager } from '../tools/XPreferences'

@ObservedV2
export class VersionInfoVM {
  /** 版本历史，最新的放最前面；同一个大版本合并成一条。 */
  historyArray: UpdateInfo[] = [
    {
      version:'2.1.1.1',
      date:'2026/12/23',
      description:"与格物阅读联调版本（格物阅读版本>=4.0.9(400093)）",
      addNewFunArray:[
       '本地书架新增一键链接到格物阅读，下载书籍自动同步格物阅读书架'
      ],
      optimizeArray:[
        '个人页面 顶部zlib账号面板在未登录时点击跳转zlib账号管理页面',
        '优化部分请求逻辑'
      ],
      fixBugsArray:[
        '下载同一本书时，两个下载任务UI竞态失效'
      ]
    },
   {
     version:'2.1.0.0',
     date:'2026/12/20',
     addNewFunArray:[
       '内置webdav服务器 便于导入其他支持webdav服务的阅读器',
       '多格式下载'
     ],
     optimizeArray:[
       '本地书架/下载记录/zlib账号管理支持左滑删除',
       '优化后台长时任务开关逻辑'
     ]
   },
    {
      version: '2.0.0.0',
      date: '2026/12/15',
      description: '界面与数据层重构版本，以下内容以此版本为基线，以下新功能列表表示当前版本已有功能',
      addNewFunArray: [
        '全新界面',
        '账号管理：多账号管理',
        '下载记录：本地与云端记录',
        '书架：本地与云端收藏',
        '首页推荐：登录后优先个性化推荐，未登录或获取失败时回退热门',
        '新增种子站与镜像站，更丝滑的站点切换',
        '新增书单页面',
        '新增书籍评论页面',
        '新增日志页面',
        '新增多视图切换',
        '书籍详细页面与书单详细页面支持碰一碰，一抓一放，接续'
      ],
    },
    {
      version: '1.2.x',
      date: '2026/9/20',
      addNewFunArray: [
        '书源测试',
        '书籍详细页面新增相似书籍推荐、分享按钮',
        '在线阅读（技术问题，无法传入登录信息）',
        '防窥保护、系统任务视图中本应用模糊处理',
        '设置中开启深色模式',
        '预留功能：推送书籍至QQ群',
        'zlibrary 地址管理器，支持检测服务地址是否可用',
        '碰一碰分享书籍、一抓一放分享书籍',
        '书架新增 zlib 收藏夹、书籍详细页新增收藏按钮',
        '新增首页列表视图',
        'webdav 服务器支持局域网 / 串流，组网访问'
      ],
      fixBugsArray: [
        '修复依赖',
        '修复不检测账户下载超额的问题',
        '下载书籍时软件异常卡顿',
        '修复首页不推荐个性化书籍',
        '修复部分书籍无法搜索'
      ],
      optimizeArray: [
        '调整请求模式，优化部分请求速度和性能',
        '新增部分 UI 沉浸光感（鸿蒙7）',
        '加载书籍切换为骨架屏',
        '优化书籍详细页面在大屏下的体验',
        '启动 webdav 服务器时启动长时任务',
        '书籍简介切换至 web 显示'
      ]
    },
    {
      version: '1.1.x',
      date: '2026/6/9',
      description: '下个版本更新预告：管理 zlibrary 地址器、碰一碰分享书籍、隔空抓取书籍、收藏书籍',
      addNewFunArray: [
        '新增内置 webdav 服务',
        '本地书籍封面绑定',
        '搜索栏显示搜索按钮',
        '使用悬浮 tab 栏，删除侧边栏',
        '添加打开侧边栏按钮（显示宽度较小时）',
        '书架书籍删除（长按 / 右键菜单）',
        '下载管理删除下载任务（左滑）',
        '账号管理支持删除',
        '允许设置下载时文件冲突的处理办法',
        '允许设置下载完成后是否打开华为分享',
        '书架、下载任务持久保存并与书架数据绑定',
        '每次冷启动删除下载文件夹缓存文件',
        '分享书架书籍、联网搜索书架书籍、联网查看详情',
        '导出书架书籍至三方阅读器：格物阅读 / 华为阅读',
        'zlib 服务地址管理、下载任务查看',
        '展示开源项目引用、提供跳转老版本链接'
      ],
      fixBugsArray: [
        '修复因仓颉导致的软件崩溃问题（API24）',
        '修复无法下载的问题',
        '书架书籍支持点击，可快捷导入三方阅读器',
        '主页顶栏新增打开下载管理器按钮',
        '在支持的设备上支持智感握持',
        '修复 zlib 官方策略修改导致无法访问的问题',
        '修复部分情况下无法获取书籍信息'
      ],
      optimizeArray: [
        '优化部分界面动画与展示',
        '在搜索栏 / 搜索列表使用系统返回手势不再直接退出应用',
        '优化部分场景性能与请求稳定性',
        '启动后进行个人信息获取'
      ]
    },
    {
      version: '1.0.0.0',
      date: '2025/11/20',
      description: '本次版本更新为版本重构更新,此前版本更新内容均失效，后续以此版本为基线版本',
      addNewFunArray: ['首页推荐(暂无个性化)', '书籍下载功能', '搜索功能', '多账号管理(当前只可以添加，切换)', '新UI'],
      optimizeArray: ['后台下载无法正常保存', '获取书籍失败时候无明显提醒']
    },
    {
      version: '1.0.0',
      date: '2025/10/4',
      addNewFunArray: ['书单收藏', '书单筛选', '书单搜索'],
      optimizeArray: ['优化隐藏搜索框逻辑'],
      fixBugsArray: ['书库搜索框点击X未清空输入框']
    },
    {
      version: '0.8.0',
      date: '2025/9/26',
      addNewFunArray: ['新增分享书籍', '新增分享书单', '新增搜索显示年份', '书库列表显示模式持久化',
        '新增Meow频道订阅'],
      fixBugsArray: ['修复登陆后卡获取个人信息'],
      optimizeArray: ['优化导入', '修复封面异常显示']
    },
    {
      version: '0.7.0',
      date: '2025/9/14',
      addNewFunArray: ['新增搜索模式切换', '新增关键词搜索', '新增书籍详细页面书籍推荐', '新增书籍详细页面关键词',
        '新增首页个性化推荐', '返回Button(仅PC/自由多窗)', '新增订阅新url推送(目前为静默通知)'],
      optimizeArray: ['优化首页搜索栏UI', '优化搜索历史', '优化状态栏图标', '优化动画', '优化手机横屏布局',
        '优化无封面书籍展示效果', '优化逻辑'],
      fixBugsArray: ['书单异常显示', '解决版本号过低bug', '修复未打开局域网书库就进行获取',
        '修复打开局域网书库按钮，不获取书籍bug']
    },
    {
      version: '0.6.0',
      date: '2025/9/7',
      addNewFunArray: ['内置PDF阅读器', '查看书籍评论', '在线预览书籍', '搜索历史记录', '导出至华为阅读', '自定义导出',
        '键盘高度监听'],
      optimizeArray: ['优化滚动效果', '禁用Tab栏滚动', '优化双栏显示效果'],
      fixBugsArray: ['PC系统单击标题栏全屏', '解决版本号过低bug']
    },
    {
      version: '0.5.0',
      date: '2025/9/6',
      addNewFunArray: ['一键回到列表顶部', '搜索筛选', '滚动时自动隐藏侧边按钮和搜索栏'],
      fixBugsArray: ['无法获取下载链接']
    },
    {
      version: '0.4.0',
      date: '2025/9/5',
      addNewFunArray: ['新增保存封面按钮', '新增鼠标控制封面', '新增自定义背景'],
      optimizeArray: ['优化动画', '优化卡片效果'],
      fixBugsArray: ['修复P80无法正常使用问题']
    },
    {
      version: '0.3.0',
      date: '2025/9/1',
      addNewFunArray: ['新增查看大图(书籍详细页点击)', '扫描条形码并自动搜索ISBN', '运行日志', '新增接续'],
      optimizeArray: ['优化tab出现动画', '优化动画曲线', '优化层级'],
    },
    {
      version: '0.2.0',
      date: '2025/8/26',
      addNewFunArray: ['新增自定义API', '新增本地书导入', '新增API设置', '新增下载完自动分享设置', '新增书架拖动分享',
        '书架长按书籍直接导入格物阅读,搜索书籍展示主文件格式'],
      optimizeArray: ['优化动画', '更换icon(感谢群友:楠柒Zayn)', '优化部分展示效果', '优化书架展示',
        '优化书架书籍是否存在显示', '登录确定按钮位置移动', '导出至格物阅读新增校验文件是否定存在'],
      fixBugsArray: ['修复重复加载', '内置阅读器首次打开异常', '修复部分右侧箭头无法使用', '后台下载异常问题',
        '首次打开APP个人信息不加载']
    },
    {
      version: '0.1.0',
      date: '2025/8/16',
      addNewFunArray: ['新增书单', '新增引导注册页'],
      optimizeArray: ['优化Tab动画']
    },
    {
      version: '0.0.4', date: '2025/8/6', optimizeArray: ['UI优化', '新增动画']
    },
    {
      version: '0.0.3',
      date: '2025/8/5',
      addNewFunArray: ['版本信息页面', '鸣谢页面', '打开仓库按钮', '打开issues按钮']
    },
    {
      version: '0.0.2',
      date: '2025/8/4',
      fixBugsArray: ["重复入栈", '历史记录排序问题', '深色模式bug', '书籍图片异常比例', 'tabs伪卡顿', 'loding图标位置']
    },
    {
      version: '0.0.1',
      date: '2025/7/28',
      addNewFunArray: ["zlib推荐页面获取", 'zlib下载', '个人信息界面', '下载通知', '下载历史']
    },
  ]

  /** 当前安装包实际版本号（versionName）。 */
  @Trace currentVersion: string = ''

  /** 本次版本变更对应的更新记录。 */
  @Trace updateInfo?: UpdateInfo = undefined

  /** 是否显示版本更新半模态。 */
  @Trace showUpdateSheet: boolean = false

  /** 读取当前安装包的实际版本号；读取失败返回空串。 */
  readCurrentVersion(): string {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
      return info.versionName ?? ''
    } catch (error) {
      return ''
    }
  }

  /**
   * 启动时检查：软件实际版本与上次记录版本不一致时，弹出更新内容半模态。
   * 优先匹配当前版本的更新记录；找不到时回退到最新一条，保证升级后仍能展示更新说明。
   */
  checkVersionUpdate(): void {
    this.currentVersion = this.readCurrentVersion()
    if (this.currentVersion.length === 0) {
      return
    }
    const recorded = XPreferencesManager.getPreferencesValue('SelineRead', 'RecordedVersion', '') as string
    if (recorded === this.currentVersion) {
      return
    }
    let info: UpdateInfo | undefined = undefined
    for (let i = 0; i < this.historyArray.length; i++) {
      if (this.historyArray[i].version === this.currentVersion) {
        info = this.historyArray[i]
        break
      }
    }
    if (info === undefined && this.historyArray.length > 0) {
      info = this.historyArray[0]
    }
    if (info === undefined) {
      return
    }
    this.updateInfo = info
    this.showUpdateSheet = true
  }

  /** 关闭前记录当前版本，保证同一版本只弹一次。 */
  confirmUpdate(): void {
    this.recordCurrentVersion()
    this.showUpdateSheet = false
  }

  /** 半模态被下滑/返回手势关闭时同样记录版本。 */
  onUpdateSheetDisappear(): void {
    if (this.updateInfo === undefined) {
      return
    }
    this.recordCurrentVersion()
    this.updateInfo = undefined
  }

  private recordCurrentVersion(): void {
    if (this.currentVersion.length === 0) {
      return
    }
    XPreferencesManager.putPreferencesValue('SelineRead', 'RecordedVersion', this.currentVersion)
  }
}

export const versionInfoVM: VersionInfoVM = new VersionInfoVM()
