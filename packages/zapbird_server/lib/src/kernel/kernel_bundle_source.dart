import 'package:zapbird_protocol/zapbird_protocol.dart';

/// What the development server needs to serve a compiled Flutter project.
abstract interface class KernelBundleSource {
  /// The last bundle that compiled, or null before the first build succeeds.
  Future<KernelBundleManifest?> currentManifest();

  /// The content of one file of the current bundle.
  Stream<List<int>> openFile(String digest);

  /// Incremental updates on top of the current bundle, or null before the
  /// first build succeeds.
  Future<KernelUpdateList?> updates();

  /// Waits until the updates differ from what the caller has, then returns
  /// them. [base] and [after] are the bundle and the last update the caller
  /// applied, [failed] whether it last saw a build error, and [epoch] the last
  /// restart it acted on. It returns the
  /// current state after [timeout] even if nothing changed. This lets a runner
  /// learn of a save the moment it is compiled, without asking over and over.
  Future<KernelUpdateList?> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
    required Duration timeout,
  });

  /// The content of one incremental update.
  Stream<List<int>> openUpdate(String digest);

  /// Builds a new bundle from the current source. A runner that could not
  /// apply an update asks for this, then downloads the new bundle.
  Future<void> rebase();

  PreviewStatus get status;
}
