package app.marawder

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.MediaStore
import android.provider.MediaStore.Images
import com.google.zxing.client.android.Intents
import com.google.zxing.integration.android.IntentIntegrator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** What only Android can do: memory cards, QR codes, work in the background. */
class MainActivity : FlutterActivity() {
    private val pickRequest = 1
    private val scanRequest = 2
    private val notificationsRequest = 3
    private val photosRequest = 4
    private var pendingPick: MethodChannel.Result? = null
    private var pendingScan: MethodChannel.Result? = null
    private var pendingPhotos: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private val touch by lazy { Touch(this) }
    private val sounds = lazy { Sounds(this) }
    private val worker = Executors.newFixedThreadPool(3)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "marawder/lean").setStreamHandler(Lean(this))
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "marawder/platform").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFolder" -> ask(result, pickRequest) {
                        pendingPick?.success(null)
                        pendingPick = result
                        Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                    }
                    "scan" -> ask(result, scanRequest) {
                        pendingScan?.success(null)
                        pendingScan = result
                        IntentIntegrator(this@MainActivity)
                            .setDesiredBarcodeFormats(IntentIntegrator.QR_CODE)
                            .setPrompt("")
                            .setBeepEnabled(false)
                            .setOrientationLocked(false)
                            .createScanIntent()
                    }
                    "list" -> background(result) { list(Uri.parse(call.arguments as String)) }
                    "allowPhotos" -> allowPhotos(result)
                    "listPhotos" -> background(result) { listPhotos((call.arguments as Number).toLong()) }
                    // The descriptor is detached: the Dart side closes it.
                    "openFd" -> background(result) {
                        contentResolver.openFileDescriptor(original(Uri.parse(call.arguments as String)), "r")!!
                            .detachFd()
                    }
                    "saveImage" -> background(result) {
                        saveImage(call.argument<String>("name")!!, call.argument<ByteArray>("bytes")!!)
                    }
                    "keepAlive" -> try {
                        keepAlive(call.arguments as Map<*, *>?)
                        result.success(null)
                    } catch (e: Exception) {
                        // Android refuses to start it from the background.
                        result.error("refused", e.toString(), null)
                    }
                    "initialLink" -> result.success(pairingLink(intent))
                    "feel" -> {
                        touch.play(call.argument<String>("what")!!, call.argument<Double>("force")!!.toFloat())
                        result.success(null)
                    }
                    "sound" -> {
                        sounds.value.play(call.argument<String>("name")!!, call.argument<Double>("rate")!!.toFloat())
                        result.success(null)
                    }
                    "device" -> result.success("${Build.MANUFACTURER} ${Build.MODEL}")
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun ask(result: MethodChannel.Result, request: Int, intent: () -> Intent) {
        try {
            startActivityForResult(intent(), request)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            pendingScan = null
            result.error("unavailable", e.toString(), null)
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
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
            Document.COLUMN_LAST_MODIFIED,
        )
        while (folders.isNotEmpty()) {
            val folder = folders.removeFirst()
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, folder)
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
                                "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, id).toString(),
                                "folder" to folder,
                                "name" to name,
                                "size" to it.getLong(3),
                                "modified" to it.getLong(4),
                            )
                        )
                    }
                }
            }
        }
        return files
    }

    private fun granted(permission: String) =
        checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Android 14 may give access to a few chosen photos: that is fine too. */
    private fun mayReadPhotos() = granted(Manifest.permission.ACCESS_MEDIA_LOCATION) && when {
        Build.VERSION.SDK_INT >= 34 -> granted(Manifest.permission.READ_MEDIA_IMAGES) ||
            granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> granted(Manifest.permission.READ_MEDIA_IMAGES)
        else -> granted(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun allowPhotos(result: MethodChannel.Result) {
        val whole = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES
        else Manifest.permission.READ_EXTERNAL_STORAGE
        if (granted(whole) && mayReadPhotos()) {
            result.success(true)
            return
        }
        // With partial access, asking again lets the user choose more photos.
        pendingPhotos?.success(false)
        pendingPhotos = result
        val wanted = mutableListOf(whole, Manifest.permission.ACCESS_MEDIA_LOCATION)
        if (Build.VERSION.SDK_INT >= 34) wanted.add(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        requestPermissions(wanted.toTypedArray(), photosRequest)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == photosRequest) {
            pendingPhotos?.success(mayReadPhotos())
            pendingPhotos = null
        }
    }

    /** The bytes as the camera wrote them, place included. */
    private fun original(uri: Uri): Uri =
        if (uri.authority == MediaStore.AUTHORITY) MediaStore.setRequireOriginal(uri) else uri

    /** Photos taken with this phone, RAW files included, since a time in milliseconds. */
    private fun listPhotos(since: Long): List<Map<String, Any>> {
        val files = mutableListOf<Map<String, Any>>()
        val columns = arrayOf(
            Images.Media._ID,
            Images.Media.DISPLAY_NAME,
            Images.Media.RELATIVE_PATH,
            Images.Media.SIZE,
            Images.Media.DATE_TAKEN,
            Images.Media.DATE_MODIFIED,
        )
        contentResolver.query(
            Images.Media.EXTERNAL_CONTENT_URI, columns,
            "${Images.Media.RELATIVE_PATH} like ?", arrayOf("${Environment.DIRECTORY_DCIM}/%"), null,
        )?.use {
            while (it.moveToNext()) {
                val name = it.getString(1) ?: continue
                val taken = if (it.isNull(4)) it.getLong(5) * 1000 else it.getLong(4)
                if (taken < since) continue
                files.add(
                    mapOf(
                        "uri" to ContentUris.withAppendedId(Images.Media.EXTERNAL_CONTENT_URI, it.getLong(0)).toString(),
                        "folder" to (it.getString(2) ?: ""),
                        "name" to name,
                        "size" to it.getLong(3),
                        "modified" to taken,
                    )
                )
            }
        }
        return files
    }

    /** Into Pictures/Marawder, where every gallery app finds it. */
    private fun saveImage(name: String, bytes: ByteArray): Any? {
        val values = ContentValues().apply {
            put(Images.Media.DISPLAY_NAME, name)
            put(Images.Media.MIME_TYPE, "image/jpeg")
            put(Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Marawder")
            put(Images.Media.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(Images.Media.EXTERNAL_CONTENT_URI, values)!!
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
            values.clear()
            values.put(Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
        return null
    }

    private fun keepAlive(texts: Map<*, *>?) {
        val service = Intent(this, TransferService::class.java)
        if (texts == null) {
            stopService(service)
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
            !notificationsAsked
        ) {
            // The first import is when the question makes sense. A refusal is fine.
            notificationsAsked = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), notificationsRequest)
        }
        for (key in listOf("title", "text", "channel")) service.putExtra(key, texts[key] as String)
        startForegroundService(service)
    }

    private var notificationsAsked = false

    private fun pairingLink(intent: Intent?): String? =
        intent?.data?.takeIf { it.scheme == "marawder" }?.toString()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        pairingLink(intent)?.let { channel?.invokeMethod("link", it) }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val ok = resultCode == Activity.RESULT_OK
        when (requestCode) {
            pickRequest -> {
                val tree = data?.data?.takeIf { ok }
                // Kept after a restart, to finish an upload without asking again.
                if (tree != null) {
                    try {
                        contentResolver.takePersistableUriPermission(
                            tree, Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    } catch (_: SecurityException) {
                        // Not offered by this provider: fine until the app closes.
                    }
                }
                pendingPick?.success(tree?.toString())
                pendingPick = null
            }
            scanRequest -> {
                pendingScan?.success(data?.getStringExtra(Intents.Scan.RESULT)?.takeIf { ok })
                pendingScan = null
            }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        if (sounds.isInitialized()) sounds.value.release()
        super.onDestroy()
    }
}
