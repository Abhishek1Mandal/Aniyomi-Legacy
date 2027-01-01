package org.aniyomilegacy.app

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.NetworkHelper
import eu.kanade.tachiyomi.network.awaitSuccess
import eu.kanade.tachiyomi.source.ConfigurableSource
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.SourceFactory
import eu.kanade.tachiyomi.source.model.Filter
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import android.util.Log
import okhttp3.Response
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.InjektScope
import java.util.Collections
import java.util.Enumeration
import java.net.URL

/**
 * Executes installed Mihon/Tachiyomi extension APKs.
 *
 * Ported from mihonapp/mihon's extension pipeline (v0.21.3, extension-lib
 * 1.4/1.6 ABI):
 *  - packages are discovered through the `tachiyomi.extension` uses-feature
 *    and `tachiyomi.extension.*`/`tachiyomix.*` manifest meta-data,
 *  - the APK is loaded with a delegate-last class loader so extension classes
 *    win over bundled copies while `eu.kanade.tachiyomi.*`, okhttp, jsoup,
 *    kotlinx and kotlin classes resolve to the host's ABI implementation,
 *  - `tachiyomi.extension.class` entries are instantiated as [Source] or
 *    [SourceFactory],
 *  - `NetworkHelper`, `JavaScriptEngine`, `Json` and `Context` are exposed to
 *    extension code through Injekt, exactly like Mihon's registrar.
 */
object ExtensionRuntime {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val loadMutex = Mutex()

    @Volatile
    private var initialized = false

    private lateinit var appContext: Context
    private lateinit var registrar: ExtensionInjektRegistrar

    /** packageName -> loaded extension (absent = not loaded yet). */
    private val extensions = HashMap<String, LoadedExtension>()

    /** Packages that failed to load; retried on each call (not cached). */
    private val failedPackages = HashSet<String>()

    /** source.id -> owning source */
    private val sources = HashMap<Long, Source>()

    /** source.id -> owning package, used to drop stale ids on reload. */
    private val sourcePackages = HashMap<Long, String>()

    private var mangaCounter = 0L
    private var chapterCounter = 0L
    private var pageCounter = 0L
    private var filterCounter = 0L

    private val mangaCache = LinkedHashMap<String, SManga>()
    private val chapterCache = LinkedHashMap<String, SChapter>()
    private val pageCache = LinkedHashMap<String, Page>()
    private val filterCache = LinkedHashMap<String, FilterList>()

    private const val MAX_CACHE_ENTRIES = 512
    private const val TAG = "ExtRuntime"

    private const val EXTENSION_FEATURE = "tachiyomi.extension"
    private const val META_SOURCE_CLASS = "tachiyomi.extension.class"
    private const val META_LIB_VERSION = "tachiyomix.extensionLib"
    private const val META_NSFW = "tachiyomi.extension.nsfw"
    private const val META_TACHIYOMIX_NSFW = "tachiyomix.contentWarning"

    /** Extension-lib versions this ABI can execute (same set Mihon accepts). */
    private val SUPPORTED_LIB_VERSIONS = listOf(1.4f, 1.6f)

    fun init(context: Context) {
        if (initialized) return
        synchronized(this) {
            if (initialized) return
            appContext = context.applicationContext
            registrar = ExtensionInjektRegistrar(appContext as android.app.Application)
            Injekt = InjektScope(registrar)
            initialized = true
        }
    }

