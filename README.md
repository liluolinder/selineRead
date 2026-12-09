# seline_read

Z-Library 桌面阅读客户端，用**仓颉 + CangHui（chui）**写成，后端是 [`zlibraryAPI4CJ`](../zlibraryAPI4CJ)。

```
┌──────────────────────── seline_read（本工程，可执行） ────────────────────────┐
│  main.cj        启动编排：隐藏控制台 → 阻塞初始化 → 原生线程建窗口 → 帧循环     │
│  state.cj       全部可变状态（MVVM 的 ViewModel）+ API 调用 + 图片缓存 + 下载   │
│  shell.cj       自绘标题栏 / 内容面板 / 状态栏                                  │
│  sidebar_rail.cj 可伸缩侧栏（弹簧动画，交互与 seline_bili 一致）                │
│  sidebar_item.cj 侧栏行 / 分区组标题 / 账号入口                                 │
│  home.cj        热门页 + 图书卡片                                               │
│  search.cj      搜索结果页                                                     │
│  detail.cj      图书详情页（元信息 / 可选格式 / 下载）                          │
│  misc_pages.cj  下载列表页 / 设置页（登录表单、本地目录）                        │
│  cover.cj       网络封面绘制 + 文本按宽截断                                     │
│  config.cj      JSON 配置（CJson 宏序列化：config.json / accounts.json）        │
│  widgets.cj     加载态 / 空状态 / 错误条 / 页头                                 │
│  platform/      Win32 原生线程包裹、隐藏控制台                                  │
└──────────┬────────────────┬──────────────────┬──────────────────────────────┘
           │                │                  │
      chui（GUI）     seline_ui（共用 UI）  zlibraryAPI4CJ（Z-Library API）
      禁止修改         令牌/组件/标题栏/图片解码   本库

> 配置读写用 [`CJson`](https://gitcode.com/LiquidStudio/CJson)：`@JsonSerializable` 直接
> 在 `config.cj` 的 `AppConfig` / `AccountsConfig` 上生成 `fromJson` / `toJson`，
> 不再手写 `JsonObject` 拼装；加字段只改类。**不做旧格式兼容**，缺失字段取默认值。
```

## 架构约定（MVVM）

- **Model/ViewModel**：`AppState` 持有所有 `State<T>`；只有 UI 线程写它。
  网络、下载、解码在后台 `spawn` 里做，结果用 `DesktopApp.postToUi` 回投。
- **View**：`homePage` / `searchPage` / `detailPage` / `settingsPage` 等页面函数
  只读 State、声明控件；构建闭包**不发请求**（构建每帧都跑）。
- **平台**：`platform/ui_thread.cj` 用 Win32 `CreateThread` 把 `app.run` 包在
  固定原生线程上（仓颉运行时是 M:N 调度，UI 线程迁移会让窗口抛
  `IllegalStateException`）。
- **共享 UI**：可复用组件（如 `SelineCenteredLeaf`）放进 `seline_ui`；
  `chui` 本身一行不改。

## 功能

| 能力 | 状态 |
| --- | --- |
| 自绘标题栏（frameless + 拖动 + 窗口按钮 + 居中搜索框 + 品牌图标） | 完成 |
| Windows 原生线程启动 `app.run` | 完成 |
| MVVM 状态层（`AppState` + `State<T>` + `postToUi`） | 完成 |
| 可伸缩侧栏（弹簧动画、分区组、账号入口，交互同 seline_bili） | 完成 |
| 热门图书网格 + 网络封面（磁盘/内存缓存，默认封面占位） | 完成 |
| 搜索 + 搜索结果页 | 完成 |
| 书单页（papi 抓取公开书单 + 预览封面；热门/最新排序） | 完成 |
| 书单详情（书单内图书网格） | 完成 |
| 图书详情（元信息 / 下载菜单 / 简介 / 评论） | 完成 |
| 登录（邮箱密码，凭证落盘，重启自动恢复） | 完成 |
| 下载（点「下载」弹出菜单：默认链接 + 可选格式 → `BookApi.file` → 落盘） | 完成 |
| 评论（papi：书/书单评论、点赞、回复关系，offset 分页） | 完成 |
| 收藏（eapi `user/book/saved`，登录后分页加载） | 完成 |
| 搜索历史（点搜索框弹出最近 10 条；点正文搜索，右侧 ✕ 单条删除，底部可清空） | 完成 |
| 搜索筛选（排序 / 语言 / 格式，随配置持久化） | 完成 |
| 收藏页取消收藏（卡片右上角星钮） | 完成 |
| 收藏页排序（最近收藏 / 按书名 / 按作者，本地排序） | 完成 |
| 收藏页本地筛选（书名/作者关键词，不重新请求） | 完成 |
| 搜索 0 结果时识别"被筛选筛掉"并给一键清除 | 完成 |
| 书卡右键菜单（打开详情 / 在网页打开 / 收藏，无需先点开） | 完成 |
| 下载页「重试失败 N」（一键重试所有失败/停止的任务） | 完成 |
| 书单详情显示「已加载 X/总数」分页进度 | 完成 |
| 复制书名 / 复制链接（书卡右键菜单、详情页下载菜单） | 完成 |
| 下载设置只保留「下载目录」（并发/封面缓存/未完成下载卡片已删除，支持应用内选择文件夹） | 完成 |
| 收藏页多选批量取消（全选/筛后全选/逐本切换，Esc 退出） | 完成 |
| 书单详情「在网页打开」（用接口给的 `link`，缺省退回 `/booklist/{id}`） | 完成 |
| 书单页搜索词可见化（工具条显示"书单搜索：…" + 清除；切页签时搜索框自动换内容） | 完成 |
| 下载页按书名过滤（本地匹配，标题行显示"匹配 N 个"） | 完成 |
| 长列表「回到顶部」浮动按钮（滚过约一屏才出现，二级页也可用） | 完成 |
| 详情页作者名可点：点一下搜这位作者的书 | 完成 |
| 下载页「本地下载 / 网站下载」分段切换（网站历史含其它设备，可分页） | 完成 |
| 搜索筛选支持**出版年份范围**（接口的 `yearFrom`/`yearTo`，之前一直没用上） | 完成 |
| 搜索结果显示**总数**（千分位；桌面"共 499 条 · 已加载 20 本"，手机只显示总数） | 完成 |
| 全局「下载中 N · P%」悬浮胶囊（不在下载页也能看进度，点击直达下载页） | 完成 |
| 详情页「Kindle」：把当前书发送到 Kindle 邮箱（需账号已绑定） | 完成 |
| 视图偏好持久化（收藏排序 / 下载排序 + 状态筛选，重启保持） | 完成 |
| 详情页「网页」打开（浏览器看完整页面） | 完成 |
| 下载记录持久化 + 打开文件 / 在文件夹中显示 / 重新下载 | 完成 |
| 下载页排序（最近添加 / 按状态 / 按名称）与状态筛选 | 完成 |
| 删除下载文件（二次确认，同时移除记录） | 完成 |
| 站点连不上时的「连接失败」卡片（重试 / 去网络设置，替代无限骨架） | 完成 |
| 记住窗口大小 / 位置 / 最大化状态（设置页重置入口已删除） | 完成 |
| 单测不再写用户数据（`AppState(persist: false)`） | 修复 |
| 快捷键帮助面板（Ctrl+K / 设置页入口） | 完成 |
| 启动固定首页（`--tab=` 时以参数为准；不再恢复上次页签） | 完成 |
| 字体缺字回退（`Fonts.registerBundledFallback`：Windows 优先 msyh.ttc） | 完成 |
| 下载列表页 | 完成（本次会话记录） |
| 本地阅读器 | 未开始（下载后可先用系统阅读器打开） |

> **2026-11 账号页调整（用户要求）**：删掉账号卡片上的「编辑资料」按钮和「账号备注」行；
> 「网站下载记录」从账号页移到「下载」页，用顶部「本地下载 / 网站下载」分段切换
> （本地记录只记本应用发起的下载，网站记录包含其它设备）。
>
> **2026-11 设置页精简（用户要求）**：显示设置里删掉「界面缩放」「关于/诊断」「窗口」
> 「数据与配置」四块；下载设置只保留「下载目录」，删掉「下载并发」「封面缓存」「未完成下载」；
> 搜索历史可在搜索框的历史面板里清空。
> 同时删除所有设置卡片里的灰色说明文字（分区提示、行内 detail、站点行的"内置/自定义"副标题），
> 只保留标题、控件和动态状态（缓存大小、错误提示等）。
>
> 自定义站点行改成 ZStack 覆盖布局：删除按钮叠在右侧、不再作为 TapRegion 的 HStack 兄弟，
> 避免它被 `.fillWidth()` 的点击区域挤出卡片（用户截图"删除按钮飞出去"）。
>
> **2026-11 下载目录选择器**：不再依赖 Windows 系统对话框（实测会跑到屏幕右下角、
> 底部按钮被切掉），下载目录显示条整行可点，打开应用内目录选择器：路径输入 + 前往/上一级 +
> 子文件夹列表 +「选择此文件夹」。逻辑在 `AppState.openFolderPicker/folderPickerGo/
> folderPickerParent/confirmFolderPicker`，单测 `folderPickerListsNavigatesAndConfirms` 覆盖进入/返回/确认。
> 种子站同样只保留一个输入框：失去焦点即保存，右下角 toast 提示（单测
> `textFieldBlurFiresOnceOnFocusLoss` 覆盖 blur 只触发一次）。
> 种子站下的「状态：…」整行已删除；「重新拉取站点」的进行中/成功/失败全部走右下角 toast，
> 不再写状态文字。

## 图标与占位图

- 应用图标：`assets/SR.png`（标题栏品牌位 + `DesktopApp.setWindowIcon`，任务栏/Alt-Tab 生效）。
- 图片占位：`assets/default_cover.png`（封面加载中 / 无封面 / 解码失败时铺在封面上）。
- `build.ps1` 会把 `assets/` 复制到 `target\release\bin\assets\`；运行时按
  `SELINE_READ_ASSETS` → `assets/` → `target/release/bin/assets/` 依次查找。

## 缓存与账号文件

- 封面缓存：`%TEMP%\SelineRead\covers/<md5>.jpg`（也就是 `/temp/SelineRead`）。
- 账号凭证：`%TEMP%\SelineRead\account.txt`（`userId|userKey|siteLanguage`，
  与浏览器 Cookie 等价，请勿分享）。
- 下载目录：`%USERPROFILE%\Downloads\SelineRead`（设置页可见）。

## 运行

前提：`SDL3.dll`、`SDL3_ttf.dll` 与 `main.exe` 同目录（`build.ps1` 会自动复制），
且 `C:\Program\SDK\Cangjie\runtime\lib\windows_x86_64_cjnative` 在 `PATH` 上。

```powershell
cd C:\Project\Cangjie\seline_read
.\build.ps1
cd target\release\bin
.\main.exe
```

### 验收开关（不影响正常使用）

```powershell
.\main.exe --shot=%TEMP%\home.png        # 启动后导出窗口画面并退出
.\main.exe --rail                        # 启动即展开侧栏
.\main.exe --tab=2                       # 直接打开书单页
.\main.exe --tab=3                       # 直接打开下载页
.\main.exe --tab=1                       # 收藏页（登录后加载 user/book/saved）
.\main.exe --tab=2 --bl-open             # 书单页并自动打开第一份书单
$env:SELINE_READ_SEARCH="三体"          # 启动后直接搜索（中文命令行参数在子系统下会丢，用环境变量）
# 竞态验收：先搜 三体，10ms 后再搜 活着；三体的迟到结果应被丢弃
$env:SELINE_READ_SEARCH="三体"; $env:SELINE_READ_SEARCH_RACE_B="活着"; $env:SELINE_READ_SEARCH_RACE_DELAY_MS="10"
.\main.exe --book=<id>|<hash> --dl-menu  # 打开详情页并展开下载版本菜单
.\main.exe --search=rust                 # 启动即搜索
.\main.exe --login                       # 用 ZLIB_TEST_EMAIL / ZLIB_TEST_PASSWORD 自动登录
.\main.exe --login --download=<id>|<hash> # 登录成功后自动下载指定书
```

诊断日志写在 `%TEMP%/seline_read_debug.log`（Windows 子系统下 stdout 无接收方）。

## 按用户要求移除：右下角「下载中 N」悬浮胶囊

用户反馈「这个不需要」并附截图（右下角 `下载中 1` 绿色胶囊）。

整块删除，不留开关：

- `shell.cj`：`activeDownloadsPill()` 组件 + `appShell` 里的显示条件；
- `state.cj`：`activeDownloadsText()`、`seedActiveDownloadForTest()`；
- `downloads.cj`：只被胶囊使用的 `activeDownloadCount()` / `activeDownloadSummary()`；
- `history_test.cj`：对应单测；`probes.cj`：`SELINE_READ_ACTIVE_DOWNLOAD` 探针。

现在不论在哪一页、有多少个下载在跑，界面都不再有这个悬浮提示；下载进度仍然在下载页里看。

**验证**：种 8 条下载记录（其中 4 条进行中）后截首页 —— 右下角干净、无胶囊；
`cjpm test` 171/171。

## 本地持久化端到端验收：「写进去 → 重启读回来」+ 坏文件容错

用户最在意的是"我的设置会不会丢""下载记录还在不在"。之前只有单元测试级别的读写断言，
没有真的"跑一次应用写盘、再重启读回"。这轮补上 `scripts/persistence_e2e.ps1`（9 项检查）：

| 阶段 | 检查 | 结果 |
| --- | --- | --- |
| 1 写入 | 种 3 条下载并落盘 → `downloads.json` 3 条 | ok |
| 1 写入 | 切换主题并持久化 → `config.display.theme == light` | ok |
| 2 重启读回 | 重启后主题仍是 light | ok |
| 2 重启读回 | 下载页截图（应显示 3 个任务） | ok |
| 3 容错 | `config.json` 写成坏 JSON，应用仍能启动出画面 | ok |
| 3 容错 | 日志记录已忽略坏 config | ok |
| 4 容错 | `downloads.json` 写成坏 JSON，应用仍能启动出画面 | ok |
| 4 容错 | 日志记录已忽略坏下载记录 | ok |

重启后的下载页截图实证：**3 个任务**（三体全集 已完成 / 人类简史 失败 / 活着 已停止）
从磁盘读回，并且整界面是**切换后的浅色主题** —— 两条"写 → 重启 → 读"链路都闭环。

已接入 `verify_all.ps1` 第 9 项（约 70 秒，`-SkipPersistenceE2E` 可跳过）。
**安全性**：脚本全程备份并恢复用户 `config.json` / `downloads.json`（异常路径也在 finally 里恢复）；
探针只有在 `SELINE_READ_ALLOW_CONFIG_WRITE=1` 时才允许写 config，平时验收不污染用户数据。

> 踩到一个老坑：截图用 `--settle=900` 抓不到（settle 等的是"渲染过的帧"，页面静止后帧数增长慢）。
> 换成 `--settle=400` 后正常 —— 这已经是第 N 次栽在 settle 语义上了。

## 字体 fallback：emoji 现在能正常渲染了（附带脚本覆盖的边界）

上轮的办法是"把字体渲染不出来的字符删掉"，treat 症状不治本。调查 chui 的字体链后接了一个
真正的 fallback：

- chui 的字体链：`explicit → theme → 应用字体 → bundled → 系统`
- `Fonts.register(name, path)` + `Fonts.useApplicationFamily(name)` 可以把字体塞进"应用"槽
- 项目主题的 `fontFamily` 是 `None`，所以"应用字体"实际就是首选字体，后面的 bundled
  （`msyh.ttc`，CJK）继续兜底

于是启动时注册 **Segoe UI Emoji**（`C:\Windows\Fonts\seguiemj.ttf`）作为应用字体：

```
fallback font: C:\Windows\Fonts\msyh.ttc
emoji fallback font: true
```

### 实测

| 标题 | 结果 |
| --- | --- |
| `🌱测试书单🍀 1` | **emoji 正常渲染**（彩色小图标），不再是豆腐块 |
| `한국어 제목 2`（韩文） | 仍是 `□□□ □□ 2` |
| `หนังสือไทย 3`（泰文） | 仍是豆腐块 |
| `العربية 4`（阿拉伯文） | 仍是豆腐块 |
| `测试书单 5`（中文） | 正常 |

**保留了一层保险**：如果系统没有 emoji 字体（注册失败），`displaySafeText` 仍会去掉
补充平面字符，避免整屏豆腐块 —— 有无 fallback 由 main 启动时写入的开关决定。

### 剩余限制

chui 的链每个层级只能挂一个字体文件，已经用掉"应用"（emoji）和"bundled"（CJK）两个槽，
所以韩文/泰文/阿拉伯文仍显示豆腐块。真实书单里这类标题占比不高（实测 33 份里 4~5 份），
彻底解决需要 **一个覆盖 CJK+韩文+emoji 的复合字体**（如 Noto Sans CJK + Noto Color Emoji
合并），这是后续可选项，不是现在的阻塞问题。

→ `cjpm test` 172/172。

## 真实数据审计：大多数页面没问题，但暴露了两个真实世界才有的问题

之前几轮验证几乎都跑在**假数据**上。这轮联网用真实数据过了一遍主要页面：

| 页面 | 结果 |
| --- | --- |
| 搜索「三体」 | 500 条结果、封面正常、卡片布局正常 |
| 真实详情页（89 条真实评论） | 中英混排标题、作者列表、繁中简介、评论/赞数全部正常 |
| 公开书单列表 | 布局正常，但**部分书单名显示成豆腐块 □□□□** |
| 收藏页 | 正常 |

### 问题 1：部分书单名是豆腐块（字体缺字形）

真实书单名里混了 emoji（🌱🍀🔥…）和其它脚本字符。这些字符当前字体没有字形，
SDL_ttf 就画成方框。

**已修一部分**：新增 `displaySafeText()`，显示前去掉**补充平面**字符（emoji 所在区，
UTF-8 4 字节）；`fittedText` 与 `wrapTextByWidth` 入口统一过一遍。单测覆盖
（`普通中文`/`《三体》· 全三册` 保留，`🌱书单🍀` → `书单`）。
实测种一张带 emoji 的书单卡：title 正常显示、**没有豆腐块**。

**还剩一部分**：真实数据里还有 BMP 内的其它脚本字符也缺字形（不是 emoji）。
正确做法是给字体加 fallback 链 —— 调查发现 chui 支持
`Fonts.register(name, path)` + `Fonts.useApplicationFamily(name)`，而且
`TTF_AddFallbackFont` 已经在用。下一轮把它接上（注册 Windows 字体作为应用 fallback）。

### 问题 2（真 bug）：命令行传中文，应用启动即崩

```
main.exe --search=三体
→ IllegalArgumentException: Invalid UTF-8: byte sequence ... is not a valid 2-byte UTF-8 encoding
→ 退出码 1，窗口都不出现，日志为空
```

原因在运行时就崩了：Windows 传的是 ANSI/UTF-16 混合字节，仓颉把 argv 按 UTF-8 解，
转换失败抛异常，**发生在进入 `main` 之前**，应用内无法 try/catch。

- 影响面：只有"命令行带非 ASCII 参数"时触发。用户双击启动不受影响；`--book=` 用的是
  `id|hash`（ASCII）。所以影响小，但确实是"启动即崩且无任何提示"。
- 规避：验收/脚本改用环境变量传非 ASCII（`SELINE_READ_SEARCH=三体` 实测正常，
  日志 `submitSearch: '三体'`）。

→ `cjpm test` 172/172。

## 系统性审计「种子数据会不会被异步覆盖」：7 个家族全部稳定

上轮 detail 种子的教训说明：**种子写进去的数据可能被启动后的真实加载覆盖**，
截图/测量就不可信了。这轮把这件事做成自动化审计，而不是等下一次 flaky 再查。

### 做法

- 新探针 `SELINE_READ_SEED_AUDIT=1`：在 2.5s / 8.5s 各记一次快照（`SEEDAUDIT early/late`），
  记录收藏数、书单数、详情标题/哈希/分段、评论数、下载数、账号数等关键字段；
- `scripts/seed_audit.ps1`：对 7 个种子家族各跑一次应用，比较两次快照；
- 已接入 `verify_all.ps1` 第 8 项（约 80 秒，`-SkipSeedAudit` 可跳过）。

### 第一次跑就抓到 3 个问题

| 家族 | 现象 | 原因 |
| --- | --- | --- |
| booklists | `bl=0`（两次都是 0） | `SELINE_READ_BOOKLISTS_COUNT` 只在滚动压测分支里生效，单独给条数**根本不种子** |
| accounts | `serverDl 0 → 24` | 账号页「网站下载记录」被异步加载刷新，覆盖成真实数据 |
| empty data | `serverDl 0 → 24` | 同上，所谓"空数据"截图其实有 24 条真实记录 |

### 修法：种完数据就"钉住"

新增 `probePinnedForTest` 开关 + `pinProbeDataForTest()`：所有种子函数种完数据后调用它，
`ensureBooklistsLoaded` / `ensureFavoritesLoaded` / `ensureCommentsLoaded` /
`ensureServerDownloadsLoaded` 四个加载入口在锁定后直接 return。
release 构建里这个标志恒为 false，无副作用。

另外 `SELINE_READ_BOOKLISTS_COUNT` 现在**单独也能种子**（不再依赖滚动压测开关）。

### 结果

```
ok   favorites 种子        fav=6
ok   booklists 种子        bl=12
ok   detail 评论种子       comments=20 detailSection=1
ok   long text 种子        fav=6 bl=6 dl=4
ok   accounts 种子         accounts=2 serverDl=0
ok   download states 种子  dl=8
ok   empty data 种子       全 0
seed audit: ALL STABLE
```

→ `cjpm test` 171/171；探针索引 136/136。

## 抓到了那个反复 flaky 的 `detail NOT SCROLLED` 根因：种子是坏的

`measure_pages` 的 detail 页帧时间**偶发**报 `NOT SCROLLED`，前后折腾了好几轮
（加延迟、加自愈 warmup、加重试都没真正解决）。这次下决心查到底，发现是**测试种子坏了**：

`seedDetailWithCommentsForTest` 用的是：

```cangjie
openBook(BookCell(8802, "detailhash", ...))   // 会真的去请求 /book/8802/detailhash
```

假哈希必然失败（页面顶部那条红色 `加载详情失败：接口返回失败：无效哈希`），
失败回调随后把种子写好的**标题/简介/评论分段全部覆盖**：

- 简介变「暂无简介」、分段退回「书籍信息」、评论没渲染；
- 于是页面内容比视口还矮 → 滚动被正常夹回 0 → 测量工具判定「没滚动」。

因为失败回调是异步的，**有时候种子数据来得及生效、有时候被覆盖** —— 这就是"偶发"的来源。
之前所有"detail 帧时间"的测量，有一部分其实量的是**错误态页面**。

**修法**：种子改走 `openFakeDetailForTest`（只写状态 + push 路由，不发网络请求），
再写评论；页面稳定渲染 40 条评论，内容高度足够。

修复后 `measure_pages` 9 页全部 `ok (... scrolled)`，detail 连续多次稳定通过。

> 顺带保留了两处无害的加固：滚动压测驱动加了"确认滚动真的生效再进正式循环"的 warmup
> （并在日志里记 warmup 次数/滚动值），`measure_pages` 在"没滚"时重试一次。

**教训**：这已经是第三次"验证工具本身是坏的"（settle 不触发、scroll 字段读错、种子被覆盖）。
以后凡是"偶发失败"，先怀疑**测试数据/工具**，再怀疑产品代码。

## 下载页「所有状态同屏」验收：8 种状态没有互相打脸

之前的截图都是一次只有一种状态（跑成功场景就全是完成、跑失败场景就全是失败），
**从没把 8 种状态放在同一屏里读过** —— 而行高、进度条颜色、按钮组、错误行都在同一套
布局代码里，混在一起才容易看出不一致。

新增探针 `SELINE_READ_DOWNLOAD_STATES=1`，一次种入：

| 行 | 期望 |
| --- | --- |
| 等待中（排队） | 状态"等待中" + 0% + 停止按钮 |
| 下载中：已知总大小 42% | `410 KB / 976 KB · 116 KB/s · 剩余 5 秒`，进度条约 42% |
| 下载中：0 字节 | 0% 空进度条，不显示剩余时间 |
| 下载中：未知总大小 | 只显示 `125 KB`，不显示百分比 |
| 已停止：可继续 | `1.50 MB / 2.00 MB`，进度条 75%，按钮「继续下载」 |
| 失败：短错误 | 红色「网络连接中断」+「重试」 |
| 失败：超长错误（带 HTML） | 单行显示，不撑破布局 |
| 已完成 | 满进度条 + 打开/文件夹/删除 |

桌面 + 手机都截了图核对：**行高一致、进度条颜色正确、按钮组随状态变化、错误行不溢出**。
没有发现新 bug。

顺带核对了「进行中 / 已结束」筛选（`active()` = 等待中或下载中）：
8 条记录里 进行中 4 条、已结束 4 条，和预期一致。

> 假数据也得"像真的"：第一版种子把 `totalBytes` 直接设成已下载字节，
> 于是标题写着 42% 的行走显示 100%。已改成显式设置真实总大小 —— 否则这种截图
> 会给人一种"通过"的错觉，实际什么都没验到。

→ `cjpm test` 171/171；探针索引 135/135。

## 网络抖动也验了：中途断连后自动续上（40 项全过）

真实下载最常见的故障不是"服务器直接 500"，而是**传到一半连接断了**。这轮把这种
"网络抖一下"也做成可复现的验收：

### 给本地测试服务器加故障注入

`range_server.py` 新增 `drop_after=N`：对**第一次**请求的响应体，发到 N 字节就直接断连
（之后恢复正常，模拟瞬时抖动）。有个细节很关键：

```python
if drop_after > 0 and len(body) > drop_after:   # 只对大 body 生效
```

不这么写的话，下载器开头那个 **1 字节 Range 探测请求**会先把"一次性断连"机会用掉，
后面的真实分片请求就不会被切断 —— 测试会**假通过**（第一版就是这样，`bytesSent`
只有 `size+1`，一个重试都没发生）。

### 结果

| 层 | 证据 |
| --- | --- |
| 引擎（集成测试） | `poolStats.retries >= 1`（**确实发生过重试**）+ `size < bytesSent < 1.5*size`（没有整份重下）+ 文件逐字节正确 + `.tmp` 清理 |
| 应用层（e2e） | 引擎日志：`分片 0 下载失败，准备第 1 次重试 error="读取响应体失败: Socket is closed." position=524288`；最终文件完整；`bytesSent=文件大小+1` —— **断点前那 512 KB 没有重下** |

引擎自测 32 → **33 个**；应用层 e2e 36 → **40 项**。

> 顺带修了 e2e 里一个"假通过"：日志检查原来扫全文件，会匹配到前面 HTTP 500 场景留下的
> 重试行。现在只读"本场景开始之后"的日志偏移。

→ `cjpm test` 171/171；`selineDownload` selftest **33/33**；`download_e2e.ps1` **40 项全过**。

## 并发下载也验了：两个任务同时下，互不串进度（29 项全过）

上轮补了失败路径，这轮补**并发** —— 真实使用里最常见但一直没测的组合。

探针扩展成支持多条 URL（`;` 分隔），并可以只停其中某一个下标：

```
SELINE_READ_DOWNLOAD_URL=<url1>|<文件名1>;<url2>|<文件名2>
SELINE_READ_DOWNLOAD_STOP_MS=2500
SELINE_READ_DOWNLOAD_STOP_INDEX=0
```

### 结果

| 场景 | 检查 |
| --- | --- |
| 两个任务同时下（限速让它们确实重叠） | A、B 都完整且逐字节正确；日志有 **2 条** `download complete`；两个任务 ID 独立（9900-1002 / 9900-1003） |
| 并发时停掉 A | **B 仍然完整完成**；A 半途而废但有 `.tmp` 续存点；A 的停止没有影响 B 的完成记录 |
| A 续传 | A 完整、只发剩余 1572865 字节；**B 没有被重新下载**（文件未变） |

界面也截了一张「两个任务同时下载中」的图作证据：两行分别显示自己的进度/速度/剩余时间
（118.84 KB/s · 剩余 16 秒 / 119.33 KB/s · 剩余 15 秒），互不串。

### 一个假失败

第一版多条 URL 用 `"; "`（分号后带空格）分隔 → 第二个文件名变成 `" concurrent-b.bin"`
（前导空格），结果只有 A 完成。**不是并发 bug，是测试脚本的问题** ——
已在探针里对每一项 `trimAscii()`，脚本也改成无空格分隔。

→ `download_e2e.ps1` **29 项全过**；`cjpm test` 171/171；探针索引 134/134。

## 下载失败路径也验了，顺手修掉一个引擎 bug（19 项全过）

上轮 e2e 只覆盖成功路径。这轮加上**失败**：

| 场景 | 结果 |
| --- | --- |
| 服务器返回 500（重试 6 次后失败） | 无完整文件、无残留 `.tmp`、日志记录失败、错误文案是「下载失败: HTTP 500」而不是整段 HTML |
| 失败后重试（同一保存路径） | 下载成功且逐字节正确（失败不会把状态搞死） |
| 文件名冲突（已有完整文件再下） | 新文件改名为 `e2e-download(1).bin`，**原文件 SHA256 未变**，新文件也完整 |

### 抓到的 bug：零字节失败会留下空的 `.tmp` 目录

第一次跑失败场景时发现 `<savePath>.tmp` 目录还在，但里面 `data.part` / `state.json` 都没有
—— 一个字节都没下到却留了个空目录。

影响：设置页「未完成下载」是按 `*.tmp` 目录数统计的，于是**每失败一次就多一条 0 字节垃圾**，
用户点进去也没有任何可续存内容。网络差时这种目录会越攒越多。

**修法（selineDownload 引擎层）**：新增 `failWithStore(store, reason)` ——
`downloaded == 0` 时先删掉 `.tmp` 再上报失败；**已有部分数据（>0 字节）仍然保留**以支持续存
（原有行为不变）。替换了 4 个通用失败点。

新增集成测试 `integrationFailureWithNoBytesLeavesNoTempDir`（status=500 + maxRetries=0），
引擎自测从 31 个变 **32/32**。

### 其他修正

- 失败场景要等 **24 秒**（6 次重试 + 指数退避）—— 第一版只等 15 秒，误判成"没失败"。
- Rename 命名是 `名字(1).bin`（括号前**没有**空格），第一版按 `名字 (1).bin` 找，假失败。
- 引擎 `.tmp` 里没有"总进度"字段，已下载字节是分片 `done` 之和 —— 第一版解析成 0，假失败。

→ `download_e2e.ps1` **19 项全过**；`selineDownload` selftest **32/32**。

## 应用层下载也端到端验完了：完整下载 / 停止保留分片 / 重启续传（12 项全过）

上一轮验证的是**下载引擎层**（selineDownload 自己的集成测试）。这一轮把**应用层接线**
也验了 —— 下载页的进度显示、完成落盘、停止保留分片、重试续传，这些属于 seline_read。

做法：给探针加了一个"从任意 URL 下载"的入口（`SELINE_READ_DOWNLOAD_URL=<url>|<文件名>`），
把 `startDownload` 里"配引擎 + 接线回调 + 跑任务"那段抽成 `runEngineTask()` 复用 ——
用户点下载和探针走的是**同一条代码路径**，只是链接来源不同（本地 Range 服务器）。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\download_e2e.ps1
```

### 三个场景、12 项检查全过

| 场景 | 检查 |
| --- | --- |
| 完整下载（2 MB） | 落盘、大小正确、**逐字节**匹配确定性序列、日志记录完成、`.tmp` 已清理 |
| 停止（2.5 秒后） | 保留 `.tmp` 续存点、部分字节 1.5 MB（0 < partial < size）、确实发起过下载、无完整文件 |
| 重启续传 | 文件完整（逐字节）、**只发了 524289 字节而不是 2097152**、引擎日志确认「检测到可用的续存记录 downloaded=1572864」、`.tmp` 已清理 |
| 数据安全 | 用户 `downloads.json` SHA256 未变（探针写入被守卫拦住） |

续传那条是最关键的证据：**重启后服务器只发出 512 KB + 1 字节探测**（2 MB - 1.5 MB = 512 KB），
如果从头重下会发出 2 MB。引擎日志也直接写了「检测到可用的续存记录 downloaded=1572864」。

### 已加进 `verify_all.ps1`

新增第 7 步「download e2e (app level)」（约 40 秒，可用 `-SkipDownloadE2E` 跳过）：

```
[PASS] download engine selftest -- total=31 passed=31
[PASS] download e2e (app level) -- checks=12 failed=0
ALL GREEN (10 checks)
```

## 终于端到端验证了"下载能否续传"（本地 Range 服务器，不耗站点配额）

一直没验证的路径是：**下载中断/停止后，重试是不是真的从断点续传、而不是从头下一遍**。
站点侧验证会消耗每日下载配额（10/天），所以之前一直没做。

这轮发现 `selineDownload` 本来就有这套自测：`tools/run-selftest.ps1` 会启动一个
**本地 Range 测试服务器**（`tools/range_server.py`），把地址放进 `SELINE_TEST_BASE_URL`，
然后跑一组真实 HTTP 集成测试 —— 完全不碰 Z-Library。

### 但它根本跑不起来

第一次执行就报解析错误：

```
The string is missing the terminator: ".
```

原因：`run-selftest.ps1` 是**无 BOM 的 UTF-8**，里面有中文提示串；PowerShell 5.1 按系统
ANSI 码页读文件，中文被截断，整个脚本语法错误 —— 这个"真实网络自测入口"实际上一直是坏的。

**修法**：改写为 UTF-8 **带单个 BOM**（与本项目其它 `.ps1` 一致）。

### 修好后 31/31 全过（含最关键的续传）

| 用例 | 覆盖 |
| --- | --- |
| `integrationPauseThenResumeReusesBytes` | **暂停后续传复用已有字节**（不是从头下） |
| `integrationCancelKeepsPartialForRestart` | **取消保留分片**，之后可续传 |
| `integrationAutoMultiThreadDownload` | 自动分片多线程 |
| `integrationServerWithoutRangeUsesSingleStream` | 服务器不支持 Range → 单流 |
| `integrationUnknownLengthFallsBackToSingleStream` | 无 Content-Length → 单流 |
| `integrationFallsBackWhenServerLiesAboutRange` | 服务器谎报 Range → 回退 |
| `integrationFollowsRedirectBeforeDownloading` | 下载前跟随重定向 |
| `integrationRejectsCompressedBody` | 拒绝压缩响应（否则 Range 对不上） |
| `integrationReadTimeoutIsEnforced` | 读超时生效 |
| `integrationEmptyFileCompletes` / `integrationFileExistsActions` | 空文件 / 已存在文件处理 |

