package org.aniyomilegacy.app

import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest


/**
 * Extension manifests commonly encode the NSFW flag as an integer (0/1),
 * while some packages use a Boolean. Bundle.getBoolean() throws when the
 * stored value is an Integer, so read both representations safely.
 */
private fun Bundle.getBooleanCompat(key: String, default: Boolean = false): Boolean {
    return when (val value = get(key)) {
        is Boolean -> value
        is Int -> value != 0
        is Long -> value != 0L
        else -> default
    }
}

/**
 * Android host for the Mihon-compatible extension pipeline.
 *
 * Responsibilities:
 *  - enumerate installed extension packages (manifest meta-data based
 *    detection, same markers Mihon/Tachiyomi extensions declare),
 *  - read package metadata, icons and signing fingerprints,
 *  - verify downloaded APK signatures before install,
 *  - install/uninstall APKs through the system PackageInstaller session API,
 *  - stream install/uninstall results back to Dart over an EventChannel.
 *
 * The Mihon-compatible Kotlin extension runtime ([ExtensionRuntime]) loads
 * installed extension APKs through delegate-last class loaders and executes
 * their `HttpSource` implementations.
 */
class ExtensionHost(private val activity: FlutterActivity) {

    init {
        ExtensionRuntime.init(activity.application)
        AnimeRuntime.init(activity.application)
    }

