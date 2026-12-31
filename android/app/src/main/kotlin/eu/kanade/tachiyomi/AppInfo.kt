package eu.kanade.tachiyomi

import android.content.Context
import android.content.pm.PackageManager
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get

/**
 * Used by extensions. Mirrors `eu.kanade.tachiyomi.AppInfo` from Mihon.
 */
@Suppress("UNUSED")
object AppInfo {

    private fun context(): Context = Injekt.get()

    /**
     * Version code of the host application. May be useful for sharing as User-Agent information.
     *
     * @since extension-lib 1.3
     */
    fun getVersionCode(): Int {
        return try {
            val info = context().packageManager.getPackageInfo(
                context().packageName,
                0,
            )
            if (android.os.Build.VERSION.SDK_INT >= 28) {
                info.longVersionCode.toInt()
            } else {
                @Suppress("DEPRECATION")
                info.versionCode
            }
        } catch (_: PackageManager.NameNotFoundException) {
            0
        }
    }

    /**
     * Version name of the host application. May be useful for sharing as User-Agent information.
     *
     * @since extension-lib 1.3
     */
    fun getVersionName(): String {
        return try {
            context().packageManager.getPackageInfo(context().packageName, 0).versionName ?: ""
        } catch (_: PackageManager.NameNotFoundException) {
            ""
        }
    }

    /**
     * A list of supported image MIME types by the reader.
     *
     * @since extension-lib 1.5
     */
    fun getSupportedImageMimeTypes(): List<String> = listOf(
        "image/avif",
        "image/gif",
        "image/heif",
        "image/jpeg",
        "image/jxl",
        "image/png",
        "image/webp",
    )
}
