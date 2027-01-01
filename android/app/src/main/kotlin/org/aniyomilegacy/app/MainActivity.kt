package org.aniyomilegacy.app

import android.content.Intent
import android.os.Bundle
import android.util.Log
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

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
                // Extension code performs blocking HTTP through RxJava
                // Observables; keep the probe off the main thread.
                withContext(Dispatchers.IO) { runDebugTest() }
            } catch (t: Throwable) {
                Log.e(TAG, "debug test failed", t)
            }
        }
    }

    private suspend fun runDebugTest() {
        Log.i(TAG, "=== ExtDebug START ===")
        ExtensionRuntime.init(applicationContext)
        val host = ExtensionHostRegistry.host
        if (host != null) {
            val installed = host.installedExtensions()
            Log.i(TAG, "installedExtensions -> ${installed.size} packages")
            for (e in installed.filter {
                (it["packageName"] as? String)?.contains("anime") == true ||
                    (it["packageName"] as? String)?.contains("extension") == true
            }.take(30)) {
                Log.i(
                    TAG,
                    "  pkg=${e["packageName"]} label='${e["label"]}' " +
                        "class='${e["extensionClass"]}' lib='${e["extensionLibVersion"]}'",
                )
            }
        }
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

        // Anime runtime probe (Aniyomi animesource ABI).
        try {
            AnimeRuntime.init(applicationContext)
            val animeAll = AnimeRuntime.allSources()
            Log.i(TAG, "anime allSources -> ${animeAll.size} sources")
            for (las in animeAll.take(40)) {
                val s = las.source
                Log.i(
                    TAG,
                    "  anime src id=${s.id} name='${s.name}' lang='${s.lang}' " +
                        "pkg=${las.extension.packageName} lib=${las.extension.libVersion} " +
                        "supportsLatest=${s.supportsLatest} torrent=${las.extension.torrent} " +
                        "class=${s.javaClass.name}",
                )
            }
            val animeTarget = animeAll.firstOrNull {
                it.extension.packageName.contains("animeonsen")
            } ?: animeAll.firstOrNull()
            if (animeTarget != null) {
                probeAnimeSource(animeTarget)
            } else {
                Log.w(TAG, "no anime sources loaded")
            }
        } catch (t: Throwable) {
            Log.e(TAG, "anime probe failed", t)
        }
        Log.i(TAG, "=== ExtDebug DONE ===")
    }

    private suspend fun probeAnimeSource(las: AnimeRuntime.LoadedAnimeSource) {
        val source = las.source
        val sid = source.id
        val label = "anime:${las.extension.packageName}#${source.name}"
        try {
            val popular = AnimeRuntime.popularAnime(sid, 1)
            val animes = popular["animes"] as? List<*>
            Log.i(TAG, "[$label] popular -> ${animes?.size ?: 0} animes hasNext=${popular["hasNextPage"]}")
            val first = animes?.firstOrNull() as? Map<*, *>
            if (first == null) {
                Log.w(TAG, "[$label] popular returned no animes")
                return
            }
            Log.i(TAG, "[$label] first anime title='${first["title"]}' url='${first["url"]}'")

            val animeKey = first["key"] as? String
            if (animeKey != null) {
                val details = AnimeRuntime.animeDetails(sid, animeKey)
                val episodes = details["episodes"] as? List<*>
                Log.i(
                    TAG,
                    "[$label] details title='${details["title"]}' desc='${(details["description"] as? String)?.take(80)}' episodes=${episodes?.size ?: 0}",
                )
                val episodeKey = (episodes?.firstOrNull() as? Map<*, *>)?.get("key") as? String
                if (episodeKey != null) {
                    val hosters = AnimeRuntime.hosterList(sid, episodeKey)
                    val hosterList = hosters["hosters"] as? List<*>
                    Log.i(TAG, "[$label] hosters -> ${hosterList?.size ?: 0}")
                    val hosterKey = (hosterList?.firstOrNull() as? Map<*, *>)?.get("key") as? String
                    if (hosterKey != null) {
                        val videos = AnimeRuntime.videoList(sid, hosterKey)
                        val videoList = videos["videos"] as? List<*>
                        Log.i(TAG, "[$label] videos -> ${videoList?.size ?: 0}")
                        val v0 = videoList?.firstOrNull() as? Map<*, *>
                        Log.i(
                            TAG,
                            "[$label] first video url='${(v0?.get("url") as? String)?.take(120)}' " +
                                "res=${v0?.get("resolution")} title='${v0?.get("title")}'",
                        )
                    }
                }
                val thumb = try {
                    AnimeRuntime.animeThumbnail(sid, animeKey)
                } catch (t: Throwable) {
                    Log.w(TAG, "[$label] thumbnail failed: ${t.message}")
                    null
                }
                val tbytes = thumb?.get("bytes") as? ByteArray
                if (tbytes != null) {
                    Log.i(TAG, "[$label] thumbnail -> ${tbytes.size} bytes type='${thumb["contentType"]}'")
                }
            }

            val query = (first["title"] as? String)?.split(" ")?.firstOrNull() ?: "a"
            val search = AnimeRuntime.searchAnime(sid, 1, query, null, null)
            val sa = search["animes"] as? List<*>
            Log.i(TAG, "[$label] search('$query') -> ${sa?.size ?: 0} animes")

            if (source.supportsLatest) {
                val latest = AnimeRuntime.latestAnime(sid, 1)
                val la = latest["animes"] as? List<*>
                Log.i(TAG, "[$label] latest -> ${la?.size ?: 0} animes")
            }

            val f = AnimeRuntime.filters(sid)
            Log.i(TAG, "[$label] filters -> key='${f["key"]}' count=${(f["filters"] as? List<*>)?.size ?: 0}")
        } catch (t: Throwable) {
            Log.e(TAG, "[$label] probe FAILED", t)
        }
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
