package app.tunaa

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.BinaryCodec
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder

class MainActivity : FlutterActivity() {
    private lateinit var calls: MethodChannel
    private lateinit var audio: BasicMessageChannel<ByteBuffer>
    private val main = Handler(Looper.getMainLooper())
    private var microphone: Microphone? = null
    private var track: AudioTrack? = null
    private var pendingPermission: MethodChannel.Result? = null
    private val prefs: SharedPreferences by lazy { getSharedPreferences("tunaa", Context.MODE_PRIVATE) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        audio = BasicMessageChannel(messenger, "tunaa/audio", BinaryCodec.INSTANCE)
        calls = MethodChannel(messenger, "tunaa/native").also { it.setMethodCallHandler(::onCall) }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "micStatus" -> result.success(if (hasMic()) "granted" else "denied")
            "requestMic" -> requestMic(result)
            "start" -> start(result)
            "stop" -> {
                stopMicrophone()
                result.success(null)
            }
            "play" -> {
                play(call.argument<ByteArray>("samples")!!, call.argument<Int>("rate")!!)
                result.success(null)
            }
            "stopPlaying" -> {
                stopTrack()
                result.success(null)
            }
            "openSettings" -> {
                startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
                )
                result.success(null)
            }
            "openLink" -> {
                val uri = Uri.parse(call.arguments as String)
                val action = if (uri.scheme == "mailto") Intent.ACTION_SENDTO else Intent.ACTION_VIEW
                try {
                    startActivity(Intent(action, uri))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
            "load" -> result.success(HashMap(prefs.all))
            "save" -> {
                prefs.edit().putString(call.argument<String>("key"), call.argument<String>("value")).apply()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // ---- permission ----

    private fun hasMic() =
        checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun requestMic(result: MethodChannel.Result) {
        if (hasMic()) return result.success("granted")
        pendingPermission?.success("denied")
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MIC_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MIC_REQUEST) return
        val answer = when {
            hasMic() -> "granted"
            // Empty means the dialog was dismissed, not answered.
            grantResults.isEmpty() || shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO) -> "denied"
            else -> "blocked"
        }
        pendingPermission?.success(answer)
        pendingPermission = null
    }

    // ---- microphone ----

    private fun start(result: MethodChannel.Result) {
        if (!hasMic()) return result.error("permission", "Microphone not allowed", null)
        stopMicrophone()
        val record = openRecord() ?: return result.error("microphone", "Microphone unavailable", null)
        microphone = Microphone(record).also { it.start() }
        // Nobody wants the screen to go dark in the middle of tuning.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        result.success(record.sampleRate.toDouble())
    }

    private fun openRecord(): AudioRecord? {
        val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val raw = manager.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED) == "true"
        // Raw sources first: noise suppression eats ringing strings.
        val sources = listOfNotNull(
            if (raw) MediaRecorder.AudioSource.UNPROCESSED else null,
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC,
        )
        val native = manager.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)?.toIntOrNull() ?: 48000
        for (rate in listOf(native, 48000, 44100).distinct()) {
            for (source in sources) {
                try {
                    val min = AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_FLOAT)
                    if (min <= 0) continue
                    val record = AudioRecord(
                        source, rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_FLOAT,
                        maxOf(min, rate / 5 * Float.SIZE_BYTES),
                    )
                    if (record.state == AudioRecord.STATE_INITIALIZED) {
                        record.startRecording()
                        if (record.recordingState == AudioRecord.RECORDSTATE_RECORDING) return record
                    }
                    record.release()
                } catch (_: IllegalArgumentException) {
                } catch (_: IllegalStateException) {
                } catch (_: SecurityException) {
                    return null
                }
            }
        }
        return null
    }

    private inner class Microphone(private val record: AudioRecord) : Thread("tunaa-mic") {
        @Volatile private var running = true

        override fun run() {
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
            val chunk = FloatArray(record.sampleRate / 50)
            while (running) {
                val n = record.read(chunk, 0, chunk.size, AudioRecord.READ_BLOCKING)
                if (n < 0) break
                if (n == 0) continue
                val bytes = ByteBuffer.allocateDirect(n * Float.SIZE_BYTES).order(ByteOrder.nativeOrder())
                bytes.asFloatBuffer().put(chunk, 0, n)
                // Flutter reads up to the position of a direct buffer.
                bytes.position(n * Float.SIZE_BYTES)
                main.post { if (running) audio.send(bytes) }
            }
            record.release()
            // Still wanted, so the system took it away.
            if (running) main.post { if (running) calls.invokeMethod("microphoneLost", null) }
        }

        fun end() {
            running = false
            try {
                record.stop()
            } catch (_: IllegalStateException) {
            }
        }
    }

    private fun stopMicrophone() {
        microphone?.end()
        microphone = null
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    // ---- reference tone ----

    private fun play(pcm: ByteArray, rate: Int) {
        stopTrack()
        track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(rate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(pcm.size)
            .build()
            .also {
                it.write(pcm, 0, pcm.size)
                it.play()
            }
    }

    private fun stopTrack() {
        track?.release()
        track = null
    }

    override fun onDestroy() {
        stopMicrophone()
        stopTrack()
        super.onDestroy()
    }

    private companion object {
        const val MIC_REQUEST = 1
    }
}
