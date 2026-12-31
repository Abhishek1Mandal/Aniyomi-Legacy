package org.aniyomilegacy.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Android host activity. Extension repository/catalogue/install work is
 * delegated to [ExtensionHost]; the original Aniyomi extension ABI runtime
 * remains a separate porting task and is reported honestly via
 * `runtimeStatus`.
 */
class MainActivity : FlutterActivity() {
    private val extensionHost by lazy { ExtensionHost(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ExtensionHostRegistry.host = extensionHost
        extensionHost.configure(flutterEngine)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (ExtensionHostRegistry.host === extensionHost) {
            ExtensionHostRegistry.host = null
        }
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
