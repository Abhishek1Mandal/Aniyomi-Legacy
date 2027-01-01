package org.aniyomilegacy.app

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import eu.kanade.tachiyomi.animesource.AnimeSource
import eu.kanade.tachiyomi.animesource.AnimeSourceFactory
import eu.kanade.tachiyomi.animesource.model.AnimeFilter
import eu.kanade.tachiyomi.animesource.model.AnimeFilterList
import eu.kanade.tachiyomi.animesource.model.AnimesPage
import eu.kanade.tachiyomi.animesource.model.Hoster
import eu.kanade.tachiyomi.animesource.model.SAnime
import eu.kanade.tachiyomi.animesource.model.SEpisode
import eu.kanade.tachiyomi.animesource.model.Video
import eu.kanade.tachiyomi.animesource.online.AnimeHttpSource
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.awaitSuccess
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.util.LinkedHashMap

/**
 * Executes installed Aniyomi anime extension APKs.
 *
 * Ported from aniyomiorg/aniyomi's anime extension pipeline
 * (extensions-lib 14/16/17 ABI, `eu.kanade.tachiyomi.animesource.*`):
 *  - packages are discovered through the `tachiyomi.animeextension`
 *    uses-feature and `tachiyomi.animeextension.*`/`aniyomix.*` manifest
 *    meta-data,
 *  - `tachiyomi.animeextension.class` entries are instantiated as
 *    [AnimeSource] or [AnimeSourceFactory],
 *  - the same delegate-last class loader and Injekt bindings used by the
 *    manga runtime apply, so `eu.kanade.tachiyomi.network.*`,
 *    `eu.kanade.tachiyomi.util.*` and `eu.kanade.tachiyomi.AppInfo`
 *    resolve to the host ABI implementations.
 *
 * Older extensions (lib 14) implement the deprecated
 * `getVideoList(episode)`/`fetch*` Observable API instead of the lib 16+
 * hoster flow; [supportsHosterApi] detects this per source and the ops fall
 * back accordingly.
 */
object AnimeRuntime {

    private val loadMutex = Mutex()

    @Volatile
    private var initialized = false

    private lateinit var appContext: Context

    /** packageName -> loaded extension (absent = not loaded yet). */
    private val extensions = HashMap<String, LoadedAnimeExtension>()

    /** Packages that failed to load; retried on each call (not cached). */
    private val failedPackages = HashSet<String>()

    /** source.id -> owning source */
    private val sources = HashMap<Long, AnimeSource>()

    /** source.id -> owning package, used to drop stale ids on reload. */
    private val sourcePackages = HashMap<Long, String>()

    /** source.id -> whether the class implements the lib16+ hoster API. */
    private val hosterApiSources = HashMap<Long, Boolean>()

    private var animeCounter = 0L
    private var episodeCounter = 0L
    private var hosterCounter = 0L
    private var videoCounter = 0L
    private var filterCounter = 0L

    private val animeCache = LinkedHashMap<String, SAnime>()
    private val episodeCache = LinkedHashMap<String, SEpisode>()
    private val hosterCache = LinkedHashMap<String, Hoster>()
    private val videoCache = LinkedHashMap<String, Video>()
    private val filterCache = LinkedHashMap<String, AnimeFilterList>()

    private const val MAX_CACHE_ENTRIES = 512
    private const val TAG = "AnimeRuntime"

    private const val ANIME_EXTENSION_FEATURE = "tachiyomi.animeextension"
    private const val META_SOURCE_CLASS = "tachiyomi.animeextension.class"
    private const val META_LIB_VERSION = "aniyomix.extensionLib"
    private const val META_NSFW = "tachiyomi.animeextension.nsfw"
    private const val META_TACHIYOMIX_NSFW = "aniyomix.contentWarning"
    private const val META_TORRENT = "aniyomix.torrent"

    /** Extension-lib versions this ABI can execute (same set Aniyomi accepts). */
    private val SUPPORTED_LIB_VERSIONS = listOf(14.0, 16.0, 17.0)

