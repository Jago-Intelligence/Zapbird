import 'dart:developer' as developer;
import 'dart:isolate';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// Where this process's VM service is and which isolate is the runner's, as
/// the computer needs them to collect the project's output. Null when there is
/// no VM service, for example in a release build.
Future<KernelAttachRequest?> currentAttachRequest() async {
  try {
    final uri = (await developer.Service.getInfo()).serverUri;
    if (uri == null) return null;
    return KernelAttachRequest.fromJson({
      'schemaVersion': 1,
      'vmService': uri.toString(),
      'runnerIsolate': developer.Service.getIsolateId(Isolate.current),
    });
  } on Object {
    return null;
  }
}
