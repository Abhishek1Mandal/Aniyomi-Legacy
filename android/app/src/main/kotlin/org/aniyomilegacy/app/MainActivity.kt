package org.aniyomilegacy.app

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
                else -> result.notImplemented()
            }
        }
    }

    private companion object { const val CHANNEL = "org.aniyomilegacy/extensions.v1" }
}
