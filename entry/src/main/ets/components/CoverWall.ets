import { CoverWallSource } from "../models/CoverWallSource"
import { winVM } from "../viewmodels/window"
import { XContext } from "../tools/XContext"
import matrix4 from "@ohos.matrix4"

/**
 * 封面墙（Cover Flow）：中间一本正面放大，两侧绕 Y 轴转过去并带透视，
 * 每本下方有倒影，底部显示当前书名与作者。
 *
 * 几何量全部按参考图量出来的比例定。参考图 2848×1320，正中封面 833×840（方形专辑封面）：
 * - 正中封面高 0.636 倍舞台高，中心在 0.453 倍舞台高处；
 * - 侧封面是正中封面的 0.714 倍，转 63.7°；相机离得很近（1.46 倍封面宽），
 *   所以透视很强：外沿（近边）高是内沿（远边）的 1.56 倍；
 * - 第一本侧封面整块都看得见，它的远边正好贴着正中封面的边缘；
 * - 之后每本的中心线都落在前一本的近边上，于是每本只露出靠外的近半边，
 *   首尾相叠成一堵折扇。
 *
 * 透视不能用 `.transform()`：它只做 2D 变换，矩阵里的透视项会被丢掉，
 * 画出来是平行四边形。这里用 `.transform3D()` 加一张自己算的 4×4 矩阵。
 * 矩阵里**不能带位移**（在平板上实测：位移和透视写在同一个矩阵里，
 * 形状会被拉宽成 1.7 倍），所以矩阵只管「绕自己的中心转 + 透视」，
 * 位置交给外层容器的 `.translate()`。
 */

/** 一侧最多渲染几本；屏幕再宽也用不上更多 */
const MAX_SIDE_COUNT: number = 16
/** 封面高宽比 */
const COVER_ASPECT: number = 1.5
/** 正中封面高度 / 舞台短边。参考图：840 / 1320 */
const CENTER_HEIGHT_RATIO: number = 0.636
/** 正中封面中心在舞台高度的位置。参考图：(178 + 1018) / 2 / 1320 */
const CENTER_MID_RATIO: number = 0.453
/** 侧封面相对正中封面的缩放。参考图：外沿 384 / 正中半高 420 ÷ 近边放大 1.28 */
const SIDE_SCALE: number = 0.714
/** 侧封面绕 Y 轴的转角（度）。参考图：63.7° */
const SIDE_ANGLE: number = 63.7
/** 侧封面外沿 / 内沿的高度比。参考图：384 / 246 */
const SIDE_TAPER: number = 1.56
/** 倒影高度 / 封面高度。参考图约 0.1 */
const REFLECTION_RATIO: number = 0.1
/** 倒影起始不透明度。参考图约 0.3 */
const REFLECTION_OPACITY: number = 0.3
/** 松手速度低于这个值（本/秒）就当普通拖拽，只吸附到最近一本，不滑行 */
const MIN_FLING_SPEED: number = 1.2
/** 惯性滑行的减速度（本/秒²）。越小滑得越远 */
const DECEL: number = 3.2
/** 惯性滑行最长多久（秒），防止一次甩出十几本 */
const MAX_FLING_TIME: number = 1.6
/** 滑行速度低于这个值（本/秒）就认为停下，收尾吸附到最近一本 */
const STOP_SPEED: number = 0.35
/** 书名字号 / 舞台高度。参考图约 70 / 1320 */
const TITLE_SIZE_RATIO: number = 0.053
/** 作者字号 / 舞台高度。参考图约 48 / 1320 */
const AUTHOR_SIZE_RATIO: number = 0.036
/** 书名与作者之间的间距 / 舞台高度 */
const TEXT_GAP_RATIO: number = 0.021
/** 文字块底部留白 / 舞台高度 */
const TEXT_BOTTOM_RATIO: number = 0.052

@ComponentV2
export struct CoverWall {
  @Param @Require source: CoverWallSource
  /**
   * 当前所在的连续位置，单位「本」。整数就是正好停在某一本上，
   * 小数是拖拽或惯性滑行途中的中间状态。
   *
   * 名字不能叫 `position`：`CustomComponent` 基类上已有同名的通用属性方法
   * （`.position()`，设置绝对定位），ArkTS 会报「不能赋给基类同名属性」。
   */
  @Local private scrollPos: number = 0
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

  private topInset(): number {
    return Math.max(winVM.topRectHeight, 0)
  }

  /**
   * 正中封面高度（vp）。
   *
   * 按舞台的短边算：横屏是屏高，竖屏是屏宽（封面宽占屏宽的 41%，两侧还能露出几本）。
   */
  private coverH(): number {
    return CENTER_HEIGHT_RATIO * Math.min(this.stageW(), this.stageH())
  }

