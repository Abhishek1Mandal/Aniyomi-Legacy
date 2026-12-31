package org.aniyomilegacy.app

import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Android host boundary. Actual original-ABI loader is a separate porting task. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "runtimeStatus" -> result.success(
                    "Bridge endpoint is active; original Aniyomi extension loader is not yet ported."
                )
                "installedExtensions" -> result.success(emptyList<Map<String, Any?>>())
                "installExtensionApk" -> {
                    try {
                        val path = call.argument<String>("path")
                            ?: throw IllegalArgumentException("APK path is missing")
                        val apk = File(path)
                        if (!apk.exists() || !apk.isFile || !apk.extension.equals("apk", ignoreCase = true)) {
                            throw IllegalArgumentException("Selected APK file is invalid")
                        }
                        val stagedApk = File(cacheDir, "extension_install_${apk.name}")
                        apk.inputStream().use { input ->
                            stagedApk.outputStream().use { output -> input.copyTo(output) }
                        }
                        val uri: Uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            stagedApk
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("APK_INSTALLER", error.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private companion object { const val CHANNEL = "org.aniyomilegacy/extensions.v1" }
}
