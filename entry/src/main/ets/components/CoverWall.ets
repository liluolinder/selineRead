import { BookInfoBriefArk } from "libohos_app_cangjie_entry.zlibrary.so"
import { BasicDataSource } from "../models/BasicDataSource"
import { winVM } from "../viewmodels/window"
import { XContext } from "../tools/XContext"
import matrix4 from "@ohos.matrix4"

/** 一次渲染多少本（当前这本 + 两侧各 N 本），再多也没有可见空间 */
const VISIBLE_RADIUS: number = 3
/** 一侧最多渲染几本；屏幕再宽也用不上更多 */
const MAX_SIDE_COUNT: number = 8
/** 文字块距离系统底栏的留白 */
const TEXT_BOTTOM_PADDING: number = 12
/** 封面倒影与文字块之间的间距 */
const TEXT_GAP: number = 4
/**
 * 两侧封面的旋转角（度）。
 *
 * 参考图里两侧封面能看清整张脸，是斜着摆的卡片。
 * 50° 时投影剩 `cos50° ≈ 0.64` 倍宽，实测两侧摊得太开、像手掌摊平；
 * 降到 35°（`cos35° ≈ 0.82`），倾斜收敛、能看清的内容也更多。
 */
const SIDE_ANGLE: number = 35
/** 正中封面的放大倍数 */
const CENTER_SCALE: number = 1.32
/** 两侧封面的缩放倍数 */
const SIDE_SCALE: number = 0.86
/** 倒影占封面高度的比例。别太大，否则会压到底部书名 */
const REFLECTION_RATIO: number = 0.28
/** 倒影的起始透明度，越靠下越淡 */
const REFLECTION_OPACITY: number = 0.26
/** 松手后吸附到最近一本的动画时长（ms） */
const SNAP_DURATION: number = 260
/** 松手速度低于这个值（本/秒）就当普通拖拽，只吸附到最近一本，不滑行 */
const MIN_FLING_SPEED: number = 1.2
/** 惯性滑行的减速度（本/秒²）。越小滑得越远 */
const DECEL: number = 3.2
/** 惯性滑行最长多久（秒），防止一次甩出十几本 */
const MAX_FLING_TIME: number = 1.6
/** 滑行速度低于这个值（本/秒）就认为停下，收尾吸附到最近一本 */
const STOP_SPEED: number = 0.35
/**
 * 封面墙（Cover Flow）：中间一本正面放大，两侧绕 Y 轴旋转并向中心收拢，
 * 每本下方带倒影，底部显示当前书名与作者。
 *
 * 交互：左右拖拽翻页（带惯性）、点两侧封面跳到那本。
 *
 */
@ComponentV2
export struct CoverWall {
  @Param @Require dataSource: BasicDataSource<BookInfoBriefArk>
  /** 封面宽度下限（vp），高度按 2:3 推算。容器够大时会按比例放大，超过这个值 */
  @Param coverWidth: number = 168
  /**
   * 相机距离 = 封面宽度 × 这个倍数（换算成 px 后取负）。
   *
   * 越小透视越强。2.4 倍时相机离得太远，卡片转过去只是变窄，像平面堆叠；
   * 拉到 1.5 倍，近处那条边明显比远处那条高，才有参考图那种立体的斜面感。
   */
  @Param perspective: number = 1.5

  /**
   * 当前所在的连续位置，单位「本」。整数就是正好停在某一本上，
   * 小数是拖拽或惯性滑行途中的中间状态。
   *
   * 之前是 `index` + `drag` 两个状态，滑行距离被 `drag` 的上限卡住，
   * 快速滑动也就只能翻一本；合成一个连续位置后，惯性能按速度滑出好几本。
   *
   * 名字不能叫 `position`：`CustomComponent` 基类上已有同名的通用属性方法
   * （`.position()`，设置绝对定位），ArkTS 会报「不能赋给基类同名属性」。
   */
  @Local private scrollPos: number = 0
  /** 拖拽中关闭动画，否则封面会跟着手指慢半拍 */
  @Local private dragging: boolean = false
  /**
   * 松手吸附（慢速拖拽）时的长度。
   *
   * 只有吸附走补间动画：`0` 表示这次变化是惯性滑行逐帧算出来的，
   * 不能再叠加整段动画，否则每一帧都会被拉成一次长补间。
   */
  @Local private snapDuration: number = SNAP_DURATION
  /** 容器实际尺寸，用来决定封面该多大 */
  @Local private containerWidth: number = 0
  @Local private containerHeight: number = 0
  /** 手指按下那一刻的位置，拖拽位移从它算起（不是状态，不触发刷新） */
  private dragStart: number = 0
  /** 惯性滑行中的速度，单位「本/秒」；0 表示没在滑行 */
  private flingVelocity: number = 0
  /** 惯性滑行的定时器句柄，-1 表示没有在跑 */
  private flingTimer: number = -1

