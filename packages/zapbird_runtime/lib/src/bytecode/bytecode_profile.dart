import 'package:zapbird_protocol/zapbird_protocol.dart';

/// The runtime for a project compiled to bytecode and run by the interpreter
/// inside a release build of the runner. Unlike the kernel profile it needs no
/// debug engine. The artifact also names the exact runner build it fits, since
/// the bytecode calls into that build's Flutter and bundled packages.
final bytecodeProfile = RuntimeDescriptor.fromJson({
  'id': bytecodeRuntimeId,
  'version': '0.1.0',
});

/// The function every bytecode artifact exposes as its entry.
const bytecodeEntryFunction = 'dynamicModuleEntrypoint';
