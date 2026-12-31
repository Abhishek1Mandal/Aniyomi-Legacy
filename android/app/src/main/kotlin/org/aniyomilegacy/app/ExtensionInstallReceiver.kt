package org.aniyomilegacy.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build

/**
 * Receives PackageInstaller session commit / uninstall results and forwards
 * them to Flutter through [ExtensionHost]'s event channel.
 *
 * Registered in the manifest with `android:exported="false"`; only the
 * system PackageInstaller can deliver the pending intents we commit.
 */
class ExtensionInstallReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != ACTION_INSTALL && action != ACTION_UNINSTALL) return

        val packageName = intent.getStringExtra(EXTRA_PACKAGE_NAME)
        val status = intent.getIntExtra(
            PackageInstaller.EXTRA_STATUS,
            PackageInstaller.STATUS_FAILURE,
        )
        val statusMessage = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
        val sessionId = intent.getIntExtra(EXTRA_SESSION_ID, -1)

        val (result, detail) = when {
            status == PackageInstaller.STATUS_SUCCESS ->
                "success" to "Package operation completed"
            status == PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                // The system UI needs to be shown for confirmation.
                val confirm = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                }
                if (confirm != null) {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(confirm)
                }
                "pending_user_action" to "Waiting for user confirmation"
            }
            status == PackageInstaller.STATUS_FAILURE_ABORTED ->
                "aborted" to (statusMessage ?: "Installation was aborted")
            status == PackageInstaller.STATUS_FAILURE_INVALID ->
                "invalid" to (statusMessage ?: "Invalid package")
            status == PackageInstaller.STATUS_FAILURE_CONFLICT ->
                "conflict" to (statusMessage ?: "Package conflict")
            status == PackageInstaller.STATUS_FAILURE_STORAGE ->
                "storage" to (statusMessage ?: "Insufficient storage")
            status == PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
                "incompatible" to (statusMessage ?: "Incompatible package")
            else -> "failure" to (statusMessage ?: "Package operation failed")
        }

        val host = ExtensionHostRegistry.host
        host?.onInstallResult(
            mapOf(
                "type" to if (action == ACTION_INSTALL) "install" else "uninstall",
                "packageName" to packageName,
                "sessionId" to sessionId.takeIf { it >= 0 },
                "status" to result,
                "message" to detail,
                "rawStatus" to status,
            )
        )
    }

    companion object {
        const val ACTION_INSTALL = "org.aniyomilegacy.app.action.EXTENSION_INSTALL"
        const val ACTION_UNINSTALL = "org.aniyomilegacy.app.action.EXTENSION_UNINSTALL"
        const val EXTRA_SESSION_ID = "sessionId"
        const val EXTRA_PACKAGE_NAME = "packageName"
    }
}

/**
 * Tiny registry so the manifest-declared receiver can reach the active
 * [ExtensionHost] instance without a service binding.
 */
object ExtensionHostRegistry {
    @Volatile
    var host: ExtensionHost? = null
}
