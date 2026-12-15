import { AbilityConstant } from '@kit.AbilityKit'
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so'
import { XContext } from './XContext'

/** 接续数据提供者：实时返回当前页面要迁移的业务字段；返回 undefined 表示当前不可接续 */
export type ContinuationProvider = () => Record<string, Object> | undefined

/**
 * 通用应用接续（跨端迁移）封装，不包含具体业务字段，可给其它项目复用。
 *
 * 用法：
 * 1. 页面准备好可以接续时调用 register(provider, owner)，内部把迁移状态设为 ACTIVE；
 * 2. 页面离开时调用 unregister(owner)，只关闭自己注册的监听并把状态设为 INACTIVE；
 * 3. UIAbility.onContinue 调用 writeTo(wantParam)，把 provider 返回的字段写入迁移参数；
 * 4. 目标端在 onCreate/onNewWant 中读取 want.parameters，由项目自己的业务代码恢复页面。
 *
 * 注意：应用接续由系统多设备协同触发，没有页面内按钮；端侧需开启 WLAN/蓝牙/接续。
 */
export class Continuation {
  private readonly log: LinderLog = new LinderLog('Continuation')
  private provider?: ContinuationProvider
  private activeOwner?: object
  /** 本地记录的系统迁移状态；系统默认 ACTIVE，启动时 disable() 会强制同步为 INACTIVE */
  private enabled: boolean = true

  /**
   * 注册接续数据提供者并开启系统接续能力。
   * 重复注册（如页面重新显示）只替换 provider / owner。
   */
  register(provider: ContinuationProvider, owner?: object): void {
    this.provider = provider
    this.activeOwner = owner ?? provider
    this.applyState(true, false)
  }

  /** 取消注册并关闭接续；传 owner 时只有当前注册者才生效，避免旧页面误关新页面。 */
  unregister(owner?: object): void {
    if (owner !== undefined && this.activeOwner !== owner) {
      return
    }
    this.provider = undefined
    this.activeOwner = undefined
    this.applyState(false, false)
  }

  /** 强制清空本地注册并把系统接续状态设为 INACTIVE（用于应用启动 / 接续到本端时）。 */
  disable(): void {
    this.provider = undefined
    this.activeOwner = undefined
    this.applyState(false, true)
  }

  /** 当前是否有可用的接续数据提供者。 */
  isRegistered(): boolean {
    return this.provider !== undefined
  }

  /**
   * 供 UIAbility.onContinue 调用：把当前页面提供的数据写入系统迁移参数。
   * 返回值：true 表示已写入，可以返回 AGREE；false 表示当前没有可接续内容，应返回 REJECT。
   */
  writeTo(wantParam: Record<string, Object>): boolean {
    const data: Record<string, Object> | undefined =
      this.provider !== undefined ? this.provider() : undefined
    if (data === undefined) {
      this.log.warn('当前没有可接续的页面数据')
      return false
    }
    for (const key of Object.keys(data)) {
      // 系统预置字段由框架管理，不允许业务覆盖
      if (key === 'version' || key === 'targetDevice') {
        continue
      }
      const value = data[key]
      if (value !== undefined) {
        wantParam[key] = value
      }
    }
    return true
  }

  private applyState(enabled: boolean, force: boolean): void {
    if (!force && this.enabled === enabled) {
      return
    }
    this.enabled = enabled
    try {
      const context = XContext.getAbilityContext()
      if (context === undefined) {
        this.log.warn('设置接续状态失败：AbilityContext 尚未初始化')
        return
      }
      context.setMissionContinueState(enabled ? AbilityConstant.ContinueState.ACTIVE :
        AbilityConstant.ContinueState.INACTIVE, (err) => {
        // 成功时部分版本回调的 err 为 undefined，部分版本为 { code: 0 }，code 非 0 才算失败
        if (err !== undefined && err.code !== 0) {
          this.log.warn(`设置接续状态失败 enabled=${enabled} code=${err.code} message=${err.message}`)
        } else {
          this.log.info(enabled ? '已开启应用接续' : '已关闭应用接续')
        }
      })
    } catch (error) {
      this.log.warn(`设置接续状态异常 enabled=${enabled}: ${error}`)
    }
  }
}

export const continuation: Continuation = new Continuation()
