package app.pma.monitor

import com.google.firebase.Firebase
import com.google.firebase.ai.GenerativeModel
import com.google.firebase.ai.InferenceMode
import com.google.firebase.ai.DownloadStatus
import com.google.firebase.ai.InferenceSource
import com.google.firebase.ai.OnDeviceConfig
import com.google.firebase.ai.OnDeviceModelOption
import com.google.firebase.ai.OnDeviceModelStatus
import com.google.firebase.ai.ai
import com.google.firebase.ai.type.GenerativeBackend
import com.google.firebase.ai.type.PublicPreviewAPI
import com.google.firebase.ai.type.Schema
import com.google.firebase.ai.type.generationConfig
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout

/**
 * Firebase AI Logic hybrid inference for PMA.
 *
 * Flutter's firebase_ai package has no hybrid mode yet, so the Android SDK is
 * called here and exposed on the "pma/hybrid_ai" MethodChannel:
 *
 *  - status        -> on-device model status; starts the Nano download if needed
 *  - parseIntent   -> operator command -> strict JSON intent (PREFER_ON_DEVICE)
 *  - generate      -> free text answer (PREFER_ON_DEVICE, or ONLY_IN_CLOUD for
 *                     long reports)
 *
 * Every answer carries "source": "on-device" or "cloud", taken from the SDK's
 * GenerateContentResponse.inferenceSource. The model only extracts intent and
 * slots; the Dart side validates values and decides what to save.
 */
