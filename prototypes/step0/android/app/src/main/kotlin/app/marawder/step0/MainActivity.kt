package app.marawder.step0

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Folder access through the Storage Access Framework, the only way to a card. */
class MainActivity : FlutterActivity() {
    private val pickRequest = 1
    private var pendingPick: MethodChannel.Result? = null
    private val worker = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A screen turning off would skew the measurements.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "step0/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFolder" -> {
                        pendingPick = result
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), pickRequest)
                    }
                    "list" -> background(result) { list(Uri.parse(call.arguments as String)) }
                    // The descriptor is detached: the Dart side closes it.
                    "openFd" -> background(result) {
                        contentResolver.openFileDescriptor(Uri.parse(call.arguments as String), "r")!!
                            .detachFd()
                    }
                    "read" -> background(result) {
                        contentResolver.openInputStream(Uri.parse(call.arguments as String))!!
                            .use { it.readBytes() }
                    }
                    "cacheDir" -> result.success(cacheDir.absolutePath)
                    "device" -> result.success(
                        "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}, " +
                            "${Runtime.getRuntime().availableProcessors()} cores"
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any) {
        worker.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("io", e.toString(), null) }
            }
        }
    }

    /** All files under the tree, subfolders included (DCIM/100CANON and so on). */
    private fun list(tree: Uri): List<Map<String, Any>> {
        val files = mutableListOf<Map<String, Any>>()
        val folders = ArrayDeque(listOf(DocumentsContract.getTreeDocumentId(tree)))
        val columns = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
            Document.COLUMN_SIZE,
        )
        while (folders.isNotEmpty()) {
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, folders.removeFirst())
            contentResolver.query(children, columns, null, null, null)?.use {
                while (it.moveToNext()) {
                    val id = it.getString(0)
                    val name = it.getString(1) ?: continue
                    if (name.startsWith(".")) continue
                    if (it.getString(2) == Document.MIME_TYPE_DIR) {
                        folders.add(id)
                    } else {
                        files.add(
                            mapOf(
                                "name" to name,
                                "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, id).toString(),
                                "size" to it.getLong(3),
                            )
                        )
                    }
                }
            }
        }
        return files
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickRequest) return
        pendingPick?.success(if (resultCode == Activity.RESULT_OK) data?.data?.toString() else null)
        pendingPick = null
    }
}