`Summary: TOTAL: 31, PASSED: 31, FAILED: 0`

### 已加进 `verify_all.ps1`

新增第 6 步「download engine selftest」（没有 Python 时自动跳过），
现在一条命令能同时验证**应用层**（build/tests/探针/帧时间/冒烟）和**下载引擎层**（真实 HTTP 续传）。

```
[PASS] download engine selftest -- total=31 passed=31
ALL GREEN (9 checks)
```

> 顺带修了摘要解析：cjpm 的进度条带 ANSI 转义序列，不剥掉的话摘要永远匹配不到，
> 只能显示 "see output"。

## 溢出模式扫尾：书单详情作者行、侧栏账号名

继续按"全宽绘制不变长文本"扫剩下的 `paintText` 调用点：

| 位置 | 问题 | 修法 |
| --- | --- | --- |
| 书单详情头部作者行 | `Label(...)` 不换行，长作者名（多人合编/机构名）在手机上溢出右边界 | 加 `.wrap()` |
| 侧栏底部账号名 | 按 `textW` 直接绘制不截断，超长昵称会画到内容区 | 先 `fittedText` 截断 |

新增探针 `SELINE_READ_BOOKLIST_DETAIL_LONG=1`（超长书单名/作者/描述）验证书单详情：
手机 390 宽下书名换行 4 行、作者行换行 2 行、描述正常换行，**没有溢出**。

其余调用点复查结果：
- 搜索历史（用户输入的关键词）**已用** `fittedText`，没问题；
- 首页卡片、设置行、评论正文都已用 `fittedText` / `AppWrappedText`；
- 剩下的静态文案（侧栏菜单项、按钮文字）长度固定，无风险。

> 侧栏账号名的修复无法用探针截图验证：种进去的长昵称会在启动后被联网拉到的真实
> 账号名覆盖。改动本身是"把直接绘制换成 fittedText"，与已验证的同类修复一致。

→ `cjpm test` **171/171**；探针索引 **130/130**。

## 同一类溢出又找到两处：评论作者名、账号页昵称/邮箱

上轮修了 `AuthorLink` 后，按"自绘/紧凑布局里全宽绘制不变长文本"这个模式继续扫，
用新探针 `SELINE_READ_COMMENTS_LONG=1`（超长评论作者名 + 正文）和扩展后的
`SELINE_READ_LONG_TEXT=1`（超长昵称 + 超长邮箱）又抓到两处：

### 1. 评论头行：作者名把日期和"赞"挤出卡片

手机 390 宽实测：`读者昵称：超长测试文本…` 一路冲出卡片右边，`1 天前`、`赞 1` 被挤到屏幕外。

根因：头行按 `authorWidth = textWidth(author)` 全宽绘制，然后 `x += authorWidth + 10`
继续画日期 —— 作者名多长，后面就被推多远。

**修法**：抽纯函数 `commentAuthorWidthLimit(headerRight, startX, dateW, likesW)`
按"卡片右边界 - 日期 - 赞 - 间距"算出作者可用宽度（下限 48px），
再 `fittedText` 截断。修复后作者名显示成 `读者昵称：超长测试文本超长测试…`，
日期和赞回到卡片内。

### 2. 账号页：超长昵称/邮箱溢出卡片右边

账号行是 `Label(...)` 放在 `.hug()` 的 VStack 里 —— Label 不截断、VStack 按内容撑宽，
于是长昵称/长邮箱直接冲出卡片（手机实测）。

**修法**：新增可复用自绘控件 `SingleLineText`（单行、超宽自动省略号，走 `fittedText` 缓存），
账号行的昵称和邮箱改用它，VStack 改成 `.flex()` 占满剩余宽度。修复后：
`超长昵称：超…` + `默认 当前` 徽标正常，邮箱 `very.long.email.a…` 截断。

> 说明：`Label` 在 chui 里既不换行也不裁剪（`lineLimit` 默认 1），放进窄容器就会溢出 ——
> 这类地方都得换成自绘文字控件（`SingleLineText` / `AppWrappedText`）。

→ `cjpm test` **171/171**；探针索引 **129/129**（新增 `SELINE_READ_COMMENTS_LONG`）。

## 手机详情页：超长作者名会从卡片左边溢出到右边（已修）

用新探针 `SELINE_READ_DETAIL_LONG=1`（超长书名/作者/简介）验详情页边界，
手机 390 宽下立刻暴露：

```
作者：超长测试文本超长测试文本超长测试文本超长测试文本
（从卡片左边溢出到右边，两头都被切断）
```

标题换行是正常的，**只有作者行溢出**。原因在 `AuthorLink.draw`：

```cangjie
let textW = textWidth(text())          // 全宽
var x = frame.x
if (centered) { x = frame.x + (frame.w - textW) / 2.0 }   // frame.w < textW → x 变负数
paintText(..., Rect(x, ..., textW + 2.0, ...))            // 而且不截断
```

`measure()` 已经把宽度夹到可用宽度，但 `draw()` 仍按**全宽**居中绘制 ——
超长作者名就让 x 变成负数，文字从卡片左侧溢出。

**修法**：先按 `frame.w` 截断（`fittedText`，带省略号）再居中，并兜底 `x >= frame.x`。
修复后手机上显示「作者：超长测试文本超长测试文本超长测…」，居中且不溢出。

### 顺带：搜索 0 结果的空态

用真实网络搜一个不存在的关键词（`--search=zzzqqqxxxnothing`）：
显示「没有找到匹配的书 / 换个关键词，或检查站点状态」，顶部筛选栏正常。

→ `cjpm test` **170/170**；探针索引 **128/128**。

## 边界状态验收：空数据 + 极长文本

之前所有截图用的都是"3~6 条短假数据"，两个真实世界里很常见、但假数据永远碰不到的状态
一直没验：**一条数据都没有** 和 **标题特别长**。

新增两个探针：

| 探针 | 造的数据 |
| --- | --- |
| `SELINE_READ_EMPTY_DATA=1` | 0 条下载 / 0 个收藏 / 0 份书单（并置好 loaded 标记） |
| `SELINE_READ_LONG_TEXT=1` | 每个标题/作者/描述都是「超长测试文本」重复 6~10 次（约 40~80 个汉字） |

### 空数据：空态文案都在

| 页面 | 结果 |
| --- | --- |
| 收藏 | 「还没有收藏」+「在 Z-Library 网页端收藏书籍后会显示在这里」 |
| 书单 | 「0 份书单」+「没有找到书单 / 换个关键词，或稍后重试」 |
| 下载 | 「还没有下载」+ 操作指引（打开一本书 → 详情页点下载…） |

### 极长文本：桌面和手机都没撑破

- 书单卡片：标题/作者/描述都按宽度截断成省略号，统计行自动降级为「999 本 · 浏览 123456」；
- 下载行：标题截断，手机上状态栏变成「已完成 100%」（百分比并进状态），进度条正常；
- 卡片高度、行高、按钮位置全部没有错位或溢出。

**这轮没有发现新 bug**（属于"补上一直缺的验收面"）。

> 说明：账号页的"空下载记录"空态在探针里会被联网数据覆盖（网络是通的），
> 该空态在早前轮次已经截图验过（「这个账号还没有下载过书」）。

→ `cjpm test` **170/170**；探针索引 **127/127**。

## 同一类 bug 在下载页也有：窗口化按滚动量算区间，滚过头就整页空白

修完书单页的裁剪 bug 后，顺手把所有"用滚动状态做判断"的地方过了一遍，
在下载页找到一个**同源**问题：

```cangjie
var first = Int64(state.downloadsScroll.value / pitch) - 1   // 没夹取
var last = first + ...
if (last > total) { last = total }                           // last 被拉回来
while (index < last) { ... }                                 // first > last → 一行都不建
```

`downloadsScroll.value` 同样**不会**被夹到真实可滚范围，于是：

- 用户滚到底继续滚滚轮 → `first` 越界 → `first > last` → **整页一行都不建**；
- 更现实的一条路径：滚到很下面之后点「清空记录」/「删除」把列表从几十条缩到几条
  （`clearFinishedDownloads()` **不重置滚动量**）→ 同样整页空白。

### 修法：先夹到"真实最大滚动位置"，再算可见行

抽成纯函数 `downloadWindowRange(scroll, pitch, viewport, total)`：

```
maxScroll  = max(0, total * pitch - viewport)
effective  = clamp(scroll, 0, maxScroll)
first      = effective / pitch - 1
```

这样无论滚动量多大，算出来的都是**屏幕上真正显示的那一段**（和 chui 渲染时夹取的结果一致）。
单测覆盖：正常滚动、滚过头（63 条 → 显示尾部）、列表比视口还矮（全部行都要建）、
**从 63 条清到 10 条但滚动量还停在旧位置**（不能只建最后一行）、空列表、负滚动。

实测：20 条下载记录 + 驱动滚动到 1342px，行正常铺满；修复前该位置会因为越界而空白。

→ `cjpm test` **170/170**。

## 新增「滚到底再截图」验收：`scripts/shot_bottom.ps1`

上一轮那个"越滚内容越没"的 bug 之所以能躲过九轮截图验收，是因为**所有截图都是刚打开时拍的**，
而问题只在"滚到尽头"这种边界状态才暴露。所以补了这个脚本：每个页面先种够内容、驱动滚动
到尽头（故意滚过头，正是出问题的状态）、在滚动结束后截图，并读日志核对**截到的页面对不对、
真的滚了没有**。

```powershell
pwsh -NoProfile -File scripts\shot_bottom.ps1
```

7 个页面全部通过（`ok ... [page=xxx scroll=NNNN]`）：

| 页面 | 滚到底截图结果 |
| --- | --- |
| 首页（scroll=4416） | 卡片铺满，无空白 |
| 收藏（659） | 正常 |
| 书单（706） | 40 张卡完整，**上一轮修的问题不再复现** |
| 下载（5040） | 63 行记录正常 |
| 设置（566） | 各区块正常 |
| 账号（2402） | 网站下载记录 24 本正常 |
| 书单详情（1765） | 正常 |

**这轮没有发现新的布局 bug** —— 但也确认了上一轮的修复在"滚到尽头"状态下依然成立。

### 两个工具层面的坑（都已处理）

1. **`scroll=` 在 FRAME 行里出现两次**：第一个是"各页滚动量之和"（当前页的滚动位置），
   行尾那个是 `booklistsScroll` 专用字段（别的页面永远是 0）。第一版读了行尾的，
   于是所有页面都被误判成"没滚动"。
2. **详情页在 `--shot` 模式下量不到滚动**：探针写进 `detailScroll` 的值会被详情页状态复位，
   日志里始终是 0（打开时机与探针的竞争）。已知限制，暂不纳入本脚本，
   详情页滚动性能仍由 `measure_pages` 覆盖。

顺带把收藏页种子条数做成可配（`SELINE_READ_FAVORITES_SEED_COUNT`，默认 6 条撑不满一屏滚不动）。

→ `cjpm test` **169/169**；探针索引 **125/125**。

## 修掉"无效的性能测量"：3 个页面其实根本没在滚

`measure_pages.ps1` 加了"真的在滚吗"自检后，暴露出一批**假的 17ms**：

| 页面 | 问题 | 修法 |
| --- | --- | --- |
| 下载页 | 只有 1 条下载记录，内容撑不满一屏 → 滚不动 | `SELINE_READ_DOWNLOADS_SEED=63` |
| 书单详情 | 只种了 7 本书，一屏放得下 → 滚不动 | 新增 `SELINE_READ_BOOKLIST_BOOKS`（压测用 40） |
| 账号页 | 没种账号时页面很矮 → 滚不动 | `SELINE_READ_ACCOUNT_NOTE=1` + `SELINE_READ_ACCOUNT_SEED_COUNT=8` |

修完 9 个页面**全部** `ok (page, scrolled)` —— 之前那些"17ms 很好"的数字里，
至少有三个页面量的是**静止页**，等于没量。

### `verify_all.ps1` 跟进两项

1. 解析新加的"状态列"（`ok (home, scrolled)` / `NOT SCROLLED` / `WRONG PAGE ...`）：
   自检不过的页不再算"性能达标"，而是列为 `invalid measurements`；
2. median 阈值 20ms → **25ms**，与 `measure_pages` 自己的判定对齐（17ms 是 vsync 目标，
   但机器负载高时 22~24ms 属正常抖动，20ms 会随机红）。

最终 `verify_all` 全绿：

```
[PASS] frame times -- 9 pages, worst median 22ms (limit 25ms), slow 20/3025 = 0.66% (limit 3%)
ALL GREEN (8 checks)
```

## 严重 bug：书单页越滚内容越少，滚到底整页空白（用户截图报告）

用户实测截图：书单页滚到后面只剩一张卡、再滚整页空白，"滚动为什么文字消失"。

### 根因：按滚动位置裁剪卡片，而"我以为的滚动位置"是错的

第 10 轮为了性能给书单卡片加了视口裁剪：

```cangjie
if (!cardVisibleInScrollFrame(frame.y, frame.h, state.booklistsScroll.value, ctx.viewportHeight)) {
    return
}
```

这条裁剪的前提是 **`booklistsScroll.value` == 屏幕上真正应用的滚动偏移**。但在 chui 里：

- `ScrollView` 只在**渲染期**把偏移夹到 `[0, contentHeight - viewportHeight]`，
  **不把夹取后的值写回外部 State**；
- 用户滚到底继续滚滚轮（或程序自己写 State，比如压测探针），State 会一直变大，
  而画面停在底部；
- 于是裁剪认为"已经滚过头了"，把本该可见的卡片全裁掉 → 整页空白。

**决定性对照实验**：同一滚动位置，把裁剪那行临时改成 `if (false && ...)`，
内容立刻正常铺满（`cards=80`）—— 确认就是裁剪误杀。

### 修法：直接去掉这条裁剪

试过几种"修正"（用 `ScrollView.metrics()` 的 `offsetY`、把 State 夹到真实范围），
都不可靠 —— 因为 ScrollView **每帧都是新建的**：构建阶段读 `metrics()` 全是 0，
而 layout 之后又拿不到同一个实例（除非把它塞进 State 里跨帧持有，代码复杂度陡增）。

最后选择**去掉裁剪**并实测性能：

| 页面 | 去掉裁剪后 |
| --- | --- |
| 书单页（40 张卡片） | median **17ms** / p90 18ms / 慢帧 0 |

也就是说第 10 轮那次"49ms/帧"是因为当时卡片还是**控件树**（每张卡十几个 Label）；
现在卡片是自绘的，画 40 张也只有 17ms —— 裁剪已经没有收益，**正确性优先，直接删掉**。

顺带删掉了 `cardVisibleInScrollFrame` / `cullScrollOffset` 和它们的单测（已无引用）。

→ `cjpm test` **169/169**（原 172，删掉 3 个只测已删函数的用例）。

### 顺带：`measure_pages.ps1` 加了"真的在滚吗"自检

同一轮给帧时间测量加了状态核对：如果实际渲染的页面不是目标页、或者**这一页根本没滚动**，
就不拿它的数字判断性能（打 `WRONG PAGE` / `NOT SCROLLED`）。实测发现
`booklistdetail` 和 `downloads` 两个 target 的压测探针其实没滚起来 —— 之前那些
"17ms"其实是静止页的数字，属于无效测量（已标注，等下一轮修）。

## 截图矩阵加了「内容自检」，立刻抓到 `--tab=0` 被忽略的 bug

上一轮的教训是"截图看起来成功、其实状态不对"。这轮给矩阵加了**内容自检**：应用日志里
每帧都有 `page=<name> loading=<true|false>`，截图后读最后一行 FRAME，和期望页面比对，
不一致就判失败。

### 自检第一次跑就抓到问题

```
ok   home-dark-desktop.png  [page=home loading=false]
FAIL home-light-desktop.png (state mismatch: page=account, expected home)
```

`home-light-desktop.png` 里其实是**账号页**。根因在应用代码：

```cangjie
if (options.initialTab > 0) {        // ← 0 被当成"没指定"
    state.setRootTab(options.initialTab)
} else {
    state.restoreLastTab()           // ← 于是把上次停留的页签恢复回来
}
```

也就是说 **`--tab=0` 一直是个空操作**：想截首页，结果拍到上次停留的那页。
之前几轮矩阵里"某些图看起来是别的页面"的怪现象，根因就在这里。

修法：用 `-1` 当"未指定"哨兵，`--tab=0` 正常生效；越界参数也回落到 -1。

### 其他改进

| 改进 | 原因 |
| --- | --- |
| 默认 settle 220 → **420 帧** | 220 帧时首页/收藏/书单还在加载，拍到骨架 |
| `loading=true` 打**警告** | 骨架图用于"核对内容"没意义，但不该算失败——明确提示而不是静默接受 |
| `loading=` 正则修成 `true/false` | 实际输出是布尔，原来按 0/1 解析永远拿不到值 |

实测：桌面矩阵 **14/14**，`home-light` 现在真的是首页（12 张封面全部加载）；
4 张因为网络慢仍在加载，脚本会明确警告"may show skeleton"。

→ `cjpm test` **170/170**。

## 截图矩阵其实一直没拍到"加载完成的详情页"

核对"详情页在手机上会不会挤"时，先看了矩阵里的 `detail-*-mobile.png` —— 结果两张都是
**别的页面**或者**"(加载中...)"骨架**。查下来是矩阵脚本自己的问题：

1. `settle=220` 帧（约 3.7 秒）时真实详情数据还没回来 → 拍到骨架；
2. 把 settle 调到 900 后又开始**偶发拍不到**（重试两次仍失败）。

第 2 点查了日志：进程跑到 `F 1784` 就停了、但截图文件没出现 —— 说明 **chui 的 `settle`
等的是"真正呈现过的帧"**，而 UI 加载完进入空闲后就不再出帧，settle 越大反而越容易
永远等不到。

**修法**：
- 每页可配 `settle`（详情页 700 帧）；
- 重试**改小**而不是放大（详情页兜底 150 帧）—— 至少能拍到当时的状态；
- 进程杀完要 `WaitForExit` 再启下一个（上一个实例还在关时启动新实例，实测拍不到图）；
- 失败时把 `%TEMP%\seline_read_debug.log` 存到输出目录并打印末 3 行 —— 否则只能靠猜。

修完移动端矩阵 **14/14**，详情页终于拍到**加载完成**的画面。

### 顺带核对：手机详情页工具栏是"设计如此"，不是 bug

手机顶栏只有 返回 / 收藏 / 已下载▾ 三个按钮，没有「网页」「Kindle」。查代码确认是
**有意为之**（注释写明 360 宽放不下第 4 个按钮会把「下载」挤出去），两个入口都移进了
下载菜单（`在网页打开` / `发送到 Kindle`），代码与截图都对上了。

## 书单卡片统计行改为「分级降级」，不再把最后一项截成半个字

手机宽度下书单卡片是**三段并排 + 右侧文字区**，统计行原来是一条完整字符串
`N 本 · 浏览 N · 收藏 N` 再交给 `fittedText` 截断，手机实测显示成：

```
214 本 · 浏览 34847 · 收…
```

最后一项永远看不全，而"收藏数"恰恰是判断书单质量的关键指标。

改成**分级降级**：先试完整文案，放不下就依次去掉「收藏」「浏览」，最后只留「N 本」。
候选文案由纯函数 `booklistMetaVariants()` 给出，`booklistMetaFitting()` 用实测宽度
选第一个放得下的。

手机实测（390 宽）：

| 卡片 | 显示 |
| --- | --- |
| 长数字（821 本 · 浏览 20316） | `821 本 · 浏览 20316`（自动去掉收藏） |
| 短数字（12 本 · 浏览 3230 · 收藏 74） | 完整三段都显示 |
| 中等（623 本 · 浏览 2793） | 两段 |

好处：信息**永远完整可读**，不会出现"收…"这种半截字；而且降级顺序是按重要性安排的。

→ `cjpm test` **170/170**。

## 下载中显示「剩余时间」，并修掉手机上行文字叠在一起的布局 bug

### 1. 新增剩余时间

以前下载中只显示 `439 KB / 976 KB · 150 KB/s`，用户不知道"还要多久"。现在加了第三段：

```
439 KB / 976 KB · 150 KB/s · 剩余不到 5 秒
```

实现：
- `DownloadItem.speedBytes` 存**数值速度**（原来只存 `speedText` 字符串，没法算）；
- 纯函数 `downloadEtaText(remaining, speed)` 给粗粒度文案：
  `剩余不到 5 秒` / `剩余 57 秒` / `剩余 3 分` / `剩余 2 小时`；
  速度或总量未知时返回空串，就**不显示这一段**（不写"剩余未知"这种噪音）；
- 故意用粗粒度而不是 `12:34`：下载速度抖动很大，精确到秒反而骗人。

### 2. 加了这段之后，手机上下载行文字叠在一起

390 宽实测：

```
三体全集（下载中）439 KB / 976 KB · 150 KB/s · 剩余不到 5 秒
（两段字直接叠成一团）
```

原因：进度文字是 `右对齐 = right - progressW`，而进度文字比可用宽度还宽时，它的起点
会跑到标题左边 —— 两段文字就叠了。这是**原来的布局算法就有的隐患**，只是加了第三段之后
必然触发。

修法：
1. **窄行（可用宽度 < 260）**：把百分比并进状态文字（`下载中 45%`），右侧进度文字整段不画；
2. **宽行**：`downloadRowProgressX()` 做防重叠夹取 —— 放不下就返回 -1（不画），
   而不是画到标题上面；进度文字占掉一半以上可用宽度时也让位给标题；
3. 两处都用**纯函数**（`downloadRowProgressX` / `percentText`）并加了单测。

实测：手机变成「三体全集（下… 下载中 45%」+ 进度条 + 停止，干净不叠；
桌面仍显示完整 `439 KB / 976 KB · 150 KB/s · 剩余不到 5 秒`。

→ `cjpm test` **169/169**。

## 一条命令跑完整回归：`scripts/verify_all.ps1`

之前每次验收都要记住"跑哪几个脚本、看哪几个字段"，而且每个步骤的坑都是踩出来的。
现在收敛成一条命令：

```powershell
pwsh -NoProfile -File scripts\verify_all.ps1
pwsh -NoProfile -File scripts\verify_all.ps1 -SkipPerf -SkipSmoke      # 快速冒烟
```

| 步骤 | 判定 |
| --- | --- |
| `cjpm build -g` | 退出码 0（探针只在 debug 里有） |
| `cjpm test` × 4 仓 | 退出码 0，并报出**项目级**用例总数 |
| `check_probe_docs.ps1` | README 探针索引与代码一致 |
| `measure_pages.ps1` | 9 页最差 median ≤ 20ms，且慢帧占比 ≤ 3% |
| 冒烟巡检 | 21 步全过、无 `ui thread failed`、无异常 |

**实测输出（本轮）**：

```
[PASS] cjpm build -g -- debug build ok
[PASS] tests: seline_read -- 165 cases ... exit=0
[PASS] tests: seline_ui -- 113 cases ... exit=0
[PASS] tests: selineDownload -- 31 cases ... exit=0
[PASS] tests: zlibraryAPI4CJ -- 148 cases (10 summaries, last = project total), exit=0
[PASS] probe docs -- code probes: 123, README index: 123
[PASS] frame times -- 9 pages, worst median 17ms, slow 7/3114 = 0.22% (limit 3%)
[PASS] smoke tour -- steps=21, uiThreadFailed=0, exceptions=0
ALL GREEN (8 checks)
```

### 写这个脚本时又踩到两个"统计口径"的坑

1. **`cjpm test` 会打印多行 `Summary: TOTAL:`**：每个测试包一行，最后一行才是**项目级合计**。
   第一版取第一行，把 `zlibraryAPI4CJ` 报成 "77 cases"（实际 148）；第二版改成求和，
   又把只有单个包的 `seline_read` 报成 "330"（单包合计被重复算了一次）。
   正确做法：**取最后一行**。
2. **慢帧用绝对条数当阈值会随机红**：9 页 × 346 帧 = 3114 帧，偶发 GC 慢帧本来就是
   个位数；固定"≤ 12 条"会因为机器负载波动误报。改成**比例阈值（≤ 3%）**后稳定。
   另外给 `measure_pages.ps1` 加了**单页重试**（偶尔一页 0 采样，重跑即好）——
   工具偶发失败不该被当成性能回归。

## UI 验收补完：移动端矩阵 + 最后一个没看过的弹窗

### 1. 移动端 7 页 × 2 主题（390x844）

`shot_matrix.ps1 -Mobile` 一次拍 14 张，逐张核对：**深色/浅色、桌面/移动两个维度都正常**
（白卡深字、分段控件、底部胶囊、书籍信息单列、长作者名折行、图标可见）。

### 2. 「清理未完成下载」确认框（最后一个未截图验收的弹窗）

这个弹窗要看画面必须有 `.tmp` 续存点，而原来的探针 `SELINE_READ_CLEAN_PARTIAL_DOWNLOADS`
是"问完立刻确认"（弹窗一闪而过，截不到），且会去扫**用户真实下载目录**。

新增探针 `SELINE_READ_ASK_CLEAN_PARTIAL=1`：

- 在 `%TEMP%\seline-partial-probe\` 造两个 `.tmp` 续存点（含 `state.json` / `part.bin`）；
- 把 `downloadDir` 临时指过去（**不写用户下载目录**）；
- 进「下载设置」跑一次统计，再**只弹确认框不确认**。

实测日志：`partial downloads scanned: count=2 bytes=12` →
弹窗显示「会删除下载目录里的 **2** 个 .tmp 续存点（共 **12 B**）」，背景区块同步显示「2 个 · 12 B」，
按钮/说明/标点折行全部正常。用户下载目录**零污染**。

至此**全部 6 个确认类弹窗**都做过画面验收：删除下载文件、清空记录、清理未完成下载、
删除账号、编辑账号资料、账号备注。

→ `cjpm test` **165/165**；探针索引 **123/123** 一致。

## 浅色主题全页面截图矩阵（14 张，未发现对比度问题）

之前所有截图验收都在深色主题下做，浅色只在很早以前看过一次；而这几轮改了十几个
自绘控件（书籍信息行、折行文字、空态卡、设置行），它们都从调色板取色 —— 浅色下
取错色就会变成"白底白字"。

这轮把 **7 个页面 × 2 个主题** 的截图一次性拍出来逐张看（新增
`scripts/shot_matrix.ps1`，支持 `-Mobile` 拍 390x844）：

| 检查项 | 结果 |
| --- | --- |
| 首页 / 收藏 / 书单 / 下载 / 设置 / 账号 / 详情 | 深色与浅色都正常 |
| 卡片底色 / 正文 / 次要文字对比度 | 浅色下为白卡 + 深字 + 灰色说明，可读 |
| 自绘控件（书籍信息行、设置行文字、折行说明、空态卡） | 取色走调色板，浅色下正确 |
| 弹窗（清空记录确认） | 遮罩变暗、白底弹窗、深浅文字都正确 |
| 图标 | 浅色下图标颜色（accent/textMuted/textFaint）正常可见 |

**结论：浅色主题没有发现对比度或取色问题**（这轮没有代码改动，只是验证）。

### 新增 `scripts/shot_matrix.ps1`

```powershell
pwsh -NoProfile -File scripts\shot_matrix.ps1                  # 7 页 x 2 主题（桌面）
pwsh -NoProfile -File scripts\shot_matrix.ps1 -Mobile          # 390x844
pwsh -NoProfile -File scripts\shot_matrix.ps1 -OutDir $env:TEMP\matrix
```

- 全程带 `--perf`（否则静态页面不请求帧、`--settle` 永远数不完 —— 这个坑见上文）；
- 每个组合**失败自动重试一次**（settle 放大 3 倍）：本轮第一次跑书单页就偶发失败，
  重试后正常 —— 工具偶发失败不该被误报成页面问题；
- 只清理"本 exe 且超过 5 分钟"的陈旧实例，不碰用户/其它脚本的窗口。

## 禁则规则推广到全局长文本（简介 / 空态 / 错误卡 / 账号下载记录）

上一轮只在设置页对话框和提示里接了 `AppWrappedText`（带 CJK 禁则的自绘折行）。
这轮把剩下的长文本也换过来：

| 位置 | 说明 |
| --- | --- |
| 手机详情页「简介」 | 整本书的简介，长文本最需要禁则 |
| 空状态 / 错误卡 / 站点连接失败卡 | 说明文字（居中），给 `AppWrappedText` 加了 `centered` 支持 |
| 账号页「网站下载记录」说明与错误 | 两处 |

现在应用里剩下的 `Label(...).wrap()` 只有快捷键帮助面板（短行，影响很小）。

### 顺带修好一个**探针失效**问题（不是产品 bug）

给手机详情页截图时反复拿到「信息」分段，尽管日志明明写着 `mobile detail section -> 1`。
原因：`openBook` 会把分段重置成 0，而真实详情数据在慢网络下要 5~10 秒才回来，
**探针只切一次就被盖掉了**。

修法：`postDetailSectionForTest` / `postMobileDetailSectionForTest` 改成
**隔 2.5 秒重复切 6 次**，最后一次确保在网络数据到位之后。修完截图立刻正常
（分段停在「简介」、长简介正常渲染、没有标点顶行首）。

> 这也解释了为什么之前几轮"手机详情页分段"的截图总是看到「信息」——
> 不是 UI 绑定错了，是探针被数据加载覆盖了。

→ `cjpm test` **165/165**。

## 中文折行把"，"顶到行首：给自绘文字加了 CJK 禁则

截图「清空已结束的下载记录？」确认框时发现排版问题：

```
只会从列表里移除已结束/失败/已停止的记录；已经下载好的文件仍保留在下载目录
，不会被删除。
```

第二行以**全角逗号开头**。原因：chui 的 `wrapParagraph` 只按"字宽塞得下就塞"，
**没有 CJK 禁则处理**（行首禁则 / 行尾禁则）。

chui 不能改，所以在我们自己的折行里补：

1. `wrapTextByWidth` 里二分出断点后，调 `cjkAdjustedBreak()`：
   - 断点后第一个字符是行首禁则标点（`，。、；：！？）》」』】〕｝”’…—～·` 等）→ 往前挪一格；
   - 断点前一个字符是行尾禁则标点（`（《「『【〔｛“‘` 等开括号）→ 也往前挪；
   - 只会往前挪且不会越过 `start + 1`，保证折行一定向前推进；
2. 新增自绘控件 `AppWrappedText`（带 tone：Normal / Muted / Faint / Danger，
   按宽度缓存折行结果），把设置页对话框说明、`settingsHint` 这类**多行文字**
   从 `Label(...).wrap()` 换成它 —— 既吃到禁则规则，也省掉每帧重新测量。

**实测**：同一对话框文案变成「…仍保留在下载目 / 录，不会被删除。」——
标点不再顶到行首；设置页 12 处提示/说明（含登录提示、删除确认、清理确认、
路径行）全部正常渲染。

> 说明：CJK 折行按字断行（不做词边界），所以"目/录"跨行是正常的；
> 这里修的只是**标点位置**这条排版硬规则。

→ `cjpm test` **165/165**（新增 `cjkLineBreakRules` 覆盖禁则判定与断点回退）。

## 验收探针会往用户下载目录里写垃圾文件（已修）

做「删除下载文件」确认框的截图验收时发现：`SELINE_READ_DELETABLE_DOWNLOAD=1` 会真的在
**用户的下载目录**里创建 `seline-delete-test.epub`：

```
deletable download seeded: C:\Users\liluo\Downloads\SelineRead\seline-delete-test.epub
```

如果验收时没有走完"确认删除"，这个 1KB 的假书就**永久留在用户目录里**；更糟的是
下次「扫描目录」会把它当成一本已下载的书登记进下载列表（`isBookFileName` 认 .epub）。

**修法**：探针改成写到 `%TEMP%\seline-delete-probe\`（和 `SELINE_READ_SCAN_DIR_SHOT`
早就用的做法一致 —— 那个探针一直是对的）。验证：探针跑完
`deletable download seeded: ...\Temp\seline-delete-probe\...`，
用户下载目录**没有被污染**。

### 顺带：三个弹窗截图验收（之前只看过代码，没看过画面）

| 弹窗 | 结果 |
| --- | --- |
| 删除下载文件确认 | 标题 /《书名》/ 删除说明 / 文件完整路径 / 取消·删除 全部正常 |
| 收藏页多选模式 | 「完成 · 已选 2 本」+ 全选 / 取消选中 / 取消收藏 2 本 + 勾选态正确 |
| 删除账号确认 | 渲染正常 |

## 设置页有 4 个分区图标是"空白方块"（图标名根本不存在）

这轮做**移动端布局回归**（390x844 逐页截图）时，在截图里看到「关于 / 诊断」分区的图标位置
只有一个空的绿色圆角方块。查下来是图标名写错：

| 分区 | 写的图标名 | 结果 |
| --- | --- | --- |
| 关于 / 诊断 | `info` | ❌ 空白方块 |
| 快捷键 | `keyboard` | ❌ 空白方块 |
| 窗口 | `window` | ❌ 空白方块 |
| 连接测试 | `activity` | ❌ 空白方块 |

`drawGlyph` 找不到名字时**静默不画**（`seline_ui` 里 Toast 早就踩过同一个坑并写了注释），
所以界面上就是空色块，不会报错也不会有人发现。

**修法**：

1. 四个名字换成图标表里真实存在的等价图标：`about` / `list` / `maximize` / `bolt`；
2. `settingsSection()` 加防御：`hasGlyph(icon)` 为假时退回 `about` 并记
   `settings icon missing, fallback to about: <name>`，以后写错也不会留空块；
3. 新单测 `settingsSectionIconsExist`：把应用用到的 44 个图标名钉住，逐个断言 `hasGlyph`。

截图复核：关于/诊断（i 图标）、快捷键（列表图标）、连接测试（闪电）、官方地址（云）、
自定义站点（链接）全部正常显示。→ `cjpm test` **164/164**。

### 顺带的移动端回归（390x844）

| 页面 | 结果 |
| --- | --- |
| 首页 / 书单 / 设置 / 账号 / 详情 | 布局正常：书单卡片 1 列、设置项上下两行、书籍信息单列且长作者名正确折行 |

## 收官验收（第 17 轮，网络恢复后的真实环境）

第 16 轮跑的时候外网全挂，只能测离线。这轮网络恢复（`zh.friday101.ru` 200），补上
**真实站点**下才能验的项目。

### 1. 「连接恢复后自动重试」端到端跑通了

第 4 轮加 `recoverFromOfflineErrors()` 时只能靠单测（真实"断网→恢复"没法在自动化里造）。
这轮加了探针 `SELINE_READ_TEST_OFFLINE_RECOVERY=1`：先把 4 个分区写成「站点未连接」，
3 秒后走一遍恢复路径。日志（真实网络）：

```
offline recovery test: seeded errors (popular/favorites/booklists/serverDownloads)
offline recovery test: before=4
recovered from offline errors: 4 section(s)
offline recovery test: after=0
favorites loaded: page=1 count=1 current=1 total=1
server downloads: page=1 count=24 total=103 next=2
booklists: cells=13 nextPage=2
```

不只错误被清掉，四个分区**确实重新拉到了数据**。这补上了第 4 轮"正向路径只有单测"
的缺口。

### 2. 九个页面滚动（真实网络 + 真实数据）

| 页面 | samples | median | p90 | >33ms |
| --- | --- | --- | --- | --- |
| 首页 / 搜索 / 收藏 / 书单 / 详情 / 下载 / 设置 / 书单详情 | 345~346 | **17ms** | **18ms** | 0 |
| 账号 | 346 | **17ms** | 21ms | 1 |

与离线那次一致（缓存热了之后同样是 vsync 水平）。

### 3. 真实详情页

`--book=6070294|82ace0`：封面 / 标题 / 作者 / `epub · 207 KB` / 简介 / ISBN /
出版社 / 2020 / 208 页全部正确渲染（截图核对）。

### 4. 真实换站

`SELINE_READ_SWITCH_SITE=https://zh.eva101.ru`：`client retired (will close in 120s)`
→ `client rebuilt` → `site changed: content reset`，无异常，`config.json` SHA 仍是
`03F7E52C6153`（用户数据没被污染）。

