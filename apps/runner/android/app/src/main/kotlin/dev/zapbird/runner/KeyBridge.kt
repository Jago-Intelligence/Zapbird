package dev.zapbird.runner

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class KeyBridge(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "dev.zapbird/keys")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "googleMaps") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            result.error(
                "unsupported_on_android",
                "Google Maps on Android reads its key from the app manifest, so the runner cannot take it at start.",
                null,
            )
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)
}
