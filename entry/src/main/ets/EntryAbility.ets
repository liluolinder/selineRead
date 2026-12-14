import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import WindowsUtil from './tools/WindowsUtil';
import { XContext } from './tools/XContext';
import { XPreferencesManager } from './tools/XPreferences';
import { initDatabase, readAccount, readLocalDownloadHistory } from './utils/database';

export default class EntryAbility extends UIAbility {

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    XPreferencesManager.localPreferences(this.context, 'SelineRead');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('Index', (err) => {
      WindowsUtil.initWindow(this.context, windowStage)
      XContext.init(windowStage.getMainWindowSync().getUIContext())
      initDatabase().then(()=>{
        readAccount()
        readLocalDownloadHistory()
      })
    });
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
    }
  }

}
