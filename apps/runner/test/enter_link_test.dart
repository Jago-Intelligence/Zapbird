import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/connection/enter_link_screen.dart';
import 'package:zapbird_runner/connection/link_connector.dart';

PairingTicket ticket({Duration lasts = const Duration(minutes: 5)}) {
  return PairingTicket.fromJson({
    'schemaVersion': 1,
    'endpoint': 'https://192.168.0.65:8443',
    'project': 'demoapp',
    'runtime': {'id': bytecodeRuntimeId, 'version': '0.1.0'},
    'secret': 'a' * 43,
    'expiresAt': DateTime.now().toUtc().add(lasts).millisecondsSinceEpoch,
    'certificate': base64Encode(List.filled(200, 3)),
  });
}

void main() {
  PairingTicket? result;

  Widget app() {
    return MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await Navigator.push<PairingTicket>(
                context,
                MaterialPageRoute(builder: (_) => const EnterLinkScreen()),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

  setUp(() => result = null);

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a pasted link opens its project', (tester) async {
    await show(tester);
    await tester.enterText(
      find.byType(TextField),
      PairingLink.encode(ticket()),
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(result?.project, 'demoapp');
    expect(result?.endpoint.host, '192.168.0.65');
  });

  testWidgets('spaces and line breaks around the link are ignored', (
    tester,
  ) async {
    await show(tester);
    await tester.enterText(
      find.byType(TextField),
      '\n  ${PairingLink.encode(ticket())}  \n',
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(result?.project, 'demoapp');
  });

  testWidgets('something else is explained and nothing opens', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), 'hello world');
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(
      find.textContaining('pairing link that starts with zapbird://pair'),
      findsOneWidget,
    );
    expect(result, isNull);
    await tester.enterText(find.byType(TextField), 'zapbird://pair');
    await tester.pump();
    expect(
      find.textContaining('pairing link that starts with zapbird://pair'),
      findsNothing,
    );
  });

  testWidgets('an expired link says to press r for a new one', (tester) async {
    await show(tester);
    await tester.enterText(
      find.byType(TextField),
      PairingLink.encode(ticket(lasts: const Duration(minutes: -1))),
    );
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.textContaining('expired'), findsOneWidget);
    expect(find.textContaining('Press r'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('paste takes the clipboard and connects', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return {'text': PairingLink.encode(ticket())};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await show(tester);
    await tester.tap(find.text('Paste and connect'));
    await tester.pumpAndSettle();
    expect(result?.project, 'demoapp');
  });

  testWidgets('an empty clipboard is explained', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' ? null : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await show(tester);
    await tester.tap(find.text('Paste and connect'));
    await tester.pump();
    expect(find.text('The clipboard has no text.'), findsOneWidget);
  });

  testWidgets('the plain text of a QR code works too', (tester) async {
    await show(tester);
    await tester.enterText(
      find.byType(TextField),
      jsonEncode(ticket().toJson()),
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(result?.project, 'demoapp');
  });

  group('connecting by address', () {
    testWidgets('an address outside the network is explained', (tester) async {
      await show(tester);
      await tester.enterText(find.byType(TextField), 'https://example.com');
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(
        find.textContaining('not an address on your network'),
        findsOneWidget,
      );
    });

    testWidgets('the code is shown while the computer is asked', (
      tester,
    ) async {
      final connector = _FakeConnector();
      await tester.pumpWidget(
        MaterialApp(home: EnterLinkScreen(connector: () => connector)),
      );
      await tester.enterText(
        find.byType(TextField),
        'http://192.168.0.153:3000',
      );
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(find.text('Reaching your computer…'), findsOneWidget);
      expect(connector.endpoint.toString(), 'https://192.168.0.153:3000');
      connector.onCode!('482 913');
      await tester.pump();
      expect(find.text('482 913'), findsOneWidget);
      expect(find.textContaining('type this code there'), findsOneWidget);
      connector.finish.completeError(const LinkException('refused'));
      await tester.pumpAndSettle();
      expect(find.text('The computer refused this phone.'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
    });

    testWidgets('an allowed connection opens the project', (tester) async {
      final connector = _FakeConnector();
      PairingTicket? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                opened = await Navigator.push<PairingTicket>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EnterLinkScreen(connector: () => connector),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '192.168.0.65');
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(connector.endpoint.toString(), 'https://192.168.0.65:8443');
      connector.finish.complete(ticket());
      await tester.pumpAndSettle();
      expect(opened?.project, 'demoapp');
    });

    testWidgets('cancelling stops waiting and goes back to the form', (
      tester,
    ) async {
      final connector = _FakeConnector();
      await tester.pumpWidget(
        MaterialApp(home: EnterLinkScreen(connector: () => connector)),
      );
      await tester.enterText(find.byType(TextField), '192.168.0.65');
      await tester.tap(find.text('Connect'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(connector.cancelled, isTrue);
      expect(find.text('Connect'), findsOneWidget);
      expect(find.text('Cancelled.'), findsNothing);
    });

    testWidgets('an empty field asks for an address', (tester) async {
      await show(tester);
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(find.textContaining('Type the address'), findsOneWidget);
    });
  });
}

class _FakeConnector extends LinkConnector {
  final finish = Completer<PairingTicket>();
  void Function(String)? onCode;
  Uri? endpoint;
  bool cancelled = false;

  @override
  Future<PairingTicket> connect(
    Uri endpoint, {
    required void Function(String code) onCode,
    Duration wait = const Duration(minutes: 3),
  }) {
    this.endpoint = endpoint;
    this.onCode = onCode;
    return finish.future;
  }

  @override
  void cancel() {
    cancelled = true;
    if (!finish.isCompleted)
      finish.completeError(const LinkException('cancelled'));
  }
}
