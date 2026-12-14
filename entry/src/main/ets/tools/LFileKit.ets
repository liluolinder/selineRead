import { fileIo as fs, ListFileOptions, picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { LinderLog } from 'libohos_app_cangjie_entry.applog.so';
import { XContext } from './XContext';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { buffer } from '@kit.ArkTS';

export enum WriteMode {
    Override, //覆写
    Append //追加
}

/** 文件操作日志：统一走 LinderLog，和仓颉侧共用同一条日志通道。 */

export  class LFileKit {
    static stringsToArrayBuffer(content: string[]): string | ArrayBuffer {
        throw new Error("Method not implemented.");
    }
    static log = new LinderLog('LFileKit');
    static async access(dir: string): Promise<boolean> {
        return await fs.access(dir).then((res: boolean) => {
            if (res) {
                LFileKit.log.info(`${dir} 存在`);
                return true;
            } else {
                LFileKit.log.info(`${dir} 不存在`);
                return false;
            }
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`检测目录${dir}失败,失败原因:${err.message},失败码: ${err.code}`);
            return false;
        });
    }

    static async copy(srcUri: string, desUri: string): Promise<boolean> {
        return await fs.copy(srcUri, desUri)
            .then(() => {
                LFileKit.log.info('复制成功');
                return true
            })
            .catch((err: BusinessError) => {
                LFileKit.log.error(`复制失败，错误${JSON.stringify(err)}`);
                return false
            })
    }

    static async mkdir(dir: string): Promise<boolean> {
        return await fs.mkdir(dir).then(() => {
            LFileKit.log.info(`mkdir ${dir} succeed`);
            return true;
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`创建目录${dir}失败 ,失败原因:${err.message},失败码: ${err.code}`);
            return false;
        });
    }

    static async deleteDir(dir: string): Promise<boolean> {
        return await fs.rmdir(dir).then(() => {
            LFileKit.log.info(`删除目录${dir}成功`);
            return true
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`删除目录${dir}失败,错误码${err.code},错误信息${err.message}`);
            return false
        });
    }

    static async deleteSingleFile(dir: string): Promise<boolean> {
        return await fs.unlink(dir).then(() => {
            LFileKit.log.info(`删除文件${dir}成功`);
            return true
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`删除文件${dir}失败,错误码${err.code},错误信息${err.message}`);
            return false
        });
    }

    static async write(dir: string, content: string|ArrayBuffer, mode: WriteMode = WriteMode.Override): Promise<boolean> {
        let openMode: number;
        switch (mode) {
            case WriteMode.Override:
                openMode = fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE;
                break;
            case WriteMode.Append:
                openMode = fs.OpenMode.WRITE_ONLY | fs.OpenMode.APPEND;
                break;
            default:
                openMode = fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE;
        }
        try {
            let willWriteFile = fs.openSync(dir, openMode)
            try {
                const writeLen = fs.writeSync(willWriteFile.fd, content)
                LFileKit.log.info(`写入${dir}成功，字节数：${writeLen}`);
                fs.closeSync(willWriteFile);
                return true
            } catch (error) {
                LFileKit.log.error(`写入${dir}失败，错误原因：${error}`);
                fs.closeSync(willWriteFile);
                return false
            }
        } catch (error) {
            LFileKit.log.error(`打开文件${dir}失败,错误原因${error}`);
            return false
        }
    }

    static async read(dir: string): Promise<string> {
        let file = fs.openSync(dir, fs.OpenMode.READ_WRITE);
        let arrayBuffer = new ArrayBuffer(8192);
        return await fs.read(file.fd, arrayBuffer).then((readLen: number) => {
            LFileKit.log.info(`读取${dir}成功`);
            let buf = buffer.from(arrayBuffer, 0, readLen);
            return buf.toString()
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`读取文件${dir}失败,失败原因:${err.message},失败码: ${err.code}`);
            return ''
        }).finally(() => {
            fs.closeSync(file);
        });
    }

    static async listDir(dir: string, option: ListFileOptions | undefined = undefined): Promise<string[]> {
        return fs.listFile(dir, option).then((filenames: Array<string>) => {
            for (let i = 0; i < filenames.length; i++) {
                LFileKit.log.info(`fileName: ${filenames[i]}`);
            }
            return filenames
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`列出目录${dir}存在的文件(夹)失败.错误信息${err.message},错误码${err.code} `);
            return []
        });

    }

    static async pickFile(maxSelectNumber: number = 1, fileSuffixFilters: string[] = []): Promise<string[]> {
        const documentSelectOptions = new picker.DocumentSelectOptions();
        // 选择文档的最大数目（可选）。
        documentSelectOptions.maxSelectNumber = maxSelectNumber;
        // 选择文件的后缀类型['后缀类型描述|后缀类型']，若选择项存在多个后缀名，则每一个后缀名之间用英文逗号进行分隔（可选），后缀类型名不能超过100。支持通配符方式['所有文件(*.*)|.*']，表示为显示所有文件。'图片(.png, .jpg)|.png,.jpg', '文档|.txt', '视频|.mp4', '.pdf']
        documentSelectOptions.fileSuffixFilters = fileSuffixFilters;
        //开启聚合视图模式，支持拉起文件管理应用的聚合视图。默认为DEFAULT，表示该参数不生效，非聚合视图。当该参数置为非DEFAULT时，其他参数不生效。该参数在Phone设备中可正常使用，在其他设备中无效果。
        documentSelectOptions.mergeMode = picker.MergeTypeMode.DEFAULT;

        const documentViewPicker = new picker.DocumentViewPicker(XContext.getAbilityContext());

        return await documentViewPicker.select(documentSelectOptions).then((documentSelectResult: Array<string>) => {
            LFileKit.log.info('选择文件成功');
            return documentSelectResult;
        }).catch((err: BusinessError) => {
            LFileKit.log.error(`选择文件失败，错误原因${err.message},错误码${err.code}`);
            return [];
        })

    }

    static async pickMedia(): Promise<string | undefined> {
        return new Promise<string | undefined>(async (resolve) => {
            let photoPicker = new photoAccessHelper.PhotoViewPicker();
            const photoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
            photoSelectOptions.maxSelectNumber = 1;
            photoSelectOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
            photoPicker.select(photoSelectOptions).then((photoSelectResult: photoAccessHelper.PhotoSelectResult) => {
                if (photoSelectResult.photoUris.length > 0) {
                    resolve(photoSelectResult.photoUris[0])
                }
                resolve(undefined)
            })
        })
    }

    /**
     * 弹出系统保存面板，把文本以 UTF-8 写入用户选择的位置。
     * 面板只负责选位置，真正的写入需要自己完成（这里用 fileIo 写 uri）。
     *
     * @param text 文件内容
     * @param fileName 面板里的默认文件名
     * @returns 保存成功返回目标 uri；用户取消或失败返回 undefined
     */
    static async saveTextFile(text: string, fileName: string): Promise<string | undefined> {
        try {
            const options: picker.DocumentSaveOptions = {
                newFileNames: [fileName],
                pickerMode: picker.DocumentPickerMode.DEFAULT
            }
            const uris = await new picker.DocumentViewPicker(XContext.getAbilityContext()).save(options)
            if (uris === undefined || uris.length === 0) {
                return undefined
            }
            const file = fs.openSync(uris[0],
                fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC)
            try {
                fs.writeSync(file.fd, text)
            } finally {
                fs.closeSync(file)
            }
            LFileKit.log.info(`保存文件成功:${uris[0]}`)
            return uris[0]
        } catch (error) {
            LFileKit.log.error(`保存文件失败，错误原因:${error}`)
            return undefined
        }
    }

}