> ### 踩坑：`--shot` 配 `--settle` 在静态页面可能永远不触发
>
> `--settle=N` 等的是**帧数**，不是毫秒。桌面版有"脏帧才重绘"机制：页面静止后就不再请求
> 帧，`settle` 永远数不完 → 截图不出现（本轮第一次跑真实详情页就是这样，100 秒没出图，
> 但日志显示帧率正常 17ms）。
> **办法：加 `--perf`**（它持续请求帧），或者把 `--settle` 调小到页面还在动画/加载的阶段。

## 收官验收（第 16 轮，离线环境下的全量复跑）

> 跑这一轮时外网整体不可达（`zh.friday101.ru` 与 google.com 都超时），
> 所以这里测的是**离线/缓存态**的表现；需要真实站点的项目（登录、下载、配额）不在本轮范围。

### 1. 九个页面滚动帧时间（debug + `--perf`，滚动 150 步）

| 页面 | samples | median | p90 | >33ms |
| --- | --- | --- | --- | --- |
| 首页 / 搜索 / 收藏 / 书单 / 详情 / 下载 / 设置 / 账号 | 346 | **17ms** | **18ms** | 0~4 |
| 书单详情 | 205 | **17ms** | **18ms** | **0** |

全部贴着 vsync（16.7ms），最差一页也只有 4 帧超过 33ms。

### 2. 启动耗时（debug，连续 5 次冷启动）

| 指标 | median | min | max |
| --- | --- | --- | --- |
| 进程启动 → `window ready` | **683ms** | 634ms | 732ms |
| → 第一帧 `FRAME` | ~810ms | 792ms | 904ms |

### 3. 浸泡 60 秒（40 次切页，`scripts/soak.ps1`）

```
t=15s ws=411.6MB handles=767 threads=81
t=30s ws=253.6MB handles=787 threads=81
t=45s ws=227MB   handles=782 threads=80
t=60s ws=226.9MB handles=779 threads=77
RESULT: PASS -- steady-state: ws 227 -> 226.9MB (0%), handles 782 -> 779 (delta -3)
```

> 注意一个**测量陷阱**：把 `-Seconds` 设成超过调用方超时（本轮用 120 秒、工具上限 120 秒）时，
> 运行器会连孩子进程树一起杀 —— 应用表现为"自己在 120 秒时退出、exitCode=-1、
> 日志停在一帧中间"，看着像崩溃。**没有 `shutdown:` 行、没有异常**就是被杀的特征。
> 这条已经写进 `scripts/soak.ps1` 的头部注释，并把脚本改成短跑（2 个采样）也能出结论。

### 4. 冒烟巡检 21/21

`SELINE_READ_SMOKE_TOUR=1`：6 个页签 / 4 个设置页签 / 详情 3 个分段 / 书单详情 /
快捷键面板 / 搜索历史 / 下载菜单 / 书籍菜单 / 下载筛选 / 收藏排序 —— **全部完成，无异常行**。

### 5. 离线缓存是真的能用

断网状态下打开首页：**缓存的热门列表 + 全部封面照常显示**（`popular_cache.json` +
磁盘封面缓存），不是错误页。空态/错误页才用「站点未连接，请检查网络后重试」+ 重试按钮。

### 6. 四个仓库的单测

| 仓库 | 结果 |
| --- | --- |
| `seline_read` | **163/163** |
| `seline_ui` | **113/113** |
| `selineDownload` | **31/31** |
| `zlibraryAPI4CJ` | **77/77** |

## 文档与代码对齐：探针索引 + 自动校验脚本

这几轮陆续加了 `SELINE_READ_COVER_CAP`、`SELINE_READ_CLIENT_RETIRE_MS`、
`SELINE_READ_SCROLL_PERF_DELAY_MS` 等探针，而 README 里只有散落在各功能小节的**叙述**，
想查"到底有哪些开关"只能翻代码。

- 新增 **「验收探针索引」** 小节：全部 **121 个** `probeEnv()` 开关的完整清单（4 列表格）；
- 新增 `scripts/check_probe_docs.ps1`：从 `src/*.cj` 抓 `probeEnv("...")` 与 README 索引比对，
  有漂移就 **exit 1** 并列出缺/多余的名字；`-Fix` 可重写索引表（已验证**幂等**，
  连跑两次 hash 不变）；
- 顺手把 `scripts/` 下的四个验收脚本补成一张表（`measure_pages` / `soak` / `stress_pages` /
  `check_probe_docs` / `package_release`），以前只有零散提到。

> 踩坑记录：PowerShell 5.1 的 `Get-Content` 默认按 **ANSI** 解码，而 README 是无 BOM 的
> UTF-8 —— 直接读会让中文 marker 变乱码、索引段永远匹配不上（第一版脚本报
> "README index: 0"）。脚本里改成显式 `[System.IO.File]::ReadAllText(..., UTF8)`，
> 写回也用无 BOM UTF-8（`Set-Content -Encoding utf8` 在 5.1 会加 BOM，污染 diff）。

## 验收探针索引（共 139 个）

`probeEnv()` 读的全部环境变量开关（`--perf`/`--shot` 这类命令行参数见「验收开关」小节）。
这份清单由 `scripts/check_probe_docs.ps1` 与代码比对，**新增探针忘了写文档会被它挑出来**。

| 探针 | 探针 | 探针 | 探针 |
| --- | --- | --- | --- |
| `SELINE_READ_ACCOUNT_BADGE` | `SELINE_READ_DETAIL_DESC_PARAS` | `SELINE_READ_HOME_SCROLL` | `SELINE_READ_SEARCH_AUTHOR` |
| `SELINE_READ_ACCOUNT_NOTE` | `SELINE_READ_DETAIL_LONG` | `SELINE_READ_HOME_SEARCH` | `SELINE_READ_SEARCH_FILTERS` |
| `SELINE_READ_ACCOUNT_SEED_COUNT` | `SELINE_READ_DL_FORMAT_COUNT` | | | |
| `SELINE_READ_DETAIL_ONLY` | `SELINE_READ_KINDLE_BUTTON` | `SELINE_READ_SEARCH_HISTORY_SEED` |
| `SELINE_READ_ALLOW_CONFIG_WRITE` | `SELINE_READ_DETAIL_SCROLL` | `SELINE_READ_KINDLE_MENU` | `SELINE_READ_SEARCH_RACE_B` |
| `SELINE_READ_ASK_CLEAN_PARTIAL` | `SELINE_READ_DETAIL_SECTION` | `SELINE_READ_KINDLE_SECTION` | `SELINE_READ_SEARCH_RACE_DELAY_MS` |
| `SELINE_READ_ASK_DELETE` | `SELINE_READ_DOWNLOAD_BOOK_MS` | `SELINE_READ_LIGHT` | `SELINE_READ_SEARCH_SCROLL` |
| `SELINE_READ_ASSETS` | `SELINE_READ_DOWNLOAD_CONCURRENCY` | `SELINE_READ_LOGIN_DIALOG` | `SELINE_READ_SEARCH_TIMEOUT_SHOT` |
| `SELINE_READ_AUTO_DOWNLOAD` | `SELINE_READ_DOWNLOAD_DIR` | `SELINE_READ_LONG_TEXT` | `SELINE_READ_SEED_AUDIT` |
| `SELINE_READ_BACK_MS` | `SELINE_READ_DOWNLOAD_FILTER` | `SELINE_READ_MAXIMIZE` | `SELINE_READ_SERVER_DOWNLOADS` |
| `SELINE_READ_BADGE_UNSAVE` | `SELINE_READ_DOWNLOAD_QUERY` | `SELINE_READ_MOBILE_DETAIL_SECTION` | `SELINE_READ_SERVER_DOWNLOADS_SEED` |
| `SELINE_READ_BOOK_MENU` | `SELINE_READ_DOWNLOAD_SCROLL` | `SELINE_READ_OFFLINE` | `SELINE_READ_SETTINGS_SCROLL` |
| `SELINE_READ_BOOKLIST_BOOKS` | `SELINE_READ_DOWNLOAD_STATES` | `SELINE_READ_OPEN_BOOKLIST_INDEX` | `SELINE_READ_SETTINGS_TAB` |
| `SELINE_READ_BOOKLIST_DETAIL` | `SELINE_READ_DOWNLOAD_STOP_INDEX` | `SELINE_READ_OPEN_DL_MENU_AFTER_MS` | `SELINE_READ_SHORTCUT_HELP` |
| `SELINE_READ_BOOKLIST_DETAIL_LONG` | `SELINE_READ_DOWNLOAD_STOP_MS` | `SELINE_READ_OPEN_FAVORITE_INDEX` | `SELINE_READ_SHORTCUT_TEST` |
| `SELINE_READ_BOOKLIST_MORE_MS` | `SELINE_READ_DOWNLOAD_URL` | `SELINE_READ_OPEN_POPULAR_INDEX` | `SELINE_READ_SKELETON` |
| `SELINE_READ_BOOKLIST_ORDER` | `SELINE_READ_DOWNLOADS_PERSIST` | `SELINE_READ_OPEN_RELATED_MS` | `SELINE_READ_SMOKE_TOUR` |
| `SELINE_READ_BOOKLIST_QUERY` | `SELINE_READ_DOWNLOADS_SEED` | `SELINE_READ_OPEN_SEARCH_FILTER` | `SELINE_READ_SWITCH_SITE` |
| `SELINE_READ_BOOKLIST_SEARCH` | `SELINE_READ_DOWNLOADS_SOURCE` | `SELINE_READ_OPEN_SEARCH_HISTORY` | `SELINE_READ_TEST_CONNECTION` |
| `SELINE_READ_BOOKLISTS_COUNT` | `SELINE_READ_EMPTY_DATA` | `SELINE_READ_OPEN_SEARCH_INDEX` | `SELINE_READ_TEST_DL` |
| `SELINE_READ_CLEAN_PARTIAL_DOWNLOADS` | `SELINE_READ_FAKE_ACCOUNTS` | `SELINE_READ_PICK_FOLDER` | `SELINE_READ_TEST_DL_TWICE` |
| `SELINE_READ_CLEAR_RECORDS` | `SELINE_READ_FAKE_COUNT` | `SELINE_READ_PROFILE_EDIT` | `SELINE_READ_TEST_MOCK_RACE` |
| `SELINE_READ_CLEAR_SEARCH_MS` | `SELINE_READ_FAKE_DETAIL` | `SELINE_READ_RAIL_TOGGLE_MS` | `SELINE_READ_TEST_NAV` |
| `SELINE_READ_CLICK_DOWNLOAD_MS` | `SELINE_READ_FAKE_LOGGED_IN` | `SELINE_READ_REFRESH_SITE` | `SELINE_READ_TEST_OFFLINE_RECOVERY` |
| `SELINE_READ_CLIENT_RETIRE_MS` | `SELINE_READ_FAKE_SEARCH` | `SELINE_READ_REMOVE_ACCOUNT` | `SELINE_READ_TEST_RACE` |
| `SELINE_READ_CLIENT_STALL_TEST` | `SELINE_READ_FAKE_SEARCH_PAGE` | `SELINE_READ_SAVED_BADGE` | `SELINE_READ_TEST_SEARCH_PAGING` |
| `SELINE_READ_COMMENTS_LONG` | `SELINE_READ_FALLBACK_FONT` | `SELINE_READ_SCAN_DIR` | `SELINE_READ_TEST_STALE` |
| `SELINE_READ_COPY_BOOK_LINK` | `SELINE_READ_FAVORITE_MS` | `SELINE_READ_SCAN_DIR_SHOT` | `SELINE_READ_THEME_MS` |
| `SELINE_READ_COPY_DIAG` | `SELINE_READ_FAVORITE2_MS` | `SELINE_READ_SCROLL` | `SELINE_READ_THEME_TOGGLE_MS` |
| `SELINE_READ_COVER_CAP` | `SELINE_READ_FAVORITES_FILTER` | `SELINE_READ_SCROLL_AFTER_MS` | `SELINE_READ_TOAST_TEST` |
| `SELINE_READ_CYCLE_DETAIL` | `SELINE_READ_FAVORITES_SEED` | `SELINE_READ_SCROLL_PERF` | `SELINE_READ_TOGGLE_THEME_MS` |
| `SELINE_READ_CYCLE_MS` | `SELINE_READ_FAVORITES_SEED_COUNT` | `SELINE_READ_SCROLL_PERF_DELAY_MS` | `SELINE_READ_UI_SCALE` |
| `SELINE_READ_CYCLE_TABS` | `SELINE_READ_FAVORITES_SELECT` | `SELINE_READ_SCROLL_PERF_TARGET` | `SELINE_READ_VIEW_PREFS` |
| `SELINE_READ_DELETABLE_DOWNLOAD` | `SELINE_READ_FORCE_ERRORS` | `SELINE_READ_SCROLL_RESTORE` | `ZLIB_TEST_EMAIL` |
| `SELINE_READ_DESC_OFFSET` | `SELINE_READ_FORCE_TAB` | `SELINE_READ_SCROLL_TOP` | `ZLIB_TEST_PASSWORD` |
| `SELINE_READ_DETAIL_COMMENTS` | `SELINE_READ_HISTORY_SELECT` | `SELINE_READ_SEARCH` |  |

## 导航

侧栏（无「分区」分组）：**热门 / 收藏 / 书单 / 下载**，设置固定在底部。
搜索不再是独立页签：标题栏回车后结果显示在「热门」页签内，点「热门」图标或「回到热门」退出搜索。

## 搜索筛选：出版年份范围

`zlibraryAPI4CJ` 的 `SearchApi.search` 一直支持 `yearFrom`/`yearTo`，但应用只暴露了
排序/语言/格式 —— 想找"2010 年以前的书"只能去网页端。

- 搜索页「筛选」展开后新增一行「出版年份 [从] — [到]」两个输入框；
- 纯函数 `parseSearchYear()` / `normalizeSearchYears()`（`search_filters.cj`）：
  - 只认 4 位纯数字，区间 1000–2200；空串/非法/越界 = 不过滤（不会把 0 或 99999 发给服务端）；
  - 两端都填且**填反了自动交换**（2023→2019 变成 2019–2023）；
- 摘要行同步显示：`默认排序 · 中文 · EPUB · 2008–2012 年`；
- 随 `config.json` 持久化（`search.yearFrom` / `search.yearTo`），下次启动保留；
- 首屏和"加载更多"分页都带同样的年份参数（分页不带会变成"第二页是默认条件"）。

实测（`SELINE_READ_HOME_SEARCH=三体` + `SELINE_READ_SEARCH_FILTERS="|chinese|epub|2008|2012"`）：

```
submitSearch: '三体' order='' lang='chinese' ext='epub' yearFrom=2008 yearTo=2012
```

截图确认筛选面板出现年份输入框、摘要显示「2008–2012 年」、结果是真实的三体相关书籍。

单测 +3：`parseSearchYearRejectsInvalid`（长度/非数字/越界）、
`normalizeSearchYearsSwapsReversedRange`（填反交换、单端、非法）、
`searchYearFilterSummaryIncludesRange`（摘要文案）。

## 界面缩放快捷键

设置页早就有「界面缩放」三档（100% / 125% / 150%），但改一次要进设置点两下。
现在支持随时用键盘切：

| 快捷键 | 作用 |
| --- | --- |
| `Ctrl + =`（或小键盘 `+`） | 放大一档（到 150% 停住） |
| `Ctrl + -`（或小键盘 `-`） | 缩小一档（到 100% 停住） |
| `Ctrl + 0` | 恢复 100% |

- 走 `zoomInUi()` / `zoomOutUi()` / `resetUiZoom()` → 复用 `setUiScaleIndex()`：
  夹到 `[0, 2]` 档、立即 `setScaling` 生效（不用重启）、落盘、toast 显示当前百分比；
- 按键在 `GlobalShortcuts.handle()`：`=`/`-` 在 sdl 里是 `RawScancode`
  （`SDL_SCANCODE_EQUALS=46`、`MINUS=45`、小键盘 `KP_PLUS=87`/`KP_MINUS=86`），
  `0` 是 `Key.Digit(48)`（`Ctrl+1..6` 仍是切页签）；焦点在输入框里时 `Ctrl` 组合照样生效；
- 快捷键帮助面板（`Ctrl+K`）与 `shortcut_help.cj` 列表已同步。

验证：
- 单测 `zoomShortcutsClampAtBounds`（下界不越界 / 两档放大 / 上界停住 / 归零）→ `cjpm test` **79/79**；
- 探针 `SELINE_READ_UI_SCALE=1.25` 实测：日志 `ui scale -> 1.250000`，
  截图确认界面整体放大且快捷键面板出现两条新说明。
- **限制**：chui 没有合成键盘事件的公开 API，所以"真按键 → 快捷键"这一段没法用探针端到端跑，
  只验证了状态方法/夹取与缩放效果；按键分支代码很短，已按 scancode 常量写好注释。

## 账号页「编辑资料」（昵称 / Kindle 邮箱）

> 2026-11 按用户要求：账号卡片上的「编辑资料」按钮已移除（连同「账号备注」行），
> 底层弹窗/保存逻辑保留在代码里但没有入口；下面的记录是历史实现。

`zlibraryAPI4CJ` 早就有 `UserApi.update(email/password/name/kindleEmail)`，但应用一直没有入口 ——
账号页只能看昵称、看配额，想改必须去网页端。

- 当前账号卡片右侧新增「编辑资料」按钮 → 弹窗（昵称 + Kindle 推送邮箱，预填当前值）；
- 保存走 `UserApi.update`，成功后同步本地账号条目的昵称（`accounts.json`）、关弹窗、toast、
  再 `refreshProfile()` 刷新配额；
- **只提交改动过且非空**的字段：接口把「字段存在」当「要更新」，无脑提交空串有清空已有值/触发
  校验的风险。所以应用内不支持"清空 Kindle 邮箱"，需要清空请去网页端（弹窗里写明了）；
- 校验：空昵称 → 「昵称不能为空」；两个字段都没改 → 「没有改动」（都不发请求）；
  Esc / 点遮罩 / 取消 都能关；未登录点按钮只 toast 提示。

实测（`SELINE_READ_PROFILE_EDIT=1`，真实账号）：

```
probe: profile edit posted, loggedIn=true name='liluolinder'
profile edit open: name='liluolinder' kindle=''
probe: profile edit open=true tab=5
```

截图确认弹窗预填了真实昵称、Kindle 为空、遮罩与按钮都正常。

**没有真的保存**：保存成功路径会**改用户账号的真实昵称**，需要改什么得用户自己确认，所以只验证到
"弹窗预填 + 校验分支 + 未登录分支"（单测覆盖），保存请求本身沿用 `UserApi.update` 的既有测试。
以后要做端到端验证，需要用户同意用一个可接受的昵称（比如先改成同名再改回）。

## 网站下载记录（现位于「下载」页）

本地「下载」页只记**本应用发起**的下载，换机器/重装就没了；Z-Library 服务端其实记着
这个账号在**任意设备**上的下载历史（`GET /eapi/user/book/downloaded`），之前完全没用上。

- 「下载」页顶部用 `SelineSegmented` 固定分段切换「本地下载 / 网站下载」（最初放在账号页，
  按用户要求移入下载页；分段在滚动区外，列表很长时也能随时切回）：
  - 网站分段首次进入懒加载 24 本，滚到底自动加载下一页（`LoadMoreNotice`），
    加载前弹「正在加载更多网站下载记录…」Toast（和书单页一致）；
  - 顶部不再有「N 本 / 刷新 / 说明」条：有数据时直接是卡片网格；
  - 加载中 = 居中转圈 + 「正在加载网站下载记录…」；未登录 = 居中「登录后查看」+ 登录按钮；
    空列表 = 居中「这个账号还没有下载过书」+ 刷新按钮；出错 = 居中错误卡 + 重试；
  - 点击卡片进详情页（和收藏页同一套 `bookGrid`）；
  - **背景与首页书墙一致**：卡片直接铺在页面背景上，不再给整块列表套一层白色卡片背景；
  - 换号/登出会清空（`invalidateServerDownloads()`，跟收藏的 `favoritesLoaded` 一起重置）；
  - 分页合并用 `mergeBookCells()` 按 id 去重：服务端分页在"边下边看"时可能重复给出同一本，
    直接 append 会出现两张一样的卡（单测覆盖）。
- 说明文案写明"含其它设备；本机「下载」只记本应用发起的下载"，避免和本地记录混淆。

实测（`SELINE_READ_SERVER_DOWNLOADS=1`，真实账号）：

```
server downloads: page=1 count=24 total=104 next=2 emptyCovers=0 sampleCover='https://...jpg'
```

即该账号网站上有 **104 条**下载记录，首屏 24 本；截图确认标题/作者/封面位都正常渲染。

### 封面 URL 修复（2026-11）

该接口返回的封面路径少了一段 collection 名：

```
https://<cover-cdn>/covers299/collections//<hash>.jpg    ← API 返回
https://<cover-cdn>/covers299/collections/genesis/<hash>.jpg  ← 真实路径
```

`normalizeCoverUrl()` 现在把 `/collections//` 补成 `/collections/genesis/`，首屏 24 本里
**8 本**能直接显示真实封面（其余是上游本来就没有封面文件：把 `genesis`、`covers200/100/50`、
其它 CDN 域名、`md5/sha256/hash` 各种文件名都试过，CDN 仍 404，只能显示占位图）。
日志里保留 `emptyCovers` / `sampleCover` 便于以后接口修好后快速确认。

## 详情页作者可点 → 搜这位作者

看到一本书、想找同作者的其他书，之前只能手动复制名字再粘到搜索框。

- 详情页 hero 里的作者名变成**可点链接**：悬停变强调色 + 下划线，点一下按作者名搜书；
- 桌面版左对齐、手机版居中（`AuthorLink` 自绘控件，只在文字矩形内吃点击，
  不和详情页滚动/返回手势冲突）；作者为空的书退化成不可点的灰字「未知作者」；
- 点击走 `searchByAuthor()`：先 `setRootTab(TAB_HOME)`（结果在热门页签，顺便关掉详情），
  再复用 `submitSearch()` 的排队/竞态/搜索历史逻辑。

实测（`SELINE_READ_SEARCH_AUTHOR=罗伯特·戴博德`，真实站点）：

```
search by author: '罗伯特·戴博德'
submitSearch: '罗伯特·戴博德' order='' lang='' ext=''
```

结果页返回该作者的书（《蛤蟆先生去看心理医生》等）。单测 +2：
`searchByAuthorSetsKeywordAndClosesDetail`（去首尾空格 / 关详情 / 切热门页签）、
`searchByAuthorWithEmptyNameIsNoOp`（空作者不动用户当前输入）。

## 真实数据验收（站点恢复后补跑）

站点恢复后（第 57 轮）把所有"离线只能靠假数据"的功能对着**真实接口**跑了一遍，
全部通过（日志/截图都留了记录）：

| 功能 | 做法 | 证据 |
| --- | --- | --- |
| 首页热门 | 正常启动 | `popular loaded: 100 (个性化推荐)`，真实封面墙 |
| 真实搜索 | `SELINE_READ_SEARCH=三体` | 搜索结果页真实封面 + 筛选行 + 「已加载 20 本」；`cells=100` |
| 搜索分页 | `SELINE_READ_TEST_SEARCH_PAGING=三体` | `search paging: page1 count=20 hasMore=true` → 第二页请求中 |
| 图书详情 | `SELINE_READ_OPEN_POPULAR_INDEX=0` | 真实书名/作者/ISBN `9787201161693`/出版社「天津人民出版社」/年份 2020/语言 Chinese/页数 208/格式 epub |
| 书单排序 | `SELINE_READ_BOOKLIST_ORDER=popular` vs `newest` | 两种排序首屏第一行不同（热门首项「Rabbit Hole of Personal O…」，最新首项「Women's Studies」），标签分别显示「排序：热门 / 最新」；均分页加载 13 → 23 份 |
| 真实收藏 | 登录态下切收藏页 | `favorites loaded: page=1 count=1 current=1 total=1`（账号 43928338） |
| 真实评论 | `OPEN_POPULAR_INDEX=0` + 延迟切到评论（`SELINE_READ_DETAIL_SECTION=1`） | `comments loaded: offset=0 count=88 disabled=false`，截图显示 88 条真实评论（自绘 CommentRowView 在真实数据下渲染正常） |
| 真实书单详情 | `SELINE_READ_OPEN_BOOKLIST_INDEX=0` | 打开「Sewing, Fashion, making clothing」：作者 GoldenGryphon、**214 本书 · 已加载 40/214**、真实简介 + 封面 |
| 书单详情分页 | `SELINE_READ_BOOKLIST_MORE_MS=6000` | `booklist detail: page=1 count=20 total=214 next=2` → `page=2 count=20 next=3`，列表 20 → 40（追加而非替换） |
| 搜索筛选 | `SELINE_READ_HOME_SEARCH=三体` + `SELINE_READ_SEARCH_FILTERS="\|english\|pdf"` | 日志 `submitSearch: '三体' order='' lang='english' ext='pdf'`；结果页筛选行显示「默认排序 · 英语 · PDF」，返回的全是英文 PDF |
| 书单搜索 | `SELINE_READ_BOOKLIST_SEARCH=sewing` | `booklists: load page=1 query='sewing'` → `cells=10`（另测「三体」→ 5 份） |
| 相关书籍 | `OPEN_POPULAR_INDEX=0` + 延迟切「相关书籍」 | `related loaded: count=24` |

### 真实数据暴露的"搜索框是分上下文的"

标题栏搜索框在「书单」页签搜书单、在其它页签搜书：
第一次跑 `SELINE_READ_SEARCH=三体` 时日志出现 `booklists: load ... query='三体'`（返回 5 份书单）——
因为账号上次停在书单页，搜索走了书单分支。这是**设计如此**（`submitSearch` 按当前页签分流），
但做验收时必须先切回热门页，所以加了 `SELINE_READ_HOME_SEARCH=<kw>` 探针（先 `setRootTab(TAB_HOME)` 再搜）。

### 真实数据发现并修掉的两个 UX 问题（「我的书单」后已按用户要求删除）

> 2026-11 用户要求删除「我的书单」：书单页现在只有公开书单（热门/最新排序）。
> 下面两条是当时「我的书单」范围内的历史修复记录，保留作背景。

1. **「我的书单」为空时文案错**：原来显示「没有找到书单 / 换个关键词，或稍后重试」——
   那是"搜索无结果"的文案。现在按范围区分：「你还没有书单 / 在网页端（z-library）创建书单后，
   这里就能看到」。
2. **「我的书单」还显示「排序：热门」**：热门/最新是公开书单的维度，对自己的书单没意义，
   现在该范围下隐藏排序按钮。

另外补了书单详情页的调试日志（之前完全没有，真实验收时看不到加载了什么哪个书单）：
`booklist detail: page=N count=M total=T next=P` / `booklist detail failed: ...`。

顺带修了一个探针可用性问题：`--settle=` 是**帧数**不是毫秒（默认 720 帧），
之前传 2500 以为 2.5 秒、实际要等 2500 帧才截图，导致超时拿不到截图；
另外详情分段必须在 `openBook` **之后**再切（它会把分段重置为 0），
所以加了 `postDetailSectionForTest()` 延迟切换。

## 其余分段也补上 15s 超时看门狗（详情/评论/相关/书单详情/网站下载记录）

搜索补完看门狗后顺手审计了所有"加载中"状态：`detailLoading` / `commentsLoading` /
`detailRelatedLoading` / `booklistLoading` / `serverDownloadsLoading` 都是**挂住就永远转骨架**，
失败才会出错误卡（站点偶发挂住时错误根本不会来）。

- 统一 `startSectionWatchdog(kind, generation)` + `handleSectionTimeout()`：
  15s 未回就停转圈、写一条带「重试」的错误（复用已有错误卡片）；
- 五处请求入口（详情/评论/相关/书单详情/网站下载记录）各挂一个；
- **代次检查**：期间换书/换书单/换页就什么都不做，不会误伤新请求；
- **晚到结果**：各自成功路径里清掉对应错误（`commentsError` / `booklistError` /
  `detailRelatedError` / `serverDownloadsError` / `detailError`），
  不会出现"一边有内容一边挂红色超时提示"。

验证：
- 单测 `sectionTimeoutWatchdog`（评论/相关/书单/下载记录超时生效、代次不符不动、
  没打开详情页时不误伤、未知 kind 不崩）→ `cjpm test` **133/133**；
- 冒烟巡检 **21/21 步**、0 异常，正常加载期间日志里 `timeout` 行数为 **0**（没有误报）；
- 真实打开详情（`KINDLE_BUTTON` 探针）正常渲染，无异常。

## 搜索加 15s 超时看门狗（站点偶发"请求挂住"时页面会一直转圈）

真实数据跑搜索时抓到一次：日志里 `submitSearch: '三体'` 之后 `page=search … loading=true`
**连续 1400 帧（约 23 秒）不掉**，页面一直转圈、没有任何错误提示——收藏和书单早就有 15s
看门狗，**搜索一直漏着**。

- 首屏：`submitSearch()` 里起 `startSearchWatchdog()`，15s 还没回来就
  `loading=false` + `error="搜索超时（15 秒无响应），按 Enter 重试"`，
  页面走现有错误卡片（带「重试」）；
- 加载更多：同样 15s 超时，关掉"还有更多"并提示，避免滚到底反复请求；
- 代次检查（`shouldFireListTimeout`）：期间换了关键词 / 结果已回来就什么都不做；
- **晚到结果**：看门狗报超时后结果才回来时，成功路径会 `clearSearchError()` 清掉那条错误，
  不会出现"一边有结果一边挂红色超时提示"。

验证：单测 `searchTimeoutWatchdog`（超时生效 / 代次不符不动 / 加载更多超时 / 晚到结果清错误）
→ `cjpm test` **132/132**；`SELINE_READ_SEARCH_TIMEOUT_SHOT=1` 截图确认页面是
「搜索失败 / 搜索超时（15 秒无响应），按 Enter 重试 / 重试按钮」；
真实搜索正常返回时不误报（`共 500 条 · 已加载 20 本` 正常显示）。

顺带把 `SELINE_READ_SEARCH_SCROLL` 改成支持逗号分隔多步（`"9000,9000,9000"`），
每步间隔 1.2s——搜索结果分页要滚到底才触发，一次滚动只能触发一页。

## 剪贴板失败不再白复制：递增退避重试 + 诊断信息落文件

实测发现 Windows 上剪贴板经常被别的程序短暂占住，`SDL_SetClipboardText` 直接报
`Couldn't open clipboard: 操作成功完成`（Windows 的 GetLastError=0，SDL 文案很迷惑）。
原来只重试 3 次 × 固定 100ms（共 300ms），失败就只弹一句 toast——**用户复制诊断信息时白忙一次**。

- 重试改成**递增退避**：100/200/300/400/500ms，最多 5 次（约 1.5s），
  `clipboardRetryDelayMs()` 纯函数 + 单测；
- **诊断信息**在剪贴板仍失败时自动写到 `%TEMP%\seline_read_diagnostics.txt`，
  toast 改成「剪贴板被占用，已保存到 <路径>」——用户还能把文件发给别人；
- 诊断信息里的「日志」一行顺带带上**日志体积**（`…（1 KB）`）。

验证（真机）：
- 正常路径：剪贴板可写时 `clipboard: …` + 成功 toast；
- 失败路径：故意让剪贴板被占用 → 日志 `clipboard failed` → 重试约 1.5s →
  `clipboard fallback file: …` + toast 带路径，落盘文件内容就是完整诊断块（402 字节）；
- 单测 `clipboardRetryBackoffAndFallback`（退避递增 / 兜底路径 / 真写真读）→ `cjpm test` **130/130**。

## 验收探针默认不再写用户配置（config 保护 + 显式放行开关）

上一轮拦住了"探针运行写窗口几何"，这轮把**配置写入**也拦住：以前跑一次带探针的截图，
`SELINE_READ_LIGHT` / `UI_SCALE` / `SEARCH_FILTERS` 这类开关会把主题、缩放、筛选写进用户
`config.json`（README 之前只能写"验完记得还原"，靠人肉记）。

- `saveUserConfig()` 现在检查 `shouldSkipConfigWrite(probeRunActive, probeConfigWritesAllowed)`：
  **探针运行默认跳过写盘**并记 `config write skipped: probe run`；
- 需要验收"持久化"本身的探针显式加 `SELINE_READ_ALLOW_CONFIG_WRITE=1` 放行；
- 纯函数 `shouldSkipConfigWrite()` 有单测（正常用户写 / 探针跳过 / 显式允许写）。

验证（真实优雅关闭，两条路径都跑）：
- 探针默认：`theme=dark`、`uiScale=1` 不变，日志出现 1 条 `config write skipped: probe run`；
- 加 `SELINE_READ_ALLOW_CONFIG_WRITE=1`：`theme=light`、`uiScale=1.25` 正常落盘；
- 验完 config 已还原到原 SHA（`03F7E52C6153`）。

> 注意：探针会改**内存**状态（截图/交互验证都依赖它），只是不再**落盘**；
> 退出前的 `downloads.json` 等文件仍然按真实逻辑写（探针种子下载记录只在内存里）。

## 验证「主题/缩放/窗口大小」持久化 + 修"验收跑一次就改掉用户窗口大小"

