package com.gosayram.glibusta

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.OpenableColumns
import android.provider.Settings
import android.util.Log
import android.webkit.MimeTypeMap
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterFragmentActivity() {

    private companion object {
        val supportedBookExtensions = setOf(
            "epub", "fb2", "zip", "txt", "rtf", "pdf", "mobi", "azw", "azw3", "prc",
            "djvu", "djv", "docx", "docm", "cbz", "cbr",
        )
    }

    private val CHANNEL = "com.gosayram.glibusta/storage_bridge"
    private val SHARE_CHANNEL = "com.gosayram.glibusta/share"
    private val maxImportFileBytes = 500L * 1024 * 1024
    private var pendingPermResult: MethodChannel.Result? = null

    /** Files other apps have sent, until Dart takes them; true: to be opened, not only added. */
    private val sharedFiles = mutableListOf<Pair<Uri, Boolean>>()
    private var shareChannel: MethodChannel? = null

    private val notifPermLauncher =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            pendingPermResult?.success(granted)
            pendingPermResult = null
        }

    /** The settings screen returns no answer of its own: the permission is read again. */
    private val storageSettingsLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) {
            pendingPermResult?.success(hasStoragePermission())
            pendingPermResult = null
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A recreated activity, or one from the recents, has the old intent again.
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) collectSharedFiles(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        collectSharedFiles(intent)
        shareChannel?.invokeMethod("shared", null)
    }

    private fun collectSharedFiles(intent: Intent) {
        try {
            val extra = Intent.EXTRA_STREAM
            sharedFiles += when (intent.action) {
                Intent.ACTION_VIEW -> listOfNotNull(intent.data)
                Intent.ACTION_SEND ->
                    listOfNotNull(IntentCompat.getParcelableExtra(intent, extra, Uri::class.java))
                Intent.ACTION_SEND_MULTIPLE ->
                    IntentCompat.getParcelableArrayListExtra(intent, extra, Uri::class.java).orEmpty()
                else -> emptyList()
            }.filter { it.scheme == "content" || it.scheme == "file" }
                .map { it to (intent.action == Intent.ACTION_VIEW) }
        } catch (e: RuntimeException) {
            Log.w("Share", "Unreadable intent", e)
        }
    }

    /** Names come from other apps: they are shown, never used as a path. */
    private fun takeSharedFiles(result: MethodChannel.Result) {
        val shared = sharedFiles.toList()
        sharedFiles.clear()
        lifecycleScope.launch(Dispatchers.IO) {
            val files = shared.map { (uri, open) ->
                mapOf("uri" to uri.toString(), "name" to displayName(uri), "open" to open)
            }
            withContext(Dispatchers.Main) { result.success(files) }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result -> handleMethodCall(call, result) }
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") takeSharedFiles(result) else result.notImplemented()
            }
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "copyToCache" -> {
                val fileUri = call.argument<String>("uri")
                if (fileUri == null) {
                    result.error("INVALID_ARG", "URI is required", null)
                    return
                }
                val requestedMaxBytes = call.argument<Number>("maxBytes")?.toLong()
                if (requestedMaxBytes != null && requestedMaxBytes <= 0) {
                    result.error("INVALID_ARG", "maxBytes must be positive", null)
                    return
                }
                copyToCache(
                    Uri.parse(fileUri),
                    requestedMaxBytes?.coerceAtMost(maxImportFileBytes) ?: maxImportFileBytes,
                    result,
                )
            }
            "requestNotificationPermission" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    val perm = android.Manifest.permission.POST_NOTIFICATIONS
                    if (ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else {
                        requestRuntimePermission(perm, result)
                    }
                } else {
                    result.success(true)
                }
            }
            "checkStoragePermission" -> {
                result.success(hasStoragePermission())
            }
            "requestStoragePermission" -> {
                if (hasStoragePermission()) {
                    result.success(true)
                } else {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        if (pendingPermResult != null) {
                            result.error("PERMISSION_REQUEST_IN_PROGRESS", "A permission request is already open", null)
                            return
                        }
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION)
                            intent.data = Uri.parse("package:$packageName")
                            storageSettingsLauncher.launch(intent)
                        } catch (e: Exception) {
                            storageSettingsLauncher.launch(
                                Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION),
                            )
                        }
                        pendingPermResult = result
                    } else {
                        requestRuntimePermission(android.Manifest.permission.READ_EXTERNAL_STORAGE, result)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun copyToCache(fileUri: Uri, maxBytes: Long, result: MethodChannel.Result) {
        lifecycleScope.launch(Dispatchers.IO) {
            var tempFile: java.io.File? = null
            try {
                tempFile = java.io.File.createTempFile("saf_", cacheFileSuffix(fileUri), cacheDir)
                val input = contentResolver.openInputStream(fileUri)
                    ?: throw IllegalStateException("Cannot open file")
                input.use { ins ->
                    tempFile.outputStream().use { out ->
                        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                        var copiedBytes = 0L
                        while (true) {
                            val read = ins.read(buffer)
                            if (read < 0) break
                            copiedBytes += read
                            if (copiedBytes > maxBytes) {
                                throw IllegalArgumentException("File exceeds the $maxBytes byte import limit")
                            }
                            out.write(buffer, 0, read)
                        }
                    }
                }
                withContext(Dispatchers.Main) {
                    result.success(tempFile.absolutePath)
                }
            } catch (e: Exception) {
                tempFile?.delete()
                withContext(Dispatchers.Main) {
                    result.error("READ_ERROR", e.message, null)
                }
            }
        }
    }

    private fun displayName(fileUri: Uri): String? = try {
        contentResolver.query(fileUri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (column >= 0 && cursor.moveToFirst()) cursor.getString(column) else null
            }
    } catch (e: Exception) {
        null
    } ?: fileUri.lastPathSegment?.substringAfterLast('/')

    private fun cacheFileSuffix(fileUri: Uri): String {
        val extension = displayName(fileUri)?.substringAfterLast('.', "")
            ?.takeIf { it.lowercase() in supportedBookExtensions }
            ?: MimeTypeMap.getSingleton().getExtensionFromMimeType(contentResolver.getType(fileUri))
        return ".${extension ?: "tmp"}"
    }

    private fun requestRuntimePermission(permission: String, result: MethodChannel.Result) {
        if (pendingPermResult != null) {
            result.error("PERMISSION_REQUEST_IN_PROGRESS", "A permission request is already open", null)
            return
        }
        pendingPermResult = result
        notifPermLauncher.launch(permission)
    }

    private fun hasStoragePermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(
                this,
                android.Manifest.permission.READ_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED
        }
    }
}
