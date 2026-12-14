import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { setLogCallback } from 'libohos_app_cangjie_entry.applog.so';
import { initDownloadLog } from 'libohos_app_cangjie_entry.download.so';
import WindowsUtil from './tools/WindowsUtil';
import { XContext } from './tools/XContext';
import { XPreferencesManager } from './tools/XPreferences';
import { initDatabase, readAccount, readLocalDownloadHistory } from './utils/database';
import { LogInfo, logVM } from './viewmodels/logInfo';

export default class EntryAbility extends UIAbility {

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    XPreferencesManager.localPreferences(this.context, 'SelineRead');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('Index', (err) => {
      WindowsUtil.initWindow(this.context, windowStage)
      XContext.init(windowStage.getMainWindowSync().getUIContext())
      setLogCallback((level, message)=>{
        logVM.logs.pushData(new LogInfo(level, message))
      })
      initDownloadLog()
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