  /** 页面被移除时一定要停掉定时器，否则它会继续改一个已经不在界面上的组件 */
  aboutToDisappear(): void {
    this.stopFling()
  }

  /**
   * 容器可用宽度（vp）。
   *
   * `onAreaChange` 在窗口模式切换（自由多窗关闭/打开）后有时不再触发，
   * 尺寸会停留在旧窗口的大小上，封面于是按过大的尺寸算出来、顶出屏幕。
   * 所以这里取「组件自己量到的」和「窗口真实大小」里更小的那个：
   * 任一来源滞后，都会被另一个限制住。
   */
  private stageW(): number {
    const measured = this.containerWidth
    const window = winVM.windowWidth
    if (window > 0 && measured > 0) {
      return Math.min(measured, window)
    }
    return measured > 0 ? measured : window
  }

  private stageH(): number {
    const measured = this.containerHeight
    const window = winVM.windowHeight
    if (window > 0 && measured > 0) {
      return Math.min(measured, window)
    }
    return measured > 0 ? measured : window
  }

  private count(): number {
    return this.dataSource.totalCount()
  }

  /**
   * 顶部要让出的高度。
   *
   * 只避让状态栏/挖孔，不避让 `HomeToolBar`：封面墙模式下那条搜索栏本来就不该显示，
   * 把它算进避让量只会白白吃掉一半的垂直空间（之前多了 56vp，封面因此小了一圈）。
   */
  private topInset(): number {
    return Math.max(winVM.topRectHeight, 0)
  }

  /**
   * 底部文字区占的高度（vp）。
   *
   * 竖屏空间充裕，给足 92：书名 26 号一行 + 作者 16 号一行 + 行距留白。
   * 横屏容器只有 400vp 出头，再占这么多就把封面压没了，
   * 所以横屏收紧到 64，字号也相应变小。
   *
   * 判据要用 `stageW/stageH`（取两个来源里更小的），
   * 不能直接比 `containerWidth/containerHeight` ——
   * 窗口模式切换后它们可能滞后，横竖屏会判反。
   */
  private isWide(): boolean {
    return this.stageW() > this.stageH()
  }

  /**
   * 文字块自身的高度：书名一行 + 行距 + 作者一行。
   *
   * 横屏 18 + 2 + 13 的行高约 42；竖屏 26 + 6 + 16 约 61。
   */
  private bottomTextHeight(): number {
    return this.isWide() ? 42 : 61
  }

  /**
   * 底部真正要留出的空间。
   *
   * 必须和文字块的实际位置**逐项对齐**，否则封面组会提前收住，
   * 和书名之间空出一大块（之前 `bottomInset` 少了「留白」和「文字块高度」这两项，
   * 封面和书名之间就空了几十 vp）。
   *
   * 文字块的顶边 = 容器高 - 底栏 - TEXT_BOTTOM_PADDING - 文字块高度，
   * 封面组底边就在它上面 `TEXT_GAP` 处。
   */
  private bottomInset(): number {
    return Math.max(winVM.bottomRectHeight, 0) + TEXT_BOTTOM_PADDING +
      this.bottomTextHeight() + TEXT_GAP
  }

