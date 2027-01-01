package eu.kanade.tachiyomi.torrentutils

import eu.kanade.tachiyomi.torrentutils.model.TorrentInfo
import kotlinx.coroutines.runBlocking

/**
 * Torrent resolution requires a torrent engine (TorrServer / libtorrent), which is not
 * bundled in this build. The API surface matches extensions-lib so torrent-based anime
 * extensions link correctly; calls fail with a clear error instead of NoClassDefFoundError.
 */
object TorrentUtils {

    suspend fun getTorrentInfo(
        url: String,
        title: String,
    ): TorrentInfo {
        throw UnsupportedOperationException(
            "Torrent sources are not supported by this build (no torrent engine).",
        )
    }

    @Deprecated(
        message = "Binary-compatibility shim for extensions targeting forks where" +
            " getTorrentInfo was not a suspend function",
        level = DeprecationLevel.HIDDEN,
    )
    @JvmName("getTorrentInfo")
    fun blockingShimForGetTorrentInfo(
        url: String,
        title: String,
    ): TorrentInfo {
        return runBlocking {
            getTorrentInfo(url, title)
        }
    }
}