    fun init(context: Context) {
        if (initialized) return
        synchronized(this) {
            if (initialized) return
            appContext = context.applicationContext
            // Shares the Injekt scope and ABI bindings with the manga runtime.
            ExtensionRuntime.init(appContext)
            initialized = true
        }
    }

    // ------------------------------------------------------------------
    // Package discovery & loading
    // ------------------------------------------------------------------

    private fun extensionPackages(): List<android.content.pm.PackageInfo> {
        val pm = appContext.packageManager
        @Suppress("DEPRECATION")
        val packages = if (Build.VERSION.SDK_INT >= 33) {
            pm.getInstalledPackages(
                PackageManager.PackageInfoFlags.of(
                    (PackageManager.GET_META_DATA or PackageManager.GET_SIGNATURES).toLong(),
                ),
            )
        } else {
            pm.getInstalledPackages(PackageManager.GET_META_DATA or PackageManager.GET_SIGNATURES)
        }
        val matched = packages.filter { info ->
            val hasFeature = info.reqFeatures?.any {
                it.name == ANIME_EXTENSION_FEATURE || it.name == "aniyomi.extension"
            } == true
            val meta = info.applicationInfo?.metaData
            val hasMarker = meta?.keySet()?.any {
                it.startsWith("tachiyomi.animeextension") ||
                    it.startsWith("aniyomi.extension") ||
                    it.startsWith("aniyomix.")
            } == true
            hasFeature || hasMarker
        }
        Log.i(TAG, "animeExtensionPackages: ${packages.size} installed, ${matched.size} matched")
        return matched
    }

    /**
     * Loads (or returns the cached) extension for [packageName]. Returns null
     * when the package is missing, malformed or fails during class loading.
     */
    suspend fun loadExtension(packageName: String): LoadedAnimeExtension? {
        val currentVersion = installedVersionCode(packageName)
        loadMutex.withLock {
            val cached = extensions[packageName]
            if (cached != null && cached.versionCode == currentVersion) {
                return cached
            }
            if (currentVersion == null) {
                extensions.remove(packageName)
                dropPackageSources(packageName)
                return null
            }
        }
        val loaded = withContext(Dispatchers.IO) { loadExtensionInner(packageName) }
        loadMutex.withLock {
            val existing = extensions[packageName]
            if (existing != null && existing.versionCode == loaded?.versionCode) {
                return existing
            }
            if (loaded == null) {
                failedPackages.add(packageName)
                return null
            }
            failedPackages.remove(packageName)
            dropPackageSources(packageName)
            extensions[packageName] = loaded
            for (source in loaded.sources) {
                sources[source.id] = source
                sourcePackages[source.id] = packageName
                hosterApiSources[source.id] = supportsHosterApi(source)
            }
            return loaded
        }
    }

