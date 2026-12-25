import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/kernel/kernel_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.zapbird/kernel_host');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'launch sends the bundle directory and close stops the project',
    () async {
      final host = MethodChannelKernelHost();
      await host.launch(Directory('/tmp/bundle'));
      await host.close();
      expect(calls.map((c) => c.method), ['launch', 'close']);
      expect(calls.first.arguments, {
        'path': '/tmp/bundle',
        'present': true,
        'force': false,
      });
    },
  );

  test('the native side can report that the user left the project', () async {
    final host = MethodChannelKernelHost();
    var closed = 0;
    host.onClosed = () => closed++;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('closed'),
          ),
          (_) {},
        );
    expect(closed, 1);
  });

  test('a project can start hidden and be shown later', () async {
    final host = MethodChannelKernelHost();
    await host.launch(Directory('/tmp/bundle'), present: false);
    expect(calls.single.arguments, {
      'path': '/tmp/bundle',
      'present': false,
      'force': false,
    });
    expect(await host.show(), isTrue);
    expect(calls.last.method, 'show');
  });

  test('show reports that nothing is running', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'no_project');
        });
    expect(await MethodChannelKernelHost().show(), isFalse);
  });

  test('a restart can be forced', () async {
    await MethodChannelKernelHost().launch(
      Directory('/tmp/bundle'),
      force: true,
    );
    expect((calls.single.arguments as Map)['force'], true);
  });

  test('build errors are shown and hidden', () async {
    final host = MethodChannelKernelHost();
    await host.showError('lib/main.dart:1:1: Error: nope');
    await host.hideError();
    expect(calls.map((c) => c.method), ['showError', 'hideError']);
    expect(calls.first.arguments, {
      'message': 'lib/main.dart:1:1: Error: nope',
    });
  });

  test('the restart button reaches the app', () async {
    final host = MethodChannelKernelHost();
    var restarts = 0;
    host.onRestart = () => restarts++;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('restart'),
          ),
          (_) {},
        );
    expect(restarts, 1);
  });
}
