import { bundleManager } from "@kit.AbilityKit"
import { uiMaterial } from "@kit.ArkUI"
import { ButtonWithArrow } from "../components/ButtonWithArrow"
import { UpdateInfo } from "../models/UpdateInfo"
import { XAnimation } from "../tools/AnimationManager"
import { winVM } from "../viewmodels/window"

@Builder
export function VersionInfoBuilder() {
  VersionInfo()
}

@ComponentV2
export struct VersionInfo {

  /** 版本历史，最新的放最前面；同一个大版本合并成一条。 */
  @Local historyArray: UpdateInfo[] = [
    {
      version: '2.0.0.0',
      date: '2026/12/14',
      description: '界面与数据层重构版本，以下内容以此版本为基线',
      addNewFunArray: [
        '全新界面',
        '账号管理：添加 / 切换 / 删除账户，并记住上次使用的账号',
        '下载记录持久化：写入本地数据库，重启后仍然保留',
        '本地书架：扫描下载目录里的书籍，支持打开、导出到格物阅读 / 华为阅读、删除',
        '下载页区分「本地下载」与「账户下载」两个页签',
        '首页推荐：登录后优先个性化推荐，未登录或获取失败时回退热门',
        '新增版本信息、鸣谢、开源项目引用页面',
        '宽屏适配：平板与 2in1 上使用双栏或多列布局',
        '设置页：支持深色模式、语言切换、通知设置与 Zlib 站点管理',
        '新增主页搜索历史与书单搜索历史，重复搜索自动置顶'
      ],
      optimizeArray: [
        '下载卡片显示下载时间与真实落盘文件名',
        '列表统一改为卡片式布局，深浅色跟随系统',
        '下载通知默认开启，发送前实时校验权限，首次下载时按需申请授权',
        'Zlib 自动换站后同步覆盖当前选中站点并持久化',
        '书架切换到该页签时强制刷新，书籍文件不存在时自动重扫'
      ],
      fixBugsArray: [
        '修复 Zlib 自动换站后当前选中站点未同步的问题',
        '修复系统通知关闭后应用内下载通知开关仍显示开启的问题'
      ]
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

  /** 当前展开的条目下标，-1 表示全部收起。 */
  @Local currentIndex: number = -1

  /** 顶部图标是否切换成「又改崩了」表情包 */
  @Local showSticker: boolean = false

  /** 从包信息里读出来的版本号；读不到留空。 */
  @Local versionName: string = ''

  aboutToAppear(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
      this.versionName = info.versionName
    } catch (error) {
      this.versionName = ''
    }
  }

  /** 展开的条目箭头朝上，收起朝下。 */
  private arrowIcon(index: number): Resource {
    return index == this.currentIndex ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down')
  }

  /** 点同一条收起，点别的展开。 */
  private toggle(index: number): void {
    XAnimation.runWithAnimation(() => {
      this.currentIndex = this.currentIndex == index ? -1 : index
    })
  }

  /** 页头：图标 + 名称 + 版本 + 一句话介绍。 */
  @Builder
  headerBlock() {
    Column({ space: 14 }) {
      Image(this.showSticker ? $r('app.media.version_broken_sticker') : $r('app.media.zlib'))
        .width(this.showSticker ? 144 : 72)
        .height(this.showSticker ? 139 : 72)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .clip(true)
        .onClick(() => {
          XAnimation.runWithAnimation(() => {
            this.showSticker = !this.showSticker
          })
        })

      Column({ space: 4 }) {
        Text($r('app.string.EntryAbility_label'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)

        Text(this.versionName.length > 0 ? `版本 ${this.versionName}` : '版本未知')
          .fontSize(12)
          .opacity(0.5)
      }
      .alignItems(HorizontalAlign.Center)

      Text('基于 Z-Library 的书籍检索与下载工具，支持多账号、书单与本地书架。')
        .fontSize(13)
        .lineHeight(20)
        .opacity(0.6)
        .textAlign(TextAlign.Center)
        .padding({ left: 8, right: 8 })

    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
  }

  /** 一个版本卡片：版本号 + 日期，展开后接明细。 */
  @Builder
  versionCard(item: UpdateInfo, index: number) {
    Column() {
      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(item.version)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)

            if (index == 0) {
              Text('最新')
                .fontSize(10)
                .fontColor($r('sys.color.font_emphasize'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
            }
          }

          Text(item.date)
            .fontSize(12)
            .opacity(0.55)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph(this.arrowIcon(index))
          .fontSize(16)
          .fontColor([$r('sys.color.font_secondary')])
          .opacity(0.6)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .alignItems(VerticalAlign.Center)

      if (index == this.currentIndex) {
        Column({ space: 14 }) {
          if (item.description != undefined) {
            Text(item.description)
              .fontSize(13)
              .lineHeight(19)
              .fontColor($r('sys.color.font_emphasize'))
              .width('100%')
          }

          if (item.addNewFunArray != undefined) {
            this.sectionBlock('新增功能', item.addNewFunArray, $r('sys.color.font_emphasize'))
          }

          if (item.fixBugsArray != undefined) {
            this.sectionBlock('BUG 修复', item.fixBugsArray, $r('sys.color.warning'))
          }

          if (item.optimizeArray != undefined) {
            this.sectionBlock('优化更新', item.optimizeArray, $r('sys.color.font_secondary'))
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, bottom: 16 })
      }
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .clip(true)
    .onClick(() => {
      this.toggle(index)
    })
  }

  /** 一个分类：彩色圆点小标题 + 条目列表。 */
  @Builder
  sectionBlock(title: string, items: string[], color: ResourceColor) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Row()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor(color)

        Text(title)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(color)
          .opacity(0.9)
      }
      .alignItems(VerticalAlign.Center)

      Column({ space: 6 }) {
        ForEach(items, (text: string, i: number) => {
          Row({ space: 8 }) {
            Row()
              .width(4)
              .height(4)
              .borderRadius(2)
              .margin({ top: 8 })
              .backgroundColor($r('sys.color.font_secondary'))
              .opacity(0.5)

            Text(text)
              .fontSize(14)
              .lineHeight(21)
              .opacity(0.85)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (text: string, i: number) => `${i}_${text}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 宽屏时左右留白，让内容大约 720 宽居中；窄屏仍是 16。
   *
   * 不用 `constraintSize` 把 List 收窄：那样列表的触摸区域也跟着变窄，
   * 两侧空白处滑动不会触发滚动。这里改成给整屏宽的列表加内边距。
   */
  private horizontalPadding(): number {
    const side = (winVM.windowWidth - 720) / 2
    return side > 16 ? side : 16
  }

  build() {
    NavDestination() {
      List({ space: 10 }) {
        ListItem() {
          this.headerBlock()
        }

        ForEach(this.historyArray, (item: UpdateInfo, index: number) => {
          ListItem() {
            this.versionCard(item, index)
          }
          .transition(XAnimation.getAnimation('bottom', (index + 1) * 50))
        }, (item: UpdateInfo, index: number) => item.version)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')
      .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      .contentEndOffset(Math.max(16, winVM.bottomRectHeight))
    }
    .title($r('app.string.user_version'), {
      systemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: { color: Color.White }
      }),
      barStyle: BarStyle.STANDARD
    })
    .padding({ top: Math.max(16, winVM.topRectHeight) })
    .size({ width: '100%', height: '100%' })
    .backgroundColor($r('sys.color.comp_background_gray'))
  }
}
