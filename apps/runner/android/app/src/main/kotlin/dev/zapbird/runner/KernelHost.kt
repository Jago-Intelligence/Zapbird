package dev.zapbird.runner

import android.content.Intent
import android.content.pm.ApplicationInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class KernelHost(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "dev.zapbird/kernel_host")
    private var engine: FlutterEngine? = null
    private var path: String? = null
    private var disposed = false
    private var closing = false
    private var presenting = false
    var screen: KernelPreviewActivity? = null
    var error: String? = null
        private set

    init {
        channel.setMethodCallHandler(::handle)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (disposed || closing) {
            result.error("busy", "Preview is closing", null)
            return
        }
        try {
            when (call.method) {
                "launch" -> {
                    check(activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
                        "Kernel previews require a debug runner"
                    }
                    val requested = requireNotNull(call.argument<String>("path"))
                    val assets = KernelBundlePath.assets(activity.filesDir, requested)
                    if (path != assets.path || call.argument<Boolean>("force") == true) {
                        stop {
                            if (disposed) {
                                result.error("closed", "Runner was closed", null)
                                return@stop
                            }
                            try {
                                val next = FlutterEngine(activity.applicationContext)
                                try {
                                    next.dartExecutor.executeDartEntrypoint(
                                        DartExecutor.DartEntrypoint(assets.path, "main"),
                                    )
                                } catch (failure: Exception) {
                                    next.destroy()
                                    throw failure
                                }
                                engine = next
                                path = assets.path
                                FlutterEngineCache.getInstance().put(ENGINE_ID, next)
                                if (call.argument<Boolean>("present") != false) show()
                                result.success(null)
                            } catch (failure: Exception) {
                                stop {
                                    result.error("engine_failed", "Preview could not start", null)
                                }
                            }
                        }
                    } else {
                        if (call.argument<Boolean>("present") != false) show()
                        result.success(null)
                    }
                }
                "show" -> { show(); result.success(null) }
                "close" -> stop { result.success(null) }
                "showError" -> {
                    error = call.argument<String>("message")?.take(16000)
                    screen?.renderError()
                    result.success(null)
                }
                "hideError" -> {
                    error = null
                    screen?.renderError()
                    result.success(null)
                }
                "notify" -> {
                    screen?.notify(call.argument<String>("message").orEmpty().take(1000))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (failure: Exception) {
            result.error("invalid_preview", "Preview unavailable or invalid", null)
        }
    }

    private fun show() {
        check(engine != null) { "No preview" }
        if (screen != null || presenting) return
        active = this
        val intent = FlutterActivity.CachedEngineIntentBuilder(
            KernelPreviewActivity::class.java, ENGINE_ID,
        ).destroyEngineWithActivity(false).build(activity)
        intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        presenting = true
        try {
            activity.startActivity(intent)
        } catch (failure: Exception) {
            presenting = false
            throw failure
        }
    }

    fun attached(owner: KernelPreviewActivity) {
        screen = owner
        presenting = false
        if (closing) owner.finish()
    }

    fun hidden(owner: KernelPreviewActivity) {
        if (screen !== owner) return
        screen = null
        val completion = afterHidden
        afterHidden = null
        if (completion != null) completion() else channel.invokeMethod("closed", null)
    }

    fun restart() = channel.invokeMethod("restart", null)

    private var afterHidden: (() -> Unit)? = null

    private fun stop(completion: () -> Unit) {
        if (closing) {
            val previous = afterHidden
            afterHidden = { previous?.invoke(); completion() }
            return
        }
        closing = true
        val finish = {
            FlutterEngineCache.getInstance().remove(ENGINE_ID)
            engine?.destroy()
            engine = null
            path = null
            error = null
            if (active === this) active = null
            closing = false
            completion()
        }
        val current = screen
        if (current == null && !presenting) finish() else {
            afterHidden = finish
            current?.finish()
        }
    }

    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        stop {}
    }

    companion object {
        const val ENGINE_ID = "dev.zapbird.project"
        var active: KernelHost? = null
            private set
    }
}
