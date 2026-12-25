package dev.zapbird.runner

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class KernelBundlePathTest {
    private val root = Files.createTempDirectory("zapbird-kernel").toFile()

    @After fun clean() { root.deleteRecursively() }

    private fun bundle(): File = File(root, "kernel/bundles/abc").apply {
        File(this, "flutter_assets").mkdirs()
        File(this, ".complete").writeText("complete")
        File(this, "flutter_assets/kernel_blob.bin").writeBytes(byteArrayOf(1))
    }

    @Test fun acceptsCompletedPrivateBundle() {
        val bundle = bundle()
        assertEquals(File(bundle, "flutter_assets").canonicalFile, KernelBundlePath.assets(root, bundle.path))
    }

    @Test fun rejectsOutsideStorage() {
        assertThrows(IllegalArgumentException::class.java) {
            KernelBundlePath.assets(root, root.path)
        }
    }

    @Test fun rejectsIncompleteBundle() {
        val bundle = bundle()
        File(bundle, ".complete").delete()
        assertThrows(IllegalArgumentException::class.java) {
            KernelBundlePath.assets(root, bundle.path)
        }
    }

    @Test fun rejectsMissingKernel() {
        val bundle = bundle()
        File(bundle, "flutter_assets/kernel_blob.bin").delete()
        assertThrows(IllegalArgumentException::class.java) {
            KernelBundlePath.assets(root, bundle.path)
        }
    }

    @Test fun rejectsEscapingSymlink() {
        val bundle = bundle()
        val kernel = File(bundle, "flutter_assets/kernel_blob.bin")
        kernel.delete()
        val outside = File(root, "outside.bin").apply { writeText("outside") }
        Files.createSymbolicLink(kernel.toPath(), outside.toPath())
        assertThrows(IllegalArgumentException::class.java) {
            KernelBundlePath.assets(root, bundle.path)
        }
    }
}
