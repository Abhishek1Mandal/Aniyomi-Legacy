package tachiyomi.i18n

/**
 * Minimal stand-in for the generated moko `MR` resources class. Only the
 * string keys referenced by the ported extension runtime are provided, as
 * plain English text.
 */
@Suppress("unused")
object MR {
    object strings {
        const val information_cloudflare_bypass_failure =
            "Failed to bypass Cloudflare challenge"
        const val information_webview_outdated =
            "The Android System WebView is outdated. Please update it to solve Cloudflare challenges."
        const val information_webview_required =
            "A WebView is required to solve this Cloudflare challenge. Please install or update Android System WebView."
    }
}