  /**
   * 封面实际宽度。
   *
   * 取宽、高两个约束里更小的那个，并且**下限不能是 `coverWidth`**：
   * `coverWidth` 是竖屏下的期望值，横屏时容器高度只有 400vp 出头，
   * 若硬把它抬到 `coverWidth`，封面就会顶出屏幕（横屏下整张卡片飞出去）。
   *
   * 高度约束必须扣掉：顶部避让、底部文字区（`bottomInset`）。
   * 封面 + 倒影的总高按 `1.5 × (1 + REFLECTION_RATIO)` 算，
   * 再乘 `CENTER_SCALE`（中间那本被放大）。
   */
  private coverW(): number {
    const w = this.stageW()
    const h = this.stageH()
    if (w <= 0 || h <= 0) {
      return this.coverWidth
    }
    /*
     * 横向占比：竖屏 0.42 让两侧各露半本；
     * 横屏横向更宽，用 0.30 让中间这本更收敛一些，把省下的空间换成高度。
     */
    const byWidth = w * (this.isWide() ? 0.30 : 0.42)
    // 封面组可用的垂直空间：上下都避让之后剩下的
    const usableHeight = Math.max(h - this.topInset() - this.bottomInset(), 100)
    const totalRatio = 1.5 * (1 + REFLECTION_RATIO)
    // 留 4% 间隙，避免浮点误差导致刚好贴住边界
    const byHeight = usableHeight * 0.96 / totalRatio / CENTER_SCALE
    // 下限给 56：横屏最小的手机也放得下，同时不至于缩到看不见
    return this.clamp(Math.min(byWidth, byHeight), 56, 640)
  }

  /**
   * 构造「矩形 → 梯形」的投影矩阵，供 `transform` 使用。
   *
   * ## 为什么不用 rotate / transform3D
   *
   * `.rotate({ y, angle, perspective })`：透视不生效，封面转过去只是变窄，上下边是平的。
   * `.transform3D(matrix4.init([...]))`：`matrix4.init` 是**列主序**，
   * 按行主序写会把透视项放到 z 平移的位置，旋转也被抵消。
   *
   * ## setPolyToPoly 的坐标系与「不能拉伸」
   *
   * `src` / `dst` 的点都在**组件自身坐标系**内，原点在组件左上角，单位 px。
   *
   * 关键约束：`setPolyToPoly` 做的是**四角映射**，它会按目标四边形的包围盒
   * 把源矩形整体拉伸过去。所以 `dst` 的宽高比例必须和 `src` 接近，
   * 否则画面会被压扁/拉长，看起来像斜切而不是旋转。
   *
   * 上一版的错误就在这里：目标宽取了 `w·cosθ·scale`（只有源的 55%），
   * 高度却接近源尺寸，横向硬挤了一次，于是每本书都成了斜切的平行四边形。
   *
   * 现在的做法：目标梯形**横向保持源宽**，只让左右两条边的**高度**不同：
   *   - 近边高 `h·d/(d-z)`，远边高 `h·d/(d+z)`
   *   - 两边各自以中心对齐（上下各差一半），整体高度取两者平均
   *
   * 这样画面只被纵向拉伸了极小的比例，透视效果靠「一边高一边低」表达。
   * 投影收窄（cosθ）改由外层 `.scale()` 负责，两者分开就不会互相污染。
   */
  private coverMatrix(i: number): matrix4.Matrix4Transit {
    const angle = this.itemAngle(i)
    const rad = Math.abs(angle) * Math.PI / 180
    const sin = Math.sin(rad)

    // 矩阵单位是 px，封面尺寸是 vp
    const w = XContext.vp2px(this.coverW())
    const h = w * 1.5 * (1 + REFLECTION_RATIO)
    const d = XContext.vp2px(this.coverW() * this.perspective)

    // 透视系数：近边放大，远边缩小
    const z = (w / 2) * sin
    const near = d / (d - z)
    const far = d / (d + z)

    // 以组件中心为基准，左右两条边各自居中，只改高度
    const cx = w / 2
    const cy = h / 2
    const nearH = (h / 2) * near
    const farH = (h / 2) * far

    /*
     * 近边在**内侧**：左侧那本的右边缘靠近观察者，右侧那本反之。
     *
     * 这样两侧的书都是朝中心「收拢」的 —— 和参考图一致：
     * 中间那本正面朝向观众，两侧的书像绕着一个圆心向外展开。
     *
     * 上一版把近边放在外侧（左书左边缘更高），画面是向外翻的，
     * 和参考图的圆心方向正好相反。
     */
    const leftH = angle > 0 ? farH : nearH
    const rightH = angle > 0 ? nearH : farH

    const src: matrix4.Point[] = [
      { x: 0, y: 0 }, { x: w, y: 0 }, { x: w, y: h }, { x: 0, y: h }
    ]
    const dst: matrix4.Point[] = [
      { x: 0, y: cy - leftH },
      { x: w, y: cy - rightH },
      { x: w, y: cy + rightH },
      { x: 0, y: cy + leftH }
    ]
    return matrix4.identity().setPolyToPoly({ src: src, dst: dst })
  }

