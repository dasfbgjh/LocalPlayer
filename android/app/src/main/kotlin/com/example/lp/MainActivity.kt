package com.example.lp

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaMetadataRetriever
import android.media.audiofx.Equalizer
import android.media.audiofx.Visualizer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.provider.Settings
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sqrt

class MainActivity : AudioServiceActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.example.lp/audio_spectrum/methods"
        private const val EVENT_CHANNEL = "com.example.lp/audio_spectrum/events"
        private const val MEDIA_CHANNEL = "com.example.lp/media/methods"
        private const val PLAYER_CHANNEL = "com.example.lp/player/methods"
        private const val EQUALIZER_CHANNEL = "com.example.lp/equalizer/methods"
        private const val DEFAULT_BAND_COUNT = 36
        private const val MIN_FREQ = 60.0
        private const val MAX_FREQ = 16000.0

        // 以各频段长期平均值作为中点做归一化，偏差超过该范围即视为满格/归零
        private const val RANGE_DB = 24.0

        // 长期平均值的滑动系数：越小越稳定，越大越跟手
        private const val AVG_ALPHA = 0.06

        // 噪声门：低于该能量视为静音，避免把底噪放大成满格
        private const val GATE_FLOOR_DB = 10.0
        private const val GATE_FULL_DB = 26.0

        // 刚挂上 Visualizer 的前几帧只用来建立各频段的长期均值，期间不发送数据，
        // 让界面继续显示占位动画；否则这几帧的取值会是一排 0，
        // 表现为"频谱先回落到 0 再跳起来"
        private const val WARMUP_FRAMES = 8

        // 预热音效链用的静音音轨参数
        private const val PRIME_SAMPLE_RATE = 44100
        private const val PRIME_DURATION_MS = 150L
    }

    private var visualizer: Visualizer? = null
    private var eventSink: EventChannel.EventSink? = null
    private var smoothed: FloatArray? = null
    private var bandAverage: DoubleArray? = null
    private var bandCount = DEFAULT_BAND_COUNT
    private var activeSessionId = 0
    private var warmupFrames = 0

    private var equalizer: Equalizer? = null
    private var equalizerSessionId = 0
    private var equalizerThread: HandlerThread? = null
    private var equalizerHandler: Handler? = null
    // 已经用静音音轨预热过音效链的会话 id，避免重复预热
    private var equalizerPrimedSessionId = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val sessionId = call.argument<Int>("sessionId") ?: 0
                        val bands = call.argument<Int>("bandCount") ?: DEFAULT_BAND_COUNT
                        result.success(startVisualizer(sessionId, bands))
                    }

                    "stop" -> {
                        stopVisualizer()
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "audioMetadata" -> {
                        val path = call.argument<String>("path")
                        // 读取标签同样需要解析文件，放到后台线程避免阻塞界面
                        Thread {
                            val metadata = readAudioMetadata(path)
                            runOnUiThread { result.success(metadata) }
                        }.start()
                    }

                    "audioArtwork" -> {
                        val path = call.argument<String>("path")
                        val size = call.argument<Int>("size") ?: 320
                        Thread {
                            val bytes = readAudioArtwork(path, size)
                            runOnUiThread { result.success(bytes) }
                        }.start()
                    }

                    "videoMetadata" -> {
                        val path = call.argument<String>("path")
                        Thread {
                            val metadata = readVideoMetadata(path)
                            runOnUiThread { result.success(metadata) }
                        }.start()
                    }

                    "videoThumbnail" -> {
                        val path = call.argument<String>("path")
                        val width = call.argument<Int>("width") ?: 480
                        val height = call.argument<Int>("height") ?: 270
                        // 抽帧属于耗时操作，放到后台线程避免阻塞列表滚动
                        Thread {
                            val bytes = loadVideoThumbnail(path, width, height)
                            runOnUiThread { result.success(bytes) }
                        }.start()
                    }

                    "imageSize" -> {
                        val path = call.argument<String>("path")
                        // 只读取图片头信息，同样放到后台线程
                        Thread {
                            val metadata = readImageSize(path)
                            runOnUiThread { result.success(metadata) }
                        }.start()
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PLAYER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getBrightness" -> result.success(getBrightness())

                    "setBrightness" -> {
                        val value = call.argument<Double>("value")
                        if (value == null) {
                            result.error("BAD_ARGS", "value is required", null)
                        } else {
                            setBrightness(value)
                            result.success(true)
                        }
                    }

                    "getVolume" -> result.success(getVolume())

                    "setVolume" -> {
                        val value = call.argument<Double>("value")
                        if (value == null) {
                            result.error("BAD_ARGS", "value is required", null)
                        } else {
                            setVolume(value)
                            result.success(true)
                        }
                    }

                    "canBindAudioService" -> result.success(canBindAudioService())

                    // 播放中按返回键时把整个任务移到后台，而不是结束 Activity，
                    // 这样播放不中断，用户再次进入时仍停留在原来的页面
                    "moveToBackground" -> {
                        moveTaskToBack(true)
                        result.success(true)
                    }

                    // 视频播放期间保持屏幕常亮，避免系统超时后自动息屏变暗
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setKeepScreenOn(enabled)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }

        // 均衡器由原生侧自己管理：just_audio 会在会话建立时按当时的 enabled 状态
        // 立刻启用原生效果，那一刻各频段还是设备默认值（部分 ROM 是带增益的厂商预设），
        // 于是首次播放开头会出现一瞬间的大音量。这里改为先写增益、再启用。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EQUALIZER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setEqualizer" -> {
                        val sessionId = call.argument<Int>("sessionId") ?: 0
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val gains = (call.argument<List<*>>("gains") ?: emptyList<Any>())
                            .mapNotNull { (it as? Number)?.toDouble() }
                        val prime = call.argument<Boolean>("prime") ?: false
                        val handler = ensureEqualizerHandler()
                        handler.post {
                            val applied = applyEqualizer(sessionId, enabled, gains, prime)
                            runOnUiThread { result.success(applied) }
                        }
                    }

                    "clearEqualizer" -> {
                        val handler = ensureEqualizerHandler()
                        handler.post {
                            releaseEqualizer()
                            runOnUiThread { result.success(true) }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    // 部分 ROM 会拦截 MediaBrowserService 的绑定（bindService 直接返回 false），
    // 这种情况下系统媒体控制不可用，只能回退到纯本地播放
    private fun canBindAudioService(): Boolean {
        val intent = android.content.Intent("android.media.browse.MediaBrowserService")
        intent.component = android.content.ComponentName(
            this,
            "com.ryanheise.audioservice.AudioService",
        )
        val connection = object : android.content.ServiceConnection {
            override fun onServiceConnected(
                name: android.content.ComponentName?,
                service: android.os.IBinder?,
            ) = Unit

            override fun onServiceDisconnected(name: android.content.ComponentName?) = Unit
        }
        val bound = try {
            // 不带 BIND_AUTO_CREATE，只探测系统是否允许建立绑定，不会真的拉起服务
            bindService(intent, connection, 0)
        } catch (e: Exception) {
            false
        }
        if (bound) {
            try {
                unbindService(connection)
            } catch (e: Exception) {
                // 已解绑
            }
        }
        return bound
    }

    // 只调整当前窗口亮度，不改系统设置，退出页面后自动恢复
    private fun getBrightness(): Double {
        val attribute = window.attributes.screenBrightness
        if (attribute >= 0f) return attribute.toDouble().coerceIn(0.0, 1.0)

        val system = try {
            Settings.System.getInt(
                contentResolver,
                Settings.System.SCREEN_BRIGHTNESS,
            )
        } catch (e: Exception) {
            128
        }
        return (system / 255.0).coerceIn(0.0, 1.0)
    }

    private fun setBrightness(value: Double) {
        val level = value.coerceIn(0.0, 1.0).toFloat()
        runOnUiThread {
            val attribute = window.attributes
            // 0 会让窗口全黑，留一点下限保证画面仍可见
            attribute.screenBrightness = if (level < 0.02f) 0.02f else level
            window.attributes = attribute
        }
    }

    // 只给当前窗口加 FLAG_KEEP_SCREEN_ON，不改系统休眠设置；
    // 窗口不可见（如退到后台）时该标记自然失效，无需额外处理
    private fun setKeepScreenOn(enabled: Boolean) {
        runOnUiThread {
            if (enabled) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
    }

    private fun audioManager(): AudioManager =
        getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private fun getVolume(): Double {
        val manager = audioManager()
        val maxIndex = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (maxIndex <= 0) return 0.0
        val index = manager.getStreamVolume(AudioManager.STREAM_MUSIC)
        return (index.toDouble() / maxIndex).coerceIn(0.0, 1.0)
    }

    private fun setVolume(value: Double) {
        val manager = audioManager()
        val maxIndex = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (maxIndex <= 0) return
        val index = (value.coerceIn(0.0, 1.0) * maxIndex)
            .roundToInt()
            .coerceIn(0, maxIndex)
        manager.setStreamVolume(AudioManager.STREAM_MUSIC, index, 0)
    }

    private fun loadVideoThumbnail(path: String?, width: Int, height: Int): ByteArray? {
        if (path.isNullOrEmpty()) return null

        val retriever = MediaMetadataRetriever()
        return try {
            if (path.startsWith("content://")) {
                retriever.setDataSource(this, Uri.parse(path))
            } else {
                retriever.setDataSource(path)
            }

            val frame = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(
                    1_000_000L,
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    width,
                    height
                )
            } else {
                retriever.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            } ?: return null

            val scaled = if (frame.width > width && frame.height > height) {
                Bitmap.createScaledBitmap(frame, width, height, true)
            } else {
                frame
            }

            val out = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 78, out)
            if (scaled !== frame) scaled.recycle()
            frame.recycle()
            out.toByteArray()
        } catch (e: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败时忽略
            }
        }
    }

    // 统一创建 MediaMetadataRetriever，同时支持本地路径与 content:// 两种来源
    private fun openRetriever(path: String?): MediaMetadataRetriever? {
        if (path.isNullOrEmpty()) return null
        val retriever = MediaMetadataRetriever()
        return try {
            if (path.startsWith("content://")) {
                retriever.setDataSource(this, Uri.parse(path))
            } else {
                retriever.setDataSource(path)
            }
            retriever
        } catch (e: Exception) {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败时忽略
            }
            null
        }
    }

    // 读取音频标签，失败时返回 null 由 Dart 侧回退到文件名
    private fun readAudioMetadata(path: String?): Map<String, Any?>? {
        val retriever = openRetriever(path) ?: return null
        return try {
            mapOf(
                "title" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_TITLE
                ) ?: ""),
                "artist" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_ARTIST
                ) ?: ""),
                "album" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_ALBUM
                ) ?: ""),
                "duration" to (
                    retriever.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_DURATION
                    )?.toLongOrNull() ?: 0L
                ),
                // 码率与采样率用于详情页展示音质，部分格式取不到时记 0 由 Dart 侧估算兜底
                "bitrate" to (
                    retriever.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_BITRATE
                    )?.toLongOrNull() ?: 0L
                ),
                "sampleRate" to (
                    retriever.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_SAMPLERATE
                    )?.toLongOrNull() ?: 0L
                )
            )
        } catch (e: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败时忽略
            }
        }
    }

    // 读取内嵌封面并按最长边缩放到 maxSize，避免大图占用内存
    private fun readAudioArtwork(path: String?, maxSize: Int): ByteArray? {
        val retriever = openRetriever(path) ?: return null
        return try {
            val picture = retriever.embeddedPicture ?: return null
            compressScaledBitmap(picture, maxSize)
        } catch (e: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败时忽略
            }
        }
    }

    private fun compressScaledBitmap(data: ByteArray, maxSize: Int): ByteArray? {
        val limit = if (maxSize < 64) 64 else maxSize

        val bounds = BitmapFactory.Options()
        bounds.inJustDecodeBounds = true
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        // 采样率按 2 的幂递减，先把大图缩到接近目标尺寸再精确缩放
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= limit &&
            bounds.outHeight / (sample * 2) >= limit
        ) {
            sample *= 2
        }

        val options = BitmapFactory.Options()
        options.inSampleSize = sample
        val bitmap = BitmapFactory.decodeByteArray(data, 0, data.size, options)
            ?: return null

        val longest = max(bitmap.width, bitmap.height)
        val scaled = if (longest > limit) {
            val ratio = limit.toFloat() / longest
            Bitmap.createScaledBitmap(
                bitmap,
                max(1, (bitmap.width * ratio).roundToInt()),
                max(1, (bitmap.height * ratio).roundToInt()),
                true
            )
        } else {
            bitmap
        }

        return try {
            val out = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 86, out)
            out.toByteArray()
        } catch (e: Exception) {
            null
        } finally {
            if (scaled !== bitmap) scaled.recycle()
            bitmap.recycle()
        }
    }

    // 读取视频时长与分辨率，供列表展示使用
    private fun readVideoMetadata(path: String?): Map<String, Any?>? {
        val retriever = openRetriever(path) ?: return null
        return try {
            mapOf(
                "duration" to (
                    retriever.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_DURATION
                    )?.toLongOrNull() ?: 0L
                ),
                "width" to (
                    retriever.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
                    )?.toIntOrNull() ?: 0
                ),
                "height" to (
                    retriever.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
                    )?.toIntOrNull() ?: 0
                )
            )
        } catch (e: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败时忽略
            }
        }
    }

    // 读取图片宽高，仅解析头部信息，避免把整张大图读进内存
    private fun readImageSize(path: String?): Map<String, Any?>? {
        if (path.isNullOrEmpty()) return null
        return try {
            val options = BitmapFactory.Options()
            options.inJustDecodeBounds = true
            if (path.startsWith("content://")) {
                contentResolver.openInputStream(Uri.parse(path))?.use { stream ->
                    BitmapFactory.decodeStream(stream, null, options)
                }
            } else {
                BitmapFactory.decodeFile(path, options)
            }
            mapOf(
                "width" to options.outWidth,
                "height" to options.outHeight
            )
        } catch (e: Exception) {
            null
        }
    }

    // 均衡器的原生调用统一放到独立线程串行执行：
    // 既避免在主线程创建音效造成卡顿，也保证"先写增益、再启用"的顺序不被打乱
    private fun ensureEqualizerHandler(): Handler {
        equalizerHandler?.let { return it }
        val thread = HandlerThread("lp-equalizer").also { it.start() }
        val handler = Handler(thread.looper)
        equalizerThread = thread
        equalizerHandler = handler
        return handler
    }

    private fun applyEqualizer(
        sessionId: Int,
        enabled: Boolean,
        gains: List<Double>,
        prime: Boolean,
    ): Boolean {
        if (sessionId <= 0) {
            releaseEqualizer()
            return false
        }

        // 会话变化后旧的效果已经失效，必须按新会话重建
        if (equalizer != null && equalizerSessionId != sessionId) {
            releaseEqualizer()
        }

        val effect = equalizer ?: createEqualizer(sessionId) ?: return false

        return try {
            val range = effect.bandLevelRange
            val minLevel = range[0].toInt()
            val maxLevel = range[1].toInt()
            val count = effect.numberOfBands.toInt()
            for (i in 0 until count) {
                val gainDb = if (i < gains.size) gains[i] else 0.0
                // 界面上的增益单位是 dB，设备频段电平单位是毫贝（1dB = 1000）
                val level = (gainDb * 1000.0).roundToInt().coerceIn(minLevel, maxLevel)
                effect.setBandLevel(i.toShort(), level.toShort())
            }
            // 增益全部写完之后才启用：此时设备默认预设（部分 ROM 带增益）已被覆盖，
            // 因此不会出现启用瞬间的大音量。已经处于目标状态时不重复设置，
            // 避免播放过程中再次触发音效链的重新初始化
            if (effect.enabled != enabled) {
                effect.enabled = enabled
            }
            // 首次出声前先把音效链挂到会话上预热一次，见 primeEqualizer 说明
            if (enabled && prime && equalizerPrimedSessionId != sessionId) {
                equalizerPrimedSessionId = sessionId
                primeEqualizer(sessionId)
            }
            true
        } catch (e: Exception) {
            releaseEqualizer()
            false
        }
    }

    // 首次出声前，用一条静音音轨把音效链先挂到会话上。
    // 本机均衡器实现带 "volume mgmt: implements control" 标志，音效链刚挂到音频轨道时
    // 链上的音量还没和系统媒体音量同步，开头几帧会按满音量输出，听起来就是一瞬间的大音量；
    // 等实例初始化完成后音量才对齐，所以第二次播放起就正常。
    // 这里提前用静音音轨完成"挂链 + 音量同步"，用户真正播放时第一帧就是正常音量。
    private fun primeEqualizer(sessionId: Int): Boolean {
        var track: AudioTrack? = null
        return try {
            val minBuffer = AudioTrack.getMinBufferSize(
                PRIME_SAMPLE_RATE,
                AudioFormat.CHANNEL_OUT_STEREO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            if (minBuffer <= 0) return false
            val bufferSize = minBuffer * 2
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            val format = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(PRIME_SAMPLE_RATE)
                .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                .build()
            // 指定会话 id，让音效链立刻挂到这条音轨上
            track = AudioTrack(
                attributes,
                format,
                bufferSize,
                AudioTrack.MODE_STREAM,
                sessionId,
            )
            if (track.state != AudioTrack.STATE_INITIALIZED) {
                return false
            }
            val silence = ShortArray(bufferSize / 2)
            track.play()
            val deadline = SystemClock.uptimeMillis() + PRIME_DURATION_MS
            while (SystemClock.uptimeMillis() < deadline) {
                track.write(silence, 0, silence.size)
            }
            track.stop()
            true
        } catch (e: Exception) {
            false
        } finally {
            try {
                track?.release()
            } catch (e: Exception) {
                // 释放失败忽略
            }
        }
    }

    private fun createEqualizer(sessionId: Int): Equalizer? {
        val created = try {
            Equalizer(0, sessionId)
        } catch (e: Exception) {
            // 部分设备在会话还没有音频轨道时不允许创建音效
            null
        } ?: return null

        // 新建的效果默认关闭，这里再显式关闭一次，
        // 确保写增益的过程中不会用设备默认预设处理音频
        try {
            created.enabled = false
        } catch (e: Exception) {
            // 忽略，后续写增益失败会统一释放
        }
        equalizer = created
        equalizerSessionId = sessionId
        return created
    }

    private fun releaseEqualizer() {
        try {
            equalizer?.let {
                it.enabled = false
                it.release()
            }
        } catch (e: Exception) {
            // 释放失败时忽略，避免影响后续重建
        }
        equalizer = null
        equalizerSessionId = 0
        equalizerPrimedSessionId = 0
    }

    private fun startVisualizer(sessionId: Int, bands: Int): Boolean {
        if (sessionId <= 0) return false

        val requestedBands = max(1, bands)
        // 同一会话且频段数没变时直接复用，避免暂停/恢复、重复下发时反复创建音效；
        // Activity 重建后这些字段会被重置，所以这里会重新创建
        if (visualizer != null && activeSessionId == sessionId && bandCount == requestedBands) {
            return true
        }

        stopVisualizer()
        bandCount = requestedBands
        smoothed = FloatArray(bandCount)
        // 用 -1 表示"均值尚未建立"，避免和真实的 0 dB 混淆
        bandAverage = DoubleArray(bandCount) { -1.0 }
        warmupFrames = WARMUP_FRAMES

        return try {
            val vis = Visualizer(sessionId)
            try {
                val captureSize = Visualizer.getCaptureSizeRange()[1]
                if (vis.setCaptureSize(captureSize) != Visualizer.SUCCESS) {
                    throw IllegalStateException("setCaptureSize failed")
                }
                val listener = object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(
                        visualizer: Visualizer?,
                        waveform: ByteArray?,
                        samplingRate: Int
                    ) {
                    }

                    override fun onFftDataCapture(
                        visualizer: Visualizer?,
                        fft: ByteArray?,
                        samplingRate: Int
                    ) {
                        if (fft == null) return
                        emitBands(fft, samplingRate)
                    }
                }
                if (vis.setDataCaptureListener(
                        listener,
                        Visualizer.getMaxCaptureRate(),
                        false,
                        true
                    ) != Visualizer.SUCCESS
                ) {
                    throw IllegalStateException("setDataCaptureListener failed")
                }
                // 部分 ROM 在会话还没有音频轨道时会拒绝启用，需要让 Dart 侧知道失败并重试
                if (vis.setEnabled(true) != Visualizer.SUCCESS) {
                    throw IllegalStateException("setEnabled failed")
                }
            } catch (e: Exception) {
                try {
                    vis.release()
                } catch (_: Exception) {
                    // 释放失败时忽略
                }
                throw e
            }

            visualizer = vis
            activeSessionId = sessionId
            true
        } catch (e: Exception) {
            visualizer = null
            activeSessionId = 0
            smoothed = null
            bandAverage = null
            false
        }
    }

    private fun stopVisualizer() {
        try {
            visualizer?.let {
                it.setEnabled(false)
                it.release()
            }
        } catch (e: Exception) {
            // 释放失败时忽略，避免影响后续重建
        }
        visualizer = null
        activeSessionId = 0
        smoothed = null
        bandAverage = null
        warmupFrames = 0
    }

    private fun emitBands(fft: ByteArray, samplingRate: Int) {
        val levels = smoothed ?: return
        val averages = bandAverage ?: return
        val binCount = fft.size / 2
        if (binCount <= 2) return

        // 注意：Visualizer 回调给出的采样率单位是毫赫兹（mHz），
        // 例如 44100Hz 会传成 44100000，直接当 Hz 使用会让所有频段
        // 都映射到第 1 个频点，从而显示成完全等高的一排柱子
        val rateHz = when {
            samplingRate <= 0 -> 44100.0
            samplingRate >= 1_000_000 -> samplingRate / 1000.0
            else -> samplingRate.toDouble()
        }

        val nyquist = rateHz / 2.0
        // 低采样率链路（8k/16k、部分蓝牙）的奈奎斯特频率可能低于 MAX_FREQ，
        // 此时右侧频段会全部挤到同一个最高频点，显示成一排等高柱
        val maxFreq = min(MAX_FREQ, nyquist * 0.9)
        if (maxFreq <= MIN_FREQ * 1.5) return
        val ratio = maxFreq / MIN_FREQ

        // FFT 数组布局：索引 0 为直流分量，索引 1 为奈奎斯特分量，
        // 其后按 (实部, 虚部) 成对排列，第 i 个频点位于 2*i 与 2*i+1
        val magnitudes = DoubleArray(binCount)
        for (i in 1 until binCount - 1) {
            val real = fft[2 * i].toInt()
            val imag = fft[2 * i + 1].toInt()
            magnitudes[i] = sqrt((real * real + imag * imag).toDouble())
        }

        // 启动前几帧只建立均值，输出静默数据，避免首帧整排柱子跳到半高
        val warming = warmupFrames > 0
        if (warming) warmupFrames--

        for (b in 0 until bandCount) {
            val lowFreq = MIN_FREQ * ratio.pow(b.toDouble() / bandCount)
            val highFreq = MIN_FREQ * ratio.pow((b + 1).toDouble() / bandCount)
            val lowBin = lowFreq / nyquist * binCount
            val highBin = highFreq / nyquist * binCount

            val magnitude = if (highBin - lowBin >= 1.0) {
                // 宽频段：按重叠权重求平均，避免只取单个频点时噪声跳动过大
                val startBin = lowBin.toInt().coerceIn(1, binCount - 2)
                val endBin = highBin.toInt().coerceIn(startBin, binCount - 2)
                var weighted = 0.0
                var weight = 0.0
                for (i in startBin..endBin) {
                    val overlap = min(highBin, i + 1.0) - max(lowBin, i.toDouble())
                    val w = if (overlap > 0.0) overlap else if (i == startBin) 1.0 else 0.0
                    weighted += magnitudes[i] * w
                    weight += w
                }
                if (weight > 0.0) weighted / weight else 0.0
            } else {
                // 窄频段（低频段宽度不足一个频点）：在频段的几何中心做亚频点线性插值。
                // 只按区间取整会让相邻低频段落在同一个频点上，左侧显示成完全等高的阶梯
                val centerBin = sqrt(lowFreq * highFreq) / nyquist * binCount
                val index = centerBin.toInt().coerceIn(1, binCount - 2)
                val fraction = (centerBin - index).coerceIn(0.0, 1.0)
                magnitudes[index] * (1.0 - fraction) + magnitudes[index + 1] * fraction
            }

            val db = 20.0 * log10(magnitude + 1.0)

            // 噪声门：低于该能量视为静音，避免把底噪放大成满格
            val gate = ((db - GATE_FLOOR_DB) / (GATE_FULL_DB - GATE_FLOOR_DB))
                .coerceIn(0.0, 1.0)

            // 静音时 db 接近 0，此时不能更新长期均值：
            // 否则静音几秒后均值被拉到 0，重新出声时所有柱子会先顶到满格再回落
            if (gate > 0.0) {
                averages[b] = when {
                    averages[b] < 0.0 -> db
                    warming -> averages[b] * 0.5 + db * 0.5
                    else -> averages[b] * (1.0 - AVG_ALPHA) + db * AVG_ALPHA
                }
            }

            // 以长期平均值为中点：低于平均就变矮、高于平均就变高，
            // 这样每根柱子都在中间位置上下摆动，而不是各自顶到满格
            val normalized = if (averages[b] < 0.0) {
                0.0
            } else {
                (0.5 + (db - averages[b]) / RANGE_DB).coerceIn(0.0, 1.0)
            }
            val target = (normalized * gate).toFloat()

            val previous = levels[b]
            levels[b] = if (target > previous) {
                previous + (target - previous) * 0.85f
            } else {
                previous * 0.55f + target * 0.45f
            }
        }

        // 预热期间以及音频还没有真正出声时（各频段都低于噪声门、长期均值尚未建立）
        // 不发送数据：此时算出来的是一排 0，发出去会让界面从占位动画突然掉到 0，
        // 等第一帧有效数据再接管，视觉上是直接跳到正常高度
        if (warming) return
        var baselineReady = false
        for (b in 0 until bandCount) {
            if (averages[b] >= 0.0) {
                baselineReady = true
                break
            }
        }
        if (!baselineReady) return

        val snapshot = ArrayList<Double>(bandCount)
        for (b in 0 until bandCount) {
            snapshot.add(levels[b].toDouble())
        }

        // Visualizer 的采集回调本身就 post 在创建它的主线程 Handler 上，
        // 这里直接下发，省掉一次多余的线程切换
        eventSink?.success(snapshot)
    }

    override fun onDestroy() {
        stopVisualizer()
        equalizerHandler?.let { handler ->
            handler.post { releaseEqualizer() }
            // quitSafely 会先处理已排队的释放任务再退出线程
            equalizerThread?.quitSafely()
        }
        equalizerHandler = null
        equalizerThread = null
        super.onDestroy()
    }
}