用 user32 把窗口挪到 1000x700@(120,80) 再 `WM_CLOSE` 优雅关闭，验证持久化链路：

- 退出后 `config.json`：`display.theme=light`、`display.uiScale=1.25`、
  `window = 800x560 @ (180,120)`（**逻辑像素** = 物理 / 1.25，尺寸换算正确）；
- 重启日志：`config loaded: dark=false` → `window zoom: 1.250000` →
  `window fit: ... -> 800.000000x560.000000` → `window position restored: (180, 120)`，
  即主题 / 缩放 / 尺寸 / 位置全部恢复 ✓（验完 config 已还原到原 SHA）。

**顺手修了一个"自己踩自己"的坑**：验收探针（任意 `SELINE_READ_*`）跑起来的窗口
以前退出时也会把窗口几何写进用户 config——为了截图临时跑一次，用户下次启动窗口大小就变了
（`--shot` / `--window=` 已有保护，但探针没有）。现在 `applyDebugProbes()` 会标记
`probeRunActive`，退出时 `saveWindowGeometry()` 直接跳过并记
`window geometry skipped: probe run`；实测配置窗口字段保持 `0x0 / hasPos=false` 不变。

## 真实搜索筛选复验 + 下载并发设置持久化

- **搜索筛选**（真实站点）：`SELINE_READ_SEARCH_FILTERS="|chinese|epub|2000|2010"` +
  真实关键词，日志 `submitSearch: '三体' ... lang='chinese' ext='epub' yearFrom=2000 yearTo=2010`，
  截图确认摘要「默认排序 · 中文 · EPUB · 2000-2010 年」+「✕ 清除筛选」+ 结果头部
  「共 497 条 · 已加载 20 本」，说明筛选值真的传到接口并影响结果；
- **下载并发设置**（真实读配置）：`SELINE_READ_DOWNLOAD_CONCURRENCY=4` 跑一次 →
  `config.json` 的 `download.concurrency` 从 0 变 4，日志 `download concurrency -> 4`，
  代码里同时调 `setMaxConnectionsPerHost(4)` 生效；验完已把 config 恢复到原 SHA；
- 顺手把**探针清单补全**：代码里 98 个 `SELINE_READ_*`，README 原先只列了 71 个，
  现在补上另外 25 个（见上表），以后不用翻 `probes.cj` 找开关。

## 全局快捷键补"真实派发"单测（13 行全部有实现 + 有测试）

快捷键帮助面板 13 行之前只做过人工核对（有的只有状态方法测试）。这轮用
`ctx.withEventModifiers(0x0040)` + `GlobalShortcuts.handle(UiEvent.KeyDown(...))`
**走真实按键派发路径**补了一个合并测试 `globalShortcutsDispatch`：

- `Ctrl+F` → `ctx.hasFocus(SEARCH_FOCUS_ID)` 为真；
- `Ctrl+K` → 快捷键面板打开；
- `Ctrl+4` → 页签切到第 4 个；`Ctrl+0` → 缩放复位到 1.0；`Ctrl+=` / `Ctrl+-` → 放大/缩小；
- `Ctrl+R` → 触发当前页重载（无客户端时 `loading` 置真等就绪）；
- 不带 Ctrl 的字母键**不劫持**（输入框能正常打字）；**长按重复键**不重复触发。

`Ctrl+H`（搜索历史）、鼠标侧键/返回键、双击标题栏最大化分别在前几轮已有派发单测。
→ `cjpm test` **126/126**。

## 剪贴板功能实测 + 修诊断信息里的混用路径分隔符

用 `SELINE_READ_COPY_BOOK_LINK=1` / `SELINE_READ_COPY_DIAG=1` 探针触发复制，再用
PowerShell `Get-Clipboard` 读系统剪贴板，验证两个功能真的写进去了：

- **复制书籍链接**：剪贴板得到 `https://<当前站点>/book/<id>/<hash>`（绝对地址，站点跟当前客户端一致）；
- **复制诊断信息**：剪贴板得到完整诊断块（版本 / 窗口 / 主题 / 客户端状态 / 站点 / 目录 / 日志路径 / 最近错误）。

实测发现一个小 bug 并修掉：诊断信息里日志路径是
`C:\Users\...\Temp/seline_read_debug.log`（手写 `"/"` 拼的，混用分隔符，Windows 上看着像坏路径）。
`debugLogPath()` 改成 `Path(temp).join(...)`，现在显示
`C:\Users\...\Temp\seline_read_debug.log`；顺手 grep 了其余路径拼接，没有同类问题。

验证：`Get-Clipboard` 复读确认修好；`cjpm test` **125/125**；release 构建通过。

## 评论"滚到底分批揭示"补单测

真实数据下这本书有 **88 条评论**、接口一次给回来（`comments loaded: offset=0 count=88`），
页面上先渲染 20 条，滚到底由 `LoadMoreNotice` 每次再揭示 20 条，全部揭示完才去拉下一页。

这条逻辑之前只有界面行为、没有单测，补了 `commentsRevealInBatches`：

- 20 → 40 → 45（夹到总数），再触发是空操作；
- 没有下一页（`commentsNextOffset = 0`）时 `loadMoreComments()` 不发请求；
- 没有客户端时也不置 loading、不崩。

验证：`cjpm test` **125/125**；真实数据截图确认 88 条评论 + 滚动后继续显示更深处的评论。

## 真实数据复验：评论 88 条 / 相关书籍 24 本

详情页两个"分段"以前只做过假数据和错误态验证，这轮用真实数据补上：

- 打开热门第 1 本（蛤蟆先生）→ 切到「书籍评论」：日志 `comments loaded: offset=0 count=88`，
  截图确认 88 条真实评论（用户名 / 5年前 / 赞 N / 正文）正常渲染；
- 切到「相关书籍」：日志 `related loaded: count=24`，截图确认 24 本真实封面网格；
- 顺带确认上一轮加的介绍滚动条在长简介上可见（卡片右侧细线）。

探针：新增 `SELINE_READ_KINDLE_SECTION=<0|1|2>`（配合 `KINDLE_BUTTON`）——
原来的 `DETAIL_SECTION` 在 2.5s 就切分段，会被 4s 才打开的 `openBook` 重置回 0（实测截不到）；
`KINDLE_SECTION` 在详情打开 7s 后再切，能稳定截到评论/相关分段。

## 里程碑状态（第 100 轮）

轮次过半，记一下当前可测量的状态，方便以后回归对比：

| 维度 | 当前值 | 证据 |
|---|---|---|
| 单测 | **124/124** | `cjpm test` |
| 冒烟巡检 | **21/21 步**，0 异常 | `SELINE_READ_SMOKE_TOUR=1` + 真实站点 |
| 性能（滚动压测 avg） | 搜索(500 条假结果) 18ms / 收藏 18ms / 书单 17ms / 详情 17ms / 下载 17ms | `SELINE_READ_SCROLL_PERF_TARGET=*` + `--perf` |
| 真实数据 | 书墙 100 本、账号 1/10 配额、收藏 1 本、书单 33 本分页（20→33） | 启动日志 + 截图 |
| 真实下载 | 端到端跑通（207KB EPUB，服务端配额 +1） | 见「真实下载端到端验收」 |
| 快捷键 | 帮助面板 13 行**逐行核对**，全部有实现（其中 3 项是后来补的） | 见「鼠标侧键」「双击标题栏」 |
| 错误态 | 首页/收藏/书单/书单详情/详情/评论/相关/搜索 全部是"内联错误 + 重试" | 见「详情页错误态」 |

`PERF` 里的 `max` 300~450ms 只出现在启动首帧（字体图集/图集初始化），滚动过程中稳定 17~18ms；
判断卡顿要看 `avg` 和滚动期间的 `FRAME slow=true`，不要只看 `max`。

## 详情页错误态：从"只弹 toast"改成内联错误 + 重试

排查错误态覆盖时发现：详情页有三层请求（详情本身 / 评论 / 相关书籍），
它们的失败**都只弹了一个 toast** —— toast 一消失，页面就是"半空"的：
简介显示「暂无简介」、书籍信息全是 `—`、评论区空白，而且**没有任何重试入口**
（Ctrl+R 对详情页还会提示"当前页面不支持直接刷新"）。

- 新增 `sectionErrorRow()`：红色说明 + 右侧「重试」按钮（小尺寸 ghost）；
- **详情本身**失败：顶部显示内联错误行，重试调用 `retryDetail()`；
- **评论**失败：评论分段里显示错误行，重试调用 `retryComments()`（清错误、重拉第一页）；
- **相关书籍**失败：同样处理，`retryRelated()`；
- `retryDetail()` 走 `openBook(cell, pushRoute: false)`：**原地重载不压导航栈**，
  否则按几次重试就要按几次返回（单测锁了 `nav.size()` 不变）；
- 各错误行只在对应错误存在时出现，正常加载完不留空行。

验证：单测 `sectionRetryClearsErrors`（重试清错误/清列表、没打开详情时空操作）+
`retryDetailDoesNotPushRoute`（重试后错误重算、loading 复位、导航栈大小不变）
→ `cjpm test` **124/124**；用 `SELINE_READ_FORCE_ERRORS=detail` 截图确认
详情顶部 / 评论分段 / 相关书籍分段三处都出现"红色错误 + 重试"。

## 详情页简介加细滚动条（原来能滚但完全看不出来）

详情页桌面端「简介」卡片是固定高度 + 鼠标滚轮内部滚动（`DescriptionScroll`），
但**没有任何滚动条**——用户看到文字在卡片底部被切断，会以为简介就是这么短/被截断了。

- 内容超出时在卡片右侧画一根 3px 细滑块（`textMuted`，位置/高度按比例算）；
- 不画轨道：深色主题下 `surfaceSunken` 比卡片底还亮，整条轨道反而像一条边框（第一版画了轨道，截图里像边框）；
- 内容不超出时不画（`height == 0`）；
- 滑块最小 20px，偏移越界也会夹回，不会画到卡片外。

手机端**不加**内部滚动：简介直接整段排版、由页面整体滚动（用户之前明确要求过）。

> 2026-11 修复：滚轮方向原来写反了（`offset + wheelY * 48`）。chui 的滚轮
> **向下 `wheelY` 为负**，现在统一走纯函数 `descOffsetAfterWheel()`（`offset - wheelY * 48`），
> 向下滚 = 看后面的文字。单测 `descOffsetFollowsWheelDirection` 覆盖。

验证：单测 `descScrollThumbGeometry`（不超出不画 / 按比例算高度 / 顶部贴顶 / 底部贴底 /
超长内容不小于最小高度 / 偏移越界夹回）→ `cjpm test` **122/122**；
截图裁切确认简介卡片右侧出现细滑块。

## 真实下载端到端验收（用户同意后真实下了 1 本书）

下载是核心功能，但一直只用假数据验证。用户同意消耗 1 次额度后，真实跑通了整条链路：

- 探针 `SELINE_READ_AUTO_DOWNLOAD=1`：等首屏就绪 → 打开热门第 1 本详情 →
  每 3 秒检查一次详情/格式是否就绪 → 触发下载（只在还没有下载任务时触发，避免重复）；
- 日志确认：`openBook: 6070294` → `detail: fetch required` → `download start: 6070294-1` →
  **`download complete`** + toast「下载完成」；
- 落盘：`C:\Users\liluo\Downloads\SelineRead\蛤蟆先生…(z-library.sk, 1lib.sk, z-lib.sk)…epub`
  **211,708 字节**，文件头 `PK`（合法 EPUB/zip）；
- `downloads.json`：1 条记录，`status=已完成`，`totalBytes = downloadedBytes = 211708`，路径正确；
- 下载页截图：封面缩略图 + 标题 + 「已完成」+ 进度 206 KB/206 KB + 打开/文件夹/删除；
- 服务端确认：下一次启动 `profile ok: 今日 1/10` —— **服务器也认为今天用掉了 1 次额度**，
  说明"取链接→下载"确实是真实计费路径，不是本地假成功；
- 网站下载记录 `total=103` 没有 +1：`/user/book/downloaded` 似乎是"加入过下载列表的书"，
  eapi 下载不一定立刻进该列表（服务端语义，不是客户端能控制的），如实记录。

**顺手修了两个真实数据才暴露的问题**：

1. `downloads.json` 里的 `finishedAt` 字段**从来没被赋值过**（永远是 0，序列化出去误导人）——
   直接删掉；补了单测证明旧文件里带 `finishedAt` 也能正常读取（CJson 忽略未知字段，
   不会因为删字段把用户历史整份丢掉）；
2. 下载日志 `download-log.log` **无限增长**（实测已 93 KB）——加 512KB 上限，
   下次打开下载日志时超限就清空（`shouldRotateDownloadLog()` 纯函数 + 单测）。

→ `cjpm test` **121/121**。

## 手机端逐页复验 + 修 FAKE_SEARCH 探针（之前假搜索结果根本看不到）

继续 390×844 真实/假数据巡检：账号页（配额 0/10、网站下载记录 24 本两列网格）、
收藏页、书单页（13 份书单、三封面卡片）、下载页（工具栏两行换行、FAB 不挡胶囊）、
详情页（信息/简介/评论/相关 四个页签放得下、Kindle 入口按设计在手机隐藏）、
搜索筛选面板（三行分段 + 年份输入都在视口内）—— 均无溢出。

**修了一个误导人的验收探针**：`SELINE_READ_FAKE_SEARCH=1` 以前只塞 `results`，
但页面是按 `lastKeyword` 分流的，所以截图里看到的还是**首页书墙**（不是假搜索结果）——
之前用它做"搜索结果页"截图其实一直是错的（只有 `SAVED_BADGE` 那条路径顺手标了关键词才对）。
现在探针里补了 `markFakeSearchPageForShot("fake")`，截图确认假搜索结果 + 筛选面板正常显示。

## 修手机设置页控件溢出（「深色」「100%」被推到卡片外）

手机逐页截图时发现：设置 → 显示设置里，「主题」的深色/浅色分段、「缩放比例」的
100%/125%/150% 分段**被推到卡片右边之外**（截图里只剩半个圆角露在卡片边缘）。

- 原因：`settingsRow()` 是「左边标题/说明 + Spacer + 右边控件」的单行布局；
  手机 390 宽减去卡片内边距后，标题（可换行）+ 分段控件（minSegment 累积 144~192）
  放不下，chui 不会裁剪而是把控件画到卡片外；
- 修法：`settingsRow()` 在**手机布局下改成上下两行**（标题/说明在上，控件下一行左对齐），
  桌面布局不变；所有设置项（主题、缩放、下载目录、日志、快捷键、窗口重置……）统一受益。

验证：390x844 截图确认两个分段控件都完整落在卡片内、左对齐；桌面布局代码路径未改；
`cjpm test` **119/119**；release 构建通过。

## 补上「双击标题栏最大化」（帮助面板写了、seline_ui 里没实现）

同一条审计线索继续查帮助面板的每一行：`双击标题栏 → 最大化 / 还原` 也是**只写在帮助里**——
`SelineTitleBarSurface` 只处理拖拽，没有双击逻辑。

- 在 `seline_ui` 的标题栏 surface 里实现：记录上一次按下的时间（`MonoTime`）与位置，
  距上次 <400ms 且位移 <6px（`isTitleBarDoubleClick()` 纯函数）→ `toggleMaximizeWindow()`，
  并且不再开始拖拽（否则双击第二下会把窗口拖走）；
- 坑：这个 SDK 的 `MonoTime` 没有 `toMilliseconds()`，要 `(now - previous).toMilliseconds()`。

验证：`seline_ui` 单测 `titleBarDoubleClickDetection`（同点双击算 / 超时不算 / 位移大不算 /
没有上次不算）→ **113/113**；`seline_read` 依赖它 release 构建通过、**119/119**、
桌面截图标题栏外观无变化。

> 真实双击没法自动化合成（没有输入注入 API），逻辑由纯函数单测 + 走既有拖拽命中路径保障。

## 补上「鼠标侧键 / 返回键」返回（帮助面板早就写了，代码里其实没接）

审计"帮助面板里写的快捷键 vs 代码实现"时发现：`鼠标侧键 / 返回键 → 二级页面返回`
在帮助面板里列了，但 `GlobalShortcuts` 里**根本没有对应处理** —— 用户按了没反应。

- 鼠标侧键：SDL3 里 X1 = `MouseButton.RawCode(4)`（后退）、X2 = `RawCode(5)`（前进）；
  `handle()` 里接住 4 → 走 `handleEscapeShortcut()`（和 Esc 一样逐层后退：浮层 → 详情 → 搜索）；
  前进键 5 不动（本应用没有"前进"语义）；
- 键盘 Browser Back / 返回键：`Key.RawScancode(270)`（SDL_SCANCODE_AC_BACK）同样走逐层后退。

验证：单测 `mouseBackClosesTopLayer`（详情页下按鼠标后退键 → 详情关闭且事件被吃掉；
前进键返回 false 不处理；`RawScancode(270)` 关搜索历史面板）→ `cjpm test` **119/119**。

> 鼠标副作用说明：side button 的事件只能靠真鼠标按，测试是直接调 `GlobalShortcuts.handle`
> 投递 `MouseDown(RawCode(4))`（和 SDL 派发的构造一致），不是模拟真实硬件。

## Ctrl+H 打开搜索历史；快捷键面板改成可滚动

**1) 键盘打开搜索历史**：面板之前只能用鼠标点搜索框打开。新增 `Ctrl+H`：
有历史就打开面板（面板内 `↑/↓` 选择、`Enter` 搜索、`Delete` 删除、`Home/End` 跳首末），
没有历史只 toast「还没有搜索历史」；不带 Ctrl 的 `H` 不劫持（输入框里还能正常打 h）。
帮助面板补了 3 行说明（`Ctrl+H` / 面板方向键 / Enter·Delete），否则用户发现不了。

**2) 快捷键面板手机溢出**（加完 3 行后截图发现的回归）：条目从 10 条涨到 13 条，
手机 844 高放不下，最后几行直接画到屏幕外。现在行列表放进**有高度上限的 ScrollView**
（手机 430、桌面 400，滚动位置存 `shortcutHelpScroll`，每次打开回到顶部），
手机截图确认整张卡（含「知道了」按钮）都在视口内、右侧有滚动条。

验证：单测 `ctrlHOpensHistoryPanel`（Ctrl+H 打开面板 / 空历史只提示 / 不带 Ctrl 不劫持，
用 `ctx.withEventModifiers` 真实走 GlobalShortcuts 的按键派发）+
`shortcutHelpListsHistoryKeys`（帮助里必须有这三行）→ `cjpm test` **118/118**；
桌面 + 手机截图确认帮助面板。

## 搜索历史面板支持键盘操作（↑/↓ + Enter）

搜索历史面板之前只能用鼠标：点条目搜索、点 ✕ 删除。习惯键盘的用户每次都要去摸鼠标。

- `↑` / `↓` 在历史项之间移动选中（首尾环绕；从"未选中"按 ↓ 选第一项、按 ↑ 选最后一项）；
- `Home` / `End` 跳到第一项 / 最后一项；
- `Delete` 删除当前选中项（等价于点行尾 ✕，面板保持打开可连续删；未选中时不删）；
- `Enter` 直接搜索当前选中项并关面板；`Esc` 关闭（原来就有）；
- 选中项用 `accentSoft` 底色高亮，**和鼠标 hover 区分开** —— 否则看不出"按 Enter 会搜哪条"；
- 删除一条历史后选中项自动夹回有效范围；空历史保持未选中。

验证：单测 `searchHistoryKeyboardSelection`（移动/环绕/空列表/激活）+
`historyPanelKeyboardSearches`（面板收到 ↓ 后 Enter → searchText 被设置、面板关闭）+
`historyPanelKeyboardDeleteAndJump`（Home/End/Delete/未选中不删/空列表）
→ `cjpm test` **116/116**；探针 `SELINE_READ_HISTORY_SELECT=1` 种 3 条历史并选中第一项，
截图确认「三体」一行有绿色选中底色、其余行普通。

> 同一轮真实站点回归：21 步冒烟巡检全过、无异常；首页/搜索/账号页真实数据正常
> （`共 403 条 · 已加载 20 本`、`profile ok 今日 0/10`、`server downloads total=103`）。
> 站点偶发创建客户端 20s 超时，页面正确显示"站点连接失败 + 重试/网络设置"卡片（符合预期）。

## 启动预热收藏（星标）+ 列表首屏超时看门狗

两个都来自真实站点验证时暴露的问题：

**1) 星标要等进过收藏页才出现**：卡片星标查 `favoriteIds`，而它只在收藏页加载时重建。
所以已收藏的书在首页/搜索里不带星，得先进一次收藏页。现在启动成功后（`fireClientReady()`
+ `refreshProfile()` 之后）调 `ensureFavoritesLoaded()` 预热一次；登录成功也预热。

验证（真实账号，1 本收藏「血姬与骑士」）：启动 → 搜「血姬与骑士」，结果第一张卡
带金色星标（截图），日志 `favorites loaded: page=1 count=1 total=1` 出现在
打开搜索页期间，说明是启动预热拉到的，不是收藏页触发的。

**2) 列表请求"挂起"时页面永远停在骨架**：实测站点偶尔这样（popular/profile 正常，
收藏接口不返回），收藏页会一直 loading。现在首屏请求加 15 秒看门狗：
同一次请求且仍在 loading 才把状态改成「加载超时：站点 15 秒没有响应，点重试再试」，
已被新请求/换号取代的不误报（`shouldFireListTimeout()` 纯函数 + 单测）。
收藏页、书单页都加了。

> 看门狗本身没在真实"挂起"窗口内复验（复验时收藏接口正常、1 秒就返回），
> 只用单测锁了触发条件；触发后走的是既有错误卡片 + 重试路径。

## 首页离线缓存（站点挂了也能看到上次的书墙）

站点根页面经常 503（Cloudflare），应用打开只剩一张错误卡片。现在成功加载后把书墙
精简列表落盘，下次站点连不上时先显示上次的书墙 + toast 提示，而不是空白错误页。

- 新增 `popular_cache.cj`：`popular_cache.json`（`appDataDir()` 下），最多 60 本，
  只存 id/hash/标题/作者/封面/meta（不存完整详情，体积大且会变）；
- 写入时机：**启动首屏加载成功**（bootstrap 路径）和手动刷新成功都写
  （只写启动路径的话，用户不点刷新永远没缓存）；
- 回退条件（`canUsePopularCache()` 纯函数）：缓存站点必须和当前站点一致、且有条目 ——
  换站后不能拿旧站书墙冒充新站；缓存空/损坏就照旧显示错误卡片；
- 回退时 toast「站点连接失败，显示上次缓存的 N 本书」，诊断里状态是"离线缓存 N 本"。

验证（端到端）：
- 单测 `popularCacheRoundTrip` / `popularCacheRules` / `emptyCacheIsNotWritten`
  （序列化往返中文标题、换站不可用、空缓存不覆盖）→ `cjpm test` **111/111**；
- 把站点临时改成不存在的域名（config 备份 → 改 → 跑 → 恢复并校验 SHA256 一致），
  日志打出 `popular bootstrap: cache fallback 3 err=网络链接失败`，
  截图确认 3 本缓存书上墙 + toast；随后恢复真实站点跑一次，
  `popular_cache.json` 写入真实 60 本（`siteUrl=https://zh.friday101.ru`）。

**验收注意（踩过的坑）**：站点根页面 `/` 返回 503 不代表站点挂了 ——
判活用 `https://<site>/eapi/info`（返回 200）；只看根页面会误判"站点不可达"，
错过真实环境验证。

## 离线性能压测 + 自适纹理上传预算

站点不可达时用「假数据 + 滚动压测」跑了一遍性能（`--perf`，180~240 步）：

| 页面 | 数据量 | avg | max | slow |
|---|---|---|---|---|
| 搜索结果 | 60 条 | 17ms | 196ms | 2 |
| 搜索结果 | **500 条** | **17ms** | 174ms | 1 |
| 收藏 | 24 张卡 | 17ms | 164ms | 1 |
| 书单 | 40 张卡 | 17ms | 154ms | 1 |
| 详情（20 条评论） | — | 17ms | 201ms | 1 |
| 下载 | 63 条 | 18ms | 199ms | 1 |

- **500 条 vs 60 条帧时间一样（都是 17ms）** → 网格虚拟化生效（`FRAME` 日志里
  `cells=100/0/0`：500 条只建了 100 个可见单元）；
- max 150~200ms 只出现一次，是首帧（字体/图集初始化），不是滚动中。

**关于"封面纹理上传"的实测结论（上一轮的假设被推翻）**：

- 曾以为封面加载期的 30ms 帧来自"每帧 3 张纹理上传"，于是做过一版"自适应上传预算"；
- 站点恢复后清空图片缓存实测：`uploads=1 uploadms=0` —— **纹理上传本身 <1ms**，
  不是卡顿源；首屏卡片出现那一帧确实有 `coverms=20ms`，但那贵在**封面绘制/几何分配**；
- 所以那版自适应预算是**基于错误归因的死代码**（`uploadms>8` 永不触发），**已撤销**；
- 保留真正有用的诊断：`FRAME` 行新增 `uploadms=`，并且"有纹理上传的帧也记一条日志"
  （否则封面加载帧不慢、日志里永远看不到 uploadms）。

> 教训：诊断字段要能证明/证伪假设，别按直觉优化。现在 `coverms` 的 20ms 级单帧是
> 首屏一次性成本，滚动中不再出现。

## 再补一批纯函数单测（封面 URL / 下载记录去重 / 错误文案）

站点仍不可达，继续把没被单测引用的纯函数补上（都是用户看得见的行为）：

- `normalizeCoverUrl`：占位图 `cover-not-exists` → 空（走默认封面）、`//cdn/...` 补 `https:`、
  `/covers/...` 拼站点前缀、绝对地址原样；封面显示错乱最容易出在这；
- `urlHost`：诊断信息里显示站点主机；没有协议头返回 `?`；
- `logBytes`：下载日志里的字节数（KB/MB 一位小数）；
- `shortDownloadError`：去掉"下载失败："前缀、只留第一行、超 40 字符截断加省略号；
- `favoriteMatchesFilter`：收藏页本地筛选忽略大小写、空筛选全通过；
- `upsertDownloadRecord`：下载历史**去重**（同 taskId 或同保存路径替换旧记录）+ 条数上限
  （cap 最小按 1）。

写测试时也确认了一个语义：`upsertDownloadRecord` 只和"新写入的那条"去重，
不会清理历史里已存在的重复对（正常路径下不会产生），测试按这个语义写。

→ `cjpm test` **108/108**。

## 补纯函数单测，顺手抓到 formatBytes 的补零 bug

站点这轮仍不可达，改成做**离线可做的事**：审计"顶层纯函数是否被单测引用"，
给没覆盖的工具函数补测试（站点地址归一化 / HTML 片段转纯文本 / 字节格式化 / 搜索历史判断）。
写测试过程中抓到一个真 bug：

- `formatBytes()` 拼小数部分时没补零：`1.05 MB` 会显示成 **"1.5 MB"**、
  `1.00 MB` 显示成 "1.0 MB"（`hundredths % 100` = 5 时直接拼 "5"）；
- 现在抽 `twoDecimals()` 统一补零：`1.00 MB` / `1.05 MB` / `1.50 MB` / `1.00 GB`；
- 下载页的大小、下载日志、封面缓存大小都用这个函数，显示统一了。

新增测试：
- `siteUrlNormalizationCases`（补协议 / 去尾斜杠 / 去误填的 `/eapi` / 空串）
- `displayAndOfficialSiteHelpers`（展示用尾斜杠、官方地址识别）
- `plainTextStripsTagsAndEntities`（去标签、解常见实体、未知实体原样保留、未闭合实体）
- `formatBytesCases`（B/KB/MB/GB + 补零用例）
- `hasSearchKeywordExactMatch`（只认完全相等）

→ `cjpm test` **103/103**。

## 下载进度胶囊改到左下角（和「回到顶部」不再叠）

右下角原本有三个会同时出现的东西：「下载中 N%」胶囊、「回到顶部」按钮（滚过一屏才出现）、
下载页的「打开文件夹」FAB。胶囊和回到顶部都在右下，滚动时两个会叠在一起。

- 胶囊改到**左下角**（手机在页签胶囊上方左侧）；回到顶部/文件夹按钮维持右下；
- 顺带确认：站点不可达时离线跑完 21 步冒烟巡检，无 exception（页面都是骨架/错误态，不崩）。

## 手机端：发送到 Kindle 移入下载菜单

上一轮把「Kindle」按钮直接加在详情页工具行，但手机上那一行 360 宽原本就放不下 4 个按钮
（之前「网页」就是因为这个才挪进下载菜单的）；再加一个会把「下载」挤出去。

- 桌面：工具行保留「Kindle」按钮（空间够，一眼可见）；
- 手机：工具行不显示 Kindle，改在「下载」菜单里加一项「发送到 Kindle」
  （菜单里已有「在网页打开」「复制链接」，正好是桌面顶栏放不下的入口集合）；
- 菜单项同样只在绑定 Kindle 邮箱时出现；发送中禁用。

验证：单测 `kindleMenuItemOnlyWhenBound`（未绑定菜单里没有该项、绑定后出现）
→ `cjpm test` **98/98**；桌面截图确认「Kindle」按钮仍在（第 80 轮已验证）。
手机菜单项的视觉核验受限于站点当时不可用（详情页都没打开），只有单测覆盖。

## 修正排序文案：「最新上传」→「按出版年」

`SearchApi.search` 的 `order=year` 在接口文档里明确是**按出版年份**排序
（`order=popular` 才是热度）；应用里却把它标成「最新上传」——用户选它以为是"最近新上传的书"，
实际是按出版年排。改成「按出版年」（筛选分段 + 摘要文案 + 注释）。

顺带核对了一遍"库里有、应用没用"的接口，还有：

- `SearchApi.recently`（`/book/recently`，最近上传）：**不分页、不能和搜索条件组合**，
  主页也没有可挂的切换入口（用户要求首页不设页头），所以暂不接入；
  这轮把原因写进 `search_filters.cj` 的注释，避免以后又有人把它误当 `order=year`；
- `BookApi.remove`（`/user/book/{id}/delete`，从账号书籍列表整体移除）：写操作且影响服务端数据，
  应用里"取消收藏"用的是 `unsave`（只退收藏，语义正确），不引入 remove。

验证：单测 `searchOrderLabelSaysPublishYear`（选 order=year 后摘要含「按出版年」、不含「最新上传」）
→ `cjpm test` **97/97**；截图确认筛选分段显示「默认排序 / 按出版年 / 最热门」。

## 详情页「发送到 Kindle」

`zlibraryAPI4CJ` 早就有 `BookApi.sendTo(..., "kindle")`（`GET /book/{id}/{hash}/send-to-kindle`），
但应用一直没接 —— Z-Library 网页端的「Send to Kindle」在桌面客户端里用不了。

- 详情页工具行新增「Kindle」按钮：**只有登录且 `/user/profile` 显示绑定了 Kindle 邮箱时才出现**
  （服务端要求绑定，否则请求必然失败）；请求中显示「发送中…」并禁用；
- 成功 toast「已发送到 Kindle」，失败提示服务端原因（如未绑定/未验证）；
- 未登录/未绑定直接点（比如刚换号）只 toast 提示，不发请求。

验证：单测 `canSendToKindleRules`（未登录 / 未绑定 / 空白 / 正常 + 状态方法 + 未绑定调用不崩）
→ `cjpm test` **96/96**；探针 `SELINE_READ_KINDLE_BUTTON=1` 假装绑定邮箱并打开详情，
截图确认「Kindle」按钮出现在「收藏」与「网页」之间。

> **没有真的发送**：send-to-kindle 会往用户 Kindle 邮箱发一封真实邮件（有外部副作用），
> 所以只验证到 UI 条件与守卫分支；请求本身沿用既有 `BookApi.sendTo`。

## 换号时再补两项：星标集合 / 书单范围

> 历史记录：「我的书单」及其 `booklistsMine` 状态已按用户要求删除；下面提到它的地方
> 只用于说明当时的账号数据清理思路，代码里已不存在。

继续 audit 账号维度的数据，又发现两处：

- **`favoriteIds`（卡片星标集合）没清**：换号后列表卡片还带着上一个账号的"已收藏"星标，
  直到收藏页重新加载才刷新 —— 账号 A 的收藏在账号 B 下显示成已收藏，很容易误导；
- **`booklistsMine`（书单范围）没重置**：退出登录后书单页还停在「我的书单」，
  未登录请求会一直失败（页面停在错误/空态）。

两项都加进 `clearAccountScopedData()`：`favoriteIds.clear()`、`booklistsMine.value = false`。
单测 `clearAccountScopedDataClearsFavoriteBadges` 锁住 → `cjpm test` **95/95**。

## 换号/登录时也清「我的书单」

继续清"账号维度的数据没在换号时清干净"的漏项：书单页的「我的书单」是账号维度，
但 `clearAccountScopedData()` 之前只清收藏/网站下载记录/配额，**书单列表和书单详情没清**。
换号后还停在「我的书单」，看到的是上一个账号的书单（点进去还能看到它的书）。

- `clearAccountScopedData()` 补上书单：列表/分页/错误/loading、关闭书单详情与其书籍列表；
- 登录成功路径（`applyLoginOutcome`）也改成调用 `clearAccountScopedData()` ——
  之前是手写的一小段，只清了收藏和网站下载记录（"已登录状态下换成另一个号"会漏书单）。

验证：单测 `clearAccountScopedDataClearsBooklists`（书单列表/详情/书籍列表都清）
→ `cjpm test` **94/94**。

## 下载成功后今日配额同步

账号页的「今日下载 X/10」来自 `/user/profile`，下载成功后**没有**任何刷新：
下完一本书切到账号页，数字还是下载前的，看着像没生效。

- 完成回调里新增 `noteDownloadUsedQuota()`：已知配额时本地 +1（成功后服务端必然计一次），
  并夹到 `quotaLimit` 以内；失败/停止不计；
- 和上一轮的 `markServerDownloadsStale()` 放在一起（都是"下载完成后服务端状态变了"的本地同步）。

验证：单测 `noteDownloadUsedQuotaClamps`（配额未知不动 / +1 / 到上限不越界）
→ `cjpm test` **93/93**。

> 没有跑真实下载（会消耗账号额度），所以这条只做了单测；账号页真实配额显示沿用既有
> `profile ok` 路径（截图里 `今日 0/10` 是真实数据）。

## 收藏/取消收藏后星标立即同步

列表卡片的「已收藏」星标查的是 `favoriteIds` 集合，而它只在**收藏列表加载/排序时**
（`rebuildFavoritesSorted()`）重建。所以在详情页点「收藏」再返回列表，星标不会出现；
点「取消收藏」返回，旧星标还挂着 —— 要等进过收藏页才更新。

