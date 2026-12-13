package io.github.cyychenyiyicyy.zuoyetie

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pending: Pair<File, MethodChannel.Result>? = null
    private val requestSave = 5042

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "zuoyetie/download").setMethodCallHandler { call, result ->
            if (call.method != "save") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                require(file.path.startsWith(cacheDir.canonicalPath + File.separator) && file.isFile)
                if (pending != null) {
                    result.error("busy", "Another save is active", null)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/vnd.android.package-archive"
                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                }
                pending = file to result
                startActivityForResult(intent, requestSave)
            } catch (e: Exception) {
                pending = null
                result.error("save", "Cannot open document picker", null)
            }
        }
    }

    @Deprecated("Document picker compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != requestSave) return
        val (file, result) = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        Thread {
            try {
                requireNotNull(contentResolver.openOutputStream(uri, "wt")).use { output ->
                    file.inputStream().use { input -> check(input.copyTo(output) == file.length()) }
                }
                runOnUiThread { result.success(true) }
            } catch (e: Exception) {
                runOnUiThread { result.error("write", "Cannot save APK", null) }
            }
        }.start()
    }
}
