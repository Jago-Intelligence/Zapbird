package dev.zapbird.runner

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var kernelHost: KernelHost? = null
    private var keyBridge: KeyBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        kernelHost = KernelHost(this, flutterEngine.dartExecutor.binaryMessenger)
        keyBridge = KeyBridge(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        kernelHost?.dispose()
        kernelHost = null
        keyBridge?.dispose()
        keyBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
