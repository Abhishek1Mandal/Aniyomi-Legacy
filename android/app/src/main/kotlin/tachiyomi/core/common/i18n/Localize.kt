package tachiyomi.core.common.i18n

import android.content.Context

/**
 * Minimal stand-in for Mihon's localized string lookup. The extension runtime
 * only needs a handful of user-facing messages (WebView/Cloudflare notices);
 * they are provided as plain English strings by [tachiyomi.i18n.MR].
 */
fun Context.stringResource(resource: String): String = resource