    val networkHelper: NetworkHelper get() = registrar.networkHelper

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
            val hasFeature = info.reqFeatures?.any { it.name == EXTENSION_FEATURE } == true
            val meta = info.applicationInfo?.metaData
            val hasMarker = meta?.keySet()?.any {
                it.startsWith("tachiyomi.extension") || it.startsWith("tachiyomix.")
            } == true
            hasFeature || hasMarker
        }
        Log.i(
            TAG,
            "extensionPackages: ${packages.size} installed, ${matched.size} matched",
        )
        return matched
    }

    /**
     * Loads (or returns the cached) extension for [packageName]. Returns null
     * when the package is missing, malformed or fails during class loading.
     */
    suspend fun loadExtension(packageName: String): LoadedExtension? {
        // Reload when the installed package was updated since last load.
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
            // Another coroutine may have raced us; keep whichever succeeded.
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
        }
    }

    private fun loadExtensionInner(packageName: String): LoadedExtension? {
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
            Log.w(TAG, "Extension package not found: $packageName")
            return null
        }

        val appInfo = info.applicationInfo ?: return null
        val meta = appInfo.metaData ?: return null

        // Same resolution order as Mihon's ExtensionLoader: the float
        // `tachiyomix.extensionLib` meta-data, then the versionName prefix.
        // Comparison happens in Float space — Bundle stores the meta-data as
        // Float and 1.6f.toDouble() != 1.6.
        val libVersionFloat = meta.get(META_LIB_VERSION)
            .let { value ->
                when (value) {
                    is Float -> value
                    is Double -> value.toFloat()
                    is Int -> value.toFloat()
                    is String -> value.toFloatOrNull() ?: 0f
                    else -> 0f
                }
            }
            .takeUnless { it == 0f }
            ?: info.versionName?.substringBeforeLast('.')?.toFloatOrNull()
        if (libVersionFloat == null || libVersionFloat !in SUPPORTED_LIB_VERSIONS) {
            Log.w(TAG, "Extension $packageName uses unsupported lib version $libVersionFloat " +
                    "(supported: ${SUPPORTED_LIB_VERSIONS.joinToString()})")
            return null
        }
        val libVersion = libVersionFloat.toDouble()

        val classNamesRaw = meta.getString(META_SOURCE_CLASS)
        if (classNamesRaw.isNullOrBlank()) {
            Log.w(TAG, "Extension $packageName has no $META_SOURCE_CLASS meta-data")
            return null
        }

        val classLoader = try {
            createDelegateLastClassLoader(appInfo.sourceDir, appContext.classLoader)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to create class loader for $packageName: ${e.stackTraceToString()}")
            return null
        }

        val out = mutableListOf<Source>()
        for (entry in classNamesRaw.split(';')) {
            val className = entry.trim().let {
                if (it.startsWith(".")) "$packageName$it" else it
            }
            try {
                val instance = Class.forName(className, false, classLoader)
                    .getDeclaredConstructor()
                    .newInstance()
                when (instance) {
                    is Source -> out.add(instance)
                    is SourceFactory -> out.addAll(instance.createSources())
                    else -> Log.e(TAG, "Extension class $className is neither Source nor SourceFactory")
                }
            } catch (e: Throwable) {
                Log.e(TAG, "Failed to instantiate extension class $className: ${e.stackTraceToString()}")
                return null
            }
        }
        if (out.isEmpty()) {
            Log.w(TAG, "Extension $packageName produced no sources")
            return null
        }

        Log.i(TAG, "Loaded extension $packageName (${out.size} source(s), lib $libVersion)")
        return LoadedExtension(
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
                meta.getIntCompat(META_TACHIYOMIX_NSFW) != 0,
            sources = out,
        )
    }

    /** All loadable sources across installed extension packages. */
    suspend fun allSources(): List<LoadedSource> {
        val out = mutableListOf<LoadedSource>()
        for (info in extensionPackages()) {
            val pkg = info.packageName
            val loaded = loadExtension(pkg) ?: continue
            for (source in loaded.sources) {
                out.add(LoadedSource(loaded, source))
            }
        }
        return out
    }

    // ------------------------------------------------------------------
    // Source lookup helpers
    // ------------------------------------------------------------------

    private fun sourceById(sourceId: Long): Source {
        return sources[sourceId]
            ?: throw IllegalArgumentException("Unknown source id $sourceId")
    }

    private fun filterList(filterKey: String?): FilterList {
        if (filterKey.isNullOrBlank()) return FilterList()
        return filterCache[filterKey] ?: throw IllegalArgumentException("Unknown filter key $filterKey")
    }

    private fun applySelections(list: FilterList, selections: List<Map<String, Any?>>?) {
        if (selections.isNullOrEmpty()) return
        for (sel in selections) {
            val ref = (sel["ref"] as? Number)?.toInt() ?: continue
            if (ref < 0 || ref >= list.size) continue
            val filter = list[ref]
            val value = sel["value"] ?: continue
            try {
                when (filter) {
                    is Filter.Sort -> {
                        val map = value as? Map<*, *> ?: continue
                        val index = (map["index"] as? Number)?.toInt() ?: continue
                        val ascending = map["ascending"] as? Boolean ?: true
                        (filter as Filter<Any?>).state = Filter.Sort.Selection(index, ascending)
                    }
                    is Filter.Select<*> -> {
                        val index = (value as? Number)?.toInt() ?: continue
                        (filter as Filter<Any?>).state = index
                    }
                    is Filter.Text -> {
                        (filter as Filter<Any?>).state = value.toString()
                    }
                    is Filter.CheckBox -> {
                        (filter as Filter<Any?>).state = value as? Boolean ?: continue
                    }
                    is Filter.TriState -> {
                        val state = (value as? Number)?.toInt() ?: continue
                        (filter as Filter<Any?>).state = state
                    }
                    else -> Unit // Header/Separator/Group are not editable
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed to apply filter selection ref=$ref: ${e.stackTraceToString()}")
            }
        }
    }

    // ------------------------------------------------------------------
    // Public operations (called from the MethodChannel)
    // ------------------------------------------------------------------

    suspend fun popularManga(sourceId: Long, page: Int): Map<String, Any?> {
        val source = sourceById(sourceId)
        val result = source.getPopularManga(page)
        return mangasPageToMap(result)
    }

    suspend fun latestManga(sourceId: Long, page: Int): Map<String, Any?> {
        val source = sourceById(sourceId)
        return mangasPageToMap(source.getLatestUpdates(page))
    }

    suspend fun searchManga(
        sourceId: Long,
        page: Int,
        query: String,
        filterKey: String?,
        selections: List<Map<String, Any?>>?,
    ): Map<String, Any?> {
        val source = sourceById(sourceId)
        val filters = filterList(filterKey)
        applySelections(filters, selections)
        return mangasPageToMap(source.getSearchManga(page, query, filters))
    }

    suspend fun mangaDetails(sourceId: Long, mangaKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val manga = mangaCache[mangaKey] ?: throw IllegalArgumentException("Unknown manga $mangaKey")
        val update = source.getMangaUpdate(
            manga = manga,
            chapters = emptyList(),
            fetchDetails = true,
            fetchChapters = true,
        )
        val detail = update.manga
        detail.initialized = true
        val out = smangaToMap(detail).toMutableMap()
        out["chapters"] = update.chapters.map { schapterToMapWithKey(it) }
        return out
    }

    suspend fun pageList(sourceId: Long, chapterKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val chapter = chapterCache[chapterKey]
            ?: throw IllegalArgumentException("Unknown chapter $chapterKey")
        val pages = source.getPageList(chapter)
        return mapOf(
            "pages" to pages.map { pageToMapWithKey(it) },
            "sourceId" to sourceId,
        )
    }

    suspend fun imageUrl(sourceId: Long, pageKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val page = pageCache[pageKey] ?: throw IllegalArgumentException("Unknown page $pageKey")
        val url = resolveImageUrl(source, page)
        return mapOf("url" to url)
    }

    /** Resolves (and caches on the Page) the image URL for [page]. */
    private suspend fun resolveImageUrl(source: Source, page: Page): String {
        page.imageUrl?.let { return it }
        val url = (source as? HttpSource)?.getImageUrl(page)
            ?: throw IllegalStateException("Source did not provide an image URL")
        page.imageUrl = url
        return url
    }

    /**
     * Downloads a page image through the extension's own OkHttp stack
     * (source-specific headers/cookies/Cloudflare handling included).
     */
    suspend fun pageImage(sourceId: Long, pageKey: String): Map<String, Any?> {
        val source = sourceById(sourceId)
        val page = pageCache[pageKey] ?: throw IllegalArgumentException("Unknown page $pageKey")
        val response = if (source is HttpSource) {
            resolveImageUrl(source, page)
            source.getImage(page)
        } else {
            val url = resolveImageUrl(source, page)
            registrar.networkHelper.client.newCall(GET(url)).awaitSuccess()
        }
        try {
            if (!response.isSuccessful) {
                throw IllegalStateException("HTTP ${response.code} while fetching page image")
            }
            val body = response.body
            val bytes = body.bytes()
            return mapOf(
                "bytes" to bytes,
                "contentType" to (body.contentType()?.toString() ?: "image/jpeg"),
            )
        } finally {
            response.close()
        }
    }

    suspend fun filters(sourceId: Long): Map<String, Any?> {
        val source = sourceById(sourceId)
        val list = source.getFilterList()
        val key = "f${++filterCounter}"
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
            "isConfigurable" to (source is ConfigurableSource),
        )
    }

    // ------------------------------------------------------------------
    // Serialization
    // ------------------------------------------------------------------

    private fun mangasPageToMap(page: MangasPage): Map<String, Any?> {
        return mapOf(
            "mangas" to page.mangas.map { smangaToMapWithKey(it) },
            "hasNextPage" to page.hasNextPage,
        )
    }

    private fun smangaToMapWithKey(manga: SManga): Map<String, Any?> {
        val key = "m${++mangaCounter}"
        cachePut(mangaCache, key, manga)
        return smangaToMap(manga) + ("key" to key)
    }

    private fun smangaToMap(manga: SManga): Map<String, Any?> {
        return mapOf(
            "url" to manga.url,
            "title" to manga.title,
            "thumbnailUrl" to manga.thumbnail_url,
            "artist" to manga.artist,
            "author" to manga.author,
            "status" to manga.status,
            "description" to manga.description,
            "genre" to manga.genre,
            "initialized" to manga.initialized,
        )
    }

    private fun schapterToMapWithKey(chapter: SChapter): Map<String, Any?> {
        val key = "c${++chapterCounter}"
        cachePut(chapterCache, key, chapter)
        return schapterToMap(chapter) + ("key" to key)
    }

    private fun schapterToMap(chapter: SChapter): Map<String, Any?> {
        return mapOf(
            "url" to chapter.url,
            "name" to chapter.name,
            "chapterNumber" to chapter.chapter_number,
            "scanlator" to chapter.scanlator,
            "dateUpload" to chapter.date_upload,
        )
    }

    private fun pageToMapWithKey(page: Page): Map<String, Any?> {
        val key = "p${++pageCounter}"
        cachePut(pageCache, key, page)
        return pageToMap(page) + ("key" to key)
    }

    private fun pageToMap(page: Page): Map<String, Any?> {
        return mapOf(
            "index" to page.index,
            "url" to page.url,
            "imageUrl" to page.imageUrl,
        )
    }

    private fun serializeFilterList(list: FilterList): List<Map<String, Any?>> {
        return list.mapIndexed { index, filter -> serializeFilter(filter, index) }
    }

    private fun serializeFilter(filter: Filter<*>, ref: Int): Map<String, Any?> {
        val base = mutableMapOf<String, Any?>(
            "ref" to ref,
            "name" to filter.name,
        )
        when (filter) {
            is Filter.Header -> base["type"] = "header"
            is Filter.Separator -> base["type"] = "separator"
            is Filter.Text -> {
                base["type"] = "text"
                base["state"] = filter.state
            }
            is Filter.CheckBox -> {
                base["type"] = "checkbox"
                base["state"] = filter.state
            }
            is Filter.TriState -> {
                base["type"] = "tristate"
                base["state"] = filter.state
            }
            is Filter.Select<*> -> {
                base["type"] = "select"
                base["values"] = filter.values.map { it.toString() }
                base["state"] = filter.state
            }
            is Filter.Sort -> {
                base["type"] = "sort"
                base["values"] = filter.values.map { it.toString() }
                val state = filter.state
                base["state"] = state?.let {
                    mapOf("index" to it.index, "ascending" to it.ascending)
                }
            }
            is Filter.Group<*> -> {
                base["type"] = "group"
                base["children"] = filter.state.map { item ->
                    when (item) {
                        is Filter<*> -> serializeFilter(item, -1)
                        else -> mapOf("type" to "value", "name" to item.toString())
                    }
                }
            }
            else -> base["type"] = "unknown"
        }
        return base
    }

    // ------------------------------------------------------------------
    // Class loader (ported from mihon.data.dalvik.DelegateLastClassLoaderCompat)
    // ------------------------------------------------------------------

    internal fun createDelegateLastClassLoader(dexPath: String, parent: ClassLoader): ClassLoader {
        // Android 17 (CinnamonBun) ships dalvik.system.DelegateLastClassLoader;
        // use it when present so ART can map app images for our loader chain.
        return try {
            val clazz = Class.forName("dalvik.system.DelegateLastClassLoader")
            clazz.getDeclaredConstructor(
                String::class.java,
                String::class.java,
                ClassLoader::class.java,
            ).newInstance(dexPath, null, parent) as ClassLoader
        } catch (_: Throwable) {
            DelegateLastPathClassLoader(dexPath, null, parent)
        }
    }

    /**
     * A [dalvik.system.PathClassLoader] that resolves classes like
     * `DelegateLastClassLoader`: boot class loader first, then its own dex
     * path, then the parent. Falls back for devices without the platform
     * class (everything below Android 17).
     */
    internal class DelegateLastPathClassLoader(
        dexPath: String,
        librarySearchPath: String?,
        parent: ClassLoader,
    ) : dalvik.system.PathClassLoader(dexPath, librarySearchPath, parent) {

        private val bootClassLoader: ClassLoader? = Any::class.java.classLoader

        override fun loadClass(name: String?, resolve: Boolean): Class<*> {
            findLoadedClass(name)?.let { return it }

            if (bootClassLoader != null) {
                try {
                    return bootClassLoader.loadClass(name)
                } catch (_: ClassNotFoundException) {}
            }

            val fromSuper = try {
                return findClass(name)
            } catch (e: ClassNotFoundException) {
                e
            }

            return try {
                parent.loadClass(name)
            } catch (_: ClassNotFoundException) {
                throw fromSuper
            }
        }

        override fun getResource(name: String?): URL? {
            return bootClassLoader?.getResource(name)
                ?: findResource(name)
                ?: parent?.getResource(name)
        }

        override fun getResources(name: String?): Enumeration<URL> {
            val resources = buildList {
                bootClassLoader?.getResources(name)?.let { addAll(it.toList()) }
                findResources(name)?.let { addAll(it.toList()) }
                parent?.getResources(name)?.let { addAll(it.toList()) }
            }
            return Collections.enumeration(resources)
        }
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
        mangaCache.clear()
        chapterCache.clear()
        pageCache.clear()
        filterCache.clear()
        extensions.clear()
        failedPackages.clear()
        sources.clear()
        sourcePackages.clear()
    }

    data class LoadedExtension(
        val packageName: String,
        val versionName: String,
        val versionCode: Long,
        val libVersion: Double,
        val nsfw: Boolean,
        val sources: List<Source>,
    )

    data class LoadedSource(
        val extension: LoadedExtension,
        val source: Source,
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