  private coverW(): number {
    return this.coverH() / COVER_ASPECT
  }

  /** 所有封面的公共中线（vp，从舞台顶边算）。 */
  private midY(): number {
    return Math.max(CENTER_MID_RATIO * this.stageH(), this.topInset() + this.coverH() / 2 + 4)
  }

  /**
   * 相机到封面所在平面的距离（vp）。
   *
   * 透视只取决于「半宽在视线方向上的分量 ÷ 视距」。
   * 侧封面转过 `SIDE_ANGLE` 后外沿 / 内沿的高度比是 `SIDE_TAPER`，
   * 也就是 `(d + z) / (d - z) = SIDE_TAPER`，解出 `d = z·(TAPER + 1) / (TAPER - 1)`。
   */
  private cameraDistance(): number {
    const z = SIDE_SCALE * this.coverW() / 2 * Math.sin(SIDE_ANGLE * Math.PI / 180)
    return z * (SIDE_TAPER + 1) / (SIDE_TAPER - 1)
  }

  /**
   * 侧封面的近半边 / 远半边在屏幕上的宽度（vp）。
   *
   * 封面绕自己的中心转过去，近边放大、远边缩小，所以近半边比远半边宽。
   */
  private sideHalfWidth(near: boolean): number {
    const halfW = SIDE_SCALE * this.coverW() / 2
    const z = halfW * Math.sin(SIDE_ANGLE * Math.PI / 180)
    const d = this.cameraDistance()
    return halfW * Math.cos(SIDE_ANGLE * Math.PI / 180) * d / (near ? d - z : d + z)
  }

  /** 相邻两本侧封面的中心距（vp）：后一本的中心线正好落在前一本的近边上。 */
  private pitch(): number {
    return this.sideHalfWidth(true)
  }

  /** 第一本侧封面的中心离正中多远（vp）：它的远边正好贴着正中封面的边缘。 */
  private firstOffset(): number {
    return this.coverW() / 2 + this.sideHalfWidth(false)
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.min(Math.max(value, min), max)
  }

  /** 第 i 本相对中心的偏移，单位「本」；负数在左，正数在右 */
  private offsetOf(i: number): number {
    return i - this.scrollPos
  }

  /**
   * 第 i 本的姿态：`[中心横向偏移(vp), 中心纵向偏移(vp), 带符号转角(度), 缩放]`。
   *
   * 偏移从舞台中心算起。
   * - 偏不到一本：转角、缩放、位置都按偏移量线性过渡，
   *   封面从正中「转出去」的同时滑到第一本侧封面的位置。
   * - 偏过一本：转角和缩放不再变，按 `pitch()` 一格格往外排。
   *
   * 转角的符号：右半边的封面要让**右**沿（外沿）靠近镜头，
   * 矩阵里 `z' = sin(转角)·x`、`w' = 1 + z'/d`，所以右半边取负、左半边取正。
   */
  private pose(i: number): number[] {
    const o = this.offsetOf(i)
    const a = Math.abs(o)
    const t = Math.min(a, 1)
    const x = a <= 1 ? a * this.firstOffset() : this.firstOffset() + (a - 1) * this.pitch()
    const sign: number = o < 0 ? -1 : 1
    return [
      sign * x,
      this.midY() - this.stageH() / 2,
      -sign * t * SIDE_ANGLE,
      1 + (SIDE_SCALE - 1) * t
    ]
  }

  /**
   * 第 i 本的 4×4 变换矩阵（列主序，`.transform3D()` 用）。
   *
   * `transform3D` 的矩阵是**以组件中心为原点**作用的（在平板上实测：
   * 按左上角原点写的矩阵会被整体偏到 `中心 + 矩阵(0)` 的位置）。
   * 组件在 Stack 里居中，封面中心又正好落在组件中心（内层 Column 下移了半个倒影），
   * 所以矩阵里封面的局部坐标就是「相对封面中心」的坐标：
   * 先缩放、绕 Y 轴旋转，再以封面中心为消失点做透视（`w' = 1 - z/d`）。
   *
   * 消失点落在每本封面自己的中心上 —— 这样每一本的梯形都一模一样，
   * 不会因为离屏幕中心越远而被拉得越宽（参考图里各本形状相同）。
   *
   * 矩阵里不带位移：位置由外层容器的 `.translate()` 负责。
   */
  private cardMatrix(i: number): matrix4.Matrix4Transit {
    const p = this.pose(i)
    const rad = p[2] * Math.PI / 180
    const s = p[3]
    const c = Math.cos(rad)
    const k = s * Math.sin(rad)
    const d = XContext.vp2px(this.cameraDistance())
    return matrix4.init([
      s * c, 0, -k, k / d,
      0, s, 0, 0,
      k, 0, s * c, -(s * c) / d,
      0, 0, 0, 1
    ])
  }