  private coverHeight(): number {
    return this.coverW() * 1.5
  }

  /**
   * 相邻封面之间的间距：正中到第一本。
   *
   * 中间那本放大 1.32 倍，半宽 0.66 倍封面宽；第一本侧面书转过 35°，
   * 投影半宽约 `0.86 × cos35° ÷ 2 ≈ 0.35` 倍。它的内边缘落在 `gap - 0.35`，
   * 要压住中间那本的边缘（0.66），gap 得小于 1.01。
   *
   * 取 0.74：算上梯形变换后侧面的实际视觉边缘会再收一点，
   * 这个值能让第一本侧面书稳稳压在中间那本后面，不留黑缝。
   */
  private gap(): number {
    return this.coverW() * 0.74
  }

  /**
   * 两侧封面之间的间距。
   *
   * 侧面书转过 35° 后，投影宽约 `0.86 × cos35° ≈ 0.70` 倍封面宽。
   * 30% 的间距让每本露出约六成，从截图看偏松散；收到 22%，
   * 每本露出约七成重叠、只露一条明显可见的边，和参考图的紧贴感一致。
   */
  private stackGap(): number {
    return this.coverW() * 0.22
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.min(Math.max(value, min), max)
  }

  /**
   * 一侧要渲染几本。
   *
   * 参考图里两侧的封面是**铺出屏幕边缘**的（最外那本被屏幕截断），
   * 所以这里不做避让：算到能盖住半屏之后再多给两本，让它们自然溢出窗口。
   */
  private sideCount(): number {
    const w = this.stageW()
    if (w <= 0) {
      return VISIBLE_RADIUS
    }
    const room = w / 2 - this.gap()
    if (room <= 0) {
      return 1
    }
    // +2：让最外两本落在屏幕外，视觉上书堆是「延伸出去」的
    return this.clamp(Math.ceil(room / this.stackGap()) + 2, 2, MAX_SIDE_COUNT)
  }

  /** 第 i 本相对中心的偏移，单位「本」；负数在左，正数在右 */
  private offsetOf(i: number): number {
    return i - this.scrollPos
  }

  private itemX(i: number): number {
    const o = this.offsetOf(i)
    const a = Math.abs(o)
    if (a <= 1) {
      return o * this.gap()
    }
    const sign = o < 0 ? -1 : 1
    return sign * (this.gap() + (a - 1) * this.stackGap())
  }

  /**
   * 封面的 Y 轴旋转角。
   *
   * 方向要符合「从正面围成一圈」：左侧那本朝右、右侧那本朝左，
   * 两侧的**内侧边缘朝观察者、外侧边缘朝里**。
   *
   * 这个符号是**在设备上试出来的**，不是推导出来的：
   * 之前按「x 右、y 下、z 朝里是右手系」推过一次，结论是 `offset × SIDE_ANGLE`，
   * 实测转反了（两侧封面背向中心）。所以这里取负号。
   *
   * 如果哪天又反了，只改这一行的符号即可 —— `perspectiveValue()` 的负号
   * 不要一起动，那是相机方向，和旋转方向是两件事。
   *
   * 超过 1 本之后角度不再增加，否则远处的封面会转到背面。
   */
  private itemAngle(i: number): number {
    return -this.clamp(this.offsetOf(i), -1, 1) * SIDE_ANGLE
  }

  private itemScale(i: number): number {
    const a = Math.min(Math.abs(this.offsetOf(i)), 1)
    return CENTER_SCALE + (SIDE_SCALE - CENTER_SCALE) * a
  }

  private itemZ(i: number): number {
    return Math.round(100 - Math.abs(this.offsetOf(i)) * 10)
  }

