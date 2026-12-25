import 'package:zapbird_protocol/zapbird_protocol.dart';

/// Returns the rebuild instruction when the compiler and runner differ.
String? versionMismatch({
  required String runnerDartVersion,
  required String runnerFlutterVersion,
  required String runnerEngineRevision,
  required KernelBundleManifest manifest,
}) {
  final engine = runnerEngineRevision.toLowerCase();
  final expected = manifest.engineRevision.toLowerCase();
  final knownEngine = RegExp(r'^[a-f0-9]{10,40}$').hasMatch(engine);
  if (runnerDartVersion == manifest.dartVersion &&
      runnerFlutterVersion.isNotEmpty &&
      runnerFlutterVersion == manifest.flutterVersion &&
      knownEngine &&
      expected.startsWith(engine))
    return null;
  return 'Your computer compiled this project with Flutter '
      '${manifest.flutterVersion} (Dart ${manifest.dartVersion}, '
      'engine ${manifest.engineRevision}), but this Zapbird app was built '
      'with Flutter ${runnerFlutterVersion.isEmpty ? "unknown" : runnerFlutterVersion} '
      '(Dart $runnerDartVersion, engine ${engine.isEmpty ? "unknown" : engine}). '
      'Rebuild the app with the same Flutter SDK: run "flutter run" from '
      'apps/runner using the Flutter you use for the project.';
}

/// The Dart version in `Platform.version`, such as `3.11.5 (stable) (...)`.
String dartVersionOf(String platformVersion) =>
    platformVersion.split(' ').first;

/// The project cannot run on this app because its SDK is incompatible.
final class KernelVersionException implements Exception {
  const KernelVersionException(this.message);
  final String message;
  @override
  String toString() => message;
}