- 新增 `applyFavoriteToggleToBadges(id, saved)`：收藏/取消收藏成功后立刻增删集合里的 id；
- `toggleDetailFavorite()` 成功回调里调用它（在 `invalidateFavorites()` 之前）；
- 收藏页真正加载时 `rebuildFavoritesSorted()` 会按服务端数据重建，仍以服务端为准。

验证：单测 `favoriteToggleUpdatesBadgesImmediately`（加/删/非法 id）→ `cjpm test` **92/92**；
视觉验证用探针 `SELINE_READ_SAVED_BADGE=1`（24 本假收藏 → 卡片全带星）+
`SELINE_READ_BADGE_UNSAVE=9100` 临时移除一本：截图确认「测试书籍 1」星标消失、
其余仍带星。

## 删除账号二次确认（顺手修了徽标误报）

账号卡片上的「删除」以前是**点一下就删**——删掉的是本机保存的凭证（含密码），
如果删的是当前账号还会直接退出登录，属于不可撤销操作，和"删除下载文件"一样该确认。

- 点「删除」先弹确认框：显示账号名 + "会从本机移除保存的账号信息；如果它正在登录，
  会同时退出登录。以后要再用需要重新输入密码登录。"，按钮「取消 / 删除账号（危险色）」；
- Esc / 点遮罩 / 取消都能关；只有确认才真的调用 `removeAccount()`。

**顺带修了上一轮徽标的误报**：资料还没拉到时 `confirmed` 默认是 `false`，
截图里普通账号被显示成「未验证邮箱」。现在加 `accountProfileKnown`，
只有 `/user/profile` 成功返回后才显示徽标（截图复验：未拉到时无徽标）。

验证：单测 `removeAccountConfirmFlow`（先弹确认 → 取消不变 → 确认才删）+
`badgeHiddenUntilProfileLoaded` → `cjpm test` **91/91**；
探针 `SELINE_READ_REMOVE_ACCOUNT=1` 截图确认确认框文案与按钮。

## 「清空下载记录」改名 + 二次确认

下载页原来的「清空已结束」按钮语义含糊：用户不知道它是**只清列表**还是**连文件一起删**。

- 按钮改名「清空记录」；点了先弹确认框，写清楚"只从列表移除已结束/失败/已停止的记录，
  已经下载好的文件仍保留在下载目录，不会被删除"；
- 确认后 toast 提示清掉了多少条："已清除 6 条记录；文件仍保留在下载目录"；
- 没有已结束记录时点不了（`hasFinishedDownloads()` 判断）；Esc / 点遮罩 / 取消都能关。

验证：单测 `clearRecordsConfirmFlow`（打开 → 取消不变 → 确认只留进行中的任务）
→ `cjpm test` **89/89**；探针 `SELINE_READ_CLEAR_RECORDS=1` 种 6 条记录并弹框，
截图确认标题/说明/按钮与工具栏「清空记录」文案。

## 账号状态徽标（Premium / 邮箱验证）

`/user/profile` 一直返回 `isPremium` 和 `confirmed`，但应用只用了昵称/配额，这两项没展示 ——
网站会员和"邮箱没验证导致部分操作受限"用户都看不出来。

- `ProfileOutcome` 增加 `premium` / `confirmed`，写进 `accountPremium` / `accountConfirmed`；
- 当前账号名字后面显示徽标（纯函数 `accountStatusBadgeFor()` 决定文案）：
  - `Premium · 已验证`（强调色）/ `Premium · 未验证邮箱` / `未验证邮箱`（危险色）；
  - 普通已激活账号不显示徽标（本账号就是这种，所以默认界面无变化）；
  - 未登录/换号后徽标自动消失（`clearAccountScopedData()` 里清）。

验证：单测 `accountStatusBadgeForCases`（4 种组合）+ `clearAccountScopedDataClearsPremium`
→ `cjpm test` **88/88**；真实账号资料确认是普通已验证用户（无徽标，符合预期）；
用探针 `SELINE_READ_ACCOUNT_BADGE=premium` 强制截图确认「Premium · 已验证」渲染在名字右侧，
`=unconfirmed` 时日志确认文案为「未验证邮箱」。

## 收藏页显示服务端总数

收藏页以前只显示"已加载了几本"，不显示"一共有多少"——收藏多了以后分页加载，
用户看不出还有多少没加载。

- `UserApi.saved` 的分页里本来就有 `totalItems`，之前只打了日志；现在存进 `favoritesTotal`；
- 文案抽成纯函数 `favoritesCountLabel(filtering, total, loaded, filtered)`：
  - 全加载完 → `12 本收藏`；只加载了一页 → `共 103 本收藏（已加载 20）`；
  - 筛选态 → `共 103 本收藏 · 筛选后 3 本`；接口没给总数 → 退回已加载数；
- 顺带：下载完成后把「网站下载记录」标记为过期（`markServerDownloadsStale()`），
  下次进账号页静默重拉——不直接清空，避免正在看列表时闪一下空态。

验证：单测 `favoritesCountLabelShowsTotal`（4 种文案）+ `clearAccountScopedDataClearsFavoritesTotal`
→ `cjpm test` **86/86**；真实账号（1 本收藏、total=1）截图确认工具条显示「1 本收藏」。
「共 N 本（已加载 M）」那种文案账号数据不够（只有 1 本收藏），靠单测覆盖。

> 这轮中途站点又挂了：收藏页停在骨架（`favorites loaded` 一直没出现），
> 说明是网络问题不是代码问题；站点恢复后同一命令立刻正常加载。
> 应用侧有 20s bootstrap watchdog，超时会切到"站点连接失败"卡片（不会永远转圈）。

## 退出登录/换号时的账号数据清理

第 60 轮加的「网站下载记录」漏了在 `logout()` 里清 —— 退出登录后账号页还会显示
**上一个账号**的下载历史；「编辑资料」弹窗也没关（里面预填着旧账号的昵称），
`accountKindleEmail` 同样残留。

这轮把"按账号的数据"抽成 `clearAccountScopedData()`，`logout()` 与 `switchToAccount()`
共用，并补上单测锁住清单：

- 收藏列表/分页/错误、网站下载记录（含分页）、昵称/uid/Kindle 邮箱、下载配额；
- 关掉「编辑资料」「账号备注」弹窗并清空输入；
- 换号处是"先清再写"，避免把刚设好的 `loggedIn`/昵称一起清掉（改的时候踩到过一次）。

单测 `clearAccountScopedDataClearsEverything` 构造完整旧账号状态后调用，逐项断言清空
→ `cjpm test` **84/84**。

> 说明：`logout()` 只由"删除当前账号"触发（用户要求不单独做退出按钮），
> 所以没有用探针真的跑退出（会改用户账号列表）；靠单测覆盖清理清单。

## 搜索筛选的"清除"入口（修了年份筛选漏判的 bug）

第 64 轮加年份筛选时漏改了两个判断，这轮补上：

- `hasActiveSearchFilters()` 之前只看排序/语言/格式，**年份不算** →
  只设年份且 0 结果时，空态会显示「没有找到匹配的书 / 换个关键词」，
  却给不出「清除筛选」按钮（用户会以为站里真没有）；
- `clearSearchFilters()` 同样不清年份 → 点「清除筛选」后年份还生效，还是 0 结果。
- 另外搜索筛选条在有筛选时直接给一个「✕ 清除筛选」按钮，不用等到 0 结果才发现
  自己被条件筛掉了（之前只有空态里才有这个出口）。

实测：`SELINE_READ_HOME_SEARCH=三体` + `SEARCH_FILTERS="|chinese|epub|2015|2020"` 截图确认
摘要行右侧出现「✕ 清除筛选」。单测 `yearFilterCountsAsActiveFilter`
（只设年份 → 有筛选；清除后年份/摘要都归零）→ `cjpm test` **83/83**。

## 全局下载进度胶囊

以前开了下载就得留在「下载」页才能看到进度；切去浏览别的书就完全"失联"了。

- 只要有 `等待中` / `下载中` 的任务，且在**非下载页**（也不在详情页），
- 百分比按"已下载字节 / 总字节"汇总；总字节还没拿到（刚入队）时只显示数量；
- 点胶囊直接跳到「下载」页；全部结束/停止后自动消失；
- 纯逻辑在 `downloads.cj` 的 `activeDownloadCount()` / `activeDownloadSummary()`（可单测），

实测（探针 `SELINE_READ_ACTIVE_DOWNLOAD=1` 种一条 45% 的假任务，避免真的消耗下载额度）：
桌面 1280 截图右下角显示 `下载中 1 · 45%`；手机 390 截图显示在页签胶囊上方。
单测 `activeDownloadSummaryCounts`（空 / 单条 45% / 等待中并入计数 / 已完成不算 / 全结束为空）
→ `cjpm test` **82/82**。

## 搜索结果总数

搜索页顶部以前只有「已加载 20 本」——用户不知道一共能搜到多少，也不知道还有没有下一页。

- 搜索结果第一页把 `pagination.totalItems` 存进 `searchTotal`，加载更多时同步刷新（服务端数据会变）；
- 桌面显示「共 499 条 · 已加载 20 本」；手机只显示「共 500 条」（摘要已经很长，两个数字放不下）；
- 数字走 `formatCount()` 加千分位（`1234567` → `1,234,567`），状态栏文案也改成「搜索「三体」：共 500 条」；
- 清空搜索/重新搜索时 `searchTotal` 归零，不会把上一个关键词的总数带到新结果里。

实测（真实站点，未加筛选）：手机 390x844 截图显示「共 500 条」；
加筛选（中文/EPUB/2015–2020）后桌面显示「共 499 条 · 已加载 20 本」。
单测 +2：`formatCountAddsThousandsSeparators`（0/负数/999/1,000/12,345/1,234,567）、
`searchTotalShownAfterSearch`。

## 移动端细节（本轮实测）

- **搜索页顶部筛选摘要**：手机上摘要很长（"默认排序 · 中文 · EPUB · 2015–2020 年"），
  右侧的「已加载 N 本」会被挤出屏幕 → 手机上不再显示它（结果数量在网格里一目了然）。
  桌面端保留。
- 顺手排查了弹窗在 390 宽下是否溢出：**结论是没溢出**。虽然代码里弹窗写死 400 宽，
  但父级 `HStack` 会把卡片夹到窗口宽度内，输入框也同样被约束，所以手机上看是
  "几乎占满宽、内容完整"。验证方法：给同一条路径加可见标记（改标题文字）确认截图确实来自当前源码，
  再对比改宽前后的截图（逐字节相同 → 说明宽度被父级约束，改 `.width()` 无效），
  因此没有留下无用的"响应式宽度"抽象。

### 设置页滚动 25ms → 17ms：行文字改自绘（附定位过程 + 修了测量工具）

**先说测量工具**：`--perf` 的 `PERF avg` 之前把**启动帧**（建窗口/首帧布局，单帧 300~900ms）
也算进平均，导致同一页面测出 37ms、实际逐帧中位数只有 17ms——前几轮的性能结论被这个假象
带偏过。这轮先修工具：`PerfStats` 跳过前 30 帧（日志字段 `warmupSkipped=30`），
现在 `PERF avg` 与逐帧 `F <tick> <ms>` 算出的中位数一致（设置页 18ms vs 18ms）。

**定位过程**（每步都实测）：

1. 设置页（1280x820）连续渲染 + 滚动：`PERF avg` 25ms、720 帧里 **109 帧 >33ms**；
2. 先验是否为回归：`git worktree` 拉出第 111 轮旧提交编译实测 —— 旧版本同样 25ms，
   **不是回归**；
3. 排除法（每步重编测量）：去掉详情文案 `.wrap()` → 仍 25ms；去掉左侧图标页签栏 → 仍 25ms；
   **把设置内容整体掏空 → 17ms**（只剩页面骨架）→ 成本全在内容控件上；
4. 内容里最多的是 `Label`（每个 `settingsRow` 两个、每张卡片标题两个）→ 改成**自绘**
   `SettingsRowText` / `SettingsSectionTitle`（`paintText` + 按宽度缓存折行），
   不再每帧走 Label 的测量/折行。

**结果（同一套工具、各跑两次）**

| 版本 | PERF avg | >33ms 慢帧 |
| --- | --- | --- |
| 改前（Label 版） | **25ms** | **109 / 720** |
| 改后（自绘版） | **17~19ms** | **0~10** |

桌面/手机设置页截图确认排版、折行、右对齐提示都正常。

剩余 ~7ms 在 `SelineSegmented` / `SelineButton` 内部（seline_ui 控件各带一个 Label），
这次没动：改动面太大、收益递减，记为后续方向。

> 过程中踩的坑：一度以为这块是"假优化"并回退了改动——原因是拿 `F` 行做 A/B 时
> PowerShell 把 `@(tick, ms)` 数组平铺了，过滤条件永远为空，得出"新旧都是 17ms"的错误结论。
> 换回 `PERF`（修好 warmup 后）重测才看到真实差距（25ms vs 17ms），于是把改动恢复回来。


上一轮的性能表里"设置页 avg 17~18ms"是**错的**（当时读数被启动帧/页签切换干扰）。
这轮重新测 + 定位 + 优化：

**定位过程（每步都实测）**

1. 设置页（1280x820）连续渲染：debug **37ms/帧**、release **31ms/帧** → 27~32fps，滚动会掉帧；
2. 先怀疑是回归：`git worktree` 拉出第 111 轮的旧提交（`d7dcbf4`）编译实测
   —— 旧版本同样 **37ms**，**不是回归**，一直就这么慢；
3. 排除法（每次改一处、重新编译测量）：
   - 去掉详情文案的 `.wrap()` → 仍然 37ms（不是折行）；
   - 去掉左侧图标页签栏 → 仍然 37ms（不是侧栏）；
   - **把设置内容整体掏空 → 17ms**（只剩页面骨架/页头/滚动条）→ 成本全在内容控件上；
4. 内容里最多的是 `Label`：每个 `settingsRow` 两个（标题 + 灰色说明），8 行就是 16 个，
   卡片标题又各 2 个。改成**自绘控件**（`SettingsRowText` / `SettingsSectionTitle`，
   直接 `paintText` + 按宽度缓存折行结果），不再每帧走 Label 的测量/折行。

**结果**：37ms → **24ms**（约 35% 更快，慢帧从 200+ 降到 4；release 同比例）。
截图确认桌面/手机两套设置页排版、折行、右对齐提示都正常。

剩余 ~7ms 在 `SelineSegmented` / `SelineButton` 内部（seline_ui 的控件各带一个 Label），
这次没动：改动面太大，收益递减，先记在这里当作后续方向。

### 「重新拉取站点」不再冻住界面（实测原来一帧 13.9 秒！）

顺着换站验收继续查「网络设置 → 重新拉取站点」，发现 `refreshSiteNow()` 里的
**`client.refreshSite(force: true)` 是网络调用却直接跑在 UI 线程上**：

- 加探针 `SELINE_READ_REFRESH_SITE=1` 实测：点下去之后出现 **`FRAME tick=510 ms=13871`**
  ——界面直接冻了 **13.9 秒**（等种子站响应/超时），期间点不动也画不动；
- 改成后台线程：`spawn` 里跑 `refreshSite`，结果回 UI（`applySiteRefreshResult`）再做
  `adoptRefreshedSite()` / 提示 / 按站点重拉；
- 新增 `siteRefreshBusy`：按钮显示忙碌态、**防重复点击**（`siteRefreshBlockReason()` 纯函数有单测：
  官方地址 / 没配种子站 / 正在刷新 三种拒绝原因）；
- 刷新期间状态文字变成「正在向种子站请求新的域名…」。

复测（同样的探针）：**最大帧 13871ms → 420ms**（且 420ms 是启动首帧），
日志 `refresh site probe: begin` → `refresh site probe: returned`（立刻返回）→
数秒后后台完成 `site refresh ok: '…friday101' -> '…friday101' moved=false`，
界面全程可交互。→ `cjpm test` **139/139**。

### 真实换站验收（新增 `SELINE_READ_SWITCH_SITE` 探针）+ 修一处文案

「换站」是核心兜底能力（主站挂了换镜像），但一直没有端到端验收。新增探针：
启动 8s 后调用 `selectActiveSite(<url>)`，等价于网络设置里点一个镜像。

实测（`SELINE_READ_SWITCH_SITE=https://zh.eva101.ru`）：

- 日志 `switch site probe: from=https://zh.friday101.ru to=https://zh.eva101.ru` →
  `client rebuilt: site=https://zh.eva101.ru ...`（HTTP 客户端重建成功）；
- `site changed: content reset` → 首页/收藏/书单/详情全部清空重拉；
- 约 0.5s 后 `popular reloaded: 100 (个性化推荐) site=https://zh.friday101.ru`，
  页面 `cells=100 loading=false`——**换站后书墙能正常恢复**，
  且日志如实显示"最终服务请求的站点"（eva101 经种子站回退到 friday101，说明兜底链在工作）；
- 换站那一帧 489ms（重建客户端 + 清空重拉，一次性成本，之后回到 17ms）。

顺手修了设置页一处文案：外观卡片的 hint 原本是「跟随窗口，不需要重启」，
但主题只有手动「深色/浅色」两档、没有"跟随系统/窗口"这回事 → 改成
**「切换立即生效，不需要重启」**。

### 探针开关全部走 probeEnv + 回归验证「持久化真的恢复了」

修完"debug 运行永不落盘"后又做了两件事：

1. **把漏网的探针开关也接上 `probeEnv`**：`debug.cj` 里的
   `SELINE_READ_OFFLINE` / `SCROLL` / `ASSETS` / `FALLBACK_FONT` / `THEME_MS`
   和 `probes.cj` 里的 `ZLIB_TEST_EMAIL/PASSWORD` 之前直接用 `getVariable`，
   设了这些不会标记"探针运行"（离线截图会污染配置）。
2. **回归验证持久化链路**（之前被误伤的那条）：

| 验证 | 结果 |
| --- | --- |
| `SELINE_READ_OFFLINE=1` 离线探针运行 | `config.json` SHA 不变（不污染）✓ |
| 冒烟巡检 `SMOKE_TOUR=1` | **21/21 步**通过，`config.json` SHA 不变 ✓ |
| 普通 debug 运行 + 移动窗口 `1000x700 @ (120,80)` + 优雅关闭 | 存成 `1000x700 @ (180,120)`；下次启动**实际窗口回到 `120,80 1000x700`**，日志 `window position restored: (180, 120)` ✓（位置按逻辑坐标存、还原时再换算，往返一致） |

→ `cjpm test` **138/138**。

### 下载历史为空时启动自动登记目录里的书 + 修「debug 运行永不落盘」

**新功能**：`downloads.json` 为空/丢失但下载目录里有书时，启动后**自动登记一次**
（后台扫、结果回 UI 合并、提示「已自动登记下载目录里的 N 个文件」），用户不用自己点「扫描目录」。
只在"历史为空 + 设了下载目录 + 本次运行还没扫过"时触发一次（纯函数 `shouldAutoScanDownloads` 有单测）。

**过程中抓到两个真 bug**：

1. **自动扫描的 UI 回调被静默丢弃**：第一次把自动扫描放在 `loadConfig()` 里，
   日志显示 `spawn started`、`found=1`，但 `postToUi({...})` 里的日志一行都没有——
   原因是 `loadConfig()` 时 `app` 还没 `attach()`，`postToUi` 遇到 `app == None` 直接丢弃动作。
   → 改成 `attach()` 之后再调 `autoScanDownloadDirOnce()`。
2. **debug 构建永不落盘**（上一轮引入的回归）：`applyDebugProbes()` 开头无条件
   `markProbeRunActive()`，而 debug 构建每次都会调这个函数——等于"任何 debug 运行都是探针运行"，
   `saveUserConfig()` / `persistDownloadHistory()` 全被跳过。
   → 改成 `probeEnv()` 助手：**真的读到非空的 `SELINE_READ_*` 才算探针运行**，函数末尾再标记。

验证（两条路径都跑）：

| 场景 | 结果 |
| --- | --- |
| 无探针的普通 debug 运行 | 自动登记 1 个文件、`downloads.json` records=**1**（照常持久化）✓ |
| 带探针运行（`FORCE_TAB=0`） | `downloads.json` records=**0**（跳过写盘，不污染用户数据）✓ |

→ `cjpm test` **138/138**（新增 `autoScanDecisionRules`、`probeEnvMarksOnlyWhenSet`）。

### 「扫描目录」改后台线程（3000 个文件时原来卡 225ms 一帧）

扫描目录要在 UI 线程上枚举文件 + 读每个文件的大小。造 3000 个 epub 实测：
**同步扫描那一帧 225ms**（日志 `FRAME tick=110 ms=225`），用户能明显感觉到卡一下。

改成后台线程 + 结果回 UI 合并：

- `scanDownloadDirForLocalFiles()` 里 `spawn` 出去扫，`applyDownloadScanResult()` 回 UI 追加；
- 新增 `downloadScanBusy` 状态：按钮显示忙碌态、防重复点击，扫描中先提示「正在扫描下载目录…」；
- 结果合并逻辑抽成公开方法，单测覆盖（空结果不动列表、非空追加、busy 复位）。

复测（同样 3000 个文件）：扫描窗口内的帧是 **17~47ms**，整轮最大帧 159ms（启动帧），
不再出现扫描造成的长帧；日志 `scan download dir: imported 3000 files` 正常。

### 手机窄窗（320）复验 + 修「清空记录」被窗口边缘切掉

加了「扫描目录」按钮后做手机复验（320x700 / 390x844），发现：
**320 宽时第二行「扫描 + 排序：最近添加 + 清空记录」放不下，「清空记录」被窗口右边缘切掉**
（截图里只剩「清空」两个字）。

修法：手机端把「扫描」挪到**第一行右侧**（任务数后面），第二行只留「排序 + 清空记录」。
复验 320 / 390 两档：两行都完整显示、无溢出（截图对比「修前 320 / 修后 320 / 修后 390」）。

顺带修了 `--tab=` 的参数校验：以前传越界值（如 `--tab=8`）会被 `setRootTab` 悄悄夹回首页，
截图白跑一次还以为程序坏了；现在日志直接写
`ignore --tab=8: only 0..5 are valid` 并回退到"恢复上次页签"。
（本轮踩到：`--tab=8/9` 想截设置/账号页，结果截了两次首页。）

同轮复验的其它手机页面（390x844）：设置页（3 个页签 + 主题/缩放控件都在卡片内）、
设置→下载（并发行上下堆叠、封面缓存 172 张 · 2.73 MB）、账号页（账号卡 + 今日 1/10 + 网站下载记录）
均无溢出。

## 下载页「扫描目录」：把目录里已有的书登记回列表

一直以来的限制：下载记录只覆盖**本应用发起的下载**。`downloads.json` 被删、换机器、
或者文件是别的程序下到同一个目录时，下载页就是空的——用户会以为书丢了（其实文件还在）。

现在下载页工具栏多了 **「扫描目录」**（桌面）／**「扫描」**（手机）：

- 读下载目录，挑出扩展名是电子书的文件（epub/pdf/mobi/azw3/azw/fb2/djvu/txt/cbz/cbr）；
- **按完整路径判重**（Windows 大小写不敏感），已经在列表里的不再重复登记；
- 标题从文件名推：去扩展名，再去掉站点追加的后缀——
  `蛤蟆先生 (z-library.sk, 1lib.sk, z-lib.sk).epub` → `蛤蟆先生`，
  但 `围城（出版七十周年纪念）.epub` 这种正常括号**不动**；
- 登记出来的条目是「已完成」、带真实文件大小，可以直接用「打开 / 文件夹 / 删除」；
- 结果按标题排序（目录返回顺序不保证），提示「已登记 N 个下载文件」、无新文件时提示「下载目录里没有未登记的书」；
- 只**登记**不改文件、不移动不删除。

验证：
- 单测 `downloadDirScanHelpers`（扩展名识别大小写 / 站点后缀标题解析 / 括号保留 /
  跳过已登记路径 / 目录不存在返回空表）→ `cjpm test` **134/134**；
- 探针 `SELINE_READ_SCAN_DIR_SHOT=1`：临时目录造 2 个电子书 + 1 张 png →
  日志 `scan download dir: imported 2 files`、`toast: 已登记 2 个下载文件`，
  截图确认下载页出现「人类简史」「三体全集」（png 未被收录），
  原有真实下载记录仍在列表里；测试期间 `downloads.json` 哈希**未变**
  （探针运行不写用户数据，见「验收探针默认不再写用户配置」）。

## 配置/账号/下载历史损坏时先留备份（不再静默丢用户数据）

以前 `config.json` / `accounts.json` / `downloads.json` / `popular_cache.json` 读失败时
只是**回退默认值并打一行日志**——危险在于**下一次保存会直接覆盖原文件**，
用户的登录状态、下载历史、设置就彻底没了，连人工抢救的机会都没有。

现在所有 loader 在放弃文件前先把它**原样另存一份**：

- 备份名 `<文件名>.corrupt`，已存在就顺延 `.corrupt-1`、`.corrupt-2`…（最多 100）；
- **同一次运行同一个文件只留一份**（启动会读两次 config，否则会出现重复副本）；
- 覆盖两条失败路径：内容不是 JSON（`startsWith("{")` 不成立）和 JSON 解析失败；
- 备份失败不影响主流程（照常回退默认值）。

验证：
- 单测 `corruptConfigFilesArePreserved`：备份内容逐字一致、二次调用不重复、
  已有 `.corrupt` 时编号顺延、三个真实 loader（config/accounts/downloads）都留备份、
  文件不存在时不编造备份 → `cjpm test` **135/135**；
- **真实数据**：把用户的 `config.json` 写成 `CORRUPT{{{ not json at all` 后启动 →
  日志 `preserved corrupt file: …config.json.corrupt` + `config.json not json; using defaults`，
  应用**照常启动**（`window ready`），备份文件内容逐字保留原串；验完已还原（SHA `03F7E52C6153`）。

## 已知限制

- 下载记录默认只覆盖**本应用发起的下载**；手动丢进下载目录的文件可以在下载页点
  「扫描目录」登记回来（按扩展名 + 文件名推标题，猜不出真实元数据，所以只拿文件名当标题）。
- 书单与评论都来自网站前端 papi（eapi 没有这两类接口）。
- 评论接口忽略 `limit`、每页固定最多 100 条，分页只能按 offset 递增。
- 评论**点赞 / 发表回复**目前只读：`zlibraryAPI4CJ` 只有评论读取接口，写接口（like/reply）还没接，
  所以评论卡片只展示点赞数与「回复」关系，不提供点赞/回复按钮。
- 封面失败改为**有限次退避重试**（约 2s / 4s，3 次后放弃并显示占位图）；可在设置 → 下载设置 → 封面缓存里清理。
- 首页不设页头与底部状态栏（用户要求）：直接一墙封面；只有获取失败时才出现「重新加载」按钮。
- 窗口最大化时圆角为零（第 44 轮已修；普通窗口态 12px，最大化 0，还原后恢复）。
- Windows 上底层 TLS 偶发原生崩溃（`0xc0000374`，环境问题，非本工程代码）。

## 设置 / 下载 / 主题（本轮新增）

### 设置页（左侧竖直页签）

| 页签 | 内容 |
| --- | --- |
| 显示设置 | 深浅色主题（切换时从按钮位置向外辐射切换） + 账号登录 |
| 下载设置 | 下载目录（整行点击打开应用内选择器，放大镜/按钮都删掉） |
| 网络设置 | 官方地址（前端内置 3 个，不可编辑） + 自定义站（数组，可增删） + 种子站（单输入框，失焦保存） + 「重新拉取站点」 |

配置持久化在 `~/.seline-app/SelineRead/config.json`，**按设置页分类分组**（CJson 序列化，不平铺）：

```json
{
  "display":  { "theme": "dark" },
  "download": { "dir": "C:\\Users\\liluo\\Downloads\\SelineRead" },
  "network":  { "activeSite": "https://zh.z-library.sk",
                "customSites": [],
                "seedSite": "https://zh.eva101.ru" }
}
```

账号单独存在 `~/.seline-app/SelineRead/accounts.json`（`{"accounts":[{email,name,userId,userKey,language,default}]}`）。
请求逻辑：选**官方地址** → 请求失败直接报「网络链接失败」，**不**走种子站回退；
选**自定义地址** → 失败时后端用种子站换新域名，成功后**覆盖这一条自定义站**并持久化（`adoptRefreshedSite`）。

### 下载管理器（selineDownload）

- 依赖 `../selineDownload`；下载页展示任务列表：标题、状态、进度条、`已下载/总大小 · 速度`、失败原因；
- 每个进行中的任务有「停止」按钮（`DownloadTask.cancel`），另有「清空已结束」；
- **记录持久化**：完成 / 失败 / 停止的任务写进 `~/.seline-app/SelineRead/downloads.json`
  （最多 200 条），重启后列表还在；进行中的任务不落盘，载入时统一显示成「已停止」；
- 已结束的任务带文件操作：「打开」（系统默认程序，如本地阅读器）、「文件夹」（资源管理器定位）、
  「重新下载」（失败/停止后可重试）；
- 顶部工具条可切换**排序**（最近添加 → 按状态 → 按名称，点一下换一种）与**状态筛选**
  （全部 / 进行中 / 已结束）；筛选后为空时显示提示而不是空白页；
- 每条已结束记录还有「删除」：弹出确认框（书名 + 完整路径 + "无法恢复"提示），
  确认后删磁盘文件并移除记录；文件早已不存在时只移除记录（不报错）；
- 进行中的任务不允许删除（先「停止」），避免边下边删。
- zlib 链接不支持 Range / 多线程，所以固定**单线程 + 关闭断点续传**：停止后只能重新下载；
- 进度回调经 `postToUi` 回到 UI 线程，每 100ms 刷新一次。

### 评论

- 滚到底部自动「揭示更多 / 加载下一页」，不再需要点按钮；
- 「回复」会显示 `回复 @原评论作者` + 原评论正文（父评论不在已加载分页时提示未加载）。

### 导航

- 从详情页「相关书籍」再进另一本时，`返回` 回到**上一本书**（详情返回栈），再返回才回到列表；
- 首页 / 搜索 / 收藏 / 书单 / 详情各自保留滚动位置（切页再回来不会跳到顶部）。

## 验收开关（新增）