  /**
   * 需要渲染的索引：离中心最近的那本 ± VISIBLE_RADIUS。
   *
   * 必须跟着 `position` 一起算，否则滑行途中外侧的封面还没渲染，
   * 画面边缘会先空一格、停下后才突然冒出来。
   *
   * 半径取 `sideCount()`：屏幕多宽就铺多少本，一直铺到边缘，
   * 而不是固定 3 本 —— 那样两侧会空出一大片。
   */
  private visibleRange(): number[] {
    const result: number[] = []
    const center = Math.round(this.scrollPos)
    const radius = this.sideCount()
    const start = Math.max(0, center - radius)
    const end = Math.min(this.count() - 1, center + radius)
    for (let i = start; i <= end; i++) {
      result.push(i)
    }
    return result
  }

  /** 离中心最近的那本，底部文字用它 */
  private focusIndex(): number {
    return this.clamp(Math.round(this.scrollPos), 0, Math.max(0, this.count() - 1))
  }

  private lastIndex(): number {
    return Math.max(0, this.count() - 1)
  }

  /**
   * 立刻停掉正在跑的惯性滑行。
   *
   * 每次触碰、点按钮、点封面都要先调它，否则滑行定时器会继续往回改 `scrollPos`，
   * 把用户新的操作覆盖掉。
   */
  private stopFling(): void {
    if (this.flingTimer !== -1) {
      clearInterval(this.flingTimer)
      this.flingTimer = -1
    }
    this.flingVelocity = 0
  }

  /**
   * 平滑地移动到某一本（点击封面、点按钮时用）。
   *
   * 为什么不直接 `scrollPos = i` 配补间：
   * 补间是「起点 → 终点」一次插值，曲线固定、中途速度不受距离影响，
   * 跨两三本时就是一段匀速平移，看起来硬。
   *
   * 这里用**指数逼近**：每帧吃掉剩余距离的固定比例，
   * 于是起步快、越接近越慢，跨多本和跨一本的观感一致，
   * 和系统列表松手后的收尾是同一种手感。
   */
  private glideTo(target: number): void {
    this.stopFling()
    this.dragging = false
    // 逐帧推进，不能再叠补间
    this.snapDuration = 0

    const end = this.clamp(target, 0, this.lastIndex())
    this.flingTimer = setInterval(() => {
      const remain = end - this.scrollPos
      // 剩下不到 0.4% 一本就落位
      if (Math.abs(remain) < 0.004) {
        this.scrollPos = end
        this.stopFling()
        this.snapDuration = SNAP_DURATION
        return
      }
      // 每帧吃掉剩余距离的 18%，约 230ms 收敛
      this.scrollPos = this.scrollPos + remain * 0.18
    }, 16)
  }

  /**
   * 松手：慢速拖拽直接吸附到最近一本；快速滑动交给惯性滑行。
   *
   * 为什么之前「生硬」：
   * 上一版把滑行终点一次性算好（d = v·t/2），再让 `.animation()` 用一条曲线补过去。
   * 那是**一段固定时长的补间**，速度曲线是框架给的，和手指甩出去的速度没关系，
   * 所以无论怎么划，看起来都是「匀速平移一段然后停住」。
   *
   * 现在改成逐帧积分：每 16ms 让 `scrollPos` 前进 `v·dt`，同时 `v` 按 `DECEL` 衰减。
   * 位置更新时 `snapDuration = 0`，不叠加补间，于是每帧就是当帧的真实位移 ——
   * 甩得越猛，起始速度越快、滑得越远，最后自然减速停住，和系统列表的手感一致。
   *
   * @param velocityX 手势速度，单位 vp/s；往左划（翻到下一本）为负
   */
  private settle(velocityX: number): void {
    this.stopFling()
    this.dragging = false

    // vp/s → 本/秒；往左划为负，取反后「往后翻」为正
    const v = -velocityX / this.gap()

    if (Math.abs(v) < MIN_FLING_SPEED) {
      // 慢速拖拽：吸附到最近的一本。
      // 位移不到半本时用补间最平滑；一旦要跨过一整本，补间就是长距离匀速平移，
      // 改走指数逼近，起步快、收尾慢。
      const target = this.clamp(Math.round(this.scrollPos), 0, this.lastIndex())
      if (Math.abs(target - this.scrollPos) > 0.9) {
        this.glideTo(target)
      } else {
        this.snapDuration = SNAP_DURATION
        this.scrollPos = target
      }
      return
    }

    this.flingVelocity = v
    const startTime = Date.now()
    this.flingTimer = setInterval(() => {
      const elapsed = (Date.now() - startTime) / 1000
      // 超过时长上限：收尾
      if (elapsed >= MAX_FLING_TIME) {
        this.endFling()
        return
      }

      // 速度按匀减速衰减，v = v0 - a·t
      const speed = Math.abs(this.flingVelocity)
      const decayed = speed - DECEL * 0.016
      if (decayed <= STOP_SPEED) {
        this.endFling()
        return
      }
      this.flingVelocity = Math.sign(this.flingVelocity) * decayed

      // 逐帧推进，且不叠加补间
      const next = this.scrollPos + this.flingVelocity * 0.016
      const max = this.lastIndex()
      this.snapDuration = 0
      if (next <= 0 || next >= max) {
        // 撞到两端：停在边界
        this.scrollPos = this.clamp(next, 0, max)
        this.endFling()
        return
      }
      this.scrollPos = next
    }, 16)
  }

