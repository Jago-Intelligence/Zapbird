import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/app_splash.dart';

void main() {
  testWidgets('the opening screen shows the shiny icon, then the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AppSplash(child: Text('home'))),
    );
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.bySemanticsLabel('Zapbird'), findsOneWidget);
    expect(AppSplash.duration, const Duration(milliseconds: 2500));
    await tester.pump(AppSplash.duration);
    expect(find.bySemanticsLabel('Zapbird'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });
}