    private fun installedVersionCode(packageName: String): Long? {
        return try {
            val pm = appContext.packageManager
            val info = if (Build.VERSION.SDK_INT >= 33) {
                pm.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(packageName, 0)
            }
            if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun dropPackageSources(packageName: String) {
        val ids = sourcePackages.entries
            .filter { it.value == packageName }
            .map { it.key }
        for (id in ids) {
            sources.remove(id)
            sourcePackages.remove(id)
            hosterApiSources.remove(id)
        }
    }

    private fun loadExtensionInner(packageName: String): LoadedAnimeExtension? {
        val pm = appContext.packageManager
        val info = try {
            if (Build.VERSION.SDK_INT >= 33) {
                pm.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(
                        (PackageManager.GET_META_DATA or PackageManager.GET_SIGNATURES).toLong(),
                    ),
                )
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(packageName, PackageManager.GET_META_DATA or PackageManager.GET_SIGNATURES)
            }
        } catch (_: PackageManager.NameNotFoundException) {
            Log.w(TAG, "Anime extension package not found: $packageName")
            return null
        }

        val appInfo = info.applicationInfo ?: return null
        val meta = appInfo.metaData ?: return null

        // Same resolution order as Aniyomi's AnimeExtensionLoader:
        // `aniyomix.extensionLib` meta-data, then the versionName prefix.
        // Comparison happens in Double space (Aniyomi stores 14.0/16.0/17.0).
        val libVersion = meta.get(META_LIB_VERSION)
            .let { value ->
                when (value) {
                    is Float -> value.toDouble()
                    is Double -> value
                    is Int -> value.toDouble()
                    is String -> value.toDoubleOrNull() ?: 0.0
                    else -> 0.0
                }
            }
            .takeUnless { it == 0.0 }
            ?: info.versionName?.substringBeforeLast('.')?.toDoubleOrNull()
        if (libVersion == null || libVersion !in SUPPORTED_LIB_VERSIONS) {
            Log.w(TAG, "Anime extension $packageName uses unsupported lib version $libVersion " +
                    "(supported: ${SUPPORTED_LIB_VERSIONS.joinToString()})")
            return null
        }

        val classNamesRaw = meta.getString(META_SOURCE_CLASS)
        if (classNamesRaw.isNullOrBlank()) {
            Log.w(TAG, "Anime extension $packageName has no $META_SOURCE_CLASS meta-data")
            return null
        }

        val classLoader = try {
            ExtensionRuntime.createDelegateLastClassLoader(appInfo.sourceDir, appContext.classLoader)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to create anime class loader for $packageName: ${e.stackTraceToString()}")
            return null
        }

        val out = mutableListOf<AnimeSource>()
        for (entry in classNamesRaw.split(';')) {
            val className = entry.trim().let {
                if (it.startsWith(".")) "$packageName$it" else it
            }
            try {
                val instance = Class.forName(className, false, classLoader)
                    .getDeclaredConstructor()
                    .newInstance()
                when (instance) {
                    is AnimeSource -> out.add(instance)
                    is AnimeSourceFactory -> out.addAll(instance.createSources())
                    else -> Log.e(TAG, "Anime extension class $className is neither AnimeSource nor AnimeSourceFactory")
                }
            } catch (e: Throwable) {
                Log.e(TAG, "Failed to instantiate anime extension class $className: ${e.stackTraceToString()}")
                return null
            }
        }
        if (out.isEmpty()) {
            Log.w(TAG, "Anime extension $packageName produced no sources")
            return null
        }

        Log.i(TAG, "Loaded anime extension $packageName (${out.size} source(s), lib $libVersion)")
        return LoadedAnimeExtension(
            packageName = packageName,
            versionName = info.versionName ?: "",
            versionCode = if (Build.VERSION.SDK_INT >= 28) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            },
            libVersion = libVersion,
            nsfw = meta.getBooleanCompat(META_NSFW) ||
                meta.getIntCompat(META_TACHIYOMIX_NSFW) >= 2,
            torrent = meta.getBooleanCompat("tachiyomi.animeextension.torrent") ||
                meta.getBooleanCompat(META_TORRENT),
            sources = out,
        )
    }

    /** All loadable anime sources across installed extension packages. */
    suspend fun allSources(): List<LoadedAnimeSource> {
        val out = mutableListOf<LoadedAnimeSource>()
        for (info in extensionPackages()) {
            val pkg = info.packageName
            val loaded = loadExtension(pkg) ?: continue
            for (source in loaded.sources) {
                out.add(LoadedAnimeSource(loaded, source))
            }
        }
        return out
    }

    // ------------------------------------------------------------------
    // Source lookup helpers
    // ------------------------------------------------------------------

    private fun sourceById(sourceId: Long): AnimeSource {
        return sources[sourceId]
            ?: throw IllegalArgumentException("Unknown anime source id $sourceId")
    }

    private fun filterList(filterKey: String?): AnimeFilterList {
        if (filterKey.isNullOrBlank()) return AnimeFilterList()
        return filterCache[filterKey] ?: throw IllegalArgumentException("Unknown filter key $filterKey")
    }

