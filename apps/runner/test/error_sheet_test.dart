import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/shell/ui/sheets/error_sheet.dart';

void main() {
  testWidgets('an error shows in a bottom sheet that one button closes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showErrorSheet(
              context,
              message:
                  'Pairing QR expired. Scan a fresh QR from your computer.',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(
      find.text('Pairing QR expired. Scan a fresh QR from your computer.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong'), findsNothing);
  });

  test(
    'an error opens the sheet once, not on every retry of the same error',
    () {
      final watcher = ErrorWatcher();
      expect(watcher.isNew(null), isFalse);
      expect(watcher.isNew('connect_TransportException'), isTrue);
      // The runner retries by itself and fails the same way.
      expect(watcher.isNew('connect_TransportException'), isFalse);
      expect(watcher.isNew('connect_TransportException'), isFalse);
      // A different error is new.
      expect(watcher.isNew('execute_StateError'), isTrue);
      // Once it has cleared, the same error counts as new again.
      expect(watcher.isNew(null), isFalse);
      expect(watcher.isNew('execute_StateError'), isTrue);
    },
  );
}