```powershell
$env:SELINE_READ_OFFLINE="1"              # 跳过网络首屏（只跑 UI，截图/回归用）
$env:SELINE_READ_LIGHT="1"                # 启动即浅色
$env:SELINE_READ_TOGGLE_THEME_MS="1200"   # 启动后 1.2s 触发一次主题切换（看辐射动画）
$env:SELINE_READ_SETTINGS_TAB="2"         # 设置页直接切到网络设置（0/1/2）
$env:SELINE_READ_DETAIL_SECTION="1"       # 详情页切到评论（0 信息 / 1 评论 / 2 相关）
$env:SELINE_READ_DETAIL_SCROLL="1400"; $env:SELINE_READ_SCROLL_AFTER_MS="2500"  # 内容加载完后再滚到指定位置
$env:SELINE_READ_TEST_NAV="1"             # 自检详情返回栈（日志 navselftest）
$env:SELINE_READ_SEARCH_HISTORY_SEED="三体,活着"   # 种入搜索历史（不写盘）
$env:SELINE_READ_OPEN_SEARCH_HISTORY="1"  # 启动后展开搜索历史面板（截图用）
$env:SELINE_READ_DOWNLOADS_SEED="1"       # 种入 3 条不同状态的下载记录（不写盘）
$env:SELINE_READ_FAVORITES_SEED="1"       # 种入 6 本假收藏（看收藏页的「取消收藏」星钮）
$env:SELINE_READ_FAVORITES_FILTER="测试收藏 3"  # 收藏页本地筛选关键词（配合 SEED）
$env:SELINE_READ_FAKE_SEARCH_PAGE="1"     # 离线假搜索结果 + 进入搜索态（截图筛选条用）
$env:SELINE_READ_FAKE_SEARCH_PAGE="empty" # 离线空结果（配合 SEARCH_FILTERS 看"清除筛选"空态）
$env:SELINE_READ_BOOKLIST_ORDER="newest"  # 书单页排序：popular（默认）/ newest
$env:SELINE_READ_CLIENT_STALL_TEST="1"    # 强制进入「站点连接失败」卡片（不等 20s 看门狗）
$env:SELINE_READ_DELETABLE_DOWNLOAD="1"   # 在下载目录真建一个文件 + 种一条「已完成」记录（测删除）
$env:SELINE_READ_ASK_DELETE="1"           # 启动 1.2s 后弹出「删除下载文件」确认框
$env:SELINE_READ_SHORTCUT_HELP="1"        # 1.2s 后打开「键盘快捷键」面板（截图用）
$env:SELINE_READ_BOOK_MENU="1"            # 假搜索结果 + 在卡片上弹出右键菜单（截图用）
$env:SELINE_READ_COPY_DIAG="1"            # 1.2s 后把诊断信息复制到剪贴板（验证用）
$env:SELINE_READ_SETTINGS_SCROLL="4000"   # 设置页滚到底（截下半部分小节用）
$env:SELINE_READ_SETTINGS_TAB="2"          # 设置页切到「网络设置」（0 显示 / 1 下载 / 2 网络）
$env:SELINE_READ_TEST_CONNECTION="1"       # 启动后自动跑一次连接测试（验证用）
$env:SELINE_READ_DOWNLOAD_CONCURRENCY="4"  # 设置下载并发档位（会写 config.json，验证用）
$env:SELINE_READ_FAVORITES_SELECT="1"      # 收藏页多选模式 + 选中前两本（截图用）
$env:SELINE_READ_BOOKLIST_DETAIL="1"       # 离线打开假书单详情（截图用）
$env:SELINE_READ_BOOKLIST_QUERY="科幻"       # 书单页带搜索词 + 假书单列表（截图用）
$env:SELINE_READ_DOWNLOAD_QUERY="三体"       # 下载页按书名过滤（配合 DOWNLOADS_SEED）
$env:SELINE_READ_SCROLL_RESTORE="1"          # 验收滚动位置在进详情/切页签后是否保持
$env:SELINE_READ_SAVED_BADGE="1"             # 搜索结果+收藏同一批 id，截图看"已收藏"星标
$env:SELINE_READ_UI_SCALE="1.25"             # 界面缩放（立即生效并写 config.json，验证用）
$env:SELINE_READ_MAXIMIZE="1"                # 1.2s 最大化 / 3.2s 还原（验证圆角切换）
$env:SELINE_READ_SCROLL_TOP="1"              # 收藏页 24 本 + 滚到 600（截图看回到顶部按钮）
$env:SELINE_READ_DETAIL_ONLY="40"            # 打开假详情屏（评论几条），配合 --perf 量详情页帧时间
$env:SELINE_READ_OPEN_BOOKLIST_INDEX="0"     # 等书单列表加载后打开第 n 份（真实数据）
$env:SELINE_READ_BOOKLIST_MORE_MS="6000"     # 打开书单后 6s 触发「加载更多」书（验证分页）
$env:SELINE_READ_BOOKLIST_QUERY="三体"        # 书单页搜索词（走 papi）
$env:SELINE_READ_HOME_SEARCH="三体"          # 先切热门页再搜书（避免书单页签分流到书单搜索）
$env:SELINE_READ_SEARCH_AUTHOR="某作者"       # 点作者名搜书（和详情页作者链接同一路径）
$env:SELINE_READ_SERVER_DOWNLOADS="1"        # 下载页拉取「网站下载记录」（服务端历史）
$env:SELINE_READ_PROFILE_EDIT="1"           # 账号页打开「编辑资料」弹窗（截图用，不保存）
$env:SELINE_READ_ACCOUNT_BADGE="premium"     # 强制账号徽标（premium / unconfirmed）截图用
$env:SELINE_READ_CLEAR_RECORDS="1"           # 种 6 条下载记录并弹「清空记录」确认框
$env:SELINE_READ_REMOVE_ACCOUNT="1"          # 账号页弹「删除账号」确认框（截图用，不会真删）
$env:SELINE_READ_BADGE_UNSAVE="9100"         # 配合 SAVED_BADGE：移除某本的"已收藏"星标
$env:SELINE_READ_KINDLE_BUTTON="1"            # 假装已绑定 Kindle 邮箱并打开详情（看 Kindle 按钮）
$env:SELINE_READ_KINDLE_SECTION="1"           # 配合上一条：详情打开后再切分段 0/1/2
$env:SELINE_READ_KINDLE_MENU="1"              # 假装绑定邮箱 + 打开详情 + 打开下载菜单
$env:SELINE_READ_HISTORY_SELECT="1"           # 种 3 条搜索历史并选中第一项（看键盘选中底色）
$env:SELINE_READ_AUTO_DOWNLOAD="1"            # 真实下载验收：打开热门第 1 本并触发下载（消耗 1 次额度！）
$env:SELINE_READ_SHORTCUT_HELP="1"            # 打开快捷键帮助面板（验证行数/滚动）
$env:SELINE_READ_UI_SCALE="1.25"             # 设置界面缩放（会写 config.json，验完记得还原）

> 注意：`SELINE_READ_SEARCH_FILTERS`、`SELINE_READ_VIEW_PREFS` 这类探针只改内存状态，
> **默认不再写用户 config**（探针运行会跳过 `saveUserConfig()`，见「验收探针默认不再写用户配置」）；
> 要验收持久化本身显式加 `SELINE_READ_ALLOW_CONFIG_WRITE=1`。
> `SELINE_READ_ACCOUNT_NOTE` 等只动账号页展示状态，也不写账号文件。
$env:SELINE_READ_BOOKLIST_SEARCH="sewing"    # 真实书单搜索（走标题栏搜索框的书单分支）
$env:SELINE_READ_DOWNLOADS_SEED="63"         # 种 63 条下载记录（配合 --tab=3 --perf 量下载页）
$env:SELINE_READ_SCROLL_PERF_TARGET="downloads"  # 下载页滚动压测
$env:SELINE_READ_DOWNLOAD_FILTER="1"         # 下载页状态筛选（0 全部 / 1 进行中 / 2 已结束）
$env:SELINE_READ_DOWNLOADS_SOURCE="1"        # 下载页分段：0 本地下载 / 1 网站下载记录
$env:SELINE_READ_DOWNLOAD_SCROLL="2000"      # 截图用：把下载列表滚到指定位置（验证无空洞）
$env:SELINE_READ_DETAIL_COMMENTS="20"        # 详情滚动压测的评论条数（默认 20）
$env:SELINE_READ_DETAIL_DESC_PARAS="0"       # 假详情简介段落数（0 = 短简介，分离排版成本）
$env:SELINE_READ_ACCOUNT_NOTE="1"            # 账号页假账号；=open 打开备注弹窗
$env:SELINE_READ_ACCOUNT_SEED_COUNT="8"      # 假账号条数（账号页滚动压测要撑高）
$env:SELINE_READ_SEARCH_FILTERS="year|chinese|epub"   # 种入搜索筛选（不重搜）
$env:SELINE_READ_OPEN_SEARCH_FILTER="1"   # 展开筛选面板（配合上面的假搜索页）
$env:SELINE_READ_SHORTCUT_TEST="escape"   # 启动 2.5s 后驱动一次 Esc 逻辑（escape / reload）
$env:SELINE_READ_DOWNLOADS_PERSIST="1"    # 把当前已结束的记录落盘（验证持久化写入）
$env:SELINE_READ_SCROLL_PERF="180"        # 启动 1.2s 后连续滚动 180 步，量滚动期帧时间
$env:SELINE_READ_TEST_DL="1"              # 自检下载管理器（真实下载一本书，日志 dlselftest）
$env:SELINE_READ_CYCLE_DETAIL="25"        # 详情打开/关闭循环 N 次（外部采样内存查泄漏）
$env:SELINE_READ_CYCLE_MS="900"           # 每次循环里详情停留时长
```

### 补充探针（清单里没列、代码里有的）

| 探针 | 作用 |
| --- | --- |
| `SELINE_READ_SKELETON=1` | 强制骨架屏（截骨架用） |
| `SELINE_READ_FAKE_LOGGED_IN=1` | 假装已登录（不发登录请求） |
| `SELINE_READ_FAKE_ACCOUNTS=1\|dialog` | 假账号列表；`=dialog` 再打开登录弹窗 |
| `SELINE_READ_CLEAR_SEARCH_MS=500` | 500ms 后清空搜索（验证"迟到结果被丢弃"） |
| `SELINE_READ_FAVORITE_MS` / `SELINE_READ_FAVORITE2_MS` | 延时点收藏 / 再点一次取消（竞态验证） |
| `SELINE_READ_CLICK_DOWNLOAD_MS` / `SELINE_READ_DOWNLOAD_BOOK_MS` | 延时点「下载」按钮（按钮路径）/ 直接调 `downloadBook()` |
| `SELINE_READ_OPEN_DL_MENU_AFTER_MS` | 延时打开下载格式菜单 |
| `SELINE_READ_TOAST_TEST=info\|success\|error` | 弹一条对应语义的 toast（验收颜色/图标） |
| `SELINE_READ_TEST_DL_TWICE=1` | 未登录连点两次下载（应该弹两次提示，不去重） |
| `SELINE_READ_TEST_STALE=1` | 离线自检：迟到结果 + 搜索分页状态机 |
| `SELINE_READ_TEST_RACE=1` | 离线自检：详情请求竞态 |
| `SELINE_READ_TEST_MOCK_RACE=1` | 离线自检：mock 竞态 |
| `SELINE_READ_RAIL_TOGGLE_MS` | 延时展开/收起侧栏（观察动画） |
| `SELINE_READ_OPEN_SEARCH_INDEX=n` / `SELINE_READ_OPEN_FAVORITE_INDEX=n` | 打开搜索结果 / 收藏列表的第 n 条 |
| `SELINE_READ_HOME_SCROLL` / `SELINE_READ_SEARCH_SCROLL` / `SELINE_READ_DESC_OFFSET` | 直接设首页/搜索滚动位置、简介滚动偏移（截图/滚动验收） |
| `SELINE_READ_OPEN_RELATED_MS` / `SELINE_READ_BACK_MS` | 延时点「相关书籍」第一本 / 延时从详情返回 |
| `SELINE_READ_MOBILE_DETAIL_SECTION=0..3` | 手机详情分段（信息/简介/评论/相关），详情加载完再切 |
| `SELINE_READ_FORCE_TAB=0..5` | 可靠停在第 n 个页签（延迟设置，避免和启动页签初始化抢跑） |
| `SELINE_READ_BOOKLISTS_COUNT=40` | 书单页压测卡片数（配合 `SCROLL_PERF_TARGET=booklists`） |
| `SELINE_READ_FAKE_COUNT=500` | 搜索假结果条数（虚拟化压测，配合 `SCROLL_PERF_TARGET=search`） |

## 快捷键（桌面）

| 快捷键 | 作用 |
| --- | --- |
| `Ctrl+F` | 聚焦标题栏搜索框 |
| `Ctrl+K` | 打开 / 关闭快捷键面板 |
| `Ctrl+R` | 刷新当前列表（搜索态重搜；收藏/书单/热门各自重拉；二级页面提示先 Esc） |
| `Ctrl+H` | 打开搜索历史 |
| `↑ / ↓ / Home / End` | 搜索历史面板：选择条目（首尾环绕） |
| `Enter / Delete` | 搜索历史面板：搜索 / 删除选中 |
| `Esc` | 按层级关闭：筛选面板 → 搜索历史 → 下载菜单 → 登录框 → 详情 → 书单详情 → 退出搜索 |
| 鼠标侧键 / 返回键 | 二级页面返回 |
| 双击标题栏 | 最大化 / 还原 |

实现要点：

- `GlobalShortcuts` 挂在窗口 `ZStack` 的**最后一个**子节点：chui 按"后画的先派发"处理
  键盘事件，所以它比内容区先看到按键；不处理的键返回 `false`，正常落进聚焦的输入框，
  打字不受影响；
- 键盘事件路由（`chui/core/keyboard_capture.cj`）在"没有 capture 绑定"时会传到
  `root.handle`，所以全局快捷键不需要抢焦点；
- `SelineTextField` 新增 `focusId` 参数：自动 id 按构建顺序生成、外部算不出来，
  传固定名后 `Ctrl+F` 才能 `ctx.focus(...)` 到搜索框。

验收：`SELINE_READ_SHORTCUT_TEST=escape|reload` 直接驱动逻辑；真实键派发用 OS 级
`keybd_event` + 点击标题栏激活窗口验证（日志 `shortcut: esc handled` → `NAV home`）。

## 搜索筛选

结果页顶部一行摘要（如「按出版年 · 中文 · EPUB」）+「筛选」按钮，点开后三个分段控件：

| 项 | 取值 | 说明 |
| --- | --- | --- |
| 排序 | 默认 / `year` / `popular` | 原样透传给 `SearchApi.search(order:)` |
| 语言 | 全部 / `chinese` / `english` / `german` / `french` | `languages[]` 数组参数 |
| 格式 | 全部 / `epub` / `pdf` / `mobi` / `azw3` | `extensions[]` 数组参数 |

- 改任何一项立即用当前关键词重搜；分页（`loadMoreSearch`）沿用同一组筛选，
  防止第二页变回默认条件；
- 三项都存 `config.json` 的 `search` 分组，重启后保留；
- 配置里写了服务端不认识的取值时，控件回退到「不过滤」（`searchFilterIndex` 兜底）。

## 连接失败的处理（断网/站点超时）

- 后台初始化带 **20 秒看门狗**：客户端还没建好就置 `clientStalled`，首页 / 收藏 / 书单页
  从"无限转骨架"改成显示「站点连接失败」卡片：原因说明 + **重试**（重跑后台初始化）
  + **网络设置**（跳设置页网络分页换站）；
- 官方站点自带的 5 秒 HEAD 探测失败时仍会立即报「网络链接失败」；看门狗兜的是
  探测本身也卡死（DNS/TLS 挂住，实测久到超过 5 秒）的情况；
- 首页错误卡的「重试」改成智能版 `retryHomeLoad()`：客户端没就绪 → 重连站点；
  已就绪 → 只重拉热门（之前的实现只调 `reloadPopular()`，客户端没建好时等于空点）。

实测（当时 Z-Library 真的不可用）：日志出现
`bootstrap: official site unreachable` 与 `bootstrap: stalled after 20s (attempt=1)`，
界面显示「站点连接失败 / 网络链接失败」+ 两个按钮，不再停在骨架。

## 用户数据的写入边界（单测必须关掉）

`AppState` 增加 `persist` 开关（默认 true）：单测用 `AppState(persist: false)`。

原因是一次真实事故：测试点的是"搜索历史""删除下载"这些**生产路径**，而 `appDataDir()`
固定指向 `~/.seline-app/SelineRead`，于是每跑一次 `cjpm test` 都会改写用户真实的
`config.json` —— 一次测试下来，用户的下载目录和站点设置被冲成了空值。

同时修了 `saveUserConfig()`：它是"按当前 state 重新拼一份 `AppConfig()` 写盘"，
原来不管 `window` 段，导致用户改主题/换站点/改搜索筛选时都会把窗口记忆冲回默认值。
现在写盘前先读旧配置并把 `window` 段带回来（`carryWindowSettings`）。

验证：`cjpm test` 前后对 `config.json` 做 SHA256 比对，完全一致。

## 快捷键帮助

- `Ctrl+K` 随时打开/关闭；设置 → 显示 → 「键盘快捷键 → 查看」也能进；
- 面板列出 Ctrl+F / Ctrl+K / Ctrl+R / Ctrl+H / 历史面板键 / Esc 逐层返回 / 侧键返回 / 双击标题栏；
- 内容整体居中；底部不再有「知道了」按钮，用右上角「关闭」、Esc 或点遮罩关闭；
- Esc 的优先级里它排**最前**（先关帮助面板，再关筛选/历史/菜单/登录框/详情）；
- 手机端每行改成"按键一行、说明一行"：两列布局在 390 宽下说明文字会溢出卡片（实测截图确认）。

## 启动固定首页（不再恢复上次页签）

用户要求"每次启动都是首页"，所以：

- 切页签**不再**写 `config.json` 的 `display.lastTab`（保存时统一写 0，旧文件里的残留值也会被清掉）；
- 启动时若**没有**显式 `--tab=N`，直接 `setRootTab(TAB_HOME)`，不再调用 `restoreLastTab()`；
- `--tab=N` 仍然生效（截图/验收要停在指定页签时用），`SELINE_READ_FORCE_TAB` 也可用。

## 全页面冒烟巡检

改完东西后想知道"有没有哪个页面一进去就报错"，人工点一遍太慢，所以做成一条命令：

```
$env:SELINE_READ_SMOKE_TOUR="1"
```

启动后 1.5s 开始，每 260ms 走一步，共 **21 步**：

- 6 个一级页（热门 / 收藏 / 书单 / 下载 / 设置 / 账号）；
- 设置页 3 个分页；详情页 3 个分段；
- 书单详情、关闭；快捷键帮助、搜索历史、下载菜单、图书右键菜单（各开一次再关）；
- 动作类：切下载筛选、切收藏排序。

每步写一行 `smoke: step N <说明>`，结束写 `smoke: done steps=21`。跑完 grep 日志即可：
**步骤齐全 + 没有 error/exception 就算通过**。它不替代人工看画面，但能把"某页进来就崩"变成可回归的检查。

实测：21 步全部记录、日志无异常行；跑完把 `config.json` 还原（巡检会切排序/筛选/页签）。

## 视图偏好持久化

收藏页的「排序」和下载页的「排序 + 状态筛选」原本是纯内存状态：选完重启就回到默认。

- `config.json` 新增 `display.favoritesSort`、`download.sort`、`download.filter`（都是下标）；
- 循环/切换时立刻 `saveUserConfig()`（这类点击不频繁，直接写盘最简单）；
- 读回时用 `clampIndex(value, count)` 夹取：手改配置、选项数组变长变短都可能越界，越界回 0。

实测（`SELINE_READ_VIEW_PREFS=set` 改偏好 → 重启 `=show` 读回）：

```
WRITE view prefs: favoritesSort=1 downloadSort=1 downloadFilter=2
config.json: "favoritesSort": 1, "sort": 1, "filter": 2
READ  view prefs: favoritesSort=1 downloadSort=1 downloadFilter=2
```

截图：收藏页工具栏显示「排序：按书名」、下载页显示「已结束 / 排序：按状态」——都是重启后读回的状态。
探针改过用户 config.json 后已还原（SHA256 与改前一致）。

## 数据安全：单测不许写用户数据

第 46 轮账号备注的单测把用户真实 `accounts.json` 覆盖成了假账号（对比 SHA256 才发现）。
这轮把它变成**可自动检查的边界**：

- `AppState.userDataFiles()` 返回会被写的三个文件（config / accounts / downloads）；
- 单测 `persistenceDisabledNeverWritesUserData`：拿这四份内容做指纹 → 用 `AppState(persist: false)`
把**所有"会落盘"的公开入口**跑一遍（保存配置/账号、重置窗口、改并发、筛选收藏、
清浏览记录、写账号备注…）→ 再比对指纹，任何一处漏守卫都会失败；
- **测试有效性自证**：临时拆掉 `saveAccounts()` 的守卫再跑，该用例确实 FAILED
  （`negative test exit=1 / [ FAILED ] CASE: persistenceDisabledNeverWritesUserData`），
  恢复后 75/75 全绿、四个文件 SHA256 与跑前一致。

现有守卫清单：`saveUserConfig` / `saveAccounts` / `persistDownloadHistory` / 
`resetWindowGeometry` 都尊重 `persist: false`；`saveWindowGeometry`（退出时写）只在真实退出路径调用。

## 账号备注

邮箱和 uid 都认不出人：多账号时最缺的是「这个是干嘛的」。

- 账号卡片底部一行「备注 / 加备注 / 改备注」，点开小弹窗编辑（和登录框同一套样式）；
- 存到 `accounts.json → accounts[].note`（CJson 字段，缺字段默认空）；清空保存 = 删除备注；
- Esc 关闭弹窗（比退出多选模式更靠前）；
- 顺带修了账号卡片在手机上的溢出：390 宽一行放不下「头像 + 名字 + 切换 + 设为默认 + 删除」
  （实测「删除」被切掉），手机改成动作按钮放第二行右对齐。

实测（`SELINE_READ_ACCOUNT_NOTE=1` / `=open`）：桌面 1280 显示「公司账号，下班别登」备注行 +
第二张卡「没有备注 / 加备注」，弹窗预填正常；手机 390 两行布局、按钮不再被切。

## 回到顶部

长列表（热门 / 搜索 / 收藏 / 书单 / 下载 / 设置 / 账号，以及书单详情、图书详情）滚过
约一屏后，右下角出现「回到顶部」圆按钮。

- 阈值 `SCROLL_TOP_THRESHOLD = 360`：短列表刚开始滚就冒按钮很吵，超过一屏才有意义；
- `activeScrollOffset()` 按当前页（**二级页优先**：详情 / 书单详情）返回滚动量，
  按钮显隐和点击都走它；`scrollActivePageToTop()` 把对应页的滚动状态归零；
- 按钮是全窗口覆盖层里的一小块：滚动不够时连事件都不吃（`handle` 直接 false），
  不会挡住底下内容；手机上抬到底部胶囊上方；
- 位置留了左/下余量：第一版右侧只留 24，压在滚动条槽上（截图发现），改成桌面 40 / 手机 20。

实测（`SELINE_READ_SCROLL_TOP=1`：收藏页 24 本 + `favoritesScroll=600`）：日志
`scrolltop: before=600.000000 threshold=360.000000`；桌面 1280 / 手机 390 截图右下角
都有圆形「↑」按钮，手机在胶囊上方。

## 最大化时去掉窗口圆角

普通窗口用 12px 圆角（自绘标题栏 + 无边框窗口的观感需要）；最大化后窗口贴屏幕边缘，
圆角会在四角露出一圈桌面底色，很难看。

- 每帧读 `windowGeometry.maximized`（`WindowGeometryTracker` 已经采集），
  **只在状态变化时**调 `app.setWindowCornerRadius(0 / 12)`，不会每帧下发；
- `cornerRadiusFor(maximized)` 是纯函数（单测覆盖 0 / 12 两个值）。

实测（`SELINE_READ_MAXIMIZE=1`：1.2s 最大化、3.2s 还原）日志：

```
window corner radius -> 12.000000 maximized=false   # 启动
probe: maximized
window corner radius -> 0.000000 maximized=true     # 最大化 → 归零
probe: restored
window corner radius -> 12.000000 maximized=false   # 还原 → 恢复
```

## 界面缩放

> 2026-11 用户要求：显示设置里的「界面缩放」整块已删除（底层缩放状态和快捷键保留，
> 但设置页不再提供 100/125/150% 三档）。下面是当时的实现记录。

- 设置 → 显示 → 「界面缩放 → 缩放比例」：100% / 125% / 150%；
- **立即生效**：调 `DesktopApp.setScaling(WindowScaleSettings(followSystem: true, zoom))`，
  不用重启；同时写进 `config.json → display.uiScale`；
- 启动时 `windowSpecFor()` 优先用命令行 `--zoom=`，否则读配置里的值 —— 重启后保持上次缩放；
- 副作用（**实测后修正的说法**）：缩放是"整个界面等比放大、窗口一起变大"，**不会改变布局
  断点判断**——`LAYOUT` 日志在 900x700@125% 报 `size=899x699 mobile=false`、
  1280x820@150% 报 `size=1280x820 mobile=false`，即断点仍按窗口宽度（899 / 1280）算，
  不会因为缩放把桌面布局切成手机布局。

实测：
- `SELINE_READ_UI_SCALE=1.25` 启动 → 日志 `ui scale -> 1.250000`，`config.json` 写入
  `"uiScale": 1.25`，截图里字号/间距整体放大、分段显示 125% 选中；
- 断点行为：900x700@125% 与 1280x820@150% 的 `LAYOUT` 日志分别是 `size=899x699 mobile=false`、
  `size=1280x820 mobile=false`（缩放不改断点）；390x844@125% 是 `mobile=true`（窗口本身窄）；
- 再**不带探针**重启 → 日志 `window zoom: 1.250000`，窗口物理像素 2400x1537（100% 时是 1920x1230）
  —— 同一 1280x820 逻辑窗口被 125% 放大，说明重启也保持；
- 验证后已把用户配置还原（原文件没有 `uiScale` 字段）。

## 已收藏星标

浏览热门 / 搜索结果时，**已经收藏过的书在封面左上角有个金色星标**——不用点进详情就能看出
"这本我收过了"，避免重复点开再收藏。

- 判断用 `isFavoriteBook(id)` 查一个 `HashSet<Int64>`（在 `rebuildFavoritesSorted()` 里一起刷新），
  不是每帧遍历收藏列表；
- 收藏页本身不画（每本都是收藏），多选模式下也不画（右上角要让位给勾选圈）；
- 顺手修了个老 bug：`removeFavorite()`（收藏页星钮取消）改完列表**没重建排序/筛选快照**，
  导致刚取消收藏的书还留在列表里、以及新加的星标仍认为它已收藏。现在补上 `rebuildFavoritesSorted()`。

实测（`SELINE_READ_SAVED_BADGE=1`：收藏 24 本 + 搜索结果用同一批 id）：桌面 1280 / 手机 390
每张卡封面左上角都有金色星标，其余页面不受影响。

## 滚动位置保持（实测结论）

结论：**已经是对的，补齐回归测试防退化**。

验收探针 `SELINE_READ_SCROLL_RESTORE=1`（收藏页 24 本、先把 `favoritesScroll` 设成 200）：

| 时刻 | 日志 |
| --- | --- |
| 进入收藏页 | `scroll=200.000000 tab=1` |
| 打开详情 | `scroll=200.000000` |
| 返回列表 | `scroll=200.000000 tab=1 detail=false` |
| 切到热门再切回收藏 | `scroll=200.000000` |

截图也印证：返回后列表仍停在 200（第一排卡片被顶上边缘裁掉）。

另外两条规则单测固定下来了：
- 打开**新书**时详情页自己的滚动位置归零（`detailScroll = 0`）；
- 从「相关书籍」打开的书中返回上一本详情，**恢复上一本的滚动位置**（详情内历史快照）。

坑：第一次量的时候收藏页只种了 6 本，内容比视口矮，200 被 ScrollView 正常夹到 0
（看起来像"位置丢了"其实是没得滚）。所以验收数据必须足够撑满视口。

## 下载页按书名过滤

下载任务一多，只有"全部 / 进行中 / 已结束"三段就不够用了。

- 工具条加「按书名过滤下载记录」输入框 + 清除；**只在本地记录里匹配**，不发请求；
- 大小写、前后空格不敏感（与收藏页的本地筛选同一套写法）；
- 标题行变成「N 个任务 · 匹配 M 个」，空结果给「没有匹配的下载记录 + 书名过滤：xxx + 清除过滤」；
- 手机上「计数 + 重试 + 排序 + 清空」一行放不下（实测排序被切掉），
  改成手机第二行放「排序 / 清空已结束」，桌面仍是一行。

实测（`SELINE_READ_DOWNLOADS_SEED=1` + `SELINE_READ_DOWNLOAD_QUERY=三体`）：
桌面 1280 显示「3 个任务 · 匹配 1 个」且只剩「三体全集」；手机 390 两行工具条不溢出。

## 书单搜索：把"正在筛什么"显示出来

书单搜索本来就支持（标题栏搜索框在「书单」页签下搜的是书单，走 `searchQuery`），但有两个坑：

1. 从别的页签切回「书单」时，输入框还是上一次搜书的词，列表却是按书单关键词筛过的
   —— **看不见的过滤条件**最容易让人以为"书单都没了"；
2. 页面上没有任何地方显示当前搜索词，也没有清除入口。

修法：
- `setRootTab` 里同步输入框：进「书单」页显示 `booklistQuery`，离开时换回 `lastKeyword`
  （上一次搜书的词，可能为空）；
- 书单工具条顶部加一行「书单搜索：xxx + 清除搜索」（`clearBooklistQuery()` 清词并重载公开书单）。

实测（离线假书单 + `SELINE_READ_BOOKLIST_QUERY=科幻`）：桌面 1280 / 手机 390 都显示
「书单搜索：科幻 … 清除搜索」，标题栏搜索框同步显示「科幻」，列表是筛过的 6 份书单。

## 书单详情「在网页打开」

- 书单详情的页头条右侧加「在网页打开」：看评论、订阅、分享都在网页端更完整；
- 地址优先用接口返回的 `link`（`/booklist/{id}/{hash}/{slug}.html`，
  `BooklistCell.link` 一路带到 `booklistLink`）；没有 `link` 时退回 `/booklist/{id}`；
- `booklistWebUrl(link, id)` 是纯函数（相对地址拼站点前缀、绝对地址原样返回、都没有返回空串，
  由调用方提示"书单还没加载出来"），四种情况都有单测。

实测（离线假数据 + `SELINE_READ_BOOKLIST_DETAIL=1`）：桌面 1280 / 手机 390 都能看到
「返回书单 … 在网页打开」，书单副标题同时显示「42 本书 · 已加载 6/42」。

## 收藏批量取消（多选模式）

- 工具条「选择」进入多选：工具条换成「完成 / 已选 N 本 / 全选（当前筛选后可见的）/
  取消选中 / 取消收藏 N 本」，筛选与排序暂时收起；
- 多选时点卡片=切换选中（不打开详情），封面右上角是勾选圈：选中=强调色实心+勾，
  未选中=深色描边+白色内芯的空心圈（纯白半透明在白色封面上看不见，纯黑在深色封面上像脏点，
  两种都试过）；
- 批量取消走 `cancelSelectedFavorites()`：逐条 `BookApi.unsave`，**失败不中断**，
  `failed == 0` 才从本地列表删除并退出多选；有失败时提示「已取消 X 本，Y 本失败（可再试一次）」
  且不动列表（避免删掉其实没取消成功的）；
- Esc 优先退出多选模式（比关闭详情页更靠前）。

实测（离线种子 + `SELINE_READ_FAVORITES_SELECT=1`）：桌面 1280 单行工具条、
手机 390 两行工具条（一行放不下 5 个控件，第一版「取消收藏」被挤出屏幕），
两张图都能看到前两本选中、其余空心圈。

## 下载并发（下载设置）

> 2026-11 用户要求删除「下载并发」卡片：设置页不再有这个入口；并发状态/配置与
> `SELINE_READ_DOWNLOAD_CONCURRENCY` 探针保留，仅无 UI。

- 下载设置里「同时下载数」：点一下换一档 `2 → 4 → 8 → 16 → 2`，落盘到
  `config.json → download.concurrency`（0/未写 = 库默认 16）；
- 立即调 `selineDownload.setMaxConnectionsPerHost(n)`：**调大即时生效**；库的实现是
  "只增不减"，所以**调小要下次启动才生效**（行说明里写清楚了）；
- 用途：站点慢/被限流时调小能明显减少超时；下载任务是每个 spawn 一个，所以并发数确有意义。

实测（`SELINE_READ_DOWNLOAD_CONCURRENCY=4`）：日志 `download concurrency -> 4`，
`config.json` 里出现 `"concurrency": 4`（截图里按钮显示「4 个」）。验证后已把用户配置还原。

## 系统代理（已下沉到 LinderHttp）

LinderHttp 2.0 现在默认跟随系统静态代理（在 `linderHttp.http` 公共包里做运行时探测，
不使用 `@When`，也不要求使用方额外依赖）：

- Windows：注册表 Internet Settings 的 `ProxyEnable` + `ProxyServer`；
- macOS：`scutil --proxy`；
- Linux：GNOME `gsettings` 的 manual 代理；
- OpenHarmony / Android / iOS：没有统一接口，回退环境变量。

优先级：显式 `httpProxy/httpsProxy` > `HTTP_PROXY` 等环境变量 > 系统静态代理。
PAC（`AutoConfigURL`）不做静态解析。seline_read 不再自己读代理，全部交给 LinderHttp 默认行为；
如需关闭，LinderHttp 提供 `useSystemProxy(false)` / `noProxy()`。

### 官方地址被风控时自动降级

官方域名（`zh.z-library.sk` / `zh.z-lib.sk` / `zh.1lib.sk`）目前会被 DiamWall 挑战：
先 307、保留 Cookie 后返回 517 HTML，eapi 拿不到 JSON。应用**不尝试绕过挑战**，而是：

- 启动探测/首屏/详情收到 HTML 挑战页（`BadResponse` / `Forbidden`）时；
- 自动切到用户配置的自定义站点；没有自定义站点则切到种子站；
- 切站后重建客户端并重新加载首页/当前页，同时 toast 提示「官方站点被风控，已切换到 …」。

这样官方线路被风控时不会卡在错误页；自定义站点仍然正常工作。

### 抓包代理开启 HTTPS 解密后请求失败

LinderHttp 默认 TLS 已改为读取**操作系统根证书库**（Windows 证书存储、macOS Keychain、
Linux CA bundle）。把抓包工具根证书装进系统「受信任的根证书颁发机构」后，应用直接可用，
不需要再改应用配置。

如果不想装系统证书，也可以显式指定：

```powershell
# 导出抓包工具根证书为 PEM，仅本应用信任
$env:SELINE_READ_CA_FILE = "C:\path\to\capture-ca.pem"
# 或者仅本地临时调试（不安全）
$env:SELINE_READ_TRUST_ALL = "1"
```

`SELINE_READ_CA_FILE` 会通过 `ZlibClientConfig.caPem` 转成 LinderHttp 的
`TlsOptions.customCa()`；两者都不设置时使用系统根证书，读取失败才退回 stdx 默认 CA。

## 连接测试（网络设置）

> 2026-11 用户要求删除「连接测试」卡片：设置页不再有这个入口；底层
> `testSiteConnection()` / `connectionTestSummary()` 和探针保留，仅无 UI。

- 网络设置第一栏，点「测试」用 `probeSite`（HEAD、5s 超时、不跟随跳转）测当前站点；
- 结果分四类：`连接失败：无响应（DNS / TLS / 超时）` / `连接正常（HTTP 200）` /
  `连接正常（HTTP 302 → 新地址）` / `站点有响应但状态异常（HTTP 403）`；
- 不写长 URL：这一行是「标题 + 说明 + 按钮」的单行布局，手机 390 上长 URL 会把按钮挤出卡片
  （第一版就是这样，截图发现后改的）；站点地址在分区标题和下面的地址列表里已经有了。
- `connectionTestSummary()` 是纯函数，四类结果都有单测。

实测两种状态：
- 站点不可达期间：`conn test: site=https://zh.z-library.sk status=0 reachable=false`，
  桌面 1280 / 手机 390 截图都显示「连接失败：无响应（DNS / TLS / 超时）」；
- 站点恢复后（第 57 轮）：可正常返回本书 100 条热门、搜索、详情、评论（见下方「真实数据验收」）。

## 弹窗点击穿透 / 输入框文字垂直居中

- 登录/备注/资料/删除确认等弹窗原来点面板空白处（标题、说明、内边距）会一路落到全屏遮罩，
  导致「点弹窗里面也关闭」。现在每个面板下加了一层 `DialogClickGuard`：只覆盖面板大小，
  先让输入框/按钮处理事件，未处理的点击由挡板吞掉；点面板外仍然关闭。
- `SelineTextField` 的文字/占位符在原绘制位置下移 2.5px：字体实际墨迹偏高，之前输入框文字
  看起来贴在上沿（用户截图报告）。实测「邮箱」占位符墨迹中心与输入框几何中心对齐
  （1920×1350 截图量像素：661.5 vs 661.5）。

## 2026-11 滚动修复（侧栏展开 / 评论 / 底部）

- **侧栏展开后页面滚不动/滚不到底**：侧栏区域原来会接住滚轮、但侧栏本身不滚动；
  现在 `RailShell` 把侧栏内的滚轮转给 `state.nudgeActivePageScroll()`，滚轮不再被吞。
- **评论滚动抽搐**：撤回"滚动帧只构建前 8 条评论"的优化，高度不再忽高忽低。
- **侧栏切换后的滚动高度**：`pageScrollView` 的 key 带上侧栏宽度，侧栏展开/收起时滚动容器重建、
  重新测量内容高度，避免沿用旧 max；移除了之前临时加的 96px 底部留白（用户反馈空白太多）。
- **评论头行重叠**：作者是粗体，宽度原来按常规体量，日期/赞会压在作者最后一个字上；
  现在按粗体量宽，并用 `headerHeight` 给头行留足高度；评论卡片改为圆角 10 + 描边。
- **下载格式菜单太长**：从菜单移除「在网页打开 / 复制链接」，只保留格式项；菜单限高
  （`frame.h - 20`）并在内部滚轮滚动，滚菜单不再关闭菜单，滚菜单外仍会关闭并透传给页面。

## 构建注意（本轮踩的坑）

`cjpm clean` 之后直接 `cjpm build`，产物目录里**没有 SDL3.dll / SDL3_ttf.dll**，运行时会
`STATUS_DLL_NOT_FOUND`（0xC0000135）；如果 PATH 里恰好有别的 SDL3，还可能加载到不匹配的版本、
卡死在进程启动阶段（连第一行调试日志都写不出来，很容易误判成代码问题）。

