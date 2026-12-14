import { window } from '@kit.ArkUI'
import { common, Context } from '@kit.AbilityKit'
import { deviceInfo, settings } from '@kit.BasicServicesKit'
import { winVM } from '../viewmodels/window'
import { XAnimation } from './AnimationManager'
import { XContext } from './XContext'


class Windows {
    windowClass: window.Window | undefined = undefined
    windowStage: window.WindowStage| undefined = undefined
    async initWindow(context: common.UIAbilityContext, windowStage: window.WindowStage) {
        this.windowClass = await context.windowStage.getMainWindow()
        this.windowClass.setWindowLayoutFullScreen(true)
        try {
            this.windowClass.setWindowDecorVisible(false)
            this.windowClass.setWindowTitleButtonVisible(false, false, false)
            this.windowClass.setWindowDecorHeight(winVM.DecorHeight)
        } catch {
        }
        this.updateAvoidArea(this.windowClass)

        this.pcMode(context)

        this.updateScreenSize(undefined, undefined)

        this.windowClass.on('windowSizeChange', (size) => {
            this.updateScreenSize(size.width, size.height)
        })
        this.windowClass.on('windowStatusChange', (state) => {
            winVM.windowState = state
        })
        this.windowClass.on('avoidAreaChange', () => {
            this.updateAvoidArea(this.windowClass!)
        })


        this.updateDecorHeight()
    }

    pcMode(context: Context) {
        if (deviceInfo.deviceType.toUpperCase() == 'PC' || deviceInfo.deviceType.toUpperCase() == '2IN1') {
            winVM.pcMode = true
        } else {
            winVM.pcMode = settings.getValueSync(context, 'window_pcmode_switch_status', 'false',
                settings.domainName.USER_PROPERTY) === 'true'
            //监听：
            settings.registerKeyObserver(context, 'window_pcmode_switch_status', settings.domainName.USER_PROPERTY,
                () => {
                    const pcMode =
                        settings.getValueSync(context, 'window_pcmode_switch_status', 'false',
                            settings.domainName.USER_PROPERTY) ===
                            'true'
                    winVM.pcMode = pcMode
                    if (pcMode) {
                        try {
                            this.windowClass?.setWindowDecorVisible(false)
                            this.windowClass?.setWindowTitleButtonVisible(false, false, false)
                            this.windowClass?.setWindowDecorHeight(50)
                            this.windowClass?.setWindowLayoutFullScreen(true)
                        } catch {
                        }
                    }
                    setTimeout(() => {
                        this.updateScreenSize(undefined, undefined)
                    }, 500)
                });
        }
    }

    isPC(): boolean {
        return deviceInfo.deviceType.toUpperCase() == 'PC' || deviceInfo.deviceType.toUpperCase() == '2IN1'
    }

    async updateAvoidArea(windowClass: window.Window) {
        let cutOut = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT)
        let system = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
        let nav = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
        XAnimation.runWithAnimation(() => {
            winVM.topRectHeight =
                Math.max(XContext.getContext().px2vp(Math.max(cutOut.topRect.height * 1.5, system.topRect.height)),
                    windowClass.getWindowDecorHeight())
            winVM.bottomRectHeight = XContext.getContext()
                .px2vp(Math.max(nav.bottomRect.height * 0.8, system.bottomRect.height, cutOut.bottomRect.height * 1.5))
            winVM.leftRectHeight =
                XContext.getContext().px2vp(Math.max(cutOut.leftRect.width * 1.5, system.leftRect.width))
            winVM.rightRectHeight =
                XContext.getContext().px2vp(Math.max(cutOut.rightRect.width * 1.5, system.rightRect.width))
        })
    }

    setBarState(status: boolean, navigationIndicator: boolean) {
        this.windowClass?.setSpecificSystemBarEnabled('status', status)
        this.windowClass?.setSpecificSystemBarEnabled('navigationIndicator', navigationIndicator)
    }

    setKeepScreenOn(isOn: boolean) {
        this.windowClass?.setWindowKeepScreenOn(isOn)
    }

    async updateScreenSize(width: number | undefined, height: number | undefined) {
        XAnimation.runWithAnimation(() => {
            winVM.windowWidth =
                this.windowClass?.getUIContext().px2vp(width ||
                this.windowClass.getWindowProperties().windowRect.width) || 0
            winVM.windowHeight =
                this.windowClass?.getUIContext().px2vp(height ||
                this.windowClass.getWindowProperties().windowRect.height) || 0
        })
    }

    async updateDecorHeight() {
        XAnimation.runWithAnimation(() => {
            try {
                winVM.DecorHeight = this.windowClass?.getWindowDecorHeight() as number;
            } catch (exception) {
            }
        })
    }

    getWindowClass(): window.Window | undefined {
        return this.windowClass
    }

    setPreferredOrientation(orientation:Orientation){
        if (this.windowClass) {
            this.windowClass.setPreferredOrientation(orientation);
        }
    }
}

const WindowsUtil = new Windows()

export default WindowsUtil