    private fun applySelections(list: AnimeFilterList, selections: List<Map<String, Any?>>?) {
        if (selections.isNullOrEmpty()) return
        for (sel in selections) {
            val ref = (sel["ref"] as? Number)?.toInt() ?: continue
            if (ref < 0 || ref >= list.size) continue
            val filter = list[ref]
            val value = sel["value"] ?: continue
            try {
                when (filter) {
                    is AnimeFilter.Sort -> {
                        val map = value as? Map<*, *> ?: continue
                        val index = (map["index"] as? Number)?.toInt() ?: continue
                        val ascending = map["ascending"] as? Boolean ?: true
                        (filter as AnimeFilter<Any?>).state = AnimeFilter.Sort.Selection(index, ascending)
                    }
                    is AnimeFilter.Select<*> -> {
                        val index = (value as? Number)?.toInt() ?: continue
                        (filter as AnimeFilter<Any?>).state = index
                    }
                    is AnimeFilter.Text -> {
                        (filter as AnimeFilter<Any?>).state = value.toString()
                    }
                    is AnimeFilter.CheckBox -> {
                        (filter as AnimeFilter<Any?>).state = value as? Boolean ?: continue
                    }
                    is AnimeFilter.TriState -> {
                        val state = (value as? Number)?.toInt() ?: continue
                        (filter as AnimeFilter<Any?>).state = state
                    }
                    else -> Unit // Header/Separator/Group are not editable
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed to apply anime filter selection ref=$ref: ${e.stackTraceToString()}")
            }
        }
    }

    /**
     * Lib 16+ extensions implement `getHosterList`/`getVideoList(Hoster)`;
     * lib 14 extensions only implement the deprecated `getVideoList(SEpisode)`
     * Observable API. Detect via reflection so old classes don't hit
     * AbstractMethodError.
     */
    private fun supportsHosterApi(source: AnimeSource): Boolean {
        // Suspend functions compile to `name(args..., Continuation)` — a
        // name+arity check is the reliable signal that the extension class
        // was built against extensions-lib 16+.
        return try {
            source.javaClass.methods.any {
                it.name == "getHosterList" && it.parameterCount == 2
            }
        } catch (_: Throwable) {
            false
        }
    }

    // ------------------------------------------------------------------
    // Public operations (called from the MethodChannel)
    // ------------------------------------------------------------------

    suspend fun popularAnime(sourceId: Long, page: Int): Map<String, Any?> {
        val source = sourceById(sourceId)
        return animesPageToMap(source.getPopularAnime(page))
    }

    suspend fun latestAnime(sourceId: Long, page: Int): Map<String, Any?> {
        val source = sourceById(sourceId)
        return animesPageToMap(source.getLatestUpdates(page))
    }

    suspend fun searchAnime(
        sourceId: Long,
        page: Int,
        query: String,
        filterKey: String?,
        selections: List<Map<String, Any?>>?,
    ): Map<String, Any?> {
        val source = sourceById(sourceId)
        val filters = filterList(filterKey)
        applySelections(filters, selections)
        return animesPageToMap(source.getSearchAnime(page, query, filters))
    }

    suspend fun animeDetails(sourceId: Long, animeKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val anime = animeCache[animeKey] ?: throw IllegalArgumentException("Unknown anime $animeKey")

        // Prefer the lib 17 combined update API; older extension classes do
        // not implement it (AbstractMethodError), so fall back to the
        // individual fetches every lib version supports.
        var detail: SAnime
        var episodes: List<SEpisode>
        try {
            val update = source.getAnimeEpisodeUpdate(
                anime = anime,
                episodes = emptyList(),
                fetchDetails = true,
                fetchEpisodes = true,
            )
            detail = update.anime
            episodes = update.episodes
        } catch (e: Throwable) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            Log.d(TAG, "getAnimeEpisodeUpdate unavailable for source $sourceId, using fallback: ${e.javaClass.simpleName}")
            detail = source.getAnimeDetails(anime)
            episodes = source.getEpisodeList(anime)
        }
        detail.initialized = true
        val out = sanimeToMap(detail).toMutableMap()
        out["episodes"] = episodes.map { sepisodeToMapWithKey(it) }
        return out
    }

    suspend fun episodeList(sourceId: Long, animeKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val anime = animeCache[animeKey] ?: throw IllegalArgumentException("Unknown anime $animeKey")
        val episodes = source.getEpisodeList(anime)
        return mapOf("episodes" to episodes.map { sepisodeToMapWithKey(it) })
    }

