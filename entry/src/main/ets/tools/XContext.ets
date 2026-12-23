import { bundleManager, common, ConfigurationConstant, Want } from "@kit.AbilityKit";
import { BusinessError } from "@kit.BasicServicesKit";
import { WindowMode } from "@ohos.UiTest";
import { fileUri, picker } from "@kit.CoreFileKit";
import { AdvancedDialogV2Button, AlertDialog, AlertDialogV2, ButtonOptions, ComponentContent } from "@kit.ArkUI";

export class XContext {
  private static UIAbilityContext: common.UIAbilityContext
  private static UIContext: UIContext

  private static downloadFolderUri:string|undefined

  public static init(UIContext: UIContext) {
    XContext.UIContext = UIContext;
    XContext.UIAbilityContext = UIContext.getHostContext() as common.UIAbilityContext;
  }

  /** Ability onCreate 阶段先注入 context，供首选项初始化时立即应用深浅色等设置。 */
  public static initAbilityContext(context: common.UIAbilityContext) {
    XContext.UIAbilityContext = context;
  }

  public static px2vp(px: number) {
    return XContext.UIContext.px2vp(px);
  }

  public static vp2px(vp: number) {
    return XContext.UIContext.vp2px(vp);
  }

  public static getContext() {
    return XContext.UIContext;
  }

  public static getAbilityContext() {
    return XContext.UIAbilityContext;
  }

  public static getApplicationContext() {
    return XContext.UIAbilityContext.getApplicationContext();
  }

  public static getStringFromResource(resource: Resource, ...args: Array<string | number>): string {
    return XContext.getAbilityContext().resourceManager.getStringSync(resource.id, ...args)
  }

  public static setColorMode(colorMode: ConfigurationConstant.ColorMode) {
    try {
      XContext.getApplicationContext().setColorMode(colorMode)
    } catch (error) {
    }
  }

  public static getColorMode(): ConfigurationConstant.ColorMode {
    return XContext.getAbilityContext().config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
  }

  public static mergeResourceStrings(...rest: ResourceStr[]): string {
    let result = '';
    rest.forEach((item) => {
      if (typeof item === 'string') {
        result = result.concat(item);
      } else {
        result = result.concat(XContext.getAbilityContext().resourceManager.getStringSync(item.id));
      }
    })
    return result;
  }

  public static getPixelMapFromResoure(source: Resource): PixelMap {
    const resManager = XContext.getAbilityContext().resourceManager;
    const drawableDesc = resManager?.getDrawableDescriptor(source.id);
    return drawableDesc?.getPixelMap();
  }

  public static getColorFromResource(resource: Resource) {
    return XContext.getAbilityContext().resourceManager.getColorSync(resource.id)
  }

  public static getFilesDir() {
    return XContext.UIAbilityContext.filesDir;
  }

  //系统不定时清理
  public static getCacheDir() {
    return XContext.UIAbilityContext.cacheDir;
  }

  //应用退出后清理
  public static getTempDir() {
    return XContext.UIAbilityContext.tempDir;
  }

  public static getPromptAction() {
    return XContext.UIContext.getPromptAction();
  }

  public static startAbility(want: Want) {
    XContext.getAbilityContext().startAbility(want)
  }

  public static toast(msg: ResourceStr, duration: number = 1500) {
    try {
      XContext.UIContext.getPromptAction().showToast({ message: msg, duration: duration });
    } catch (error) {

    }
  }

  // /xxxx/xxx
  public static async getDownloadFolderPath(): Promise<string> {
    let path = new fileUri.FileUri(await XContext.getDownloadFolderURI()).path + '/'
    return path
  }

  //file:xxxx
  public static async getDownloadFolderURI(): Promise<string> {

    if (!XContext.downloadFolderUri) {
      const documentViewPicker = new picker.DocumentViewPicker()
      let documentSaveResult = await documentViewPicker.save({ pickerMode: picker.DocumentPickerMode.DOWNLOAD })
      XContext.downloadFolderUri = documentSaveResult[0]
    }
    return XContext.downloadFolderUri
  }

  public static openMenu(id: string, builder: WrappedBuilder<[]>) {
    let promptAction = XContext.getPromptAction()
    let contentNode = new ComponentContent(XContext.getContext(), builder);
    promptAction.openMenu(contentNode, { id: id })
  }

  public static openTextDialog(param: AlertDialogParamWithConfirm | AlertDialogParamWithButtons | AlertDialogParamWithOptions) {
    XContext.UIContext.showAlertDialog(param)
  }
}
