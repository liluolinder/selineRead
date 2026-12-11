package ohos_app_cangjie_entry

import zlibraryAPI4CJ.*
import ohos.ark_interop_advance.*

var globalcontext: Option<JSContext> = None

let _ = JSModule.registerModule {
    context, _ => globalcontext = context
}

public func run2JS(task: () -> Unit) {
    if (let Some(context) <- globalcontext) {
        context.postJSTask {
            task()
        }
    }
}