    /**
     * Returns the hoster list for an episode. For lib 14 extensions without
     * the hoster API, videos are fetched directly via the deprecated
     * `getVideoList(episode)` and wrapped in a synthetic hoster.
     */
    suspend fun hosterList(sourceId: Long, episodeKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val episode = episodeCache[episodeKey]
            ?: throw IllegalArgumentException("Unknown episode $episodeKey")
        val hosters = if (hosterApiSources[sourceId] == true) {
            source.getHosterList(episode)
        } else {
            val videos = source.getVideoList(episode)
            listOf(Hoster(hosterName = "Default", videoList = videos))
        }
        return mapOf("hosters" to hosters.map { hosterToMapWithKey(it) })
    }

    /**
     * Resolves the playable videos for a hoster. Videos that are not yet
     * initialized are passed through [AnimeHttpSource.resolveVideo] so
     * `videoUrl`/headers are populated before playback.
     */
    suspend fun videoList(sourceId: Long, hosterKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val hoster = hosterCache[hosterKey]
            ?: throw IllegalArgumentException("Unknown hoster $hosterKey")

        var videos = hoster.videoList
        if (videos == null) {
            videos = if (hosterApiSources[sourceId] == true) {
                source.getVideoList(hoster)
            } else {
                // Lib 14 fallback: the synthetic hoster already carries the
                // videos fetched by getVideoList(episode).
                emptyList()
            }
        }
        if (source is AnimeHttpSource) {
            videos = videos.map { video ->
                if (video.initialized) video else source.resolveVideo(video) ?: video
            }
        }
        return mapOf("videos" to videos.map { videoToMapWithKey(it) })
    }

    /** Direct video list for lib 14 sources (no hoster step). */
    suspend fun episodeVideos(sourceId: Long, episodeKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val episode = episodeCache[episodeKey]
            ?: throw IllegalArgumentException("Unknown episode $episodeKey")
        var videos = source.getVideoList(episode)
        if (source is AnimeHttpSource) {
            videos = videos.map { video ->
                if (video.initialized) video else source.resolveVideo(video) ?: video
            }
        }
        return mapOf("videos" to videos.map { videoToMapWithKey(it) })
    }

    /**
     * Downloads an anime thumbnail through the extension's own OkHttp stack
     * so source-specific headers/cookies apply.
     */
    suspend fun animeThumbnail(sourceId: Long, animeKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val anime = animeCache[animeKey] ?: throw IllegalArgumentException("Unknown anime $animeKey")
        val url = anime.thumbnail_url
            ?: throw IllegalStateException("Anime has no thumbnail")
        val headers = (source as? AnimeHttpSource)?.headers
        val request = if (headers != null) GET(url, headers) else GET(url)
        val response = ExtensionRuntime.networkHelper.client
            .newCall(request)
            .awaitSuccess()
        try {
            if (!response.isSuccessful) {
                throw IllegalStateException("HTTP ${response.code} while fetching thumbnail")
            }
            val body = response.body
            return mapOf(
                "bytes" to body.bytes(),
                "contentType" to (body.contentType()?.toString() ?: "image/jpeg"),
            )
        } finally {
            response.close()
        }
    }