  /**
   * 需要渲染的索引：离中心最近的那本 ± 能铺满半屏的本数。
   *
   * 必须跟着 `scrollPos` 一起算，否则滑行途中外侧的封面还没渲染，
   * 画面边缘会先空一格、停下后才突然冒出来。
   */
  private visibleRange(): number[] {
    const result: number[] = []
    const center = Math.round(this.scrollPos)
    const radius = this.clamp(
      Math.ceil((this.stageW() / 2 - this.coverW() / 2) / this.pitch()) + 1,
      2, MAX_SIDE_COUNT)
    const start = Math.max(0, center - radius)
    const end = Math.min(this.count() - 1, center + radius)
    for (let i = start; i <= end; i++) {
      result.push(i)
    }
    return result
  }

  private count(): number {
    return this.source.totalCount()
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
   * 每次触碰、点封面都要先调它，否则滑行定时器会继续往回改 `scrollPos`，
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
   * 平滑地移动到某一本（松手吸附、点击封面时用）。
   *
   * 用**指数逼近**：每帧吃掉剩余距离的固定比例，于是起步快、越接近越慢，
   * 跨多本和跨一本的观感一致，和系统列表松手后的收尾是同一种手感。
   * 最后一段按最小步长走完，不留长尾巴。
   */
  private glideTo(target: number): void {
    this.stopFling()

    const end = this.clamp(target, 0, this.lastIndex())
    this.flingTimer = setInterval(() => {
      const remain = end - this.scrollPos
      // 剩下不到 0.4% 一本就落位
      if (Math.abs(remain) < 0.004) {
        this.scrollPos = end
        this.stopFling()
        return
      }
      // 每帧吃掉剩余距离的 20%；最后几步走不动了就直接落位
      const step = remain * 0.2
      this.scrollPos = Math.abs(step) < 0.006 ? end : this.scrollPos + step
    }, 16)
  }

  /**
   * 松手：慢速拖拽直接吸附到最近一本；快速滑动交给惯性滑行。
   *
   * 惯性是逐帧积分：每 16ms 让 `scrollPos` 前进 `v·dt`，同时 `v` 按 `DECEL` 衰减，
   * 甩得越猛起始速度越快、滑得越远，最后自然减速停住。
   *
   * @param velocityX 手势速度，单位 vp/s；往左划（翻到下一本）为负
   */
  private settle(velocityX: number): void {
    this.stopFling()

    // vp/s → 本/秒；往左划为负，取反后「往后翻」为正
    const v = -velocityX / this.pitch()

    if (Math.abs(v) < MIN_FLING_SPEED) {
      this.glideTo(Math.round(this.scrollPos))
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

      const next = this.scrollPos + this.flingVelocity * 0.016
      const max = this.lastIndex()
      if (next <= 0 || next >= max) {
        // 撞到两端：停在边界
        this.scrollPos = this.clamp(next, 0, max)
        this.endFling()
        return
      }
      this.scrollPos = next
    }, 16)
  }

  /** 惯性结束：吸附到最近一本 */
  private endFling(): void {
    this.glideTo(Math.round(this.scrollPos))
  }

  /**
   * 舞台横坐标 x 处点的是离中心第几本（带符号）；0 表示点的是正中那本。
   *
   * 封面的显示位置全在矩阵和 translate 里，布局盒都叠在舞台正中，
   * 命中测试靠不上，只能按投影后的位置反推：
   * 第 1 本露出的是「正中边缘 ~ 它自己的近边」（整块都看得见），
   * 之后每本只露 `pitch()` 宽的一段。
   */
  private hitOffset(x: number): number {
    const half = this.stageW() / 2
    const dx = Math.abs(x - half)
    const coverHalf = this.coverW() / 2
    if (dx <= coverHalf) {
      return 0
    }
    const first = this.sideHalfWidth(true) + this.sideHalfWidth(false)
    const k = dx <= coverHalf + first ? 1 : 2 + Math.floor((dx - coverHalf - first) / this.pitch())
    return x < half ? -k : k
  }

  private titleSize(): number {
    return this.clamp(this.stageH() * TITLE_SIZE_RATIO, 18, 64)
  }

  private authorSize(): number {
    return this.clamp(this.stageH() * AUTHOR_SIZE_RATIO, 13, 48)
  }

  private textBottom(): number {
    return Math.max(this.stageH() * TEXT_BOTTOM_RATIO, winVM.bottomRectHeight + 6)
  }

