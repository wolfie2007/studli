package app.studylibrary.study_library

import android.content.BroadcastReceiver
import android.content.Context
import android.app.AlarmManager
import android.content.IntentFilter
import android.os.PowerManager
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.provider.Settings
import android.provider.DocumentsContract
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import androidx.core.app.NotificationManagerCompat
import android.os.StatFs
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import androidx.core.content.edit
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var firstFlutterFrame = false
    private var launchSplash: android.window.SplashScreenView? = null
    private var motionChannel: MethodChannel? = null
    private var interactionSounds: InteractionSounds? = null
    private var powerRegistered = false
    private val powerReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            motionChannel?.invokeMethod("power", (getSystemService(POWER_SERVICE) as PowerManager).isPowerSaveMode)
        }
    }
    private val worker = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var pending: MethodChannel.Result? = null
    private var saveSource: File? = null
    private var scanReply: MethodChannel.Result? = null
    private var scanActive = false
    private var backupPicker = false
    private var notificationReply: MethodChannel.Result? = null
    private val preferences by lazy { getSharedPreferences("incoming", MODE_PRIVATE) }

    /**
     * The appearance the app itself is in, kept outside the library database
     * so the launch window can be painted before Flutter runs. The system
     * night mode only decides the window when the app has never run (V9).
     */
    private val launchPreferences by lazy { getSharedPreferences("studli-launch", MODE_PRIVATE) }
    private var launchDark = false

    private fun launchColor(dark: Boolean): Int =
        if (dark) Color.parseColor("#201F1D") else Color.parseColor("#FFFEFC")

    /** Paints the launch window in the app's own appearance. */
    private fun applyLaunchBackground() {
        val color = launchColor(launchDark)
        try { window.setBackgroundDrawable(ColorDrawable(color)) } catch (_: Exception) {}
        if (Build.VERSION.SDK_INT >= 31) {
            try {
                splashScreen.setOnExitAnimationListener { view ->
                    view.setBackgroundColor(color)
                    if (firstFlutterFrame) releaseLaunchSplash(view) else launchSplash = view
                }
            } catch (_: Exception) {}
        }
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        launchDark = launchPreferences.getBoolean("dark", false)
        super.onCreate(savedInstanceState)
        // Flutter swaps in its own NormalTheme while the activity starts, so
        // the launch appearance is chosen again afterwards: the window and
        // the system splash are painted from this theme (V9).
        setTheme(if (launchDark) R.style.LaunchThemeAppDark else R.style.LaunchThemeAppLight)
        // Android 12's default exit can expose an unpainted SurfaceView. Hold
        // its matching paper until Flutter has actually submitted its frame.
        applyLaunchBackground()
        backupPicker = savedInstanceState?.getBoolean("studliBackupPicker") ?: false
        scanActive = savedInstanceState?.getBoolean("studliScanActive") ?: false
        saveSource = savedInstanceState?.getString("studliSaveSource")?.let { path ->
            try { internalFile(path) } catch (_: Exception) { null }
        }
        if (savedInstanceState == null) {
            receiveShare(intent)
            handleDeepLink(intent)
        }
    }

    private var initialDeepLink: String? = null

    private fun handleDeepLink(intent: Intent?) {
        val data = intent?.data ?: return
        if (intent.action == Intent.ACTION_VIEW && data.scheme == "studli") {
            val uriStr = data.toString()
            val ch = channel
            if (ch != null) {
                runOnUiThread { ch.invokeMethod("deepLink", uriStr) }
            } else {
                initialDeepLink = uriStr
            }
        }
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        firstFlutterFrame = true
        if (Build.VERSION.SDK_INT >= 31) {
            launchSplash?.let { releaseLaunchSplash(it) }
            launchSplash = null
        }
    }

    @androidx.annotation.RequiresApi(31)
    private fun releaseLaunchSplash(view: android.window.SplashScreenView) {
        // The renderer callback precedes Android's surface composition. Allow
        // its submitted buffer and first system-bar traversal to reach a vsync.
        // Frame synchronization, rather than a device-dependent millisecond wait.
        view.postOnAnimation { view.postOnAnimation { view.remove() } }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("studliBackupPicker", backupPicker)
        outState.putBoolean("studliScanActive", scanActive)
        saveSource?.let { outState.putString("studliSaveSource", it.path) }
        super.onSaveInstanceState(outState)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        motionChannel?.setMethodCallHandler(null)
        motionChannel = null
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        // Finish queued copies/saves, then release this Activity's worker.
        if (powerRegistered) unregisterReceiver(powerReceiver)
        powerRegistered = false
        interactionSounds?.release()
        interactionSounds = null
        worker.shutdown()
        super.onDestroy()
    }

    private fun notice(message: String) {
        preferences.edit(commit = true) { putString("notice", message) }
        runOnUiThread { channel?.invokeMethod("platformNotice", null) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        motionChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "studli/motion")
        motionChannel!!.setMethodCallHandler { call, result ->
            if (call.method == "powerSaving") result.success((getSystemService(POWER_SERVICE) as PowerManager).isPowerSaveMode)
            else result.notImplemented()
        }
        if (!powerRegistered) {
            val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(powerReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            else registerReceiver(powerReceiver, filter)
            powerRegistered = true
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "study_library/platform")
        channel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "prepareInteractionSounds", "playInteractionSound" -> {
                    try {
                        val sounds = interactionSounds ?: InteractionSounds(applicationContext).also { interactionSounds = it }
                        if (call.method == "playInteractionSound") sounds.play(call.argument<String>("sound") ?: "")
                        result.success(null)
                    } catch (_: Exception) {
                        result.success(null)
                    }
                }
                "pinWidget" -> {
                    val provider = when (call.argument<String>("widget")) {
                        "exam" -> app.studylibrary.study_library.widgets.ExamCountdownProvider::class.java
                        "class" -> app.studylibrary.study_library.widgets.NextClassProvider::class.java
                        "reading" -> app.studylibrary.study_library.widgets.ContinueReadingProvider::class.java
                        "search" -> app.studylibrary.study_library.widgets.SearchQuickAddProvider::class.java
                        "favorites" -> app.studylibrary.study_library.widgets.FavoritesShelfProvider::class.java
                        else -> null
                    }
                    if (provider == null) {
                        result.error("invalid_widget", "Unknown widget", null)
                    } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                        result.success(false)
                    } else {
                        try {
                            val manager = android.appwidget.AppWidgetManager.getInstance(this)
                            result.success(manager.isRequestPinAppWidgetSupported && manager.requestPinAppWidget(
                                android.content.ComponentName(this, provider), null, null
                            ))
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                "setToolPrivacy" -> {
                    if (call.argument<Boolean>("enabled") == true) window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "scanDocument" -> {
                    if (pending != null || scanActive) {
                        result.error("busy", "A scanner or picker is already open.", null)
                    } else {
                        try {
                            scanReply = result
                            scanActive = true
                            startActivityForResult(Intent(this, ScanActivity::class.java), 605)
                        } catch (_: Exception) {
                            scanReply = null
                            scanActive = false
                            result.error("unavailable", "The scanner could not open; try again.", null)
                        }
                    }
                }
                "latestScan" -> worker.execute {
                    try {
                        val scan = ScanStore(applicationContext).latest()
                        runOnUiThread { result.success(scan) }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("scan", "The saved scan could not open; try again.", null) }
                    }
                }
                "filterScan" -> worker.execute {
                    var output: File? = null
                    try {
                        check(!scanActive) { "Wait for the scanner to close" }
                        val store = ScanStore(applicationContext)
                        val path = call.argument<String>("path") ?: ""
                        when (call.argument<String>("filter")) {
                            "original" -> store.restoreOriginal(path)
                            "bw" -> {
                                val source = store.originalSource(path)
                                output = ScanFilter.blackAndWhite(store.root, source)
                                store.publishFilter(path, source, checkNotNull(output))
                                output = null
                            }
                            else -> error("Unknown scan filter")
                        }
                        val scan = store.latest()
                        runOnUiThread { result.success(scan) }
                    } catch (error: Exception) {
                        output?.delete()
                        val message = when (error.message) {
                            "Use B&W on scans up to 200 pages." -> "Use B&W on scans up to 200 pages."
                            "The filtered PDF is too large; use Original." -> "The filtered PDF is too large; use Original."
                            else -> "The filter could not finish; your original is kept. Try again."
                        }
                        runOnUiThread { result.error("filter", message, null) }
                    } catch (_: OutOfMemoryError) {
                        output?.delete()
                        runOnUiThread { result.error("filter", "Not enough memory for B&W; use Original or scan fewer pages.", null) }
                    }
                }
                "nameScan" -> worker.execute {
                    try {
                        check(!scanActive) { "Wait for the scanner to close" }
                        ScanStore(applicationContext).name(call.argument<String>("path") ?: "", call.argument<String>("title") ?: "")
                        runOnUiThread { result.success(null) }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("scan", "The title could not be saved; try again.", null) }
                    }
                }
                "discardScan" -> worker.execute {
                    try {
                        check(!scanActive) { "Wait for the scanner to close" }
                        ScanStore(applicationContext).discard(call.argument<String>("path") ?: "")
                        runOnUiThread { result.success(null) }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("scan", "Could not remove this scan; reopen it and try again.", null) }
                    }
                }
                "scannerSettings" -> {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=com.google.android.gms")))
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("services", "Google Play services cannot be updated here.", null)
                    }
                }
                "openWeb" -> {
                    val uri = Uri.parse(call.argument<String>("url") ?: "")
                    if (uri.scheme != "https" || uri.host.isNullOrBlank()) {
                        result.error("link", "This source has no supported web link.", null)
                    } else {
                        try { startActivity(Intent(Intent.ACTION_VIEW, uri)); result.success(null) }
                        catch (_: Exception) { result.error("link", "No browser could open this link.", null) }
                    }
                }
                "consumeNotice" -> worker.execute {
                    val message = preferences.getString("notice", null)
                    val recoveredBackup = preferences.getBoolean("recoverBackup", false)
                    val payload = message?.let { mapOf("message" to it, "backup" to recoveredBackup,
                        "date" to preferences.getString("savedDate", null), "location" to preferences.getString("savedLocation", null)) }
                    preferences.edit(commit = true) { remove("notice"); remove("recoverBackup") }
                    runOnUiThread { result.success(payload) }
                }
                "saveReceipt" -> result.success(mapOf("name" to preferences.getString("savedName", "Backup"), "location" to preferences.getString("savedLocation", "Your chosen location")))
                "consumeInitialDeepLink" -> {
                    val link = initialDeepLink
                    initialDeepLink = null
                    result.success(link)
                }
                "consumeBackupReminder" -> {
                    val backup = intent?.getBooleanExtra("backupReminder", false) == true
                    intent?.removeExtra("backupReminder")
                    result.success(backup)
                }
                "clearIncoming" -> worker.execute {
                    val incoming = File(filesDir, "incoming").canonicalFile
                    call.argument<List<String>>("paths")?.forEach { path ->
                        val file = File(path).canonicalFile
                        if (file.parentFile == incoming) file.delete()
                    }
                    runOnUiThread { result.success(null) }
                }
                "notifications" -> {
                    val allowed = NotificationManagerCompat.from(this).areNotificationsEnabled()
                    if (call.argument<Boolean>("request") == true && Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        if (notificationReply != null) { result.error("busy", "Notification choice is already open.", null) }
                        else { notificationReply = result; requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 604) }
                    } else result.success(allowed)
                }
                "reminder" -> {
                    BackupReminder.schedule(this, call.argument<String>("rhythm") ?: "off")
                    result.success(null)
                }
                "timetableReminders" -> {
                    val enabled = call.argument<Boolean>("enabled") == true
                    val lead = call.argument<Int>("lead") ?: 15
                    val reminders = call.argument<List<Map<String, Any>>>("reminders").orEmpty().mapNotNull { item ->
                        val id = item["id"] as? String ?: return@mapNotNull null
                        ClassReminder.Reminder(
                            id = id,
                            at = (item["at"] as? Number)?.toLong() ?: 0L,
                            start = (item["start"] as? Number)?.toLong() ?: 0L,
                            title = (item["title"] as? String) ?: "Class",
                            room = (item["room"] as? String) ?: "",
                            lead = (item["lead"] as? Number)?.toInt() ?: lead,
                            day = (item["day"] as? Number)?.toLong() ?: -1L,
                            startMin = (item["startMin"] as? Number)?.toInt() ?: -1,
                        )
                    }
                    worker.execute {
                        try {
                            ClassReminder.sync(this, enabled, lead, reminders)
                            runOnUiThread { result.success(null) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error("reminder_schedule", "Class reminders could not be updated.", error.javaClass.simpleName)
                            }
                        }
                    }
                }
                "timetableTest" -> {
                    val sent = ClassReminder.test(this)
                    result.success(sent)
                }
                "timetablePermission" -> result.success(
                    mapOf(
                        "notifications" to ClassReminder.notificationsEnabled(this),
                        "exactAlarm" to (Build.VERSION.SDK_INT < 31 || (getSystemService(AlarmManager::class.java)).canScheduleExactAlarms()),
                    )
                )
                "timetableExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= 31) {
                        try {
                            startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).setData(Uri.parse("package:$packageName")))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    } else result.success(true)
                }
                "notificationSettings" -> {
                    val channelId = call.argument<String>("channelId")
                    val settings = Intent(if (channelId == null) Settings.ACTION_APP_NOTIFICATION_SETTINGS
                        else Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    if (channelId != null) settings.putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
                    startActivity(settings)
                    result.success(null)
                }
                "batteryOptimizationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                "pickFolder" -> {
                    if (pending != null || scanActive) { result.error("busy", "A picker is already open.", null); return@setMethodCallHandler }
                    pending = result
                    backupPicker = false
                    try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), 603) }
                    catch (_: Exception) { pending = null; result.error("picker", "No folder picker is available.", null) }
                }
                "pick" -> {
                    if (pending != null || scanActive) { result.error("busy", "A picker is already open.", null); return@setMethodCallHandler }
                    pending = result
                    backupPicker = call.argument<Boolean>("backup") == true
                    val images = call.argument<Boolean>("images") == true
                    // "Add PDFs" promises documents, so the picker only offers
                    // PDFs instead of every file its importer can read.
                    val pdfOnly = call.argument<Boolean>("pdfOnly") == true
                    val picker = Intent(if (images && Build.VERSION.SDK_INT >= 33) android.provider.MediaStore.ACTION_PICK_IMAGES else Intent.ACTION_OPEN_DOCUMENT).apply {
                        if (!(images && Build.VERSION.SDK_INT >= 33)) addCategory(Intent.CATEGORY_OPENABLE)
                        // A restore pick is only ever a Studli archive. Offering
                        // every file type meant a photo could be chosen and
                        // then rejected after a copy (L6).
                        type = if (images) "image/*" else if (backupPicker) "application/zip" else if (pdfOnly) "application/pdf" else "*/*"
                        putExtra(Intent.EXTRA_ALLOW_MULTIPLE, !backupPicker)
                        if (images && Build.VERSION.SDK_INT >= 33) putExtra(android.provider.MediaStore.EXTRA_PICK_IMAGES_MAX, minOf(100, android.provider.MediaStore.getPickImagesMaxLimit()))
                        if (backupPicker) putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf("application/zip", "application/x-zip-compressed", "application/octet-stream"),
                        ) else if (pdfOnly) putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf")) else if (!images) putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "image/png", "image/jpeg", "image/webp"))
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                    }
                    try { startActivityForResult(picker, 601) }
                    catch (_: Exception) { pending = null; result.error("picker", "No document picker is available on this phone.", null) }
                }
                "pendingShares" -> result.success(jsonMaps(JSONArray(preferences.getString("files", "[]"))))
                "clearShares" -> worker.execute {
                    val paths = call.argument<List<String>>("paths")?.toSet() ?: emptySet()
                    val current = JSONArray(preferences.getString("files", "[]")); val kept = JSONArray()
                    for (i in 0 until current.length()) { val entry = current.getJSONObject(i); if (entry.optString("path") !in paths) kept.put(entry) else { val source=File(entry.optString("path")); if(source.path.isNotEmpty() && source.canonicalFile.parentFile==File(filesDir,"incoming").canonicalFile) source.delete() } }
                    // Flush the queue on this worker before acknowledging removal.
                    preferences.edit(commit = true) { putString("files",kept.toString()) }
                    runOnUiThread { result.success(null) }
                }
                "freeSpace" -> result.success(StatFs(filesDir.path).availableBytes)
                "setLaunchTheme" -> {
                    // The app's own appearance, remembered for the next cold
                    // start so the launch window never flashes the wrong
                    // colour (V9).
                    val dark = call.argument<Boolean>("dark") == true
                    launchDark = dark
                    launchPreferences.edit(commit = true) { putBoolean("dark", dark) }
                    applyLaunchBackground()
                    result.success(null)
                }
                "save" -> {
                    if (pending != null || scanActive) { result.error("busy", "A picker is already open.", null); return@setMethodCallHandler }
                    try {
                        saveSource = internalFile(call.argument<String>("path")!!)
                        pending = result
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            val outputName = safeName(call.argument<String>("name")!!)
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = ScanFiles.saveMime(call.argument<Boolean>("image") == true,
                                outputName, call.argument<String>("mime"))
                            putExtra(Intent.EXTRA_TITLE, outputName)
                        }, 602)
                    } catch (_: Exception) { pending = null; result.error("save", "Could not open a save location.", null) }
                }
                "share", "open" -> worker.execute {
                    try {
                        val source = internalFile(call.argument<String>("path")!!)
                        val mime = call.argument<String>("mime") ?: "application/octet-stream"
                        val name = safeName(call.argument<String>("name") ?: source.name)
                        val outgoing = File(cacheDir, "outgoing").apply { mkdirs() }
                        outgoing.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86400000 }?.forEach { it.deleteRecursively() }
                        val folder = File(outgoing, UUID.randomUUID().toString()).apply { mkdirs() }
                        val copy = File(folder, name); source.copyTo(copy)
                        val uri = FileProvider.getUriForFile(this, "$packageName.files", copy)
                        runOnUiThread {
                            try {
                                val action = if (call.method == "share") Intent(Intent.ACTION_SEND).apply { type = mime; putExtra(Intent.EXTRA_STREAM, uri) }
                                else Intent(Intent.ACTION_VIEW).apply { setDataAndType(uri, mime) }
                                action.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                action.clipData = ClipData.newRawUri("Study material", uri)
                                startActivity(if (call.method == "share") Intent.createChooser(action, "Share material") else action)
                                result.success(null)
                            } catch (_: Exception) { result.error("open", "No app can open this file. It is still saved in your library.", null) }
                        }
                    } catch (_: Exception) { runOnUiThread { result.error("share", "Could not prepare this file. Check storage and try again.", null) } }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent); setIntent(intent); receiveShare(intent); handleDeepLink(intent)
        if (intent.getBooleanExtra("backupReminder", false)) channel?.invokeMethod("backupReminder", null)
    }

    private fun receiveShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND && intent?.action != Intent.ACTION_SEND_MULTIPLE) return
        @Suppress("DEPRECATION")
        val sharedIntent = intent ?: return
        val uris = if (sharedIntent.action == Intent.ACTION_SEND_MULTIPLE) sharedIntent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.toList() ?: emptyList()
        else listOfNotNull(sharedIntent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
        worker.execute {
            val saved = JSONArray(preferences.getString("files", "[]"))
            stage(uris, false).forEach { saved.put(JSONObject(it)) }
            preferences.edit(commit = true) { putString("files", saved.toString()) }
            runOnUiThread { channel?.invokeMethod("shareReady", null) }
        }
    }

    @Deprecated("Activity callback remains compatible with FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 605) {
            scanActive = false
            val reply = scanReply
            scanReply = null
            if (resultCode == RESULT_CANCELED) reply?.success(null)
            else if (resultCode == RESULT_OK) {
                worker.execute {
                    val scan = ScanStore(applicationContext).latest()
                    runOnUiThread {
                        if (scan == null) reply?.error("output", "The scan could not be read; scan again.", null)
                        else reply?.success(scan)
                    }
                }
            } else {
                val code = data?.getStringExtra("code") ?: "unavailable"
                val message = data?.getStringExtra("message") ?: "The scanner could not open; try again."
                if (reply != null) reply.error(code, message, null) else notice(message)
            }
            return
        }
        if (requestCode !in listOf(601, 602, 603)) return
        val reply = pending; pending = null
        if (resultCode != RESULT_OK || data?.data == null && data?.clipData == null) { if (requestCode == 602) saveSource = null; reply?.success(if (requestCode == 602) false else emptyList<Map<String, Any>>()); return }
        if (requestCode == 602) {
            val uri = data!!.data!!; val source = saveSource; saveSource = null
            worker.execute {
                try {
                    check(source != null && source.exists()) { "The save was interrupted." }
                    contentResolver.openOutputStream(uri, "wt")!!.use { output -> source.inputStream().use { input -> input.copyTo(output, 65536) } }
                    val original = java.security.MessageDigest.getInstance("SHA-256")
                    source.inputStream().use { input -> val buffer = ByteArray(65536); while (true) { val n = input.read(buffer); if (n < 0) break; original.update(buffer, 0, n) } }
                    val destination = java.security.MessageDigest.getInstance("SHA-256"); var count = 0L
                    contentResolver.openInputStream(uri)!!.use { input -> val buffer = ByteArray(65536); while (true) { val n = input.read(buffer); if (n < 0) break; count += n; destination.update(buffer, 0, n) } }
                    check(count == source.length() && original.digest().contentEquals(destination.digest()))
                    var savedName = source.name
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor -> if (cursor.moveToFirst()) savedName = cursor.getString(0) ?: savedName }
                    val provider = packageManager.resolveContentProvider(uri.authority ?: "", 0)?.loadLabel(packageManager)?.toString() ?: "Files"
                    val documentId = try { DocumentsContract.getDocumentId(uri) } catch (_: Exception) { "" }
                    val location = if (uri.authority == "com.android.externalstorage.documents" && documentId.startsWith("primary:")) "On this phone / " + documentId.removePrefix("primary:").substringBeforeLast('/', "Files") else provider
                    preferences.edit(commit = true) { putString("savedName", savedName); putString("savedLocation", location)
                        putString("savedDate", java.time.LocalDate.now().toString()); putBoolean("recoverBackup", reply == null && source.name.endsWith(".zip", true)) }
                    runOnUiThread { reply?.success(true) }
                    if (reply == null) notice("Your file was saved and verified at $location.")
                } catch (_: Exception) {
                    try { android.provider.DocumentsContract.deleteDocument(contentResolver, uri) } catch (_: Exception) { }
                    runOnUiThread { reply?.error("save", "The file could not be verified at the destination. Select another location. A partial file may need removal.", null) }
                    if (reply == null) notice("The save was interrupted. Your library is unchanged. Choose a location and try again.")
                }
            }
        } else {
            val isBackup = requestCode == 601 && backupPicker
            worker.execute {
                try {
                    val uris = if (requestCode == 603) folderFiles(data!!.data!!)
                        else data!!.clipData?.let { clip -> (0 until clip.itemCount).map { clip.getItemAt(it).uri } } ?: listOfNotNull(data.data)
                    val files = stage(uris, isBackup)
                    if (reply != null) runOnUiThread { reply.success(files) }
                    else if (!isBackup) {
                        val saved = JSONArray(preferences.getString("files", "[]"))
                        files.forEach { saved.put(JSONObject(it)) }
                        preferences.edit(commit = true) { putString("files", saved.toString()) }
                        runOnUiThread { channel?.invokeMethod("shareReady", null) }
                    } else {
                        files.forEach { file -> File(file["path"] as? String ?: "").takeIf { it.canonicalFile.parentFile == File(filesDir, "incoming").canonicalFile }?.delete() }
                        notice("Your backup selection was interrupted. Choose Restore backup again. Your current library is unchanged.")
                    }
                } catch (error: Exception) {
                    if (reply != null) runOnUiThread { reply.error("folder", error.message ?: "This folder could not be read. Choose it again.", null) }
                    else notice(error.message ?: "Your selection was interrupted. Choose it again.")
                }
            }
        }
    }

    private fun folderFiles(tree: Uri): List<Uri> {
        val found = mutableListOf<Uri>()
        var visited = 0
        fun walk(id: String, depth: Int) {
            check(depth <= 12 && ++visited <= 1000) { "This folder is too large to scan. Choose a smaller folder." }
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id)
            contentResolver.query(children, arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_MIME_TYPE), null, null, null)?.use { cursor ->
                while (cursor.moveToNext()) {
                    val child = cursor.getString(0)
                    if (cursor.getString(1) == DocumentsContract.Document.MIME_TYPE_DIR) walk(child, depth + 1)
                    else {
                        check(found.size < 100) { "Import up to 100 files at a time. Choose a smaller folder." }
                        found.add(DocumentsContract.buildDocumentUriUsingTree(tree, child))
                    }
                }
            } ?: error("This folder could not be read. Choose it again.")
        }
        walk(DocumentsContract.getTreeDocumentId(tree), 0)
        check(found.isNotEmpty()) { "This folder is empty. Choose a folder with PDFs or images." }
        return found
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 604) { notificationReply?.success(NotificationManagerCompat.from(this).areNotificationsEnabled()); notificationReply = null }
    }

    private fun stage(uris: List<Uri>, backup: Boolean): List<Map<String, Any>> {
        var batchBytes = 0L
        val queued = JSONArray(preferences.getString("files", "[]"))
        val pinned = (0 until queued.length()).mapNotNull {
            queued.optJSONObject(it)?.optString("path")?.takeIf(String::isNotEmpty)
        }.toSet()
        IncomingRetention.clean(File(filesDir, "incoming"), pinned, System.currentTimeMillis())
        return uris.mapIndexed { index, uri ->
            var name = "Shared material"; var target: File? = null
            try {
                if (index >= 100 && !backup) throw IllegalArgumentException("Select up to 100 files at a time.")
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor -> if (cursor.moveToFirst()) name = cursor.getString(0) ?: name }
                val mime = contentResolver.getType(uri) ?: ""
                contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst() && !cursor.isNull(0)) { val expected = cursor.getLong(0); if (expected > StatFs(filesDir.path).availableBytes / 2 - 20L * 1024 * 1024) throw IllegalArgumentException("This import needs more space. Choose a smaller file or free space first.") }
                }
                val type = if (backup) "backup" else if (mime == "application/pdf" || name.endsWith(".pdf", true)) "pdf" else if (mime.startsWith("image/") || Regex("\\.(png|jpe?g|webp)$", RegexOption.IGNORE_CASE).containsMatchIn(name)) "image" else throw IllegalArgumentException("Choose PDFs, PNG, JPEG, or WebP images.")
                val folder = File(filesDir, "incoming").apply { mkdirs() }
                val stagedFile = File(folder, UUID.randomUUID().toString())
                target = stagedFile
                val cap = if (backup) 2200L * 1024 * 1024 else 250L * 1024 * 1024
                var total = 0L
                contentResolver.openInputStream(uri)!!.use { input -> stagedFile.outputStream().use { output ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val n = input.read(buffer); if (n < 0) break; total += n
                        if (total > cap || !backup && batchBytes + total > 1024L * 1024 * 1024) throw IllegalArgumentException("File or batch is too large. Import fewer files at a time.")
                        if (StatFs(filesDir.path).availableBytes < n + 20L * 1024 * 1024) throw IllegalArgumentException("Not enough storage. Free some space and select this file again.")
                        output.write(buffer, 0, n)
                    }
                    output.fd.sync()
                } }
                batchBytes += total
                mapOf("path" to stagedFile.path, "name" to name, "size" to total, "type" to type)
            } catch (error: Exception) {
                target?.delete()
                mapOf("path" to "", "name" to name, "size" to 0L, "type" to "unsupported", "error" to (error.message ?: "Could not copy this selection. Select it again."))
            }
        }
    }

    private fun internalFile(path: String): File {
        val file = File(path).canonicalFile
        check(file.path.startsWith(filesDir.canonicalPath + File.separator) || file.path.startsWith(cacheDir.canonicalPath + File.separator))
        check(file.isFile); return file
    }
    private fun safeName(name: String): String = name.replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_").take(120).ifBlank { "Study material" }
    private fun jsonMaps(array: JSONArray): List<Map<String, Any>> = (0 until array.length()).map { i -> val item = array.getJSONObject(i); item.keys().asSequence().associateWith { item.get(it) } }
}
