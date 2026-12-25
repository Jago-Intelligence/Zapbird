import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';
import 'package:zapbird_runner/kernel/kernel_bundle_store.dart';
import 'package:zapbird_runner/kernel/kernel_environment.dart';
import 'package:zapbird_runner/kernel/kernel_hot_reloader.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import 'support/project_switch_fixture.dart';

void main() {
  late Directory directory;
  late List<String> events;
  late Map<String, ProjectLink> links;
  late ProjectHost host;
  late PreviewController controller;
  late _SwitchReloader reloader;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zapbird-switch-');
    events = [];
    links = {};
    host = ProjectHost(events);
    reloader = _SwitchReloader();
    controller = PreviewController(
      kernelHost: host,
      hotReloader: reloader,
      kernelStore: KernelBundleStore(directory),
      environment: KernelEnvironment(
        platform: 'ios',
        flutterVersion: '3.41.7',
        dartVersion: '3.11.5',
        engineRevision: 'd' * 40,
      ),
      recentStore: ProjectHistoryStore(),
      connectionFactory: (ticket, _) => links.putIfAbsent(
        ticket.project,
        () => ProjectLink(ticket.project, events),
      ),
    )..allowApplications = true;
  });
  tearDown(() async {
    controller.dispose();
    await directory.delete(recursive: true);
  });
  Future<void> drain() => Future<void>.delayed(Duration.zero);
  test(
    'a lost reload connection keeps the engine and stops watching',
    () async {
      expect(await controller.connect(projectTicket('first')), isTrue);
      await drain();
      final link = links['first']!;
      final digest = (StreamingDigest()..add(link.updateBytes)).close();
      link.updates.add(
        KernelUpdate.fromJson({
          'sequence': 1,
          'digest': digest,
          'size': link.updateBytes.length,
        }),
      );
      reloader.fail = true;
      await controller.checkUpdates();
      expect(controller.status, contains('Hot reload paused'));
      expect(controller.canOpen, isTrue);
      expect(host.launches, ['program-first']);
      expect(events, isNot(contains('close')));
      expect(events, isNot(contains('rebase:first')));
      await controller.refresh();
      expect(controller.status, contains('Hot reload paused'));
      expect(host.launches, ['program-first']);
      final waits = link.waits;
      link.waiting?.complete(await link.updateList());
      await drain();
      await drain();
      await controller.checkUpdates();
      expect(link.waits, waits);
      expect(reloader.calls, 1);
      expect(host.launches, ['program-first']);
    },
  );

  test(
    'switch closes the old engine and connection before pairing the new project',
    () async {
      expect(
        await controller.connect(projectTicket('first')),
        isTrue,
        reason: controller.status,
      );
      await drain();
      expect(controller.canOpen, isTrue);
      expect(
        await controller.connect(projectTicket('second')),
        isTrue,
        reason: controller.status,
      );
      expect(
        events.indexOf('disconnect:first'),
        lessThan(events.indexOf('pair:second')),
      );
      expect(events.indexOf('close'), lessThan(events.indexOf('pair:second')));
      expect(host.launches, ['program-first', 'program-second']);
      expect(controller.projectName, 'second');
      expect(controller.recentProjects, ['second', 'first']);
      expect(links['first']!.isClosed, isTrue);
      expect(controller.diagnostic, isNull);
    },
  );
  test(
    'a failed new pairing clears stale preview state and allows another attempt',
    () async {
      expect(await controller.connect(projectTicket('first')), isTrue);
      links['failed'] = ProjectLink('failed', events)
        ..pairFailure = const TransportException('http_401');
      expect(await controller.connect(projectTicket('failed')), isFalse);
      expect(controller.connected, isFalse);
      expect(controller.hasPreview, isFalse);
      expect(controller.projectName, isNull);
      expect(controller.endpoint, isNull);
      expect(controller.canOpen, isFalse);
      expect(links['failed']!.isClosed, isTrue);
      expect(controller.recentProjects, ['first']);
      expect(await controller.connect(projectTicket('recovered')), isTrue);
      expect(controller.projectName, 'recovered');
    },
  );
  test(
    'a failed download closes the new connection and does not store it as opened',
    () async {
      links['broken'] = ProjectLink('broken', events)
        ..downloadFailure = const TransportException('download_failed');
      expect(await controller.connect(projectTicket('broken')), isFalse);
      expect(controller.hasPreview, isFalse);
      expect(controller.projectName, isNull);
      expect(controller.isKernel, isFalse);
      expect(controller.recentProjects, isEmpty);
      expect(links['broken']!.isClosed, isTrue);
      expect(await controller.connect(projectTicket('valid')), isTrue);
    },
  );
  test(
    'late updates from an old long poll cannot overwrite the new project',
    () async {
      expect(await controller.connect(projectTicket('first')), isTrue);
      await drain();
      final first = links['first']!;
      expect(first.waits, 1);
      expect(await controller.connect(projectTicket('second')), isTrue);
      await drain();
      final status = controller.status;
      first.waiting!.complete(await first.updateList());
      await drain();
      expect(controller.projectName, 'second');
      expect(controller.status, status);
      expect(host.launches, ['program-first', 'program-second']);
      expect(first.waits, 1);
      expect(links['second']!.waits, 1);
    },
  );
  test(
    'disconnect is not dropped while a preview operation is still loading',
    () async {
      final gate = Completer<void>();
      links['first'] = ProjectLink('first', events)..manifestGate = gate;
      final opening = controller.connect(projectTicket('first'));
      await drain();
      final disconnecting = controller.disconnect();
      gate.complete();
      await opening;
      await disconnecting;
      expect(controller.hasPreview, isFalse);
      expect(controller.connected, isFalse);
      expect(controller.projectName, isNull);
      expect(controller.status, 'Disconnected');
      expect(controller.busy, isFalse);
    },
  );
  test(
    'disposal during native launch closes the late engine and never records success',
    () async {
      host.launchGate = Completer<void>();
      final opening = controller.connect(projectTicket('first'));
      while (host.launches.isEmpty) {
        await drain();
      }
      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.dispose();
      host.launchGate!.complete();
      expect(await opening, isFalse);
      expect(events, contains('close'));
      expect(controller.recentProjects, isEmpty);
      expect(notifications, 0);
      controller = PreviewController(recentStore: ProjectHistoryStore());
    },
  );
  test('untrusted kernel pairing leaves the current project intact', () async {
    expect(await controller.connect(projectTicket('first')), isTrue);
    controller.allowApplications = false;
    expect(await controller.connect(projectTicket('second')), isFalse);
    expect(controller.projectName, 'first');
    expect(controller.hasPreview, isTrue);
    expect(links.containsKey('second'), isFalse);
    expect(controller.status, contains('Enable Trusted Flutter apps'));
  });
  test(
    'failed native cleanup blocks the replacement and can be retried',
    () async {
      expect(await controller.connect(projectTicket('first')), isTrue);
      host.failClose = true;
      expect(await controller.connect(projectTicket('second')), isFalse);
      expect(host.launches, ['program-first']);
      expect(controller.hasPreview, isFalse);
      expect(controller.status, contains('Could not close'));
      host.failClose = false;
      await controller.disconnect();
      expect(await controller.connect(projectTicket('third')), isTrue);
      expect(controller.projectName, 'third');
    },
  );
  test(
    'switch waits for an active update instead of silently dropping the request',
    () async {
      expect(await controller.connect(projectTicket('first')), isTrue);
      final gate = Completer<void>();
      links['first']!.updateGate = gate;
      final checking = controller.checkUpdates();
      await drain();
      final switching = controller.connect(projectTicket('second'));
      expect(controller.busy, isTrue);
      gate.complete();
      await checking;
      expect(await switching, isTrue);
      expect(controller.projectName, 'second');
      expect(controller.busy, isFalse);
    },
  );
}

final class _SwitchReloader implements HotReloader {
  bool fail = false;
  int calls = 0;
  @override
  Future<HotReloadResult> apply(File update) async {
    calls++;
    return fail
        ? const HotReloadResult.failure('lost connection', unreachable: true)
        : const HotReloadResult.success();
  }
}
