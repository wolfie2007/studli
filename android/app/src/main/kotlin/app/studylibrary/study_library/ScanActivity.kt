package app.studylibrary.study_library

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

/** A native result owner survives rotation while Play services runs its own UI. */
class ScanActivity : Activity() {
    private var launched = false
    private var copying = false
    private var outputUri: String? = null
    private var outputPages = 0
    companion object {
        // All recreated owners finalize in order; no retired owner can commit
        // after a newer owner's completed receipt.
        private val worker = Executors.newSingleThreadExecutor()
        private val generation = AtomicLong()
    }
    private var owner = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        owner = generation.incrementAndGet()
        // Flutter's ScanPage remains visible underneath with its themed
        // preparation/recovery state. This Activity only owns native results.
        setContentView(android.view.View(this))
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT
            ) { cancelPreparation() }
        }
        launched = savedInstanceState?.getBoolean("launched") ?: false
        outputUri = savedInstanceState?.getString("outputUri")
        outputPages = savedInstanceState?.getInt("outputPages") ?: 0
        val returned = outputUri
        if (returned != null && outputPages > 0) transfer(Uri.parse(returned), outputPages)
        else if (!launched) prepare()
    }

    private fun prepare() {
        val memory = ActivityManager.MemoryInfo()
        (getSystemService(ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(memory)
        if (memory.totalMem < 1_700_000_000L) {
            fail("unsupported", "Document scanning needs a device with at least 1.7 GB RAM.")
            return
        }
        if (GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(this) != ConnectionResult.SUCCESS) {
            fail("services", "Update Google Play services, then try scanning again.")
            return
        }
        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(true)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_PDF)
            // Full mode exposes Google's on-device shadow/stain cleanup as
            // well as crop, rotate, reorder and native image filters.
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            .build()
        GmsDocumentScanning.getClient(options).getStartScanIntent(this)
            .addOnSuccessListener { sender ->
                if (isFinishing || isDestroyed) return@addOnSuccessListener
                try {
                    launched = true
                    startIntentSenderForResult(sender, 1, null, 0, 0, 0)
                } catch (_: Exception) {
                    fail("unavailable", "The scanner could not open; try again.")
                }
            }
            .addOnFailureListener { error ->
                if (isFinishing || isDestroyed) return@addOnFailureListener
                if (error is MlKitException && error.errorCode == MlKitException.UNSUPPORTED) {
                    fail("unsupported", "Document scanning is unavailable on this device.")
                } else {
                    fail("download", "Scanner components are unavailable; connect to the internet and retry.")
                }
            }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("launched", launched)
        outState.putString("outputUri", outputUri)
        outState.putInt("outputPages", outputPages)
        super.onSaveInstanceState(outState)
    }

    @Deprecated("Result API remains compatible with the platform Activity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 1 || copying) return
        if (resultCode != RESULT_OK) { setResult(RESULT_CANCELED); finish(); return }
        val pdf = GmsDocumentScanningResult.fromActivityResultIntent(data)?.pdf
        if (pdf == null || pdf.pageCount <= 0) {
            fail("output", "The scanner returned no pages; scan again.")
            return
        }
        transfer(pdf.uri, pdf.pageCount)
    }

    private fun transfer(uri: Uri, expectedPages: Int) {
        copying = true
        outputUri = uri.toString()
        outputPages = expectedPages
        // The returned URI and phase are saved above. Recreation restarts the
        // streaming transfer, or reports an expired grant without losing the
        // previously retained PDF. No dangling MethodChannel result owns it.
        worker.execute {
            var retained: File? = null
            try {
                val store = ScanStore(applicationContext)
                contentResolver.openInputStream(uri).use { input ->
                    check(input != null) { "The scan is no longer accessible" }
                    retained = ScanFiles.copy(store.root, input)
                }
                val file = checkNotNull(retained)
                val pages = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                    PdfRenderer(descriptor).use { renderer -> renderer.pageCount }
                }
                check(pages == expectedPages && pages > 0) { "The scan has missing pages" }
                if (generation.get() != owner) {
                    file.delete()
                    return@execute
                }
                // Storage stays on the serial worker. A successful receipt is
                // recoverable even if this Activity disappears before delivery.
                store.retain(file, pages)
                retained = null
                runOnUiThread {
                    if (!isDestroyed && !isFinishing) {
                        setResult(RESULT_OK)
                        finish()
                    }
                }
            } catch (_: Exception) {
                retained?.delete()
                runOnUiThread {
                    if (!isDestroyed && generation.get() == owner) fail("output", "The scan could not be kept; check free storage and scan again.")
                }
            }
        }
    }

    private fun fail(code: String, message: String) {
        setResult(RESULT_FIRST_USER, Intent().putExtra("code", code).putExtra("message", message))
        finish()
    }

    override fun onDestroy() {
        generation.compareAndSet(owner, owner + 1)
        super.onDestroy()
    }

    @Deprecated("Legacy devices use this callback; Android 13+ uses OnBackInvokedDispatcher")
    override fun onBackPressed() {
        cancelPreparation()
    }

    private fun cancelPreparation() {
        if (!copying) { setResult(RESULT_CANCELED); finish() }
    }
}