  @Builder
  coverItem(i: number) {
    /*
     * 三层，职责分开：
     * - 外层：只管位置（`.translate()`）。布局盒在 Stack 里居中，
     *   位移量是「封面中心相对舞台中心的偏移」。
     * - 中层：绕自己的中心转 + 透视（`.transform3D()`）。矩阵里不带位移。
     * - 内层：封面 + 倒影，整体下移半个倒影高，让封面中心落在组件中心。
     */
    Column() {
      Column() {
        Column() {
          Image(this.source.getCover(i))
            .alt($r('app.media.default_cover'))
            .width(this.coverW())
            .height(this.coverH())
            .objectFit(ImageFit.Cover)
            .borderRadius(4)
            .clip(true)

          /*
           * 倒影：当前 SDK 没有 `reflection` 属性，所以自己做。
           * 把同一张封面绕 X 轴转 180° 得到镜像，裁掉下半部分，
           * 再压一层由透明到背景色的渐变，让它向下淡出。
           */
          Stack({ alignContent: Alignment.Top }) {
            Image(this.source.getCover(i))
              .alt($r('app.media.default_cover'))
              .width(this.coverW())
              .height(this.coverH())
              .objectFit(ImageFit.Cover)
              .rotate({ x: 1, angle: 180 })
              .opacity(REFLECTION_OPACITY)

            // 渐变终点必须是纯黑：舞台背景就是纯黑，倒影才能干净地融进去
            Column()
              .width('100%')
              .height('100%')
              .linearGradient({
                direction: GradientDirection.Bottom,
                colors: [['#00000000', 0.0], ['#B3000000', 0.5], ['#FF000000', 1.0]]
              })
          }
          .width(this.coverW())
          .height(this.coverH() * REFLECTION_RATIO)
          .clip(true)
        }
        /*
         * 方向别搞反：组件高度是「封面 + 倒影」，封面本身从顶边开始，
         * 它的中心天然比组件中心**高** `R/2 × 封面高`，所以要往下挪才是对齐。
         */
        .width(this.coverW())
        .height(this.coverH() * (1 + REFLECTION_RATIO))
        .translate({ y: this.coverH() * REFLECTION_RATIO / 2 })
      }
      .width(this.coverW())
      .height(this.coverH() * (1 + REFLECTION_RATIO))
      .transform3D(this.cardMatrix(i))
    }
    .width(this.coverW())
    .height(this.coverH() * (1 + REFLECTION_RATIO))
    .translate({ x: this.pose(i)[0], y: this.pose(i)[1] })
    // 离中心越近压得越靠上：中间那本永远盖住两侧
    .zIndex(Math.round(1000 - Math.abs(this.offsetOf(i)) * 10))
    // 布局盒都叠在正中，点了哪本由舞台自己按位置判断
    .hitTestBehavior(HitTestMode.None)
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
         * 定位方式：这个 Column 必须撑满整个 Stack 的高度，再靠 `justifyContent(End)`
         * 把内部文字推到最下面。只写 `.align(Alignment.Bottom)` 是不够的 ——
         * 它的高度只有文字那么高，Stack 又是居中的，结果整块就被摆在屏幕正中。
         */
        Column({ space: this.stageH() * TEXT_GAP_RATIO }) {
          Text(this.source.getTitle(this.focusIndex()))
            .fontSize(this.titleSize())
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.source.getAuthor(this.focusIndex()))
            .fontSize(this.authorSize())
            .fontColor('#D9D9D9')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .width('100%')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: '14%', right: '14%', bottom: this.textBottom() })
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
    .onClick((event: ClickEvent) => {
      // 点两侧的封面跳到那本；点正中那本不动
      const k = this.hitOffset(event.x)
      if (k != 0) {
        this.glideTo(Math.round(this.scrollPos) + k)
      }
    })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 4 })
        .onActionStart(() => {
          // 手指一碰就接管：正在滑行的惯性必须立刻停下，否则会跟新的拖拽抢 scrollPos
          this.stopFling()
          this.dragStart = this.scrollPos
        })
        .onActionUpdate((event: GestureEvent) => {
          // offsetX 单位 vp，pitch 也是 vp，相除就是「拖了几本」；往左拖是往后翻，取负
          this.scrollPos = this.clamp(
            this.dragStart - event.offsetX / this.pitch(),
            0,
            this.lastIndex()
          )
        })
        .onActionEnd((event: GestureEvent) => {
          this.settle(event.velocityX)
        })
        // 取消时拿不到手势信息（这个重载不返回 event），所以只按位置吸附，不做惯性
        .onActionCancel(() => {
          this.glideTo(Math.round(this.scrollPos))
        })    )
  }
}
