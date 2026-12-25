import 'package:zapbird_protocol/zapbird_protocol.dart';

/// The runtime a runner needs to start a compiled Flutter project: the Flutter
/// engine in a mode that loads a kernel program, plus whatever native modules
/// the runner was built with. Changes when the bundle format or the host
/// contract changes.
final kernelProfile = RuntimeDescriptor.fromJson({
  'id': 'zapbird_kernel',
  'version': '0.1.0',
});
