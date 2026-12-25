package dev.zapbird.runner

import java.io.File

internal object KernelBundlePath {
    fun assets(root: File, path: String): File {
        val bundle = File(path).canonicalFile
        val allowed = File(root, "kernel/bundles").canonicalFile
        require(bundle.parentFile == allowed) { "Bundle is outside preview storage" }
        require(File(bundle, ".complete").isFile) { "Bundle is incomplete" }
        val assets = File(bundle, "flutter_assets").canonicalFile
        require(assets.parentFile == bundle) { "Invalid asset directory" }
        val kernel = File(assets, "kernel_blob.bin")
        require(kernel.isFile && kernel.length() > 0 && kernel.canonicalFile.parentFile == assets) {
            "Kernel is missing or invalid"
        }
        return assets
    }
}
