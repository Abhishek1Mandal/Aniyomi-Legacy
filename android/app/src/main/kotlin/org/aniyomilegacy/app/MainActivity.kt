package org.aniyomilegacy.app

import android.content.Intent
import android.os.Bundle
import android.util.Log
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.launch

/**
 * Android host activity. Extension repository/catalogue/install work and
 * the Mihon-compatible Kotlin extension runtime are delegated to
 * [ExtensionHost] / [ExtensionRuntime].
 */
class MainActivity : FlutterActivity() {
    private val extensionHost by lazy { ExtensionHost(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        maybeRunDebugTest(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        maybeRunDebugTest(intent)
    }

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

    // ------------------------------------------------------------------
    // Debug self-test: `adb shell am start -n <pkg>/.MainActivity -a <ACTION>`
    // exercises the real runtime end-to-end and logs results to logcat.
    // ------------------------------------------------------------------

    private fun maybeRunDebugTest(intent: Intent?) {
        if (intent?.action != ACTION_DEBUG_RUNTIME) return
        lifecycleScope.launch {
            try {
                runDebugTest()
            } catch (t: Throwable) {
                Log.e(TAG, "debug test failed", t)
            }
        }
    }

    private suspend fun runDebugTest() {
        Log.i(TAG, "=== ExtDebug START ===")
        ExtensionRuntime.init(applicationContext)
        val all = ExtensionRuntime.allSources()
        Log.i(TAG, "allSources -> ${all.size} sources")
        for (ls in all) {
            val s = ls.source
            Log.i(
                TAG,
                "  src id=${s.id} name='${s.name}' lang='${s.lang}' " +
                    "pkg=${ls.extension.packageName} lib=${ls.extension.libVersion} " +
                    "supportsLatest=${s.supportsLatest} class=${s.javaClass.name}",
            )
        }

        val targets = listOf(
            "eu.kanade.tachiyomi.extension.en.kaynscans",
            "eu.kanade.tachiyomi.extension.all.mangadex",
        )
        for (pkg in targets) {
            val ls = all.firstOrNull { it.extension.packageName == pkg }
            if (ls == null) {
                Log.w(TAG, "target extension not loaded: $pkg")
                continue
            }
            probeSource(ls)
        }
        Log.i(TAG, "=== ExtDebug DONE ===")
    }

    private suspend fun probeSource(ls: ExtensionRuntime.LoadedSource) {
        val source = ls.source
        val sid = source.id
        val label = "${ls.extension.packageName}#${source.name}"
        try {
            val popular = ExtensionRuntime.popularManga(sid, 1)
            val mangas = popular["mangas"] as? List<*>
            Log.i(TAG, "[$label] popular -> ${mangas?.size ?: 0} mangas hasNext=${popular["hasNextPage"]}")
            val first = mangas?.firstOrNull() as? Map<*, *>
            if (first == null) {
                Log.w(TAG, "[$label] popular returned no mangas")
                return
            }
            Log.i(TAG, "[$label] first manga title='${first["title"]}' url='${first["url"]}'")

            val mangaKey = first["key"] as? String
            if (mangaKey != null) {
                val details = ExtensionRuntime.mangaDetails(sid, mangaKey)
                val chapters = details["chapters"] as? List<*>
                Log.i(
                    TAG,
                    "[$label] details title='${details["title"]}' desc='${(details["description"] as? String)?.take(80)}' chapters=${chapters?.size ?: 0}",
                )
                val chapterKey = (chapters?.firstOrNull() as? Map<*, *>)?.get("key") as? String
                if (chapterKey != null) {
                    val pages = ExtensionRuntime.pageList(sid, chapterKey)
                    val pageList = pages["pages"] as? List<*>
                    Log.i(TAG, "[$label] pages -> ${pageList?.size ?: 0}")
                    val pageKey = (pageList?.firstOrNull() as? Map<*, *>)?.get("key") as? String
                    if (pageKey != null) {
                        val img = ExtensionRuntime.pageImage(sid, pageKey)
                        val bytes = img["bytes"] as? ByteArray
                        Log.i(
                            TAG,
                            "[$label] pageImage -> ${bytes?.size ?: -1} bytes type='${img["contentType"]}'",
                        )
                    }
                }
            }

            val query = (first["title"] as? String)?.split(" ")?.firstOrNull() ?: "a"
            val search = ExtensionRuntime.searchManga(sid, 1, query, null, null)
            val sm = search["mangas"] as? List<*>
            Log.i(TAG, "[$label] search('$query') -> ${sm?.size ?: 0} mangas")

            if (source.supportsLatest) {
                val latest = ExtensionRuntime.latestManga(sid, 1)
                val lm = latest["mangas"] as? List<*>
                Log.i(TAG, "[$label] latest -> ${lm?.size ?: 0} mangas")
            }

            val f = ExtensionRuntime.filters(sid)
            Log.i(TAG, "[$label] filters -> key='${f["key"]}' count=${(f["filters"] as? List<*>)?.size ?: 0}")
        } catch (t: Throwable) {
            Log.e(TAG, "[$label] probe FAILED", t)
        }
    }

    companion object {
        private const val TAG = "ExtDebug"
        const val ACTION_DEBUG_RUNTIME = "org.aniyomilegacy.app.action.DEBUG_RUNTIME"
    }
}