    suspend fun filters(sourceId: Long): Map<String, Any?> {
        val source = sourceById(sourceId)
        val list = try {
            source.getFilterList()
        } catch (e: Throwable) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            Log.d(TAG, "getFilterList unavailable for source $sourceId: ${e.javaClass.simpleName}")
            AnimeFilterList()
        }
        val key = "af${++filterCounter}"
        cachePut(filterCache, key, list)
        return mapOf(
            "key" to key,
            "filters" to serializeFilterList(list),
        )
    }

    fun sourceInfo(sourceId: Long): Map<String, Any?>? {
        val source = sources[sourceId] ?: return null
        return mapOf(
            "id" to source.id,
            "name" to source.name,
            "lang" to source.lang,
            "supportsLatest" to source.supportsLatest,
            "isConfigurable" to (source is eu.kanade.tachiyomi.animesource.ConfigurableAnimeSource),
            "hosterApi" to (hosterApiSources[sourceId] == true),
        )
    }

    // ------------------------------------------------------------------
    // Serialization
    // ------------------------------------------------------------------

    private fun animesPageToMap(page: AnimesPage): Map<String, Any?> {
        return mapOf(
            "animes" to page.animes.map { sanimeToMapWithKey(it) },
            "hasNextPage" to page.hasNextPage,
        )
    }

    private fun sanimeToMapWithKey(anime: SAnime): Map<String, Any?> {
        val key = "a${++animeCounter}"
        cachePut(animeCache, key, anime)
        return sanimeToMap(anime) + ("key" to key)
    }

    /**
     * Newer SAnime fields (background_url, fetch_type, season_number, memo,
     * getGenres) do not exist on lib 14 custom implementations; read them
     * defensively so old extensions cannot crash serialization.
     */
    private fun sanimeToMap(anime: SAnime): Map<String, Any?> {
        fun <T> safe(block: () -> T): T? = try {
            block()
        } catch (e: Throwable) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            null
        }
        return mapOf(
            "url" to anime.url,
            "title" to anime.title,
            "thumbnailUrl" to safe { anime.thumbnail_url },
            "backgroundUrl" to safe { anime.background_url },
            "artist" to safe { anime.artist },
            "author" to safe { anime.author },
            "status" to (safe { anime.status } ?: 0),
            "description" to safe { anime.description },
            "genre" to safe { anime.genre },
            "genres" to safe { anime.getGenres() },
            "initialized" to (safe { anime.initialized } ?: false),
            "updateStrategy" to safe { anime.update_strategy?.name },
            "fetchType" to safe { anime.fetch_type?.name },
            "seasonNumber" to safe { anime.season_number },
        )
    }

    private fun sepisodeToMapWithKey(episode: SEpisode): Map<String, Any?> {
        val key = "e${++episodeCounter}"
        cachePut(episodeCache, key, episode)
        return sepisodeToMap(episode) + ("key" to key)
    }

    private fun sepisodeToMap(episode: SEpisode): Map<String, Any?> {
        fun <T> safe(block: () -> T): T? = try {
            block()
        } catch (e: Throwable) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            null
        }
        return mapOf(
            "url" to episode.url,
            "name" to episode.name,
            "episodeNumber" to episode.episode_number,
            "scanlator" to safe { episode.scanlator },
            "dateUpload" to episode.date_upload,
            "fillermark" to (safe { episode.fillermark } ?: false),
            "summary" to safe { episode.summary },
            "previewUrl" to safe { episode.preview_url },
        )
    }

    private fun hosterToMapWithKey(hoster: Hoster): Map<String, Any?> {
        val key = "h${++hosterCounter}"
        cachePut(hosterCache, key, hoster)
        return hosterToMap(hoster) + ("key" to key)
    }

    private fun hosterToMap(hoster: Hoster): Map<String, Any?> {
        return mapOf(
            "hosterUrl" to hoster.hosterUrl,
            "hosterName" to hoster.hosterName,
            "lazy" to hoster.lazy,
            "hasVideos" to (hoster.videoList != null),
            "status" to hoster.status.name,
        )
    }

    private fun videoToMapWithKey(video: Video): Map<String, Any?> {
        val key = "v${++videoCounter}"
        cachePut(videoCache, key, video)
        return videoToMap(video) + ("key" to key)
    }

    private fun videoToMap(video: Video): Map<String, Any?> {
        fun <T> safe(block: () -> T): T? = try {
            block()
        } catch (e: Throwable) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            null
        }
        return mapOf(
            "url" to video.videoUrl,
            "title" to video.videoTitle,
            "resolution" to video.resolution,
            "bitrate" to video.bitrate,
            "preferred" to video.preferred,
            "headers" to video.headers?.let { headers ->
                headers.toMultimap().mapValues { it.value }
            },
            "subtitleTracks" to video.subtitleTracks.map {
                mapOf("url" to it.url, "lang" to it.lang)
            },
            "audioTracks" to video.audioTracks.map {
                mapOf("url" to it.url, "lang" to it.lang)
            },
            "timestamps" to video.timestamps.map {
                mapOf(
                    "start" to it.start,
                    "end" to it.end,
                    "name" to it.name,
                    "type" to it.type.name,
                )
            },
            "mpvArgs" to video.mpvArgs.map { listOf(it.first, it.second) },
            "ffmpegStreamArgs" to video.ffmpegStreamArgs.map { listOf(it.first, it.second) },
            "ffmpegVideoArgs" to video.ffmpegVideoArgs.map { listOf(it.first, it.second) },
            "initialized" to (safe { video.initialized } ?: false),
        )
    }

    private fun serializeFilterList(list: AnimeFilterList): List<Map<String, Any?>> {
        return list.mapIndexed { index, filter -> serializeFilter(filter, index) }
    }

    private fun serializeFilter(filter: AnimeFilter<*>, ref: Int): Map<String, Any?> {
        val base = mutableMapOf<String, Any?>(
            "ref" to ref,
            "name" to filter.name,
        )
        when (filter) {
            is AnimeFilter.Header -> base["type"] = "header"
            is AnimeFilter.Separator -> base["type"] = "separator"
            is AnimeFilter.Text -> {
                base["type"] = "text"
                base["state"] = filter.state
            }
            is AnimeFilter.CheckBox -> {
                base["type"] = "checkbox"
                base["state"] = filter.state
            }
            is AnimeFilter.TriState -> {
                base["type"] = "tristate"
                base["state"] = filter.state
            }
            is AnimeFilter.Select<*> -> {
                base["type"] = "select"
                base["values"] = filter.values.map { it.toString() }
                base["state"] = filter.state
            }
            is AnimeFilter.Sort -> {
                base["type"] = "sort"
                base["values"] = filter.values.map { it.toString() }
                val state = filter.state
                base["state"] = state?.let {
                    mapOf("index" to it.index, "ascending" to it.ascending)
                }
            }
            is AnimeFilter.Group<*> -> {
                base["type"] = "group"
                base["children"] = (filter.state as? List<*>)?.map { item ->
                    when (item) {
                        is AnimeFilter<*> -> serializeFilter(item, -1)
                        else -> mapOf("type" to "value", "name" to item.toString())
                    }
                } ?: emptyList<Any?>()
            }
            else -> base["type"] = "unknown"
        }
        return base
    }

    // ------------------------------------------------------------------
    // Small helpers
    // ------------------------------------------------------------------

    private fun <K, V> cachePut(cache: LinkedHashMap<K, V>, key: K, value: V) {
        if (cache.size >= MAX_CACHE_ENTRIES) {
            val eldest = cache.entries.iterator()
            repeat(MAX_CACHE_ENTRIES / 4) {
                if (eldest.hasNext()) eldest.next()
                eldest.remove()
            }
        }
        cache[key] = value
    }

    fun clearCaches() {
        animeCache.clear()
        episodeCache.clear()
        hosterCache.clear()
        videoCache.clear()
        filterCache.clear()
        extensions.clear()
        failedPackages.clear()
        sources.clear()
        sourcePackages.clear()
        hosterApiSources.clear()
    }

    data class LoadedAnimeExtension(
        val packageName: String,
        val versionName: String,
        val versionCode: Long,
        val libVersion: Double,
        val nsfw: Boolean,
        val torrent: Boolean,
        val sources: List<AnimeSource>,
    )

    data class LoadedAnimeSource(
        val extension: LoadedAnimeExtension,
        val source: AnimeSource,
    )

    private fun android.os.Bundle.getBooleanCompat(key: String): Boolean {
        return when (val value = get(key)) {
            is Boolean -> value
            is Int -> value != 0
            is Long -> value != 0L
            else -> false
        }
    }

    private fun android.os.Bundle.getIntCompat(key: String): Int {
        return when (val value = get(key)) {
            is Int -> value
            is Long -> value.toInt()
            is Boolean -> if (value) 1 else 0
            else -> 0
        }
    }
}
