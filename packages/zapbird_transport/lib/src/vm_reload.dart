import 'dart:async';
import 'vm_service_client.dart';

/// How applying an update went. [reason] says what failed, so it can be shown
/// and reported. [unreachable] means the VM service could not be connected to
/// at all, as opposed to refusing the change.
final class ReloadResult {
  const ReloadResult.success([this.isolateId])
    : ok = true,
      reason = null,
      unreachable = false;
  const ReloadResult.failure(String this.reason, {this.unreachable = false})
    : ok = false,
      isolateId = null;
  final bool ok;
  final String? reason;
  final bool unreachable;

  /// The isolate that was reloaded, so the next reload can skip the search.
  final String? isolateId;
}

/// Reloads [updateUri], an incremental kernel file, into the project's isolate
/// and rebuilds its widgets. The runner's own isolate, by id and by root
/// library, is never touched.
Future<ReloadResult> reloadProject(
  VmServiceClient client, {
  required String updateUri,
  String? runnerIsolateId,
  String runnerLibrary = 'package:zapbird_runner/',
  Duration isolateWait = const Duration(seconds: 5),
  String? knownIsolateId,
}) async {
  var step = 'finding the project';
  try {
    final String isolateId;
    if (knownIsolateId != null) {
      isolateId = knownIsolateId;
    } else {
      final (found, seen) = await _projectIsolate(
        client,
        runnerIsolateId,
        runnerLibrary,
        isolateWait,
      );
      if (found == null) {
        return ReloadResult.failure(
          'project isolate not found (${seen.join(', ')})',
        );
      }
      isolateId = found;
    }
    step = 'reloading';
    final report = await client.call('reloadSources', {
      'isolateId': isolateId,
      'pause': false,
      'rootLibUri': updateUri,
    });
    if (report['success'] != true) {
      return ReloadResult.failure(_notice(report));
    }
    // Rebuild the widgets so they use the new code.
    step = 'rebuilding widgets';
    await client.call('ext.flutter.reassemble', {'isolateId': isolateId});
    return ReloadResult.success(isolateId);
  } on Object catch (error) {
    return ReloadResult.failure('$step: $error');
  }
}

/// The runnable isolate that is not the runner's. If several qualify, the
/// newest is used.
Future<(String?, List<String>)> _projectIsolate(
  VmServiceClient client,
  String? runnerId,
  String runnerLibrary,
  Duration wait,
) async {
  final seen = <String>[];
  final deadline = DateTime.now().add(wait);
  do {
    seen.clear();
    final vm = await client.call('getVM');
    final isolates = vm['isolates'];
    String? found;
    if (isolates is List) {
      for (final entry in isolates) {
        final id = entry is Map ? entry['id'] : null;
        if (id is! String) continue;
        final isolate = await client.call('getIsolate', {'isolateId': id});
        final root = isolate['rootLib'];
        final uri = root is Map ? root['uri'] : null;
        seen.add('$id ${uri ?? '?'}');
        if (id == runnerId) continue;
        if (uri is String &&
            !uri.startsWith(runnerLibrary) &&
            isolate['runnable'] != false) {
          found = id;
        }
      }
    }
    if (found != null) return (found, seen);
    await Future<void>.delayed(const Duration(milliseconds: 100));
  } while (DateTime.now().isBefore(deadline));
  return (null, seen);
}

/// The first message of a failed reload report, if it gave one.
String _notice(Map<String, Object?> report) {
  final details = report['details'];
  final notices = details is Map ? details['notices'] : null;
  if (notices is List && notices.isNotEmpty) {
    final first = notices.first;
    if (first is Map && first['message'] is String) {
      return first['message'] as String;
    }
  }
  return 'the VM refused the change';
}

/// The project's isolate, for callers that do not reload. Null if it is not
/// running.
Future<String?> findProjectIsolate(
  VmServiceClient client, {
  String? runnerIsolateId,
  String runnerLibrary = 'package:zapbird_runner/',
}) async {
  final (id, _) = await _projectIsolate(
    client,
    runnerIsolateId,
    runnerLibrary,
    const Duration(milliseconds: 500),
  );
  return id;
}
