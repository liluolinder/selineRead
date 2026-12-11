import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import WindowsUtil from './tools/WindowsUtil';
import { XContext } from './tools/XContext';
import { XPreferencesManager } from './tools/XPreferences';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    XPreferencesManager.localPreferences(this.context, 'SelineRead');
  }

  onDestroy(): void {
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('Index', (err) => {
      WindowsUtil.initWindow(this.context, windowStage)
      XContext.init(windowStage.getMainWindowSync().getUIContext())
    });
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
    }
  }

  onWindowStageDestroy(): void {
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
