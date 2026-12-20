/**
 * 本地账户库。
 *
 * 只存「重新登录要用到的最小信息」：邮箱、用户 id、昵称、userKey，
 * 外加一个 isChoosed 记住上次用的是哪个账户。
 * 下载配额那类会变的数据不落库，进页面时用 getProfile 现拉。
 */

import { relationalStore } from "@kit.ArkData"
import { BusinessError } from "@kit.BasicServicesKit"
import { BookInfoArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { DownloadStatus } from "../models/DownloadTypes"
import { Row, XDataBase } from "../tools/XDataBase"
import { DownloadModel, downloadVM } from "../viewmodels/download"
import { ZlibAccount } from "../viewmodels/zlibAccount"
import { ZlibCustomSite } from "../viewmodels/zlibCustomSite"
import { SearchHistoryItem } from "../viewmodels/searchHistoryItem"
import { zlibVM } from "../viewmodels/zlib"
import { LinderLog } from "libohos_app_cangjie_entry.applog.so"

const log = new LinderLog("DataBase")

/** 全局唯一的库实例，后续写入也复用它。 */
export const dataBase: XDataBase = new XDataBase()

/** 建库任务。只跑一次，所有读写入口都等它。 */
let initTask: Promise<void> | undefined = undefined

/** 在途的读账户任务。并发调用复用同一个，跑完释放。 */
let readAccountTask: Promise<void> | undefined = undefined

/**
 * 确保库已打开。
 *
 * 页面可能在 EntryAbility 的 initDatabase 完成之前就发起读写（启动时
 * 首页抢跑），所以每个出口函数先走这里，而不是假设调用方一定初始化过。
 */
async function ensureOpen(): Promise<void> {
  if (dataBase.isOpen()) {
    return
  }
  await initDatabase()
}

/** 行值 -> number。列可能是 NULL 或类型不符，兜底成 0。 */
function asNumber(value: relationalStore.ValueType): number {
  return typeof value === 'number' ? value : 0
}

/** 行值 -> string。 */
function asString(value: relationalStore.ValueType): string {
  return typeof value === 'string' ? value : ''
}

/**
 * 初始化数据库：建库 + 建表。
 *
 * 只真正跑一次，后续调用复用同一个 Promise。
 * 版本号改结构时 +1，并在迁移回调里补对应增量段。
 */
export function initDatabase(): Promise<void> {
  if (initTask === undefined) {
    initTask = doInitDatabase()
  }
  return initTask
}

async function doInitDatabase(): Promise<void> {
  log.info('开始初始化 SelineRead.db')
  try {
    await dataBase.open('SelineRead.db', 1, async (from: number, to: number) => {
      log.info(`数据库版本升级 ${from} -> ${to}`)
      if (from < 1) {
        log.info('建表 ZlibAccount')
        await dataBase.createTable('ZlibAccount', [
          'accountEmail TEXT PRIMARY KEY',
          'userID INTEGER',
          'userName TEXT',
          'userKey TEXT',
          'isChoosed INTEGER DEFAULT 0'
        ])
        log.info('建表 LocalDownloadHistory')
        await dataBase.createTable('LocalDownloadHistory', [
          'downloadID INTEGER PRIMARY KEY AUTOINCREMENT',
          'cover TEXT',
          'downloadStatus INTEGER',
          'title TEXT',
          'author TEXT',
          'id INTEGER',
          'hash TEXT',
          'downloadTime INTEGER',
          'filePath TEXT'
        ])
        log.info('建表 ZlibCustomSite')
        await dataBase.createTable('ZlibCustomSite', [
          'id INTEGER PRIMARY KEY AUTOINCREMENT',
          'address TEXT NOT NULL UNIQUE'
        ])
        // 自定义站表创建时写入默认提供的官方主站
        log.info('写入默认自定义站 https://bookroom.lifestyle')
        await dataBase.execute(
          'INSERT OR IGNORE INTO ZlibCustomSite (address) VALUES (?)',
          ['https://bookroom.lifestyle']
        )
        log.info('建表 HomeSearchHistory')
        await dataBase.createTable('HomeSearchHistory', [
          'value TEXT PRIMARY KEY',
          'time INTEGER NOT NULL'
        ])
        log.info('建表 BookListSearchHistory')
        await dataBase.createTable('BookListSearchHistory', [
          'value TEXT PRIMARY KEY',
          'time INTEGER NOT NULL'
        ])
      }
    })
    log.info(`数据库就绪，当前版本 ${dataBase.getVersion()}`)
  } catch (error) {
    log.error(`初始化数据库失败: ${error}`)
  }
}

/**
 * 读取全部账户并推送到 `zlibVM.accountList`。
 *
 * 整体替换而不是追加：数据库里有什么，列表就是什么，避免反复调用后面
 * 出现重复账户。isChoosed 为 1 的那条会被设为当前账户。
 *
 * 并发调用合并成一次：启动时 EntryAbility 和首页可能同时触发，
 * 各读一遍会重复查库、重复重置列表。完成后释放，之后调用照常重读。
 */
export function readAccount(): Promise<void> {
  if (readAccountTask === undefined) {
    readAccountTask = doReadAccount().then(() => {
      readAccountTask = undefined
    }, () => {
      readAccountTask = undefined
    })
  }
  return readAccountTask
}

async function doReadAccount(): Promise<void> {
  await ensureOpen()
  log.info('开始读取账户')
  try {
    const rows: Row[] = await dataBase.query('SELECT * FROM ZlibAccount')

    const accounts: ZlibAccount[] = []
    let choosed: ZlibAccount | undefined = undefined

    for (const row of rows) {
      const account: ZlibAccount =
        ZlibAccount.fromIDAndKey(asNumber(row['userID']), asString(row['userKey']))
      account.userName = asString(row['userName'])
      account.userAccount = asString(row['accountEmail'])
      // 库里不存配额，标记为「还没拿过资料」，进页面后再 getProfile 补
      account.hasGetData = false

      if (asNumber(row['isChoosed']) === 1) {
        choosed = account
      }
      accounts.unshift(account)
    }

    zlibVM.accountList.clearData()
    zlibVM.accountList.pushAllData(accounts)

    if (choosed !== undefined) {
      zlibVM.currentAccount = choosed
      // 保存的账户即完整登录态：读取到当前账户后直接把凭证交给底层客户端
      choosed.changeClient()
      log.info(`读取账户完成，共 ${accounts.length} 条，当前账户 ${choosed.userAccount}`)
    } else {
      log.info(`读取账户完成，共 ${accounts.length} 条，没有标记当前账户`)
    }
  } catch (error) {
    log.error(`读取账户失败: ${error}`)
  }
  // 无论成功失败都标记「读过了」：失败时页面走未登录分支，不反复重试
  zlibVM.accountLoaded = true
}

/** 库里是否已经有这个邮箱。登录前用它拦重复账户。 */
export async function hasAccount(email: string): Promise<boolean> {
  await ensureOpen()
  const row: Row | undefined =
    await dataBase.queryFirst('SELECT accountEmail FROM ZlibAccount WHERE accountEmail = ?', [email])
  const exists = row !== undefined
  log.info(`查重 ${email}: ${exists ? '已存在' : '不存在'}`)
  return exists
}

/**
 * 写入 / 更新一个账户。
 *
 * 用 INSERT OR REPLACE：主键是邮箱，重复登录同一账号时就地覆盖，不会报冲突。
 * `isChoosed` 为 true 时先把其它行清零，保证只有一条「当前账户」。
 */
export async function saveAccount(account: ZlibAccount, isChoosed: boolean = false): Promise<void> {
  await ensureOpen()
  log.info(`保存账户 ${account.userAccount}${isChoosed ? '（设为当前）' : ''}`)
  try {
    if (isChoosed) {
      await dataBase.execute('UPDATE ZlibAccount SET isChoosed = 0')
    }
    await dataBase.execute(
      'INSERT OR REPLACE INTO ZlibAccount (accountEmail, userID, userName, userKey, isChoosed) VALUES (?, ?, ?, ?, ?)',
      [account.userAccount, account.userID, account.userName, account.userKey, isChoosed ? 1 : 0]
    )
    log.info(`保存账户成功 ${account.userAccount}`)
  } catch (error) {
    log.error(`保存账户失败 ${account.userAccount}: ${error}`)
  }
}

/**
 * 删除一个账户（按邮箱）。主键是邮箱，删不到就是本来没有。
 */
export async function deleteAccount(account: ZlibAccount): Promise<void> {
  await ensureOpen()
  log.info(`删除账户 ${account.userAccount}`)
  try {
    await dataBase.execute('DELETE FROM ZlibAccount WHERE accountEmail = ?', [account.userAccount])
    log.info(`删除账户完成 ${account.userAccount}`)
  } catch (error) {
    log.error(`删除账户失败 ${account.userAccount}: ${error}`)
  }
}

/**
 * 更新「当前选中账户」：把该邮箱置 1，其余全部归 0。
 *
 * 切换账号时调用。用一条 CASE 语句整表刷一遍，避免先清零再置位之间
 * 出现「没有任何账户被选中」的中间态。
 */
export async function chooseAccount(account: ZlibAccount): Promise<void> {
  await ensureOpen()
  log.info(`更新选中账户 ${account.userAccount}`)
  try {
    await dataBase.execute(
      'UPDATE ZlibAccount SET isChoosed = CASE WHEN accountEmail = ? THEN 1 ELSE 0 END',
      [account.userAccount]
    )
    log.info(`更新选中账户完成 ${account.userAccount}`)
  } catch (error) {
    log.error(`更新选中账户失败 ${account.userAccount}: ${error}`)
  }
}

/**
 * 读取本地下载历史并写入 `downloadVM.localEntries`。
 *
 * 还原出来的记录没有下载任务（`DownloadModel` 的 task 为空），
 * 只用于展示：状态、进度这类信息来自库里的快照。
 */
export async function readLocalDownloadHistory(): Promise<void> {
  await ensureOpen()
  log.info('开始读取本地下载历史')
  try {
    const rows: Row[] = await dataBase.query('SELECT * FROM LocalDownloadHistory')
    const entries: DownloadModel[] = []
    for (const row of rows) {
      const info: BookInfoArk = new BookInfoArk()
      info.id = asNumber(row['id'])
      info.title = asString(row['title'])
      info.author = asString(row['author'])
      info.cover = asString(row['cover'])
      info.hash = asString(row['hash'])

      const entry: DownloadModel = new DownloadModel(info)
      entry.downloadID = asNumber(row['downloadID'])
      entry.status = asNumber(row['downloadStatus']) as DownloadStatus
      entry.downloadTime = asNumber(row['downloadTime'])
      entry.filePath = asString(row['filePath'])
      // title 列存的是下载时的 downloadInfo.fileName；老记录里是图书标题，直接沿用即可
      entry.fileName = asString(row['title'])
      entries.unshift(entry)
    }
    downloadVM.localEntries.clearData()
    downloadVM.localEntries.pushAllData(entries)
    log.info(`读取本地下载历史完成，共 ${entries.length} 条`)
  } catch (error) {
    log.error(`读取本地下载历史失败: ${error}`)
  }
}

/**
 * 写入一条本地下载记录，返回数据库生成的自增 downloadID；
 * 失败返回 0（主键不会为 0，可当无效值用）。
 */
export async function saveLocalDownload(entry: DownloadModel): Promise<number> {
  await ensureOpen()
  // 以下载地址接口返回的文件名为准；异常缺失时退回图书标题
  const title = entry.fileName.length > 0 ? entry.fileName : entry.bookInfo.title
  log.info(`保存本地下载 ${title}`)
  // 仓颉侧有些接口返回的书目字段在运行时是 undefined，ValuesBucket 里带 undefined
  // 会让 insert 直接失败（报 "SQLite: Generic error. Possible causes: Insert failed"），
  // 所以入库前统一兜底成字符串 / 数字，顺便把原始类型打进日志便于回溯。
  const cover: string = entry.bookInfo.cover ? entry.bookInfo.cover : ''
  const author: string = entry.bookInfo.author ? entry.bookInfo.author : ''
  const bookID: number = entry.bookInfo.id ? entry.bookInfo.id : 0
  const hash: string = entry.bookInfo.hash ? entry.bookInfo.hash : ''
  const downloadTime: number = entry.downloadTime > 0 ? entry.downloadTime : Date.now()
  const filePath: string = entry.filePath ? entry.filePath : ''
  log.info(`字段类型 cover=${typeof entry.bookInfo.cover} author=${typeof entry.bookInfo.author} ` +
    `id=${typeof entry.bookInfo.id} hash=${typeof entry.bookInfo.hash} downloadTime=${typeof entry.downloadTime}`)
  try {
    const downloadID: number = await dataBase.insert('LocalDownloadHistory', {
      cover: cover,
      downloadStatus: entry.status,
      title: title,
      author: author,
      id: bookID,
      hash: hash,
      downloadTime: downloadTime,
      filePath: filePath
    })
    log.info(`保存本地下载成功 ${title} downloadID=${downloadID}`)
    return downloadID
  } catch (error) {
    const e = error as BusinessError
    log.error(`保存本地下载失败 ${title}: code=${e.code} msg=${e.message}`)
    return 0
  }
}

/** 下载完成后写回真实落盘路径（重名时下载器会自动改名）。 */
export async function updateLocalDownloadPath(downloadID: number, filePath: string): Promise<void> {
  if (downloadID <= 0 || filePath.length == 0) {
    return
  }
  log.info(`更新落盘路径 downloadID=${downloadID} path=${filePath}`)
  try {
    await dataBase.execute(
      'UPDATE LocalDownloadHistory SET filePath = ? WHERE downloadID = ?',
      [filePath, downloadID]
    )
  } catch (error) {
    log.error(`更新落盘路径失败 downloadID=${downloadID}: ${error}`)
  }
}

/** 按 downloadID 删除一条本地下载记录。downloadID 无效时直接返回。 */
export async function deleteLocalDownload(downloadID: number): Promise<void> {
  await ensureOpen()
  if (downloadID <= 0) {
    log.warn(`跳过删除：downloadID 无效（${downloadID}），这条记录本来就没入库`)
    return
  }
  log.info(`删除本地下载 downloadID=${downloadID}`)
  try {
    await dataBase.execute('DELETE FROM LocalDownloadHistory WHERE downloadID = ?', [downloadID])
    log.info(`删除本地下载完成 downloadID=${downloadID}`)
  } catch (error) {
    log.error(`删除本地下载失败 downloadID=${downloadID}: ${error}`)
  }
}

/** 按 downloadID 更新下载状态。downloadID 无效时直接返回。 */
export async function updateLocalDownloadStatus(downloadID: number, status: DownloadStatus): Promise<void> {
  await ensureOpen()
  if (downloadID <= 0) {
    // 记录还没入库（插入是异步的），这条状态无处可写
    log.warn(`跳过状态更新：downloadID 无效（${downloadID}），status=${status}`)
    return
  }
  log.info(`更新下载状态 downloadID=${downloadID} status=${status}`)
  try {
    await dataBase.execute(
      'UPDATE LocalDownloadHistory SET downloadStatus = ? WHERE downloadID = ?',
      [status, downloadID]
    )
    log.info(`更新下载状态完成 downloadID=${downloadID}`)
  } catch (error) {
    log.error(`更新下载状态失败 downloadID=${downloadID}: ${error}`)
  }
}

// ---------- ZlibCustomSite（自定义站点列表） ----------

/** 读取全部自定义站点，按 id 升序（先添加的在前）。 */
export async function listCustomSites(): Promise<ZlibCustomSite[]> {
  await ensureOpen()
  try {
    const rows: Row[] = await dataBase.query('SELECT id, address FROM ZlibCustomSite ORDER BY id ASC')
    const sites: ZlibCustomSite[] = []
    for (const row of rows) {
      sites.push(new ZlibCustomSite(asNumber(row['id']), asString(row['address'])))
    }
    log.info(`读取自定义站完成，共 ${sites.length} 条`)
    return sites
  } catch (error) {
    log.error(`读取自定义站失败: ${error}`)
    return []
  }
}

/**
 * 新增一个自定义站点。
 * @returns 成功返回新条目的自增 id；地址重复或失败返回 -1
 */
export async function addCustomSite(address: string): Promise<number> {
  await ensureOpen()
  try {
    const id = await dataBase.insert('ZlibCustomSite', { address: address })
    log.info(`新增自定义站 id=${id} address=${address}`)
    return id
  } catch (error) {
    log.error(`新增自定义站失败 address=${address}: ${error}`)
    return -1
  }
}

/**
 * 自动换站后，用新地址覆盖当前选中的自定义站记录。
 * @returns 是否更新成功
 */
export async function updateCustomSiteAddress(id: number, address: string): Promise<boolean> {
  await ensureOpen()
  if (id <= 0) {
    return false
  }
  try {
    await dataBase.execute('UPDATE ZlibCustomSite SET address = ? WHERE id = ?', [address, id])
    log.info(`更新自定义站地址 id=${id} address=${address}`)
    return true
  } catch (error) {
    log.error(`更新自定义站地址失败 id=${id} address=${address}: ${error}`)
    return false
  }
}

/** 按自增 id 删除一个自定义站点；返回是否成功。 */
export async function deleteCustomSite(id: number): Promise<boolean> {
  await ensureOpen()
  try {
    await dataBase.execute('DELETE FROM ZlibCustomSite WHERE id = ?', [id])
    log.info(`删除自定义站 id=${id}`)
    return true
  } catch (error) {
    log.error(`删除自定义站失败 id=${id}: ${error}`)
    return false
  }
}

// ---------- 搜索历史（HomeSearchHistory / BookListSearchHistory） ----------

/** 按时间倒序读取一张搜索历史表；同一时间戳再按插入顺序(rowid)倒序，保证最新在最前。 */
async function readSearchHistory(table: string): Promise<SearchHistoryItem[]> {
  await ensureOpen()
  try {
    const rows: Row[] = await dataBase.query(
      `SELECT value, time FROM ${table} ORDER BY time DESC, rowid DESC`
    )
    const items: SearchHistoryItem[] = []
    for (const row of rows) {
      items.push(new SearchHistoryItem(asString(row['value']), asNumber(row['time'])))
    }
    return items
  } catch (error) {
    log.error(`读取搜索历史失败 table=${table}: ${error}`)
    return []
  }
}

/** 记录一条搜索：value 已存在时用新的 time 覆盖，从而刷新排序位置到最前面。 */
async function saveSearchHistory(table: string, value: string, time: number): Promise<void> {
  await ensureOpen()
  const keyword = value.trim()
  if (keyword.length === 0) {
    return
  }
  try {
    await dataBase.execute(
      `INSERT OR REPLACE INTO ${table} (value, time) VALUES (?, ?)`,
      [keyword, time]
    )
    log.info(`记录搜索历史 table=${table} value=${keyword}`)
  } catch (error) {
    log.error(`记录搜索历史失败 table=${table} value=${keyword}: ${error}`)
  }
}

async function removeSearchHistory(table: string, value: string): Promise<void> {
  await ensureOpen()
  try {
    await dataBase.execute(`DELETE FROM ${table} WHERE value = ?`, [value])
    log.info(`删除单条搜索历史 table=${table} value=${value}`)
  } catch (error) {
    log.error(`删除搜索历史失败 table=${table} value=${value}: ${error}`)
  }
}

async function wipeSearchHistory(table: string): Promise<void> {
  await ensureOpen()
  try {
    await dataBase.execute(`DELETE FROM ${table}`)
    log.info(`清空搜索历史 table=${table}`)
  } catch (error) {
    log.error(`清空搜索历史失败 table=${table}: ${error}`)
  }
}

export function readHomeSearchHistory(): Promise<SearchHistoryItem[]> {
  return readSearchHistory('HomeSearchHistory')
}

export function saveHomeSearchHistory(value: string, time: number): Promise<void> {
  return saveSearchHistory('HomeSearchHistory', value, time)
}

export function removeHomeSearchHistory(value: string): Promise<void> {
  return removeSearchHistory('HomeSearchHistory', value)
}

export function wipeHomeSearchHistory(): Promise<void> {
  return wipeSearchHistory('HomeSearchHistory')
}

export function readBookListSearchHistory(): Promise<SearchHistoryItem[]> {
  return readSearchHistory('BookListSearchHistory')
}

export function saveBookListSearchHistory(value: string, time: number): Promise<void> {
  return saveSearchHistory('BookListSearchHistory', value, time)
}

export function removeBookListSearchHistory(value: string): Promise<void> {
  return removeSearchHistory('BookListSearchHistory', value)
}

export function wipeBookListSearchHistory(): Promise<void> {
  return wipeSearchHistory('BookListSearchHistory')
}
