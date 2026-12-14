/**
 * ArkData 关系型数据库（RDB）的简易封装。
 *
 * 只覆盖最常用的三件事：建表、写入、查询，参数一律走 `?` 占位符。
 * 表名 / 列名由调用方拼进 SQL——它们应当是代码里写死的结构，不要接用户输入。
 *
 * 用法：
 *   const db = new XDataBase()
 *   await db.open('reader.db', 2, async (from, to) => {
 *     if (from < 1) {
 *       // 全新安装：直接建最终结构，然后 return 跳过后面所有增量
 *       await db.createTable('book', ['id INTEGER PRIMARY KEY', 'title TEXT', 'size INTEGER'])
 *       return
 *     }
 *     if (from < 2) {
 *       // 老库从 1 升到 2：只补这一版新增的列
 *       await db.execute('ALTER TABLE book ADD COLUMN size INTEGER')
 *     }
 *   })
 *   await db.insert('book', { id: 1, title: '书名', size: 1024 })
 *   const rows = await db.query('SELECT * FROM book WHERE size > ?', [100])
 *   await db.close()
 */

import { relationalStore } from '@kit.ArkData'
import { XContext } from './XContext'

/** 一行数据：列名 -> 值。 */
export type Row = Record<string, relationalStore.ValueType>

/**
 * 版本升级回调。
 *
 * `from` 是库当前记录的版本（全新的库为 0），`to` 是本次要升到的版本。
 * 回调里可以直接用外部持有的 XDataBase 实例执行建表 / ALTER。
 */
export type Migration = (from: number, to: number) => Promise<void>

export class XDataBase {
  private store: relationalStore.RdbStore | undefined = undefined

  /**
   * 打开数据库，不存在则创建，并按需执行版本升级。
   *
   * 同名库重复调用直接复用已打开的实例——同一个进程里重复 getRdbStore
   * 同名库会出问题，所以这里先挡一道。
   *
   * 版本规则：`store.version` 记录已升到的版本，只有 `当前 < version`
   * 才会跑 `onUpgrade`，跑完再写回 `version`。全新的库版本是 0，
   * 因此第一次打开同样会走一次回调（0 -> version），初始建表可以放在那里。
   */
  async open(name: string, version: number = 1, onUpgrade?: Migration,
    securityLevel: relationalStore.SecurityLevel = relationalStore.SecurityLevel.S1): Promise<void> {
    if (this.store !== undefined) {
      return
    }
    const config: relationalStore.StoreConfig = {
      name: name,
      securityLevel: securityLevel
    }
    const store = await relationalStore.getRdbStore(XContext.getAbilityContext(), config)
    this.store = store

    const current = store.version
    if (current < version) {
      if (onUpgrade !== undefined) {
        await onUpgrade(current, version)
      }
      // 升级成功后才落版本号：中途抛错则版本保持原样，下次启动会重试
      store.version = version
    }
  }

  /** 是否已经打开。 */
  isOpen(): boolean {
    return this.store !== undefined
  }

  /** 当前库版本；未打开返回 0。 */
  getVersion(): number {
    return this.store !== undefined ? this.store.version : 0
  }

  /** 取已打开的库，未打开直接抛错，避免静默失败。 */
  private requireStore(): relationalStore.RdbStore {
    if (this.store === undefined) {
      throw new Error('XDataBase 未打开：先调用 open(name)')
    }
    return this.store
  }

  /**
   * 建表（已存在则跳过）。
   *
   * columns 直接写列定义，例如：
   * `['id INTEGER PRIMARY KEY', 'title TEXT', 'size INTEGER']`
   */
  async createTable(table: string, columns: string[]): Promise<void> {
    if (columns.length === 0) {
      return
    }
    await this.requireStore().executeSql(`CREATE TABLE IF NOT EXISTS ${table} (${columns.join(', ')})`)
  }

  /** 删表（存在才删）。 */
  async dropTable(table: string): Promise<void> {
    await this.requireStore().executeSql(`DROP TABLE IF EXISTS ${table}`)
  }

  /** 写入一行，返回 rowId；失败返回 -1。 */
  async insert(table: string, values: relationalStore.ValuesBucket): Promise<number> {
    return this.requireStore().insert(table, values)
  }

  /** 批量写入，返回成功的条数。 */
  async insertAll(table: string, values: relationalStore.ValuesBucket[]): Promise<number> {
    if (values.length === 0) {
      return 0
    }
    return this.requireStore().batchInsert(table, values)
  }

  /** 查询，返回行数组；结果集在 finally 里关掉，异常路径也不会漏。 */
  async query(sql: string, args: relationalStore.ValueType[] = []): Promise<Row[]> {
    const resultSet = await this.requireStore().querySql(sql, args)
    const rows: Row[] = []
    try {
      while (resultSet.goToNextRow()) {
        const row: Row = {}
        const names = resultSet.columnNames
        for (let i = 0; i < names.length; i++) {
          row[names[i]] = resultSet.getValue(i)
        }
        rows.push(row)
      }
    } finally {
      resultSet.close()
    }
    return rows
  }

  /** 查询第一行，没数据返回 undefined。 */
  async queryFirst(sql: string, args: relationalStore.ValueType[] = []): Promise<Row | undefined> {
    const rows = await this.query(sql, args)
    return rows.length > 0 ? rows[0] : undefined
  }

  /** 执行任意 SQL：UPDATE / DELETE / 建索引等。 */
  async execute(sql: string, args: relationalStore.ValueType[] = []): Promise<void> {
    await this.requireStore().executeSql(sql, args)
  }

  /** 关闭数据库；重复调用安全。 */
  async close(): Promise<void> {
    const store = this.store
    if (store === undefined) {
      return
    }
    this.store = undefined
    await store.close()
  }
}