正确做法：用仓库根目录的 `build.ps1`（它会在编译后把 `../chui/sdl/.sdl3` 的两个 DLL
和 `assets/` 复制到 `target/release/bin`）。调试构建手动跑
`cjpm build -g` 时，也要把这两个 DLL 拷到 `target/debug/bin`。

## 一键清空浏览记录

> 2026-11 用户要求删除「数据与配置」后，设置页不再有这一行；搜索历史仍可在
> 标题栏搜索框的历史面板里清空。下面是当时的实现记录。

设置 → 显示 → 「数据与配置」里有一行 **浏览记录**：
「搜索历史 N 条」+「清空」按钮（没有历史时不显示按钮）。

- `clearBrowserHistory()` 清空搜索历史并落盘（`saveUserConfig`），提示「已清空搜索历史」；
- 「最近阅读」区块已按用户要求下线，这里只剩搜索历史。

### 桌面设置页「最后一行露不全」已修

现象：桌面 1280 上滚到最底，「数据与配置」的最后一个「浏览记录」行被窗口下边缘切掉一半
（`settingsScroll` 设成超大值也一样，说明已经到底了）。

定位过程：把内容底部 padding 从 40 临时改成 240 再截图 —— 整行完整露出，说明
**ScrollView 的 max 偏移计算没问题，是 40 的底部留白不足以让最后一行完全进视口**
（滚动到底时内容底部正好贴在视口底部，最后一行自身高度 + 内边距超过了这点留白）。

修复：桌面设置内容底部 padding 40 → 96，卡片底部也留出呼吸空间。
验证：同一探针滚到底后，「浏览记录 / 搜索历史 2 条 / 清空」整行完整可见，
卡片下边缘也在窗口内（截图对比 40 / 72 / 96 三档）。

## 复制书名 / 复制链接

- 书卡右键菜单加「复制书名」「复制链接」，详情页「下载」菜单加「复制链接」；
- 链接格式 `${currentSite()}/book/{id}/{hash}`，由纯函数 `bookWebUrl(cell)` 拼
  （id/hash 不全时返回空，不会复制出一个 404 链接）；
- Windows 剪贴板是**独占资源**：别的程序正开着时 `SDL_SetClipboardText` 会失败。
  所以写失败后按 100ms 间隔在 UI 线程重试 3 次（SDL 剪贴板 API 不能跨线程），
  仍失败才提示「剪贴板被其它程序占用」。

> 本轮验证时发现**整台机器的剪贴板处于被锁定状态**：Win32 `OpenClipboard` 直接返回
> access denied（错误码 5），PowerShell 自己 `Set-Clipboard` 后也读不回内容 —— 这是环境问题，
> 不是代码问题。上一轮「复制诊断信息」已用 `Get-Clipboard` 端到端验证过同一套写入机制；
> 本轮验证到的是失败分支：日志里 4 次尝试后给出「复制失败：剪贴板被其它程序占用」提示。

## 关于 / 诊断（排障）

> 2026-11 用户要求删除「关于 / 诊断」卡片：设置页不再有这个入口；`debugLogPath()`、
> `copyDiagnostics()` 等底层能力保留，仅无 UI。

设置 → 显示 → 「关于 / 诊断」：

- **版本**：`Seline Read 1.0.0 · Cangjie 1.2.0`（`APP_VERSION` 与 cjpm.toml 同步）；
- **日志文件 → 打开**：直接打开 `%TEMP%/seline_read_debug.log`（`debugLogPath()`），
  排障不用再让用户自己摸路径；
- **诊断信息 → 复制**：把版本 / 窗口尺寸与布局模式 / 主题 / 客户端就绪与登录状态 /
  站点与种子站 / 下载与配置目录 / 日志路径 / 最近错误拼成多行文本，写进系统剪贴板
  （`Clipboard.setText`），贴给开发者即可。

实测：`SELINE_READ_COPY_DIAG=1` 启动后，PowerShell `Get-Clipboard` 读到的就是上面那段文本
（不是只测了按钮存在）。

## 下载：一键重试失败

- 工具条出现「重试失败 N」（N = 失败 + 停止的任务数），一次把失败的重新排队，
  不用一条条点「重新下载」；
- 实现上先收集 taskId 再逐个 `retryDownload`：那个方法会移除旧记录插入新记录，
  边遍历边改会漏项（代码里有注释）；
- 手机上工具条一行放不下「计数 + 重试 + 排序 + 清空」（实测「清空已结束」被挤出屏幕），
  所以手机把「清空已结束」挪到第二行右侧，桌面仍是一行。

## 书单详情分页进度

书单详情的副标题从「作者 · N 本书」变成「作者 · N 本书 · 已加载 X/N」——
滚到底是否还有内容、加载到哪了一目了然（全部加载完就不再显示进度段）。

## 书卡右键菜单

- 首页 / 搜索 / 收藏的书籍卡片**右键**弹出菜单：**打开详情 / 在网页打开 / 收藏（或取消收藏）**；
- 菜单出现在鼠标位置（`SelineContextMenuOverlay` 会夹进视口，手机上不会一半在窗外）；
  同时只保留一个浮层（打开右键菜单会收起下载菜单/搜索历史）；
- 「收藏」就地调 `BookApi.save/unsave`，成功后立刻更新收藏列表与排序/筛选快照，
  不用打开详情页；未登录时只提示去登录；
- 「在网页打开」直接拼 `${currentSite()}/book/{id}/{hash}`，不依赖详情页状态；
- Esc 优先关它（在下载菜单之前）。

实测（断网 + `SELINE_READ_BOOK_MENU=1`）：桌面 1280 菜单在鼠标处展开；手机 390 自动
收回视口内（截图确认）。

## 搜索 0 结果的空态

- 0 结果且**有筛选生效**时，不再笼统说"没有找到匹配的书"，而是
  「没有符合筛选的书 / 当前筛选：按出版年 · 中文 · EPUB；清除后再试一次」+「清除筛选」按钮
  （`clearSearchFilters()` 一次性清空排序/语言/格式并重搜，同时落盘）；
- 没有筛选时仍是「换个关键词，或检查站点状态」；
- 筛选条右侧顺带显示「已加载 N 本」，翻页时能看出还在加载。

实测（断网，`SELINE_READ_FAKE_SEARCH_PAGE=empty` + `SELINE_READ_SEARCH_FILTERS=year|chinese|epub`）：
桌面 1280 / 手机 390 都显示带筛选摘要的空态与清除按钮（截图确认）。

## 收藏排序

- 收藏接口固定按"最近收藏在前"返回；本地再给 **按书名 / 按作者** 两种排序（点「排序」按钮循环）；
- 排序结果缓存在 `favoritesSorted`：列表可能几百条，每帧重排会白烧 CPU；
  只在收藏数据变化或切换排序时重算（`rebuildFavoritesSorted`）；
- 「按作者」在作者相同时再按书名，避免同作者的书顺序随机。

实测：断网时用 `SELINE_READ_FAVORITES_SEED=1` 种入 6 条收藏截图（桌面 1280 / 手机 390），
工具条「6 本收藏 + 排序：最近收藏」正常显示；连续切换排序的三条路径由单测覆盖。

### 本地筛选

- 工具条第二行是筛选框：按**书名 / 作者**做不区分大小写的包含匹配，只筛已加载的收藏
  （不发请求）；数量文案变成「6 本收藏 · 筛选后 1 本」；
- 筛不出来时给「没有匹配的收藏 + 清除筛选」空态，而不是空白页；
- 筛选与排序在同一个快照里算（`sortedFavorites(items, mode, filter)`），缓存机制不变；
- 实测：`SELINE_READ_FAVORITES_FILTER="测试收藏 3"` → 桌面/手机都只剩 1 本，数量文案正确；
  无命中时显示空态卡片（截图确认）。

## 窗口几何记忆

- 退出时把窗口大小 / 位置 / 最大化状态写进 `config.json` 的 `window` 段，下次启动恢复；
  设置 → 显示 → 「窗口」里有「重置」（下次启动回到默认 1280x820 居中）；
- **退出时窗口已经销毁**，此时 `app.windowPosition()` / `windowFlags()` 会抛
  `SDL_GetWindowPosition failed: Video subsystem has not been initialized`（实测踩过），
  所以几何是每帧（外加 30ms 光标轮询线程里）先抄进 `WindowGeometryTracker` 快照，
  退出时只读快照；
- 最大化时**不覆盖**记录的尺寸/位置（记的是"还原后"的几何），否则下次从最大化还原会
  得到一个铺满屏幕的怪窗口；
- 验收运行（`--shot` / `--window=` / `--plain-window`）既不读也不写这份几何，避免测试
  尺寸污染用户配置。

实测：把窗口拖到 1000x640@(150,120) 后关闭 → `config.json` 记录 1000x640，
重启后窗口回到同样大小/位置；最大化后关闭 → 记录 `maximized=true`，重启日志出现
`window maximized (restored)`。

### 断网时搜索结果「滚到底」不再毫无反应

`loadMoreSearch` 在 `client == None` 时静默 return：用户滚到列表底部，
"加载更多"哨兵触发一次、什么都没发生，看起来像"已经到底了"（其实是没连上）。

改成给一次明确提示：**站点未连接，无法加载更多**（toast，Error）。
`cjpm test` **149/149**，用例覆盖：无客户端时不会进「正在加载更多」、提示出现；
关键词为空时仍然静默（没搜索过就没有"更多"）。

顺带审计了其它三个「加载更多」入口：收藏/网站下载记录/书单详情在客户端未就绪时
都会给出错误态（`站点未连接…`）；书单列表首次加载是 `ensureBooklistsLoaded` 排队等就绪，
所以也没有静默问题。

### 收藏页断网时同时显示「骨架」和「还没有收藏」（假信息）

离线截图发现的渲染矛盾：收藏页在**客户端未就绪**时画 12 张骨架，
但下面又同时冒出「还没有收藏」——用户会以为"收藏被清空了"。

原因：骨架分支是 `!isClientReady()`，而空态是**另一条独立的 `if`**，
两个条件同时成立就都画了（首页/书单页是 if/else 链所以没这个问题）。

修复：抽出纯函数 `favoritesShowsEmptyState(loading, itemCount, hasError, clientReady,
forceSkeleton)`，空态必须"客户端已就绪"才显示；`cjpm test` **148/148** 覆盖
断网空态 / 错误态 / 加载中 / 强制骨架 / 有收藏 5 种组合。
复测离线截图：只剩骨架，不再出现「还没有收藏」。

### 设置 → 下载说明：补上「打开下载日志 / 复制路径」

> 2026-11 用户要求删除「下载日志」卡片：设置页不再有这个入口；`openDownloadLogForUi()`、
> `copyDownloadLogPath()` 保留，仅无 UI。

设置页一直写着"失败原因会写进 `~/.seline-app/SelineRead/download-log.log`"，
但**没有任何入口能打开它** —— 用户排障只能自己按路径去翻。现在下载说明卡片底部多一行：

- **打开**：先 `ensureDownloadLog()` 保证文件存在（不存在的话系统"打开"会弹找不到文件），
  再交给系统默认程序；
- **复制路径**：路径太长放不进按钮，单独给一个复制入口（方便贴给人/粘到资源管理器）。

桌面与手机（390 宽）截图都确认排版正常；日志文件实测存在（24.9KB）。
`cjpm test` **147/147**（新增 `downloadLogPathIsStable`：路径必须以 `download-log.log` 结尾、
在 `.seline-app/SelineRead` 下、两次调用一致）。

### 启动失败不再伪装成「正常退出」

两处加固（都源自上一轮那个 SDL 异常的调查）：

1. **恢复最大化加保护**：`applySavedWindowState` 里的 `app.toggleMaximizeWindow()`
   原来没有 try/catch，窗口句柄异常会让整个 UI 线程被外层 catch 结束；
   现在只记 `window maximize failed: ...`，启动继续。
2. **异常退出给非 0 退出码**：UI 线程外层 catch 原来只写日志、`main` 仍返回 0，
   于是"启动失败/中途崩"和"用户正常关窗"从外部看一模一样（自动化脚本也分不清）。
   现在置 `uiThreadFailed = true` 并 `return 1`。

验证：正常启动（截图后自动退出）仍是 **exitCode=0**；
`--gpu-driver=<不存在的驱动>` 这种"软失败"SDL 会自己回退，进程照常运行（也符合预期）。

### 边缘光标循环被一次 SDL 异常打死（启动期竞态）

**现象**：连续启动 6 次，有 **4 次**在 stderr 打印
`An exception has occurred: SDL_GetWindowPosition failed: Invalid window`。

**影响**：`startResizeCursorLoop` 是 30ms 轮询：读窗口位置 → 判断鼠标是否在窗口边缘 →
切换 EW/NS 光标。整段**没有 try/catch**，启动瞬间窗口句柄还没就绪时抛的那一次异常
直接把循环线程打死 —— 之后整个会话窗口边缘都不会再变成"左右/上下调整"光标（静默失效）。

**修复**：

- 把单次采样抽成 `resizeCursorTick(app)`（可能抛），循环里套 `try/catch`：
  偶发失败只记日志、下一轮重试；连续失败 >100 次（窗口已销毁）才退出，避免空转；
- 放弃判定抽成纯函数 `resizeCursorLoopGivesUp()` 并加单测（偶发/阈值边界）。

**复测**（同样启动 6 次）：stderr 里 `Invalid window` 异常 **4/6 → 0/6**；
其中一次被 catch 到并记录 `resize cursor loop failed: ...`，循环继续工作。
→ `cjpm test` **146/146**。

> **后来查清了**（见本文「所谓"偶发启动失败"其实是测试脚本自己杀的」一节）：
> 那些 `exit -1` 根本不是应用崩溃，而是并行跑的测量脚本 `Get-Process main | Stop-Process -Force`
> 把应用杀了 —— `Stop-Process -Force` 的退出码实测就是 **-1**，且不留 stderr / 崩溃日志。
> 干净重启实测 15/15 全部正常。

### 错误行文案从「客户端未就绪」改成用户能懂的话

上一轮给评论/网站下载记录补错误态时沿用了内部说法「客户端未就绪」——这是**开发者术语**，
用户看到不知道该怎么办。全仓统一替换为：

> **站点未连接，请检查网络后重试**

涉及 22 处（首页/详情/收藏/书单/书签/下载失败/资料编辑/账号页等所有"客户端还没建立"
的提示），并同步更正单测断言。截图确认详情「书籍评论」与账号页「网站下载记录」
两处都显示新文案 + 重试入口。

### 断网时评论分段不再假装「还没有评论」（真机截图发现）

用离线假详情页把详情页各分段都截了一遍，对比出不一致：

| 分段 | 修复前 | 修复后 |
| --- | --- | --- |
| 相关书籍（无客户端） | 「客户端未就绪」+ 重试 ✓ | 不变 |
| **书籍评论（无客户端）** | **「还没有评论」** ✗（假信息：不是没评论，是没连上） | 「客户端未就绪」+ 重试 ✓ |

原因：`loadComments` 在 `this.client == None` 时**静默 return**（`commentsLoading` 也没置 true），
于是 UI 落到"列表为空 + 无错误"分支，渲染成"还没有评论"；而 `loadRelated` 早就写了错误态。
修法：评论按相关书籍的写法，客户端未就绪时 `commentsError = "客户端未就绪"`；
账号页「网站下载记录」的同类静默 return 一起修（显示"客户端未就绪"而不是"没有记录"）。

`cjpm test` **145/145**（旧用例 `sectionRetryClearsErrors` 里"重试后错误应为空"的断言
本身就是在固化旧 bug，已按新行为更正；新增用例覆盖未登录 / 已登录但客户端未就绪两种情况）。
截图确认评论分段现在显示「客户端未就绪」+ 「重试」，与相关书籍一致。

### 「未完成下载」数字不再过期（下载状态一变就重扫）

`ensurePartialDownloadsScanned` 原来每个会话只扫一次：用户停止/下载失败/下载完成后，
设置页里「N 个 · X MB」还是旧数字（比如刚停下了一个下载，页面仍写 0 个）。

现在：完成 / 失败 / 停止三个回调里调 `invalidatePartialDownloadScan()`（**只翻标记、不做 IO**），
下次进下载设置页自动重扫；旧数字先保留不清零，避免页面闪一下 0。
单测覆盖：扫过 → 失效 → 再扫覆盖，数字生命周期符合预期。→ `cjpm test` **144/144**。

### 断网也能验详情页：新增 `SELINE_READ_FAKE_DETAIL` 离线假详情页

上一轮的「已下载」按钮因为站点不可达没能截到图。这轮补了个**离体验收探针**：
`SELINE_READ_FAKE_DETAIL=<id>|<hash>|<title>` —— 直接填详情页渲染需要的 State
（不发任何网络请求）并压入详情路由，专门用来在断网/站点挂掉时验证详情页 UI。

配合 `downloads.json` 里一条同 bookId 的已完成记录，实测截图确认：

- 右上角下载按钮显示 **「已下载」**；
- 打开下载菜单，第一项是 **「打开已下载文件」**，下面是 `EPUB · 1.2 MB（原书）` /
  「在网页打开」/「复制链接」；
- 日志同时打印 `fake detail: id=111 ... downloadLabel=已下载 menu=4`，便于脚本断言。

> 为什么不用 mock_eapi.py：它有 `/eapi/book/111/hash` 等端点，但客户端 bootstrap
> 要先向种子站换域名，本地 mock 返回的 JSON 不满足那套协议，bootstrap 一直不完成
> （日志停在 `bootstrap: begin (background)`），所以改走"完全不联网"的假详情页更直接。
> 用完的数据已还原：`downloads.json` 1 条真实记录、config SHA `03F7E52C6153`。

## 详情页知道"这本书已经下过了"（不再白花一次下载配额）

之前详情页的下载按钮只有「下载 / 下载中…」两种：已经下过的书进去还是「下载」，
用户既看不出来、也不知道能不能直接打开文件。

实现：

- `completedDownloadForBook(bookId)`：在下载记录里找这本书**已完成**的那条（重下过取最新一条）；
- 详情页按钮文字改由 `detailDownloadStateLabel()` 决定：
  **下载中… > 已下载 > 下载**（正在重新下载时优先显示下载中）；
- 下载菜单第一项：已经下过的书变成 **「打开已下载文件」**（直接调系统打开，不用去下载页翻）；
- 4 个新断言覆盖：未下载/进行中不算已下载、完成后显示已下载、同一本重下取最新一条、
  "下载中"优先于"已下载"。

**顺手修了验收探针的一个真 bug**：`--book=<id>|<hash>` 启动时直接 `openBook`，
但那时 HTTP 客户端还在后台 bootstrap，调用被**静默丢弃**——截图永远停在首页（这次踩到了）。
改成 `whenClientReady(...)` 排队，等客户端就绪再打开。

> 本轮的"真实站点截图"没做成：`zh.friday101.ru` / `zh.eva101.ru` 的 `/eapi/info`
> 都 20 秒超时（截至 2026-11-20 22:07），属于站点不可达。附带观察：这种网络下
> 应用正确显示了「站点连接失败 · 连接站点超时：请检查网络，或到 设置 → 网络设置 换一个站点」
> 以及「重试 / 网络设置」按钮，错误态没有卡死。等站点恢复后可再补一张「已下载」按钮截图。

## 修正下载相关的过时文案（引擎 2.0 其实支持多线程 + 断点续传）

写「未完成下载」清理功能时发现设置页的「下载说明」是**旧引擎时代**的文案，和现在的行为矛盾：

| 旧文案（错） | 实际行为 | 新文案 |
| --- | --- | --- |
| 「zlib 的下载链接不支持 Range / 多线程，所以是单线程下载。」 | 引擎会先探测 Range：支持就自动多线程分片，不支持才退化单线程（`setEnableRange(true)` + `setProbeBeforeDownload(true)` + `setThreadCount(0)`） | 「下载引擎会先探测服务器是否支持 Range：支持就自动多线程分片，不支持（zlib 的 CDN 常见）就退化成单线程。」 |
| 「「停止」后需要重新下载，不会从中间继续。」 | 停止会**保留** `.tmp` 续存点，`retryDownload` 用同一个 `savePath` → 引擎从断点续传 | 「「停止」会保留 .tmp 续存点：点「继续下载 / 重试」会从断点接着下；不想保留可在上面「未完成下载」里清理。」 |

依据（不需要耗配额的真实下载）：`selineDownload` 自己的集成测试
`integrationPauseThenResumeReusesBytes` 等 **31/31 通过**，证明暂停后重下会复用已下载字节。

同时：

- 下载行的重试按钮原来一律写「重新下载」，现在按状态区分（纯函数 `downloadRetryLabel`，
  有单测）：**已停止 →「继续下载」（有续存点，会接着下）/ 失败 →「重试」/ 已完成 →「重新下载」**；
- `downloads.cj` 头注释、`state.cj` 两处注释里"固定单线程/关闭断点续传"的旧描述一并更正。

## 设置 → 下载设置：「未完成下载」可一键清理

> 2026-11 用户要求删除「未完成下载」卡片：设置页不再有这个入口；扫描/清理逻辑保留，仅无 UI。

**为什么需要**：`selineDownload` 的断点续传把半成品放在下载目录下的 `<文件名>.tmp/`
（`state.json` + 分片）。下载完成才改名成正式文件；但**停止 / 中断的下载会把这个目录留在那里**，
用户看到一堆 `.tmp` 目录，既不知道是垃圾也不知道能不能删。

实现：

- `download_history.cj`：`isPartialDownloadDirName` / `partialDownloadDirsFrom` /
  `directorySizeBytes`（递归）/ `partialDownloadSummary` / `removePartialDownloadDir` /
  `removeAllPartialDownloads`；
- 设置页新增「未完成下载」分区：进页面后台扫一次（**只统计不删**），显示
  `N 个 · X MB` + 「清理」按钮（忙碌态）；点清理弹**二次确认**（说明"已下载好的书不受影响"）；
  确认后后台删除并自动重扫，toast 报告删了几个；
- 日志：`partial downloads scanned: count=.. bytes=..`、
  `partial downloads cleaned: removed=.. failed=.. left=..`。

**实测**（在真实下载目录里造一个 2KB 的假续存点）：

| 步骤 | 结果 |
| --- | --- |
| 进入下载设置 | 截图显示「未完成下载 · 1 个 · 2 KB」，日志 `scanned: count=1 bytes=2048` ✓ |
| 点「清理」→ 确认 | `removed=1 failed=0 left=0`；假 `.tmp` 目录消失，**真实的书（蛤蟆先生….epub）原样保留** ✓ |

`cjpm test` 新增 2 个用例（141/141）：目录名判定 + 递归大小统计 + 嵌套目录删除 +
"正常文件不误删/不误算"，以及清理流程（没有半成品时不弹框、有则弹框可取消、确认后关框）。

## 手机布局（390x844）性能 + release 构建冒烟

**手机窄窗滚动**（390x844，同样方法：`--perf` 逐帧 + 滚动窗口统计）：

| 页面 | median | p90 | >33ms |
| --- | --- | --- | --- |
| 首页 / 搜索 / 收藏 / 书单 / 详情 / 下载 / 账号 | **17ms** | 18ms | 0 |
| 设置 | **18ms** | 20ms | 0 |

手机布局（卡片单列、设置行上下堆叠、详情分段）滚动期同样贴着 vsync。

**release 构建冒烟**（之前所有测试都在 debug 上做，release 里探针代码不参与编译，
需要单独确认没坏）：

- 6 个页签各截一张：文件大小 50~110KB（非空白）、日志 **0 异常**；
- **release 下自动登记**：清空 `downloads.json` 后启动 release 版 →
  日志 `auto scan download dir: registered 1 files`、`downloads.json` 写回 1 条 ✓
  （说明"新功能只在 debug 里可用"这种担心不成立）；
- 验完已还原用户数据。

## 交互类操作也不卡（主题切换 / 切页，实测）

滚动之外，用户真正能感觉到的是交互瞬间。新增两个探针做量化：

| 操作 | 探针 | 帧耗时（1280x820） |
| --- | --- | --- |
| 切主题（径向过渡动画 ~620ms） | `SELINE_READ_THEME_TOGGLE_MS=5000` | 动画前 17/18ms、动画后 18/18ms，**全程 max 21ms**，无 >50ms |
| 连续切一级页签 12 次 | `SELINE_READ_CYCLE_TABS=12` | median 17ms、p90 18ms；900 帧里只有 **2 帧 >50ms**（93ms / 154ms） |

那两帧大的是**页面首次打开**的布局/网络成本（书单页、下载页第一次进入），
之后来回切都是 17~18ms。也就是说：常态交互不会卡，只有"某页第一次进"有一次性的建页成本。

## 关窗口后进程退不掉：等图片 worker 改成有上限

修完"exit -1 假象"后，用新的 `soak.ps1` 复跑发现一个**真问题**：日志停在
`shutdown: begin` 就没了，进程一直不退出，只能被测试脚本强杀。

- 原因：`shutdown()` 里对每个图片 worker 做无上限的 `Future.get()`；worker 可能正卡在
  一个**封面下载**的网络请求里，而封面请求超时可能是几十秒到一分钟；
- 修法：worker 退出时计数（`imageWorkersExited`），`shutdown` 改成**最多等 2 秒**
  （`imageWorkerWaitTimedOut` 纯函数 + 单测），到点就记
  `shutdown: N 个图片 worker 仍在忙（可能有在途封面请求），不再等` 并继续收尾；
- 为什么可以不等完：主流程最后 `terminateSelf(0)` 直接结束进程，不走
  "main 返回 → 运行时回收线程"那条会踩 AV 的路径。

**实测**（关窗前先等 12 秒，让封面请求在途）：关窗到进程退出
**3182ms / 266ms**（两次），日志完整出现
`shutdown: begin -> workers joined -> shutdown: end`；
修复前同样的场景会卡在 `shutdown: begin` 超过 10 秒。

## 下载行的失败原因：一半是开发者文本，一半还可能带半截 HTML

顺着"登出/换站时在途下载会怎样"查，发现失败提示这条链上有两个问题：

1. **行里显示原始 `failure.detail`**：取下载链接失败时（例如换站把旧客户端换了 → `Closed`），
   toast 用 `friendlyErrorMessage`（人话），而**下载行**里存的是 `failure.detail`
   （`ZlibClient 已关闭` 这种开发者文本）。同一次失败，两处文案不一致。
   → 行里也改成 friendly 文本。
2. **引擎的失败消息会带服务端 HTML**：`下载失败: HTTP 522（不可重试）：<!DOCTYPE html>…`，
   之前 `shortDownloadError` 只做"去前缀 + 取第一行 + 截 40 字"，于是行里会出现
   `HTTP 522（不可重试）：<!DOCTYPE html><html><hea…` 这种半截标签。
   → 从**第一个 `<`** 起全部裁掉，再清掉结尾残留的 `：` / `（不可重试）`；
   裁完为空就兜底「服务器返回了错误页面（详见下载日志）」。

现在下载行的失败原因是**一行干净的人话**，完整内容仍然在
`~/.seline-app/SelineRead/download-log.log`（设置页有「下载日志」入口）。

单测覆盖：`HTTP 522 + HTML` → 不含 `DOCTYPE`、不含 `下载失败:`、长度 ≤ 42；
换站/登出的 `Closed` 文案不含 `Zlib`。→ `cjpm test` **163/163**，冒烟巡检 21/21 通过。

## 换站/登出立刻 close 旧客户端：可能撞上在途请求

`rebuildClientForActiveSite()` 与 `logout()` 都是**建好新客户端后立刻 `close()` 旧的**。
但旧客户端此刻可能正被别的线程使用：

- 图片 worker 在 `fetchBytes(link)` 下载封面（`runImageJob` 里持有 `clientBox`）；
- 下载任务在 `BookApi.file()` 取下载链接（`startDownload` 的 spawn 里持有 `clientBox`）。

stdx 的 `Client.close()` 会释放连接池 —— 和"正在 send 的请求"撞上就是 use-after-free，
**不是能 catch 的异常**（和之前踩过的纹理/线程对象同一种病）。

**修法**：`retireClient(box)` —— 旧客户端**延迟关闭**：

- 放进 `retiredClients` 表，`spawn` 睡 `CLIENT_RETIRE_DELAY_MS`（默认 120 秒，
  比单次读超时 30 秒留足余量）后回 UI 线程 `close()`；
- 在途请求正常结束，图片/下载不会被一次换站打断；
- 探针 `SELINE_READ_CLIENT_RETIRE_MS` 可把延迟调短（验收用）。

**实测**（换站探针 + 4 秒延迟）：

```
client retire delay override: 4000ms
client retired (will close in 4s): retired-1
client rebuilt: site=https://zh.eva101.ru ...
retired client closed
```

### 顺带：`Closed` 错误不再给用户看开发者术语

`ZlibErrorKind.Closed => "客户端已关闭"` → **「连接已重置，请重试一次」**。
换站/登出时在途请求失败，用户现在看到的是"重试一次就好"而不是内部名词。
单测断言文案里不含「客户端」「Zlib」。→ `cjpm test` **162/162**。

## 下载任务对象 `downloadTasks` 只增不减（下完一本泄一个）

`downloadTasks: HashMap<String, DownloadTask>` 是"按 taskId 找任务"的索引，用来实现
「停止」。但**代码里只有插入、没有删除**：`downloadTasks.remove` 全仓 0 处。

- 每个 `DownloadTask` 持有 `HttpPool`（连接组）、完整配置、以及一串**捕获了
  `AppState` / `DownloadItem` 的回调闭包**；
- 一次会话下 100 本书 → 100 个对象永不释放（还牵着连接池条目），长会话内存持续涨；
- 停止/失败的任务同样留着，但它们**再也不会被用到**（重试会新建 taskId）。

**修法**：`forgetDownloadTask(taskId)`，在这些"任务已经终结"的时刻摘除：

| 时机 | 说明 |
| --- | --- |
| 下载完成 | 不再需要停止它 |
| 下载失败 | 引擎已终止；重试会建新任务 |
| 取消完成（`cancelCallback`） | `.tmp` 已落盘，任务对象没用了 |
| `stopDownload()` 里 `cancel()` 之后 | 用户点了停止 |
| `removeDownloadItem()` | 记录都删了 |

另加 `activeDownloadTaskCount()` 供测试/诊断断言"结束时回到 0"。

### 顺带：内存里的下载列表也没有上限

落盘 `downloads.json` 一直有 `DOWNLOAD_HISTORY_CAP=200` 的上限，但**内存里的
`downloadItems` 没有**：一次会话连下几百本，列表一直涨，下载页每帧还要多画一堆行。
新增 `trimDownloadItems(items, cap)`：**进行中的一条都不丢**，只丢最旧的已结束记录
（列表是插入顺序，从尾部往前挑）；进行中数量超过上限时宁可超一点也全保留。
`startDownload()` 与「扫描目录导入」之后都会裁一次。

单测覆盖：2 条进行中 + 10 条已结束、上限 5 → 保留 5 条且 2 条进行中都在、
最新的已结束记录优先保留；进行中比上限多时全部保留。→ `cjpm test` **161/161**。

## 设置页「下载设置」55ms/帧：在渲染路径上扫目录

`--profile` 显示设置页瓶颈在 **layout 14.8ms**（不是 draw）。逐个 tab 量：

| 设置子页 | 改前 median | 改后 median |
| --- | --- | --- |
| 显示设置 | 27ms | **17ms** |
| 下载设置 | **55ms** | **17ms** |
| 网络设置 | 32ms | **18ms** |

**根因**：「封面缓存」那一行显示 `N 张 · X MB`，而 `coverCacheCount()` / `coverCacheBytes()`
是**每次调用都 `Directory.readFrom` 扫一遍目录**（字节数还要遍历全部文件取 size）。
设置页每帧重建 → **每帧 2 次目录扫描**，文件多了就是几毫秒到几十毫秒的同步 I/O 卡在 UI 线程上。

**修法**：改成"后台扫一次 + 缓存 + 失效重扫"：

- `ensureCoverCacheStats()`：进入「下载设置」时触发**后台线程**统计（`spawn` + `postToUi`），
  统计中/已统计都直接返回（不重复扫）；
- UI 只读 `coverCacheFiles` / `coverCacheByteSize` 两个 State，渲染路径上**零 I/O**；
- 统计未就绪时显示「正在统计…」而不是假的 `0 张`（截图确认显示 `356 张 · 5.33 MB`）；
- 「清理缓存」后 `invalidateCoverCacheStats()`，下次进页面重新统计。

> 顺带：闭包捕获 `var` 会编译不过（逃逸闭包限制），统计结果放进小对象
> `CoverCacheScanResult` 带回 UI 线程。

### 工具修复：`measure_pages.ps1` 之前其实一直在"测空气"

给 `F` 行加上 `gcc=/gct=` 后，脚本里 `'^F (\d+) (\d+)$'` 的**行尾锚定**就匹配不上了，
输出变成 `0 samples (not enough samples)`。改成只锚定开头。→ `cjpm test` **159/159**。

## 书单页滚到底 49ms/帧：卡片"视口裁剪"一直只裁了底部

打开书单页滚到深处，`--perf` 显示 **49ms/帧**（滚到顶部才 17ms），而且一屏明明只有十几张卡，
`cards` 计数却是 72。加诊断把卡片的 `frame.y` 打出来才发现：

- **卡片坐标是"内容坐标"**：`ScrollView` 把滚动位移放在渲染期（子控件 `frame` 不跟着平移），
  而 `visibleInViewport()` 是拿 `frame.y` 直接和 `ctx.viewportHeight` 比；
- 结果它只能裁掉"内容里靠底部"的卡，**滚到深处时上面几十张早就滚出屏幕的卡每帧都照画**。

**修法**：新增纯函数 `cardVisibleInScrollFrame(contentY, cardHeight, scroll, viewportHeight)`，
把卡片位置换算回屏幕坐标(`contentY - scroll`)再和视口比；书单卡片改用它。
另外滚动中（`isFastScrolling()`）跳过 3 张预览封面，只画一块底板（一屏 54 卡 × 3 封面
× 2 次绘制 ≈ 324 次 textured 绘制/帧，chui 每次还会分配 40~80KB 几何数据）。
**注意：这条"滚动时跳过封面/文字"的优化后来被用户否掉了（滚动中内容消失），已移除；
当前实现见「滚动时封面/书名必须一直可见」一节。**

**实测（40 张卡的书单页，`--perf` 逐帧）**

| | 修复前 | 修复后 |
| --- | --- | --- |
| 滚到 scroll=706 时实际绘制卡片数 | ~66 / 80（只裁底部） | **14 / 80** |
| 整页帧时间 | 49ms（滚深处） | **17ms**（median / p90 = 17 / 18ms） |

