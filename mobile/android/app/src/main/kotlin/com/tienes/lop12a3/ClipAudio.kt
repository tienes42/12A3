package com.tienes.lop12a3

import android.app.Activity
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.DefaultGainProvider
import androidx.media3.common.audio.GainProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.AudioEncoderSettings
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/** Local audio only. The picker grants access to one document, never the whole library. */
@androidx.annotation.OptIn(UnstableApi::class)
class ClipAudio(private val activity: Activity) {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var export: Transformer? = null
    private var exportTimeout: Runnable? = null
    private var channel: MethodChannel? = null
    private val pickRequest = 4317

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "com.tienes.lop12a3/music").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "pick" -> {
                            if (pending != null) return@setMethodCallHandler result.error("busy", null, null)
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "audio/*"
                            }
                            activity.startActivityForResult(intent, pickRequest)
                            pending = result
                        }
                        "inspect" -> {
                            val file = inputFile(call, "path")
                            require(file.length() in 1L..16777216L)
                            background(result) {
                                val meta = MediaMetadataRetriever()
                                try {
                                    meta.setDataSource(file.path)
                                    require(meta.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes")
                                    meta.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLong() ?: 0L
                                } finally { meta.release() }
                            }
                        }
                        "mix" -> mix(call, result)
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("media", e.javaClass.simpleName, null)
                }
            }
        }
    }

    private fun inputFile(call: MethodCall, key: String): File {
        val file = File(requireNotNull(call.argument<String>(key))).canonicalFile
        val dir = requireNotNull(file.parentFile)
        require(dir.parentFile == activity.cacheDir.canonicalFile && dir.name.startsWith("a3-clip-"))
        require(file.isFile)
        return file
    }

    private fun background(result: MethodChannel.Result, work: () -> Any) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error(if (e is TooLarge) "size" else "media", null, null) }
            }
        }
    }

    private class TooLarge : Exception()

    fun onPicked(code: Int, resultCode: Int, data: Intent?): Boolean {
        if (code != pickRequest) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        background(result) {
            require(uri.scheme == "content")
            val resolver = activity.contentResolver
            val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
            val bytes = ByteArrayOutputStream()
            requireNotNull(resolver.openInputStream(uri)).use { stream ->
                val chunk = ByteArray(65536)
                while (true) {
                    val n = stream.read(chunk)
                    if (n < 0) break
                    if (bytes.size() + n > 16 * 1024 * 1024) throw TooLarge()
                    bytes.write(chunk, 0, n)
                }
            }
            mapOf("data" to bytes.toByteArray(), "name" to (name ?: "audio.mp3"))
        }
        return true
    }

    private fun gain(value: Float) = Effects(
        listOf(GainProcessor(DefaultGainProvider.Builder(value).build())), emptyList()
    )

    private fun mix(call: MethodCall, result: MethodChannel.Result) {
        if (export != null) return result.error("busy", null, null)
        val video = inputFile(call, "video")
        val music = inputFile(call, "music")
        val destination = File(video.parentFile, "mix.mp4")
        require(!destination.exists())
        val start = requireNotNull(call.argument<Number>("startMs")).toLong()
        val original = requireNotNull(call.argument<Double>("original")).toFloat()
        val bed = requireNotNull(call.argument<Double>("bed")).toFloat()
        require(start in 0L..299000L && original in 0f..1f && bed in 0f..1f)
        require(video.length() in 1L..4718592L)
        require(music.parentFile == video.parentFile && music.length() in 1L..16777216L)
        val source = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(video)))
            .setRemoveAudio(original == 0f)
            .apply { if (original > 0f) setEffects(gain(original)) }
            .build()
        val videoTypes = if (original > 0f) setOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)
            else setOf(C.TRACK_TYPE_VIDEO)
        val base = EditedMediaItemSequence.Builder(videoTypes).addItem(source).build()
        val track = MediaItem.Builder().setUri(Uri.fromFile(music))
            .setClippingConfiguration(MediaItem.ClippingConfiguration.Builder().setStartPositionMs(start).build())
            .build()
        val soundtrack = EditedMediaItem.Builder(track).setRemoveVideo(true).setEffects(gain(bed)).build()
        // A looping sequence stops at the end of the sole non-looping sequence, including silent videos.
        val loop = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
            .addItem(soundtrack).setIsLooping(true).build()
        val composition = Composition.Builder(base, loop).setTransmuxVideo(true).build()
        val encoder = DefaultEncoderFactory.Builder(activity)
            .setRequestedAudioEncoderSettings(AudioEncoderSettings.Builder().setBitrate(96000).build()).build()
        lateinit var transformer: Transformer
        transformer = Transformer.Builder(activity).setAudioMimeType(MimeTypes.AUDIO_AAC)
            .setEncoderFactory(encoder).addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    if (export !== transformer) return
                    finish()
                    result.success(null)
                }
                override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                    if (export !== transformer) return
                    finish()
                    result.error("mix", exportException.errorCodeName, null)
                }
            }).build()
        export = transformer
        try {
            val timeout = Runnable {
                if (export === transformer) {
                    finish()
                    runCatching { transformer.cancel() }
                    result.error("timeout", null, null)
                }
            }
            exportTimeout = timeout
            main.postDelayed(timeout, 90000L)
            transformer.start(composition, destination.path)
        } catch (e: Exception) {
            finish()
            throw e
        }
    }

    private fun finish() {
        export = null
        // A file picker or metadata check may be returning on this handler, too.
        exportTimeout?.let { main.removeCallbacks(it) }
        exportTimeout = null
    }

    fun close() {
        val current = export
        finish()
        runCatching { current?.cancel() }
        channel?.setMethodCallHandler(null)
        pending = null
        io.shutdownNow()
    }
}