  /** 惯性结束：吸附到最近一本，走一段短补间收尾 */
  private endFling(): void {
    this.stopFling()
    this.snapDuration = SNAP_DURATION
    this.scrollPos = this.clamp(Math.round(this.scrollPos), 0, this.lastIndex())
  }

  @Builder
  coverItem(i: number) {
    /*
     * 外层只管位置和层级；旋转 + 透视放在内层。
     *
     * `translate` / `rotate` / `scale` 链在同一个组件上时，后面的 2D 变换会把
     * `rotate` 里的透视投影抹平 —— 表现就是封面只是变窄、上下边仍是平的，
     * 完全没有参考图那种梯形斜面。
     * 拆成两层之后，旋转在它自己的坐标系里完成，透视能保留下来。
     */
    Column() {
      Column() {
        Image(this.dataSource.getData(i).cover)
          .alt($r('app.media.default_cover'))
          .width(this.coverW())
          .aspectRatio(2 / 3)
          .objectFit(ImageFit.Cover)
          .borderRadius(6)
          .clip(true)

        /*
         * 倒影：当前 SDK 没有 `reflection` 属性，所以自己做。
         * 把同一张封面绕 X 轴转 180° 得到镜像，裁掉下半部分，
         * 再压一层由透明到背景色的渐变，让它向下淡出。
         * 因为和封面在同一个内层 Column 里一起旋转，倒影始终贴着封面所在的平面。
         */
        Stack({ alignContent: Alignment.Top }) {
          Image(this.dataSource.getData(i).cover)
            .alt($r('app.media.default_cover'))
            .width(this.coverW())
            .aspectRatio(2 / 3)
            .objectFit(ImageFit.Cover)
            .rotate({ x: 1, angle: 180 })
            .opacity(REFLECTION_OPACITY)

          // 渐变终点必须是纯黑：舞台背景就是纯黑，倒影才能干净地融进去
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [['#00000000', 0.0], ['#E6000000', 0.55], ['#FF000000', 1.0]]
            })
        }
        .width(this.coverW())
        .height(this.coverHeight() * REFLECTION_RATIO)
        .clip(true)
      }
      /*
       * 内层必须显式定尺寸，而且要和 `coverMatrix()` 里算的 w×h 完全一致。
       *
       * `setPolyToPoly` 的 src/dst 是相对**组件自身**的坐标：
       * 只有这个 Column 的实际尺寸恰好是 `coverW × (封面高 + 倒影高)`，
       * 矩阵里的 w/h 才对得上，梯形才会绕组件中心旋转。
       * 尺寸没定死时 Column 会按子节点撑开，一旦和矩阵里的 w/h 有偏差，
       * 每本书就绕着自己的角旋转，整组散成扇形 —— 上一版截图就是这样。
       */
      .width(this.coverW())
      .height(this.coverHeight() * (1 + REFLECTION_RATIO))
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Start)
      // 梯形变换：只负责「一边高一一边低」的透视
      .transform(this.coverMatrix(i))
    }
    /*
     * 垂直居中于「顶部避让之下、底部文字之上」这段空白带。
     *
     * 封面本来就居中在整屏，要让它的中心落在空白带的中心上，
     * 偏移量 = (顶部避让 - 底部文字区) / 2。
     */
    .translate({
      x: this.itemX(i),
      y: (this.topInset() - this.bottomInset()) / 2
    })
    /*
     * 投影收窄和整体缩放放在外层，和 `coverMatrix()` 的梯形分开。
     *
     * 横向必须乘 `cosθ`：卡片绕 Y 轴转过 θ 后，投影宽度就是 `w·cosθ`。
     * 如果把这个收窄塞进 setPolyToPoly 的目标点，它会把整个画面横向压扁
     * （目标宽只有源的 55%），看起来像斜切 —— 上一版就是这样。
     * 拆开之后，梯形只管纵向的透视，横向由 scale 负责，互不污染。
     */
    .scale({
      x: this.itemScale(i) * Math.cos(Math.abs(this.itemAngle(i)) * Math.PI / 180),
      y: this.itemScale(i)
    })
    .zIndex(this.itemZ(i))
    .animation({
      // 惯性滑行时是 0：每帧的位置已经由定时器算好，不能再套一层补间
      duration: this.dragging ? 0 : this.snapDuration,
      curve: Curve.LinearOutSlowIn
    })
    .onClick(() => {
      // 点封面：走指数逼近，跨多本时也不会是一段匀速平移
      this.glideTo(i)
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      ForEach(this.visibleRange(), (i: number) => {
        this.coverItem(i)
      }, (i: number) => `${i}`)

      if (this.count() > 0) {
        /*
         * 底部只留书名/作者，不加背景遮罩，也不放按钮栏。
         *
         * 定位方式：这个 Column 必须撑满整个 Stack 的高度，再靠 `Alignment.Bottom`
         * 把内部文字推到最下面。只写 `.align(Alignment.Bottom)` 是不够的 ——
         * 它的高度只有文字那么高，Stack 又是居中的，结果整块就被摆在屏幕正中。
         */
        Column({ space: this.isWide() ? 2 : 6 }) {
          Text(this.dataSource.getData(this.focusIndex()).title)
            .fontSize(this.isWide() ? 18 : 26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.dataSource.getData(this.focusIndex()).author)
            .fontSize(this.isWide() ? 13 : 16)
            .fontColor('#B3FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .width('100%')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(HorizontalAlign.Center)
        /*
         * 底部留白只算「系统底栏 + 留白」，**不含文字块自身高度**：
         * 文字块的高度由内容自然撑开，`bottomInset()` 已经把它算进
         * 封面组的避让量里，两边靠 `TEXT_BOTTOM_PADDING` 对齐。
         */
        .padding({
          left: '14%',
          right: '14%',
          bottom: Math.max(winVM.bottomRectHeight, 0) + TEXT_BOTTOM_PADDING
        })
        // 文字不拦截触摸，否则底部这条区域拖不动
        .hitTestBehavior(HitTestMode.None)
        .zIndex(1145)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      // Area.width 是 Length（number | string | Resource），实测给的是 number（vp）
      if (typeof newValue.width === 'number') {
        this.containerWidth = newValue.width
      }
      if (typeof newValue.height === 'number') {
        this.containerHeight = newValue.height
      }
    })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 4 })
        .onActionStart(() => {
          // 手指一碰就接管：正在滑行的惯性必须立刻停下，否则会跟新的拖拽抢 scrollPos
          this.stopFling()
          this.dragging = true
          this.dragStart = this.scrollPos
        })
        .onActionUpdate((event: GestureEvent) => {
          // offsetX 单位 vp，gap 也是 vp，相除就是「拖了几本」；往左拖是往后翻，取负
          this.scrollPos = this.clamp(
            this.dragStart - event.offsetX / this.gap(),
            0,
            this.lastIndex()
          )
        })
        .onActionEnd((event: GestureEvent) => {
          this.settle(event.velocityX)
        })
        // 取消时拿不到手势信息（这个重载不返回 event），所以只按位置吸附，不做惯性
        .onActionCancel(() => {
          this.stopFling()
          this.dragging = false
          this.snapDuration = SNAP_DURATION
          this.scrollPos = this.clamp(Math.round(this.scrollPos), 0, this.lastIndex())
        })
    )
  }
}