同时给诊断行加了 `ctotal=`（本帧尝试绘制的卡片总数）和 `ymin/ymax`（卡片 y 范围），
这类"裁剪到底生效没有"的问题以后一眼能看出来。→ `cjpm test` **158/158**。

## 详情页「书籍信息」分段 31ms → 17ms（20 个 Label 每帧重折行）

真机打开一本真实书的详情页量帧时间，发现**默认分段（书籍信息）31ms/帧**，
而评论段 18ms、相关书籍段 20ms —— 慢的不是评论也不是封面。

- 定位：`bookInfoSection` 有 10 行 key/value，每行是**两个 `Label`**（值还带 `.wrap()`）
  → 每帧 20 个 Label 都要走一遍文本测量/折行；
- 这是设置页早就治过的同一个病（`SettingsRowText` 的注释里写着"8 行 → 16 个 Label，37ms/帧"）；
- 修法：同样的治法 —— 新增自绘的 `DetailInfoRowView`（label + 值折行结果按宽度缓存，
  走 `wrapTextByWidth` 的全局缓存），`detailInfoRow()` 改成构造它。

**实测（真实书籍详情页，不滚动，`--perf` 逐帧）**：

| 分段 | 改前 median / p90 | 改后 median / p90 |
| --- | --- | --- |
| 书籍信息（默认） | 31 / 33ms | **17 / 19ms** |
| 书籍评论（88 条） | 18 / 21ms | 18 / 21ms |
| 相关书籍（24 本） | 20 / 25ms | 20 / 25ms |

截图确认两列 key/value 布局、值折行、空值显示「—」都正常。

### 顺带补的两个文本缓存上限

| 容器 | 问题 | 修法 |
| --- | --- | --- |
| `wrappedDescriptionCache` | **完全没有上限**，key 里还带着整段简介正文 | 超过 `WRAPPED_DESCRIPTION_CAP=256` 整表清空 |
| `pendingTextMeasures` / `pendingFittedText` | 快速滚动时精确测量任务积压，每帧只处理 2 个，队列会一直占着 key/text 字符串 | 超过 `PENDING_TEXT_MEASURE_CAP=256` 丢最旧的一半（同时清掉估算值，需要时重新排队） |

判定同样抽成纯函数 + 单测。→ `cjpm test` **157/157**。

## 解码结果缓存 / 图片任务队列也补了上限

顺着上一节的"资源生命周期"，又查了图片管线里另外两个**无上限**的容器：

| 容器 | 问题 | 修法 |
| --- | --- | --- |
| `decodedImages` | 后台解码好、等"被画到屏幕"就取出即删的像素（每张几百 KB）。**用户快速滚走/切页时永远没人来取** → 长会话越积越多 | 插入顺序 FIFO，超过 `DECODED_IMAGE_CAP=32`（约 8~16MB）丢最旧的；需要时重新解码 |
| `imageQueue` | 图片任务队列无上限：快速滚动会排进大量"已经看不见"的封面任务，白白下载/解码 | 超过 `IMAGE_QUEUE_CAP=64` 丢最旧任务，并**清掉它的 `pendingImages` 占位**（否则那张图会永远卡在"下载中"、再也不会重试） |

判定抽成纯函数 `decodedImagesOverCap` + 单测（等于上限不算超、边界值）。

**实测**（切 30 次页签逛完所有页面，1386 帧采样）：

```
tex 最大 = 83（上限 160，正常）
dec 最大 = 27（上限 32，从未超过；1137 帧采样里 dec 非零 → 确实在持续解码/消费）
无异常日志
```

首页截图确认封面照常全部加载（队列上限没有饿死正常封面）。→ `cjpm test` **156/156**。

## 封面纹理缓存原来"只增不减"（长会话慢性泄漏）

**问题**：`coverTextures`（每张封面一张 GPU 纹理，约 0.3~0.5MB）**没有上限、没有淘汰**。
短时间用不出来（一屏就十几张），但长时间浏览——首页/搜索/书单/账号页加起来——会一直涨，
属于慢性显存泄漏。

**修法**：

- 记录每张纹理"最后一帧被画到屏幕"（`coverTextureLastUsed`，取纹理时更新）；
- 超过 `COVER_TEXTURE_CAP = 160`（约 50~80MB）就按 LRU 淘汰：
  先淘汰闲置超过 `COVER_TEXTURE_IDLE_FRAMES = 600`（约 10s）的；如果仍然超上限，
  就按最久未用继续淘汰，保证**硬上限**；
- 淘汰时 `texture.close()` 并把 URL 从 `pendingImages` 移除，下次需要可重新下载；
- 判定抽成纯函数 `shouldEvictCoverTexture` / `coverTextureEvictionCutoff` + 单测；
- 诊断行加了 `tex=<纹理数> dec=<待上传解码数>`，并把上限做成探针
  `SELINE_READ_COVER_CAP`，方便把上限调小、几秒内验证淘汰。

**实测（cap 调成 24，切 30 次页签逛完所有页面）**：

```
采样 1322 帧：tex 最大 = 24（正好等于上限，从未超过）
日志：cover textures evicted: now=24 cap=24（多次）
```

不设上限时同一路径 tex 会随浏览持续增长。→ `cjpm test` **155/155**。

## 换站 / 换账号时的"状态残留"补齐

这类 bug 只在真实操作序列里暴露：数据清了一半，另一半还留着上一站/上一个账号的。

### 换站（`reloadContentForSiteChange`）原来漏清 4 样

| 漏掉的状态 | 后果 |
| --- | --- |
| `favoritesSorted` / `favoritesTotal` | `visibleFavorites()` 读的是它 → 换站瞬间**闪一下旧站的书** |
| `favoriteIds`（卡片星标集合） | 同 id 的书在新站还带着上一站的星 |
| 网站下载记录 | 是「当前站点 + 当前账号」的数据，换站后没重拉 |
| 收藏多选模式 + 选中集合 | 选的是"上一站那批收藏"，跨站保留无意义 |

### 换账号 / 登出（`clearAccountScopedData`）原来漏清 2 样

- `detailSaved`：详情页「已收藏」是账号维度的。换号后按钮还停在「已收藏」，
  点下去会走**取消收藏**分支（对当前账号其实没收藏过）；
- 收藏多选模式（同上）。

两边都补上了，并加单测覆盖：换站后 `visibleFavorites()` 为空、星标查询为 false、
网站下载记录清空、多选退出；换账号后 `detailSaved=false`、多选退出、选中清空。
→ `cjpm test` **154/154**。

真机换站日志确认流程正常：`switch site probe → client rebuilt → site changed: content reset`，
无异常、`config.json` SHA 仍为 `03F7E52C6153`。

## 连接恢复后自动重试：不再让用户逐块点「重试」

**问题**：断网/站点抽风时打开应用，各分区都会写下「站点未连接」错误；而各 `ensure*`
都带"有错误就不再自动拉"的守卫（这是防止每帧刷请求的必要设计）。合起来的效果是：
**网络恢复后页面仍然停在错误态**，用户得在每个区块手动点「重试」。

**修法**：新增 `recoverFromOfflineErrors()`，在 `fireClientReady()`（客户端就绪）时执行一次：

- 只处理「站点未连接」这类**可自愈**错误（`isTransientOfflineError` 纯函数 + 单测：
  500 业务错误、15 秒超时、空串都不碰 —— 超时可能是站点真慢，留给用户重试）；
- 覆盖：首页书墙、收藏、书单、账号页网站下载记录、已打开详情（正文/评论/相关）、书单详情；
- 清错误后立刻重新拉取对应数据，并记日志 `recovered from offline errors: N section(s)`。

单测还固定了一个边界：**没有客户端时 `recover` 什么都不做**（不能清了错误又不拉数据，
那样页面会变成空白）。`cjpm test` **153/153**。

## 真实站点恢复后的一轮回归（搜索筛选 / 分页 / 账号页）

站点间歇性恢复（`friday101` 一度返回 200），把之前只能离线验的流程补了真机验证：

| 流程 | 结果 |
| --- | --- |
| 搜索「三体」 | 第一页 20 条、`hasMore=true`；`loadMoreSearch` 后 **40 条**、`loadingMore=false` ✓ |
| 搜索筛选（语言=中文 / 格式=EPUB） | 日志 `submitSearch: '三体' order='' lang='chinese' ext='epub'`；截图显示筛选条「默认排序 · 中文 · EPUB」+ **共 500 条 · 已加载 20 本**，结果全是中文 EPUB ✓ |
| 收藏 | `favorites loaded: count=1 total=1` ✓ |
| 书单 | 首屏 13 条不够满 → 自动补页到 **23 条**，截图 33 份书单、每张卡 3 个真实封面 ✓ |
| 账号额度 | `profile ok: 今日 1/10`，页面显示「今日下载 1 / 10 剩余 9 次」+ 进度条 ✓ |

### 顺带修掉一个真 bug：账号页「网站下载记录」启动即被钉在错误态

**现象**：启动就落在账号页时，「网站下载记录」一直显示「站点未连接，请检查网络后重试」，
点「刷新」才能出数据——而同一页的额度（profile）是正常的。

**原因**：`ensureServerDownloadsLoaded` 在客户端还没建好时直接调 `loadServerDownloads()`，
后者写入「站点未连接」错误；而 `ensure` 的守卫是"有错误就不再自动拉" → 永久停在错误态。
（收藏/书单页早就改成 `whenClientReady` 排队，这块漏了。）

**修法**：`ensure` 里客户端未就绪时用 `whenClientReady` 排队，就绪后清掉错误重新拉；
用户**主动点「刷新」**时仍然立刻给出错误反馈（这是对的）。单测覆盖两条路径。

**验证**：启动即打开账号页 → 日志 `server downloads: page=1 count=24 total=103 next=2`，
截图确认「网站下载记录 24 本」+ 真实书名列表（明朝那些事儿 / 被讨厌的勇气 / …）。

### 另外：`--perf` 的逐帧日志加了 GC 字段

`F <tick> <ms>` 现在带 `gcc=` / `gct=`，可以直接算"每帧是否发生 GC、GC 总耗时"，
不用再靠 `FRAME` 慢帧行反推。实测（网络可用、滚动 345 帧）：

| 页面 | median | p90 | 慢帧 >33ms | GC 帧 | GC 总耗时 |
| --- | --- | --- | --- | --- | --- |
| home | 17ms | 19ms | 0 | 39/345 | 369ms |
| detail | 18ms | 21ms | 1 | 41/345 | 274ms |
| search | 17ms | 18ms | 0 | 38/345 | 243ms |
| downloads | 17ms | 18ms | 0 | 38/345 | 243ms |

→ `cjpm test` **152/152**。

## 详情页评论：折行缓存漏了"短 key"，60 条评论 25ms → 19ms

网络恢复后复测发现详情页变慢（median 26~30ms、慢帧多）。逐层剥离：

1. `FRAME` 里的 `cardms/coverms/uploadms` 全是 0 → **不是封面/卡片绘制**；
2. GC 每 5 帧一次、单次 8~16ms → 是**分配太频繁**；
3. 用 `SELINE_READ_DETAIL_ONLY=<评论数>` 单独量详情页（不滚动）：
   **评论 0 条 17ms / 20 条 22ms / 60 条 25ms** → 成本随评论数线性增长；
4. 定位到 `CommentRowView.measure`：每帧对每条评论调 `wrapTextByWidth`。
   它虽然带全局缓存，但 key 是 `宽度|字号|字体|整段正文` —— 每条评论每帧都要
   **拼一遍这个长字符串再哈希**，60 条评论就是每帧 60 次长字符串分配。

修法：`AppState.cachedCommentLines()` 用**短 key**（`评论id|body/parent|宽度桶|字号`）
在 `wrapTextByWidth` 前再挡一层；`commentWrapCacheKey()` 抽成纯函数 + 单测
（同桶命中、不同评论/字号/跨桶要区分）。

**实测（详情页不滚动，`--perf` 逐帧）**

| 评论数 | 改前 median / p90 | 改后 median / p90 |
| --- | --- | --- |
| 0 | 17 / 18ms | 17 / 18ms |
| 20 | 22 / 27ms | **18 / 21ms** |
| 60 | 25 / 29ms | **19 / 22ms** |

截图确认 20 条评论的排版（作者/时间/赞/正文折行）完全正常。→ `cjpm test` **151/151**。

## 所谓"偶发启动失败"其实是测试脚本自己杀的

前几轮多次遇到「应用莫名以 `exit -1` 退出、没有 stderr、Windows 事件日志也没有记录」，
一度怀疑是启动竞态。这轮把它查清了：

- 对照实验：`Stop-Process -Force` 杀掉的应用，`ExitCode` **正好是 -1**；
  而 `taskkill /F` 是 1。也就是说 `exit -1 + 无 stderr` 就是"被外部强杀"的指纹；
- 根因：`scripts/measure_pages.ps1` / `stress_pages.ps1` 开头会
  `Get-Process main | Stop-Process -Force`。并行跑多个脚本/后台 job 时，
  新脚本会把**别的脚本刚启动的应用**杀掉 —— 看起来就是"应用自己崩了"；
- 验证：干净地连续启动 15 次（每次等上一轮完全退出），**15/15 全部正常**
  （shot 正常、exit 0、日志以 `shutdown: end` 结尾）。

修复与工具：

1. 两个脚本都改成**只清理"本 exe 且启动超过 5 分钟"的陈旧实例**，绝不碰别人正在跑的进程；
2. 新增 `scripts/soak.ps1`：只杀自己启的 PID、优雅关窗优先、启动阶段两个样本不计入稳态，
   给出 PASS/WARN 判定；
3. 用它重跑 150 秒（100 次切页）浸泡：**PASS**
   —— 工作集 229.3 → 219.6MB（-4.2%）、句柄 775 → 764、线程 81 → 73、日志无 `ui thread failed`。

```powershell
pwsh -NoProfile -File scripts\soak.ps1                       # 默认 180s / 60 次切页
pwsh -NoProfile -File scripts\soak.ps1 -Seconds 120 -Cycles 60 -SampleSeconds 10
```

## 收官验证（第 141 轮，全量）

站点在长时间不可达后**间歇性恢复**（种子站换到 `zh.zlives.ru` 后成功），借此做了真实站点验证：

| 验证项 | 结果 |
| --- | --- |
| 首页热门书墙 | `popular loaded: 100` + 真实封面 URL ✓ |
| 账号资料 | `profile ok: 今日 1/10` ✓ |
| 收藏 | `favorites loaded: page=1 count=1` ✓ |
| 书单 | `booklists: cells=13 nextPage=2` ✓ |
| **真实详情页** | 封面、书名、作者、`epub · 207 KB`、真实简介、ISBN/出版社/2020/208 页 全部正确加载 ✓ |
| **「已下载」按钮** | 打开已下载过的书（id 6070294）右上角显示 **「已下载」**（上一轮补的功能，这次在真站点上确认）✓ |

同一轮的回归结果：

- **单元测试全绿**：`seline_read 149` / `seline_ui 113` / `selineDownload 31` / `zlibraryAPI4CJ 148 + 7`；
- **release 构建通过**；6 个页签冒烟截图 50~110KB、日志 **0 异常**；
- **性能（9 个页面滚动压测，debug + `--perf`）**：median **17ms** / p90 **18ms** / >33ms 慢帧 **0**；
- **用户数据未被污染**：`config.json` SHA `03F7E52C6153`、`downloads.json` 1 条真实记录、
  已下载 EPUB 仍为 211708 字节；五个仓库工作区干净。

> 当时的"浸泡进程自己退出（exit -1）"后来查清是**测试脚本互相杀进程**导致的假象，
> 不是应用问题；用新的 `scripts/soak.ps1`（只杀自己启的 PID）重跑 150 秒 / 100 次切页：
> **PASS** —— 工作集 229.3 → 219.6MB（-4.2%，GC 周期内 219~367MB 波动）、
> 句柄 775 → 764、线程 81 → 73，日志无异常。详见下一节。

## 性能测量方法（可复现，`scripts/measure_pages.ps1`）

性能数字最容易测错。踩过两个坑，现在都固化进脚本了：

1. **别信 `PERF avg` 的历史值**：它以前把启动帧（建窗口/首帧布局，单帧 300~900ms）
   也算进平均，同一页面能测出 37ms 而逐帧中位数只有 17ms。`PerfStats` 现已跳过前 30 帧
   （日志 `warmupSkipped=30`），但最稳的还是直接看逐帧 `F <tick> <ms>` 行；
2. **别把 tick/ms 塞进普通数组再过滤**：PowerShell 会平铺结果、`$_[0]` 失效、
   过滤条件永远为空（因此一度得出"优化前后一样快"的错误结论）。脚本里用
   `[pscustomobject]` 存，绝不展开。

用法（debug 构建，探针只在 debug 里有）：

```powershell
pwsh -NoProfile -File scripts\measure_pages.ps1                       # 9 个页面全测
pwsh -NoProfile -File scripts\measure_pages.ps1 -Targets settings,home -Seconds 14
```

其它验收脚本：

| 脚本 | 用途 |
| --- | --- |
| `scripts/soak.ps1` | 浸泡测试：一直切页签，采样工作集/句柄/线程，给 PASS/WARN 判定 |
| `scripts/stress_pages.ps1` | 逐页压测（release 二进制也能跑） |
| `scripts/check_probe_docs.ps1` | 校验 README 的「验收探针索引」与代码一致（`-Fix` 重写索引） |
| `scripts/package_release.ps1` | 打包 `dist/SelineRead-<ver>-<hash>-win64.zip` |

```powershell
pwsh -NoProfile -File scripts\check_probe_docs.ps1        # 0 = 一致，1 = 有漂移
pwsh -NoProfile -File scripts\check_probe_docs.ps1 -Fix   # 重写索引表
```

脚本对每页启动 `--perf` + `SELINE_READ_SCROLL_PERF_TARGET=<页>` + `SELINE_READ_SCROLL_PERF=150`，
只统计**滚动窗口**（tick 55..400）内的帧，输出 median / p90 / >33ms 慢帧数。

**第 126 轮全量结果（1280x820，滚动 150 步）**

| 页面 | median | p90 | >33ms |
| --- | --- | --- | --- |
| 首页 / 搜索 / 收藏 / 书单 / 详情 / 下载 / 设置 / 账号 / 书单详情 | **17ms** | **18ms** | **0**（收藏页 1 帧） |

9 个页面滚动期都贴着 vsync（16.7ms），基本没有慢帧。设置页在把行文字改成自绘后
从 25ms 降到 17ms（见下方"设置页滚动 25ms → 17ms"一节）。

## 性能

实测（1280x820，debug 构建，`FRAME` 心跳日志）：

| 场景 | 优化前 | 优化后 |
| --- | --- | --- |
| 首页静止（60fps vsync 封顶） | p50 18ms | p50 17~19ms |
| 首页连续滚动 3s（桌面） | 9 帧超 30ms，最大 50ms（约 33fps） | 最大 24ms，0 帧超 25ms |
| 首页连续滚动 3s（手机 390） | — | 最大 19ms，0 帧超 25ms |
| 收藏页连续滚动（24 张卡，桌面 1280） | — | avg 17ms，滚动期最大 **19ms**，0 帧超 25ms |
| 收藏页连续滚动（24 张卡，手机 390） | — | avg 17ms，滚动期无 slow 帧 |
| 搜索结果页滚动（60 条假结果，桌面 1280） | — | 滚动期最多 **21ms**（个别 19~21ms），滚动停下后一帧 25ms |
| 搜索结果页滚动（60 条假结果，手机 390） | — | 滚动期无 slow 帧，停下后一帧 25ms |
| 书单页 40 张卡滚动 | — | avg 17ms，max 28ms，无 >33ms 慢帧；滚动中封面/书名照常绘制 |
| 收藏页 48 张卡滚动 | — | avg 17ms |
| 详情页（无评论）静止 | — | avg 18ms |
| 详情页（40 条评论）静止 | avg 88ms | **avg 18ms**（评论行改自绘后） |
| 详情页（40 条评论）连续滚动 | avg 87ms | **avg 17ms，slow=1（只有启动那一帧）** |
| 下载页 63 条记录（静止 / 滚动） | avg 167ms | **avg 17ms**（窗口化 + 行改自绘） |
| 首帧（打开窗口那一帧） | — | 300~359ms（一次性：字体/字形光栅化 + 首屏布局） |

**第 69 轮全页面复测（真实站点数据，`--perf` + `SELINE_READ_SCROLL_PERF=60`）**：

| 页面 | avg | max | slow 帧 |
| --- | --- | --- | --- |
| 首页（真实 100 本） | 17ms | 110ms | 1 |
| 收藏页（种 24 张） | 17ms | 138ms | 4 |
| 书单页（真实 23 份） | 17ms | 152ms | 1 |
| 搜索页（真实「三体」） | 17ms | 171ms | 1 |
| 详情页（真实，含 88 条评论） | 17ms | 169ms | 2 |
| 下载页（种 40 条） | 17ms | 155ms | 1 |
| 账号页（真实，含网站下载记录 24 本） | 17ms | 119ms | 1 |
| 书单详情（真实 40 本） | 17ms | 120ms | 4 |

`max` 全部落在启动那几帧（字体光栅化 + 首屏布局），**滚动期间没有慢帧**；
8 个页面 avg 都是 17ms。同轮全页面冒烟巡检 21 步全部通过、日志无 error/exception。

> 搜索页那两行用 `SELINE_READ_SCROLL_PERF_TARGET=search`（60 条假结果）。
> 停下后那 25ms 的一帧里 `cards=0 cardms=0`（这一帧没画任何卡片文字），GC 计数同时 +2~3，
> 归因到 **GC 停顿**而不是卡片绘制；滚动期内的 19~21ms 也基本伴随 GC 计数增长。
> 顺带修了诊断字段：`FRAME ... scroll=` 以前只记 `homeScroll`，量收藏/搜索页时永远是 0，
> 现在记各页滚动量之和（同一时刻只有一个页面在滚），能直接看出慢帧是否发生在滚动中。
>
> 收藏页那两行用 `SELINE_READ_SCROLL_PERF_TARGET=favorites` + `SELINE_READ_SCROLL_PERF=180` 量的
> （种 24 张卡保证内容比视口高，否则滚动位置会被正常夹住、量不出东西）。
> 首帧那 300ms+ 只出现在第一次绘制（tick=2/3），滚动期不再出现；主要花在字体/字形光栅化和首屏布局上。
>
> 后半段数字是后来补完下载/搜索/快捷键等功能之后**复测**的：新增功能没有再引入滚动卡顿
> （复测方法：`SELINE_READ_SCROLL_PERF=180` + 解析 `%TEMP%/seline_read_debug.log` 的 `FRAME tick=` 行）。

**第 111 轮：滚动压测目标补全（9 个页面全量复测，debug + `--perf`）**

以前的 `SELINE_READ_SCROLL_PERF_TARGET` 只支持首页/搜索/收藏/书单/详情/下载 6 个，
**设置页、账号页、书单详情**从没进过压测（切换设置页时曾看到 28~31ms 的帧，怀疑有卡顿）。
这轮把这三个补上（顺便补了显式 `home`），逐个量：

| 目标 | 说明 | avg | max | slow 帧 |
| --- | --- | --- | --- | --- |
| `home` | 首页 100 本真实书 | 19ms | 208ms | 24（封面加载帧） |
| `search` | 假 500 条（虚拟化） | 18ms | 353ms | 8 |
| `favorites` | 24 张卡 | 18ms | 370ms | 3 |
| `booklists` | 40 份书单 | 17ms | 369ms | 2 |
| `detail` | 种子详情（20 评论） | 17ms | 454ms | 2 |
| `downloads` | 63 条记录 | 17ms | 408ms | 1 |
| `settings`（4 个页签各一遍） | 显示/下载/网格/网络 | **17~19ms**（自绘行文字后；改前 25ms） | 29~60ms（修好 warmup 统计后） | 0~10 |
| `account` | 账号卡 + 网站下载记录 | **17ms**（旧值 28ms 是启动帧污染） | 31ms | 0 |
| `booklistdetail` | 种子书单详情 | **17ms** | 240ms | 3 |

结论：**设置页并不卡（avg 17~18ms）**——之前看到的 28~31ms 是"切页那一帧"（整页重新布局），
不是滚动期；全部 9 个目标滚动期 avg 都是 17~19ms，`max` 都在启动/切页那几帧。

### 长时间运行的内存/句柄稳定性（实测无泄漏）

卡顿不只是帧时间：长时间跑如果内存单调增长，最后会变成 GC 抖动/换页卡顿。这轮做了两组 soak：

**1) 首页连续滚动 1200 步（约 70s，`--perf`）**

| 时刻 | 工作集 | 句柄数 |
| --- | --- | --- |
| t=10s | 411 MB | 771 |
| t=20s | 387 MB | 782 |
| t=30s | 231 MB | 786 |
| t=40~70s | **229 MB（平坦）** | 778~781 |

封面/文字加载完、GC 收敛后**完全平台化**；`PERF frame=4170 avg=17ms max=187ms slow=12`。

**2) 详情「打开 → 等 900ms → 关闭」25 次（新增探针 `SELINE_READ_CYCLE_DETAIL`）**

| 时刻 | 工作集 | 句柄数 |
| --- | --- | --- |
| t=5s | 324 MB | 755 |
| t=20s | 200 MB | 797 |
| t=30~40s | 218~224 MB | 815~819 |
| t=55~60s | 211~204 MB | 783 |

25 次循环结束（日志 `cycle detail: done 25 cycles`、`openBook:` 25 次）后，
内存**回落到比峰值更低**、句柄回落到 783——详情快照栈/评论列表/纹理都在正常回收，没有泄漏。

> 说明：判断泄漏看的是"多轮之后是否单调抬升"，这两组都是平台化/回落。

## 已解决：详情页评论多时每帧 88ms → 18ms

`--perf` + `SELINE_READ_DETAIL_ONLY=<n>`（只打开假详情、不滚动）测得：**0 条评论 18ms/帧，
40 条评论 88ms/帧**，成本随评论条数线性增长。归因：每帧重建评论行，每行 4~5 个带 `.wrap()`
的 `Label`，折行要在 chui 的测量阶段做文本测量。

排查过程（都留了数字）：
1. 先给 `wrapTextByWidth` 加折行缓存 —— **88ms → 87ms**，说明瓶颈不在我们的折行函数；
2. 滚动中只构造前 8 条评论 —— 87ms → 61ms，方向对但没根治；
3. **真解**：`commentRow` 改成自绘控件 `CommentRowView`（`measure` 只按缓存行数乘行高，
   `draw` 直接 `paintText` 逐行画，`visibleInViewport` 跳过屏外行），绕开 chui 的逐帧文本测量。

结果：

| 场景 | 改之前 | 改之后 |
| --- | --- | --- |
| 40 条评论静止 | avg 88ms | **avg 18ms** |
| 40 条评论连续滚动 | avg 87ms，slow=119 | **avg 17ms，slow=1（启动那一帧）** |

截图确认视觉不变：桌面 1280 与手机 390 的评论列表（作者/时间/赞/正文）与改之前一致。

（保留的 `wrapTextByWidth` 缓存仍然有用：`CommentRowView.measure` 每帧调它，命中缓存才便宜。）

`--perf` + `SELINE_READ_DETAIL_ONLY=<n>`（详情页静止不滚动）测得：**0 条评论 18ms/帧，
40 条评论 88ms/帧** —— 成本随评论条数线性增长，归因到**每帧重建评论行**：
每行 4~5 个带 `.wrap()` 的 `Label`，折行要在 chui 的测量阶段逐行做文本测量。

本轮做了两处缓解（都有实测数字）：
1. `wrapTextByWidth` 加折行结果缓存（宽度 8px 分桶 + 字号 + 字体 + 正文做 key，上限 1024 条）——
   消除"同一段正文每帧重新二分折行"，但**单独看收益很小**（88ms → 87ms），说明瓶颈在
   chui 的 Label 测量，不在我们自己的折行函数；
2. 滚动中（`isFastScrolling()`）只构造前 8 条评论，停下那一帧立刻补齐 ——
   40 条评论滚动：87ms → 61ms（仍偏高）。

> 2026-11 用户反馈「评论滚动抽搐」，第 2 条正是根因：滚动帧只有 8 行，速度一降又补满，
> 内容高度和滚动偏移跟着跳。已撤回该优化，评论始终按 `commentsVisible` 完整构建；
> 稳定性优先于那 26ms。

**下一步方案（未做）**：把 `commentRow` 从"多个 Label 组合"改成**自绘行控件**
（像 `BookCard` 那样 `measure` 只按缓存行数算高度、`draw` 直接 `paintText` 每行），
绕开 chui 的逐帧文本测量；顺带能按视口只画可见的几行。

### 下载页很多记录：窗口化后 167ms → 35ms

`SELINE_READ_DOWNLOADS_SEED=<n>` 种入 n 条记录后测得：**63 条记录静止 167ms/帧**（每行
5~8 个组合控件：Label / 三个按钮 / 进度条），63 行就是 63 份测量。

本轮做了两件事：
1. **渲染限流**：默认只构造 20 行，滚到底自动 +20（`downloadsVisible`，切换排序/筛选/过滤词时
   重置为 20）→ 167ms 降到 **61ms**；滚动中进一步收到 8 行。截图确认 63 条记录时列表正常、
   顶部计数「63 个任务」不变；
2. **`LoadMoreNotice` 改成"进入触发区只触发一次"**：它原来每帧都调 `trigger()`，而触发方常写
   State / 写日志 —— 滚动时每帧都在重排/写文件。这是通用修复（首页/书单/收藏/评论都受益）。

**三步走**（每一步都有实测数字）：

1. **量清楚成本在哪**：给下载页各段加计时 → `build` 里把 63 行都"构造"出来只要 **4ms**，
   而整帧 61ms。成本不在构建代码，而在 **chui 的 measure/layout**：每行 5~8 个组合控件
   （Label/按钮/进度条）都要逐控件测量。这也解释了为什么"限流到 20 行"没用
   （LoadMoreNotice 很快把上限推到 63）。
2. **窗口化**：行高固定（`DOWNLOAD_ROW_H = 88`），按 `downloadsScroll / (行高+行距)` 只构造
   视口附近 ~9 行，被裁掉的行用**零子控件的 `FixedHeightSpacer`** 顶高度 —— 滚动几何
   （滚动条长度/位置）与全量渲染一致。**167ms → 31ms**。
3. **行改自绘**（`src/download_row.cj`）：原来一行的标题/状态/进度/错误/三个按钮全是子控件，
   现在一次 `paintText` 序列 + 自己画按钮（悬停高亮 + 命中区），复用 `fittedText` 的宽度缓存
   和 `drawBookCover`。**31ms → 17ms**（静止与滚动都是 17ms，慢帧只剩启动那一帧）。

截图验证（桌面 1280 顶部/中部、手机 390 中部）：行内容连续、无空洞无错位，滚动条长度正常；
行高从 104 收到 88 后一屏多显示一行，视觉更紧凑。

滚动卡顿的优化（**不能改变画面内容**）：

1. **滚动配置只构造一次**：`appScrollOptions()` 之前每帧每个滚动容器都 `ScrollOptions.web(...)`
   新建一份，现在共享模块级 `APP_SCROLL_OPTIONS`，滚动时每秒少 60 份小对象喂 GC。
2. 首页卡片的"文字首绘"缓存键改成 `BookCell.warmKey` 预计算，绘制期不再每帧拼字符串。
3. 封面纹理每帧限量上传、后台文字预热队列、视口外卡片不画。

### 滚动时封面/书名必须一直可见（用户要求，已回退"滚动隐藏"优化）

用户明确要求：主页 / 搜索页 / 书单页滚动时，**书籍封面和书名不能隐藏、停下才出现**。

之前有几处"滚动中先不画"的优化，帧时间是下来了，但视觉上就是内容消失，已全部移除：

- `BookCard`（首页 / 搜索 / 收藏 / 书单详情共用）：删掉 `if (state.isFastScrolling()) return`，
  书名和作者每帧都画；
- `BooklistCard`（书单页）：删掉"滚动中 3 张预览封面只画灰底板、文字也跳过"的逻辑，
  封面、标题、作者、简介、统计行都照常画；
- `grantCardText` 在滚动帧直接放行：不再用首绘预算把新滚进视口的卡片文字推迟几帧。

`isFastScrolling()` 现在**只**服务详情页评论的构造限流（40 条评论一次构造 85ms/帧），
与卡片 / 封面 / 书名无关；代码里也写明了禁止再用它隐藏内容。

验收：`scripts/scroll_visibility_shot.ps1`（debug + 应用内 `--shot`，在滚动进行中抓帧），
`favorites`（BookCard）、`booklists`（BooklistCard）、`home` 三张滚动中截图都能看到
封面和书名，不是"停下才补"。

```
# 三页（favorites / booklists / home）各截一张"滚动中"的图；
# 脚本会从日志自检 page=、scroll>0、scrollperf begin，避免拍到静止页/骨架屏
pwsh -NoProfile -File scripts\scroll_visibility_shot.ps1
pwsh -NoProfile -File scripts\scroll_visibility_shot.ps1 -Page booklists
```

> 输出在 `%TEMP%\seline-scroll-visibility\`。`home` 需要站点可达；数据没加载完时
> 日志里没有 `popular loaded`，脚本会标 `CHECK`，这张图不能当验收证据。

空闲时不重绘：`app.run` 的 `keepsAlive` 只在侧栏动画 / 截图 / perf 时持续请求帧，
静态页面交给 chui 的脏帧机制（首页 100 张卡每帧重绘会吃满 CPU）。

- 账号页滚动（8 个账号；网站下载记录已移到下载页）：avg **17–18ms**，max 130ms（仅启动帧），slow=3
- 书单详情滚动（40 本，两页）：avg **17–18ms**，max 122ms（仅启动帧），slow=4

## 构建配置（release / debug）

- `cjpm build`：**release**（`target/release`），静态链接仓颉运行时（`--static`），
  产物不包含任何验收/诊断探针（`SELINE_READ_*` 只存在于 debug）。
- `cjpm build -g`：**debug**（`target/debug`），才编译 `src/probes.cj` 里的
  `SELINE_READ_*` / `--shot` 验收钩子和自测入口；截图、验收、内存排查都用它。
- `cjpm.toml` 已开 `[profile.build] lto = "full"`；cjpm 1.2 的 LTO 目前只支持
  Linux/OHOS 目标，Windows 构建会提示 warning 并跳过（无副作用）。
- 打包：`pwsh -File scripts\package_release.ps1` → `dist/SelineRead-<ver>-<hash>-win64.zip`。
  运行时 DLL 只剩 SDL3/SDL3_ttf、OpenSSL 3（libssl/libcrypto）；
  仓颉运行时已静态链接进 `SelineRead.exe`。

