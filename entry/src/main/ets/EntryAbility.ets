import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { setLogCallback } from 'libohos_app_cangjie_entry.applog.so';
import { initDownloadLog } from 'libohos_app_cangjie_entry.download.so';
import WindowsUtil from './tools/WindowsUtil';
import { XContext } from './tools/XContext';
import { XPreferencesManager } from './tools/XPreferences';
import { initDatabase, readAccount, readLocalDownloadHistory } from './utils/database';
import { initPreference } from './utils/initPreference';
import { LogInfo, logVM } from './viewmodels/logInfo';
import { configVM } from './viewmodels/config';
import { zlibVM } from './viewmodels/zlib';

export default class EntryAbility extends UIAbility {

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    XPreferencesManager.localPreferences(this.context, 'SelineRead');
    XContext.initAbilityContext(this.context)
    initPreference()
  }

  /** 回到前台时校准系统通知权限：用户在系统设置里关闭通知后，同步关闭应用内下载通知开关。 */
  onForeground(): void {
    configVM.syncDownloadNotifyWithSystem()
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
        zlibVM.loadCustomSites()
        readAccount()
        readLocalDownloadHistory()
      })
    });
    try {
      this.context.getApplicationContext().setColorMode(configVM.colorMode());
    } catch (err) {
    }
  }

}