    fun configure(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).setMethodCallHandler { call, result -> handle(call, result) }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENTS_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
    }

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    private fun emit(event: Map<String, Any?>) {
        activity.runOnUiThread { eventSink?.success(event) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "runtimeStatus" -> result.success(runtimeStatus())
                "installedExtensions" -> result.success(installedExtensions())
                "canInstallPackages" -> result.success(canInstallPackages())
                "openInstallPermissionSettings" -> {
                    openInstallPermissionSettings()
                    result.success(null)
                }
                "verifyApk" -> result.success(verifyApk(call.argument<String>("path")))
                "installExtensionApk" -> installApkFilePicker(call, result)
                "installApk" -> installApk(call, result)
                "uninstallExtension" -> uninstallExtension(call, result)
                "sources" -> respondRuntime(result) { ExtensionRuntime.allSources().map { it.toBridgeMap() } }
                "loadSources" -> loadSources(call, result)
                "popularManga" -> mangaList(call, result) { id, page -> ExtensionRuntime.popularManga(id, page) }
                "latestManga" -> mangaList(call, result) { id, page -> ExtensionRuntime.latestManga(id, page) }
                "searchManga" -> searchManga(call, result)
                "sourceFilters" -> sourceOp(call, result) { id -> ExtensionRuntime.filters(id) }
                "mangaDetails" -> mangaDetails(call, result)
                "pageList" -> pageList(call, result)
                "pageImageUrl" -> pageImageUrl(call, result)
                "pageImage" -> pageImage(call, result)
                "clearRuntimeCaches" -> {
                    ExtensionRuntime.clearCaches()
                    result.success(mapOf("cleared" to true))
                }
                "animeSources" -> respondRuntime(result) {
                    AnimeRuntime.allSources().map { it.toBridgeMap() }
                }
                "loadAnimeSources" -> loadAnimeSources(call, result)
                "popularAnime" -> animeList(call, result) { id, page -> AnimeRuntime.popularAnime(id, page) }
                "latestAnime" -> animeList(call, result) { id, page -> AnimeRuntime.latestAnime(id, page) }
                "searchAnime" -> searchAnime(call, result)
                "animeSourceFilters" -> sourceOp(call, result) { id -> AnimeRuntime.filters(id) }
                "animeDetails" -> animeDetails(call, result)
                "animeEpisodeList" -> animeEpisodeList(call, result)
                "animeHosterList" -> animeHosterList(call, result)
                "animeVideoList" -> animeVideoList(call, result)
                "animeEpisodeVideos" -> animeEpisodeVideos(call, result)
                "animeThumbnail" -> animeThumbnail(call, result)
                "clearAnimeRuntimeCaches" -> {
                    AnimeRuntime.clearCaches()
                    result.success(mapOf("cleared" to true))
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("EXTENSION_HOST", error.message, null)
        }
    }

    // ------------------------------------------------------------------
    // Status / discovery
    // ------------------------------------------------------------------

    private fun runtimeStatus(): String {
        val installed = try {
            installedExtensions().size
        } catch (_: Exception) {
            -1
        }
        return "Mihon-compatible Kotlin extension runtime active " +
            "(manga extension-lib 1.4/1.6, anime extensions-lib 14/16/17, " +
            "delegate-last class loading, Injekt DI). " +
            "Detected $installed extension package(s) on device."
    }

    // ------------------------------------------------------------------
    // Runtime calls
    // ------------------------------------------------------------------

    private fun respondRuntime(
        result: MethodChannel.Result,
        block: suspend () -> Any?,
    ) {
        Thread {
            try {
                val value = kotlinx.coroutines.runBlocking { block() }
                activity.runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("EXTENSION_RUNTIME", error.message, null)
                }
            }
        }.start()
    }

    private fun sourceIdOf(call: MethodCall): Long? =
        call.argument<Number>("sourceId")?.toLong()

    private fun loadSources(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("packageName")
        if (packageName.isNullOrBlank()) {
            result.error("INVALID_ARGS", "packageName is required", null)
            return
        }
        respondRuntime(result) {
            val loaded = ExtensionRuntime.loadExtension(packageName)
                ?: throw IllegalStateException("Extension $packageName failed to load")
            mapOf("sources" to loaded.sources.map { it.toBridgeMap(loaded) })
        }
    }

    private fun mangaList(
        call: MethodCall,
        result: MethodChannel.Result,
        block: suspend (Long, Int) -> Map<String, Any?>,
    ) {
        val sourceId = sourceIdOf(call)
        if (sourceId == null) {
            result.error("INVALID_ARGS", "sourceId is required", null)
            return
        }
        val page = (call.argument<Number>("page") ?: 1).toInt().coerceAtLeast(1)
        respondRuntime(result) { block(sourceId, page) }
    }

    private fun searchManga(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        if (sourceId == null) {
            result.error("INVALID_ARGS", "sourceId is required", null)
            return
        }
        val page = (call.argument<Number>("page") ?: 1).toInt().coerceAtLeast(1)
        val query = call.argument<String>("query") ?: ""
        val filterKey = call.argument<String>("filterKey")
        @Suppress("UNCHECKED_CAST")
        val selections = call.argument<List<Map<String, Any?>>>("selections")
        respondRuntime(result) {
            ExtensionRuntime.searchManga(sourceId, page, query, filterKey, selections)
        }
    }

    private fun sourceOp(
        call: MethodCall,
        result: MethodChannel.Result,
        block: suspend (Long) -> Map<String, Any?>,
    ) {
        val sourceId = sourceIdOf(call)
        if (sourceId == null) {
            result.error("INVALID_ARGS", "sourceId is required", null)
            return
        }
        respondRuntime(result) { block(sourceId) }
    }

    private fun mangaDetails(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        val mangaKey = call.argument<String>("mangaKey")
        if (sourceId == null || mangaKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and mangaKey are required", null)
            return
        }
        respondRuntime(result) { ExtensionRuntime.mangaDetails(sourceId, mangaKey) }
    }

    private fun pageList(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        val chapterKey = call.argument<String>("chapterKey")
        if (sourceId == null || chapterKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and chapterKey are required", null)
            return
        }
        respondRuntime(result) { ExtensionRuntime.pageList(sourceId, chapterKey) }
    }

    private fun pageImageUrl(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        val pageKey = call.argument<String>("pageKey")
        if (sourceId == null || pageKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and pageKey are required", null)
            return
        }
        respondRuntime(result) { ExtensionRuntime.imageUrl(sourceId, pageKey) }
    }

    private fun pageImage(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        val pageKey = call.argument<String>("pageKey")
        if (sourceId == null || pageKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and pageKey are required", null)
            return
        }
        respondRuntime(result) { ExtensionRuntime.pageImage(sourceId, pageKey) }
    }

    // ------------------------------------------------------------------
    // Anime runtime calls
    // ------------------------------------------------------------------

    private fun loadAnimeSources(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("packageName")
        if (packageName.isNullOrBlank()) {
            result.error("INVALID_ARGS", "packageName is required", null)
            return
        }
        respondRuntime(result) {
            val loaded = AnimeRuntime.loadExtension(packageName)
                ?: throw IllegalStateException("Anime extension $packageName failed to load")
            mapOf("sources" to loaded.sources.map { it.toBridgeMap(loaded) })
        }
    }

    private fun animeList(
        call: MethodCall,
        result: MethodChannel.Result,
        block: suspend (Long, Int) -> Map<String, Any?>,
    ) {
        val sourceId = sourceIdOf(call)
        if (sourceId == null) {
            result.error("INVALID_ARGS", "sourceId is required", null)
            return
        }
        val page = (call.argument<Number>("page") ?: 1).toInt().coerceAtLeast(1)
        respondRuntime(result) { block(sourceId, page) }
    }

    private fun searchAnime(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        if (sourceId == null) {
            result.error("INVALID_ARGS", "sourceId is required", null)
            return
        }
        val page = (call.argument<Number>("page") ?: 1).toInt().coerceAtLeast(1)
        val query = call.argument<String>("query") ?: ""
        val filterKey = call.argument<String>("filterKey")
        @Suppress("UNCHECKED_CAST")
        val selections = call.argument<List<Map<String, Any?>>>("selections")
        respondRuntime(result) {
            AnimeRuntime.searchAnime(sourceId, page, query, filterKey, selections)
        }
    }

    private fun animeDetails(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        val animeKey = call.argument<String>("animeKey")
        if (sourceId == null || animeKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and animeKey are required", null)
            return
        }
        respondRuntime(result) { AnimeRuntime.animeDetails(sourceId, animeKey) }
    }

    private fun animeEpisodeList(call: MethodCall, result: MethodChannel.Result) {
        val sourceId = sourceIdOf(call)
        val animeKey = call.argument<String>("animeKey")
        if (sourceId == null || animeKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and animeKey are required", null)
            return
        }
        respondRuntime(result) { AnimeRuntime.episodeList(sourceId, animeKey) }
    }

    private fun animeHosterList(call: MethodCall, result: MethodChannel.Result) {
        val episodeKey = call.argument<String>("episodeKey")
        val sourceId = sourceIdOf(call)
        if (sourceId == null || episodeKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and episodeKey are required", null)
            return
        }
        respondRuntime(result) { AnimeRuntime.hosterList(sourceId, episodeKey) }
    }

    private fun animeVideoList(call: MethodCall, result: MethodChannel.Result) {
        val hosterKey = call.argument<String>("hosterKey")
        val sourceId = sourceIdOf(call)
        if (sourceId == null || hosterKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and hosterKey are required", null)
            return
        }
        respondRuntime(result) { AnimeRuntime.videoList(sourceId, hosterKey) }
    }

    private fun animeEpisodeVideos(call: MethodCall, result: MethodChannel.Result) {
        val episodeKey = call.argument<String>("episodeKey")
        val sourceId = sourceIdOf(call)
        if (sourceId == null || episodeKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and episodeKey are required", null)
            return
        }
        respondRuntime(result) { AnimeRuntime.episodeVideos(sourceId, episodeKey) }
    }

    private fun animeThumbnail(call: MethodCall, result: MethodChannel.Result) {
        val animeKey = call.argument<String>("animeKey")
        val sourceId = sourceIdOf(call)
        if (sourceId == null || animeKey.isNullOrBlank()) {
            result.error("INVALID_ARGS", "sourceId and animeKey are required", null)
            return
        }
        respondRuntime(result) { AnimeRuntime.animeThumbnail(sourceId, animeKey) }
    }

    // ------------------------------------------------------------------
    // Source serialization
    // ------------------------------------------------------------------

    private fun eu.kanade.tachiyomi.source.Source.toBridgeMap(
        extension: ExtensionRuntime.LoadedExtension? = null,
    ): Map<String, Any?> {
        return mapOf(
            "id" to id,
            "name" to name,
            "lang" to lang,
            "language" to lang,
            "supportsLatest" to supportsLatest,
            "isConfigurable" to (this is eu.kanade.tachiyomi.source.ConfigurableSource),
            "packageName" to extension?.packageName,
            "versionName" to extension?.versionName,
            "versionCode" to extension?.versionCode,
            "libVersion" to extension?.libVersion,
            "nsfw" to (extension?.nsfw ?: false),
        )
    }

    private fun ExtensionRuntime.LoadedSource.toBridgeMap(): Map<String, Any?> =
        source.toBridgeMap(extension)

    // ------------------------------------------------------------------
    // Anime source serialization
    // ------------------------------------------------------------------

    private fun eu.kanade.tachiyomi.animesource.AnimeSource.toBridgeMap(
        extension: AnimeRuntime.LoadedAnimeExtension? = null,
    ): Map<String, Any?> {
        return mapOf(
            "id" to id,
            "name" to name,
            "lang" to lang,
            "language" to lang,
            "supportsLatest" to supportsLatest,
            "isConfigurable" to (this is eu.kanade.tachiyomi.animesource.ConfigurableAnimeSource),
            "packageName" to extension?.packageName,
            "versionName" to extension?.versionName,
            "versionCode" to extension?.versionCode,
            "libVersion" to extension?.libVersion,
            "nsfw" to (extension?.nsfw ?: false),
            "torrent" to (extension?.torrent ?: false),
        )
    }

    private fun AnimeRuntime.LoadedAnimeSource.toBridgeMap(): Map<String, Any?> =
        source.toBridgeMap(extension)

    fun installedExtensions(): List<Map<String, Any?>> {
        val pm = activity.packageManager
        // GET_META_DATA is required for applicationInfo.metaData to be filled.
        @Suppress("DEPRECATION")
        val packages = if (Build.VERSION.SDK_INT >= 33) {
            pm.getInstalledPackages(
                PackageManager.PackageInfoFlags.of(
                    PackageManager.GET_META_DATA.toLong(),
                ),
            )
        } else {
            pm.getInstalledPackages(PackageManager.GET_META_DATA)
        }

        val out = mutableListOf<Map<String, Any?>>()
        for (info in packages) {
            val appInfo = info.applicationInfo ?: continue
            val meta = appInfo.metaData ?: continue
            // Manga (tachiyomi/mihon) and anime (aniyomi) extensions use
            // different marker keys: `tachiyomi.extension.*`/`tachiyomix.*`
            // vs `tachiyomi.animeextension.*`/`aniyomix.*`.
            val markerKeys = meta.keySet().filter {
                it.contains("tachiyomi.extension") ||
                    it.contains("tachiyomi.animeextension") ||
                    it.contains("aniyomi.extension") ||
                    it.startsWith("tachiyomix.") ||
                    it.startsWith("aniyomix.")
            }
            // Some extensions only declare a uses-feature; accept those too.
            val hasFeature = info.reqFeatures?.any {
                it.name == "tachiyomi.extension" ||
                    it.name == "tachiyomi.animeextension" ||
                    it.name == "aniyomi.extension"
            } == true
            if (markerKeys.isEmpty() && !hasFeature) continue

            out.add(
                mapOf(
                    "packageName" to info.packageName,
                    "label" to (appInfo.loadLabel(pm)?.toString() ?: info.packageName),
                    "versionName" to (info.versionName ?: ""),
                    "versionCode" to versionCodeOf(info),
                    "minSdk" to if (Build.VERSION.SDK_INT >= 24) {
                        appInfo.minSdkVersion
                    } else {
                        0
                    },
                    "extensionClass" to (meta.getString("tachiyomi.extension.class")
                        ?: meta.getString("tachiyomi.animeextension.class")
                        ?: meta.getString("aniyomi.extension.class")),
                    "extensionLibVersion" to (meta.getString("tachiyomi.extension.lib.version")
                        ?: meta.getString("tachiyomi.extension.core.version")
                        ?: meta.getString("aniyomi.extension.lib.version")
                        ?: meta.get("aniyomix.extensionLib")?.toString()),
                    "nsfw" to (meta.getBooleanCompat("tachiyomi.extension.nsfw")
                        || meta.getBooleanCompat("tachiyomi.animeextension.nsfw")
                        || meta.getBooleanCompat("aniyomi.extension.nsfw")
                        || ((meta.get("aniyomix.contentWarning") as? Number)
                            ?.toInt() ?: 0) >= 2),
                    "torrent" to (meta.getBooleanCompat("tachiyomi.animeextension.torrent")
                        || meta.getBooleanCompat("aniyomix.torrent")),
                    "signingFingerprint" to signingFingerprintOf(info),
                    "apkPath" to appInfo.sourceDir,
                    "iconPng" to iconPng(appInfo),
                )
            )
        }
        return out
    }

    private fun versionCodeOf(info: android.content.pm.PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
    }

    private fun signingFingerprintOf(info: android.content.pm.PackageInfo): String? {
        val signers = signingCertificates(info) ?: return null
        return sha256Hex(signers.first().toByteArray())
    }

    private fun signingCertificates(info: android.content.pm.PackageInfo): Array<android.content.pm.Signature>? {
        return if (Build.VERSION.SDK_INT >= 28) {
            val signingInfo = info.signingInfo ?: return null
            if (signingInfo.hasMultipleSigners()) {
                signingInfo.apkContentsSigners
            } else {
                signingInfo.signingCertificateHistory
            }
        } else {
            @Suppress("DEPRECATION")
            info.signatures
        }
    }

    private fun iconPng(appInfo: android.content.pm.ApplicationInfo): ByteArray? {
        return try {
            val drawable: Drawable = appInfo.loadIcon(activity.packageManager)
            val bitmap = when (drawable) {
                is BitmapDrawable -> drawable.bitmap
                else -> {
                    val size = drawable.intrinsicWidth
                        .takeIf { it > 0 } ?: 96
                    val height = drawable.intrinsicHeight
                        .takeIf { it > 0 } ?: size
                    Bitmap.createBitmap(size, height, Bitmap.Config.ARGB_8888).also { bmp ->
                        val canvas = Canvas(bmp)
                        drawable.setBounds(0, 0, canvas.width, canvas.height)
                        drawable.draw(canvas)
                    }
                }
            }
            java.io.ByteArrayOutputStream().use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                out.toByteArray()
            }
        } catch (_: Exception) {
            null
        }
    }

    // ------------------------------------------------------------------
    // APK verification
    // ------------------------------------------------------------------

    /**
     * Verifies a downloaded APK: parses package metadata via PackageManager's
     * archive reader and returns identity + signing fingerprint so Dart can
     * compare package name/version and trust rules before installing.
     */
    private fun verifyApk(path: String?): Map<String, Any?> {
        if (path.isNullOrBlank()) throw IllegalArgumentException("APK path is missing")
        val apk = File(path)
        if (!apk.exists() || !apk.isFile) {
            throw IllegalArgumentException("APK file does not exist")
        }
        // Cheap ZIP/APK magic check before handing to PackageManager.
        apk.inputStream().use { input ->
            val magic = ByteArray(4)
            if (input.read(magic) != 4 ||
                !(magic[0] == 'P'.code.toByte() && magic[1] == 'K'.code.toByte())
            ) {
                throw IllegalArgumentException("File is not a valid ZIP/APK archive")
            }
        }

        val flags = if (Build.VERSION.SDK_INT >= 28) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val info = activity.packageManager.getPackageArchiveInfo(apk.absolutePath, flags)
            ?: throw IllegalArgumentException("Android could not parse this APK")

        return mapOf(
            "packageName" to info.packageName,
            "versionName" to (info.versionName ?: ""),
            "versionCode" to versionCodeOf(info),
            "minSdk" to if (Build.VERSION.SDK_INT >= 24) {
                info.applicationInfo?.minSdkVersion ?: 0
            } else {
                0
            },
            "signingFingerprint" to signingFingerprintOf(info),
            "valid" to true,
        )
    }

    // ------------------------------------------------------------------
    // Install / uninstall via PackageInstaller sessions
    // ------------------------------------------------------------------

    private fun canInstallPackages(): Boolean {
        return if (Build.VERSION.SDK_INT >= 26) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT < 26) return
        val intent = Intent(
            android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            android.net.Uri.parse("package:${activity.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(intent)
    }

    /**
     * Legacy entry point used by the manual "Install extension APK" picker:
     * stages the file into the cache and hands it to the system package
     * installer via FileProvider (ACTION_VIEW).
     */
    private fun installApkFilePicker(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
            ?: throw IllegalArgumentException("APK path is missing")
        val apk = File(path)
        if (!apk.exists() || !apk.isFile ||
            !apk.extension.equals("apk", ignoreCase = true)
        ) {
            throw IllegalArgumentException("Selected APK file is invalid")
        }
        val staged = File(activity.cacheDir, "extension_install_${apk.name}")
        apk.inputStream().use { input ->
            staged.outputStream().use { output -> input.copyTo(output) }
        }
        val uri = androidx.core.content.FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            staged,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        activity.startActivity(intent)
        result.success(null)
    }

    private fun installApk(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
            ?: throw IllegalArgumentException("APK path is missing")
        val apk = File(path)
        if (!apk.exists() || !apk.isFile) {
            throw IllegalArgumentException("APK file does not exist")
        }
        val expectedPackage = call.argument<String>("packageName")
        val expectedFingerprint = call.argument<String>("signingFingerprint")

        // Pre-verify identity and signature before opening a session.
        val meta = verifyApk(path)
        val packageName = meta["packageName"] as? String
        if (expectedPackage != null && packageName != expectedPackage) {
            throw SecurityException(
                "APK package mismatch: expected $expectedPackage, got $packageName"
            )
        }
        if (expectedFingerprint != null) {
            val actual = meta["signingFingerprint"] as? String
            val normExpected = expectedFingerprint.filter { it.isLetterOrDigit() }.lowercase()
            val normActual = actual?.filter { it.isLetterOrDigit() }?.lowercase()
            if (normActual == null || normActual != normExpected) {
                throw SecurityException(
                    "APK signature does not match the trusted repository signing key"
                )
            }
        }

        if (Build.VERSION.SDK_INT >= 26 && !canInstallPackages()) {
            result.error(
                "INSTALL_PERMISSION_REQUIRED",
                "Unknown-sources install permission is not granted",
                null,
            )
            return
        }

        val installer = activity.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL,
        )
        if (packageName != null) params.setAppPackageName(packageName)

        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)
        try {
            session.openWrite("package", 0, apk.length()).use { out ->
                apk.inputStream().use { input -> input.copyTo(out) }
                session.fsync(out)
            }
        } catch (error: Exception) {
            session.abandon()
            throw error
        }

        val intent = Intent(activity, ExtensionInstallReceiver::class.java).apply {
            action = ExtensionInstallReceiver.ACTION_INSTALL
            putExtra(ExtensionInstallReceiver.EXTRA_SESSION_ID, sessionId)
            putExtra(ExtensionInstallReceiver.EXTRA_PACKAGE_NAME, packageName)
        }
        val flags = PendingIntentFlags()
        val pendingIntent = PendingIntent.getBroadcast(
            activity,
            sessionId,
            intent,
            flags.value(),
        )
        try {
            session.commit(pendingIntent.intentSender)
        } catch (error: Exception) {
            session.abandon()
            throw error
        }
        result.success(
            mapOf(
                "sessionId" to sessionId,
                "packageName" to packageName,
                "status" to "pending_user_confirmation",
            )
        )
    }

    private fun uninstallExtension(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("packageName")
            ?: throw IllegalArgumentException("packageName is missing")
        val installer = activity.packageManager.packageInstaller
        val intent = Intent(activity, ExtensionInstallReceiver::class.java).apply {
            action = ExtensionInstallReceiver.ACTION_UNINSTALL
            putExtra(ExtensionInstallReceiver.EXTRA_PACKAGE_NAME, packageName)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            activity,
            packageName.hashCode(),
            intent,
            PendingIntentFlags().value(),
        )
        try {
            installer.uninstall(packageName, pendingIntent.intentSender)
            result.success(mapOf("packageName" to packageName, "status" to "pending"))
        } catch (error: Exception) {
            // Fall back to the system uninstall dialog.
            val fallback = Intent(Intent.ACTION_DELETE)
                .setData(android.net.Uri.parse("package:$packageName"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(fallback)
            result.success(mapOf("packageName" to packageName, "status" to "intent"))
        }
    }

    /** Called by [ExtensionInstallReceiver] with the PackageInstaller result. */
    fun onInstallResult(event: Map<String, Any?>) {
        emit(event)
    }

    private class PendingIntentFlags {
        fun value(): Int {
            var flags = android.app.PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 31) {
                flags = flags or android.app.PendingIntent.FLAG_MUTABLE
            }
            return flags
        }
    }

    private companion object {
        const val CHANNEL = "org.aniyomilegacy/extensions.v1"
        const val EVENTS_CHANNEL = "org.aniyomilegacy/extensions.events"

        fun sha256Hex(bytes: ByteArray): String {
            val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
            return digest.joinToString("") { "%02x".format(it) }
        }
    }
}