@OptIn(PublicPreviewAPI::class)
class MainActivity : FlutterActivity() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var download: Job? = null
    private var channel: MethodChannel? = null

    /**
     * Gemini Nano 4 Full (Preview, nano-v4-full). The SDK default (STABLE) is
     * Nano 3 or older; the hackathon targets Nano 4, so it is chosen explicitly
     * for every call, status check and download.
     */
    private val nanoOption = OnDeviceModelOption.PREVIEW

    /** Name AICore reports for the ready on-device model, e.g. "nano-v4-full". */
    @Volatile private var nanoName: String? = null
    private var lastStatus = ""

    private val cloudModelName = "gemini-3.8-flash"

    /**
     * Used when the newest model is overloaded: Google answers HTTP 500
     * "experiencing high demand" (ServerException) or stalls. After a failure
     * the newest model is skipped for a few minutes so each command does not
     * wait for the same timeout. Same names as lib/assistant/cloud_models.dart.
     */
    private val fallbackModelName = "gemini-3.5-flash-lite"
    private val primaryCooldownMs = 5 * 60_000L
    @Volatile private var primaryBadUntil = 0L

    private suspend fun <T> withModelFallback(
        mode: InferenceMode,
        json: Boolean,
        primaryMs: Long,
        fallbackMs: Long,
        call: suspend (GenerativeModel) -> T,
    ): T {
        if (System.currentTimeMillis() >= primaryBadUntil) {
            try {
                return withTimeout(primaryMs) { call(model(cloudModelName, mode, json)) }
            } catch (e: Exception) {
                currentCoroutineContext().ensureActive()
                primaryBadUntil = System.currentTimeMillis() + primaryCooldownMs
                android.util.Log.w("PMA-AI", "$cloudModelName failed, using $fallbackModelName: ${e.javaClass.simpleName}: ${e.message}")
            }
        }
        return withTimeout(fallbackMs) { call(model(fallbackModelName, mode, json)) }
    }

    private val intentSchema: Schema by lazy {
        Schema.obj(
            mapOf(
                "intent" to Schema.enumeration(
                    listOf(
                        "count_entries",
                        "find_missing_entries",
                        "add_th_reading",
                        "add_packing_entry",
                        "open_screen",
                        "daily_summary",
                        "unknown",
                    ),
                    "What the operator wants",
                ),
                "section" to Schema.string(
                    "Section id: chips, peri_peri, nimko, wafer or chocolate. Empty if not said.",
                ),
                "temperature" to Schema.double("Temperature in Celsius if said", true),
                "humidity" to Schema.double("Relative humidity percent if said", true),
                "shift" to Schema.string("morning or night if said, else empty"),
                "screen" to Schema.string(
                    "For open_screen: dashboard, temp_humidity, entries, analytics, settings, automations, extraction (scan paper forms). Else empty.",
                ),
                "period" to Schema.string("today, yesterday or week. Default today."),
                "product" to Schema.string("Product name for add_packing_entry, else empty"),
                "weight" to Schema.double("Gross weight in grams for add_packing_entry", true),
                "confidence" to Schema.double("0 to 1, how sure you are"),
            ),
            listOf("temperature", "humidity", "weight"),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Learn once at launch whether Nano is usable, so the first command
        // does not pay for the check.
        scope.launch { modelStatus(startDownload = true) }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pma/hybrid_ai")
        channel!!.setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> scope.launch {
                        result.success(modelStatus(startDownload = true))
                    }

                    "modelName" -> result.success(nanoName)

                    "parseIntent" -> {
                        val text = call.argument<String>("text").orEmpty().take(600)
                        val today = call.argument<String>("today").orEmpty().take(40)
                        if (text.isBlank()) {
                            result.error("EMPTY", "Nothing to parse.", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val prompt = intentPrompt(text, today)
                                val response = withModelFallback(
                                    preferredMode(), json = true,
                                    primaryMs = 6_000L, fallbackMs = 10_000L,
                                ) { it.generateContent(prompt) }
                                result.success(
                                    mapOf(
                                        "json" to response.text.orEmpty(),
                                        "source" to sourceLabel(response.inferenceSource),
                                    ),
                                )
                            } catch (e: Exception) {
                                result.error("AI_UNAVAILABLE", describe(e), null)
                            }
                        }
                    }

                    "generate" -> {
                        val prompt = call.argument<String>("prompt").orEmpty().take(12_000)
                        val cloudOnly = call.argument<Boolean>("cloudOnly") ?: false
                        if (prompt.isBlank()) {
                            result.error("EMPTY", "Nothing to send.", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val mode = if (cloudOnly) InferenceMode.ONLY_IN_CLOUD
                                else preferredMode()
                                val response = withModelFallback(
                                    mode, json = false,
                                    primaryMs = if (cloudOnly) 15_000L else 8_000L,
                                    fallbackMs = if (cloudOnly) 40_000L else 15_000L,
                                ) { it.generateContent(prompt) }
                                result.success(
                                    mapOf(
                                        "text" to response.text.orEmpty(),
                                        "source" to sourceLabel(response.inferenceSource),
                                    ),
                                )
                            } catch (e: Exception) {
                                result.error("AI_UNAVAILABLE", describe(e), null)
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun model(name: String, mode: InferenceMode, json: Boolean): GenerativeModel {
        val ai = Firebase.ai(backend = GenerativeBackend.googleAI())
        return if (json) {
            ai.generativeModel(
                modelName = name,
                generationConfig = generationConfig {
                    responseMimeType = "application/json"
                    responseSchema = intentSchema
                    temperature = 0f
                },
                onDeviceConfig = OnDeviceConfig(mode = mode, modelOption = nanoOption),
            )
        } else {
            ai.generativeModel(
                modelName = name,
                onDeviceConfig = OnDeviceConfig(mode = mode, modelOption = nanoOption),
            )
        }
    }

    private fun intentPrompt(text: String, today: String): String = """
        You read short commands from a snack factory floor operator. They speak
        English, Urdu, or Roman Urdu (Urdu in Latin letters). Extract the intent
        and slots as JSON. Do not invent values that were not said.
        Intents:
        - count_entries: how many entries were made (e.g. "aaj main ne kitni entries ki")
        - find_missing_entries: which scheduled readings are missing (e.g. "koi entry miss to nahi hui")
        - add_th_reading: record temperature and/or humidity for a section
          (e.g. "Peri Peri section ki humidity 45 dal do")
        - add_packing_entry: record a packing check (product, weight)
        - open_screen: open a sheet or screen (e.g. "Peri Peri ki sheet kholo")
        - daily_summary: a short report of today (e.g. "aaj ki report kya hai")
        - unknown: anything else
        Sections: chips, peri_peri (Peri Peri), nimko, wafer, chocolate.
        Urdu number words count, e.g. "paintalis" = 45, "pachees" = 25.
        Today is $today.
        Operator said: "$text"
    """.trimIndent()

    /**
     * Nano is only tried when this phone has reported it ready. On phones
     * without it (e.g. most mid-range devices) PREFER_ON_DEVICE spends time
     * probing the local model on every call before falling back, so those
     * phones go straight to the cloud.
     */
    @Volatile private var nanoReady = false

    private fun preferredMode(): InferenceMode =
        if (nanoReady) InferenceMode.PREFER_ON_DEVICE else InferenceMode.ONLY_IN_CLOUD

    private fun describe(e: Exception): String {
        val msg = "${e.javaClass.simpleName}: ${e.message.orEmpty()}".take(400)
        android.util.Log.w("PMA-AI", msg, e)
        return msg
    }

    private fun sourceLabel(source: InferenceSource?): String =
        if (source == InferenceSource.ON_DEVICE) "on-device" else "cloud"

    /** The on-device side of a Nano 4 model, for status, download and warm-up. */
    private fun nanoExtension() =
        model(cloudModelName, InferenceMode.PREFER_ON_DEVICE, json = false).onDeviceExtension
            ?: throw IllegalStateException("firebase-ai-ondevice is not linked")

    private suspend fun modelStatus(startDownload: Boolean): String {
        val label = try {
            val ext = nanoExtension()
            val status = ext.checkStatus()
            val wasReady = nanoReady
            nanoReady = status == OnDeviceModelStatus.AVAILABLE
            if (nanoReady && !wasReady) {
                nanoName = runCatching { ext.getModelName() }.getOrNull()
                // Load the model now so the first spoken command is fast.
                scope.launch { runCatching { ext.warmUp() } }
            }
            when (status) {
                OnDeviceModelStatus.AVAILABLE -> "available"
                OnDeviceModelStatus.DOWNLOADING -> "downloading"
                OnDeviceModelStatus.DOWNLOADABLE -> {
                    if (startDownload) startModelDownload()
                    "downloadable"
                }
                else -> "unavailable"
            }
        } catch (e: Exception) {
            android.util.Log.i("PMA-AI", "Nano 4 status unavailable: ${e.javaClass.simpleName}: ${e.message}")
            nanoReady = false
            "unavailable"
        }
        if (label != lastStatus) {
            lastStatus = label
            android.util.Log.i("PMA-AI", "on-device model ($nanoOption): $label ${nanoName.orEmpty()}")
            // Tell Dart, so the assistant routes to Nano without a restart.
            channel?.invokeMethod("statusChanged", mapOf("status" to label, "model" to nanoName))
        }
        return label
    }

    /** Fetch Gemini Nano 4 in the background; cloud answers until it is ready. */
    private fun startModelDownload() {
        if (download?.isActive == true) return
        download = scope.launch {
            try {
                nanoExtension().download().first { status ->
                    status is DownloadStatus.DownloadCompleted ||
                        status is DownloadStatus.DownloadFailed
                }
            } catch (_: Exception) {
                // Stay on cloud fallback.
            }
            modelStatus(startDownload = false)
        }
    }

    override fun onResume() {
        super.onResume()
        // AICore may have finished a download while the app was in the background.
        if (channel != null) scope.launch { modelStatus(startDownload = false) }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}
