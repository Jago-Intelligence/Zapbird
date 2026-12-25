import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/preview/draggable_bolt.dart';

void main() {
  const screen = Size(400, 800);
  final bolt = find.byKey(const ValueKey('reload-button'));

  Widget host({
    VoidCallback? onTap,
    void Function(double, double)? onMoved,
    ({double x, double y})? initial,
    bool enabled = true,
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
          size: screen,
          padding: EdgeInsets.only(top: 50, bottom: 30),
        ),
        child: Scaffold(
          body: DraggableBolt(
            onTap: onTap ?? () {},
            onMoved: onMoved ?? (_, _) {},
            initial: initial,
            enabled: enabled,
          ),
        ),
      ),
    );
  }

  setUp(() {});

  testWidgets('starts at the top right unless it was put elsewhere', (
    tester,
  ) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    final at = tester.getTopLeft(bolt);
    expect(at.dx, closeTo(screen.width - 52 - 10, 1));
    expect(at.dy, lessThan(150));
  });

  testWidgets('starts where it was left', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(initial: (x: 0.0, y: 1.0)));
    final at = tester.getTopLeft(bolt);
    expect(at.dx, closeTo(10, 1));
    expect(at.dy, greaterThan(650));
  });

  testWidgets('a tap opens it', (tester) async {
    var taps = 0;
    await tester.pumpWidget(host(onTap: () => taps++));
    await tester.tap(bolt);
    expect(taps, 1);
  });

  testWidgets('it can be dragged and then settles on the nearest side', (
    tester,
  ) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final moves = <(double, double)>[];
    var taps = 0;
    await tester.pumpWidget(
      host(onTap: () => taps++, onMoved: (x, y) => moves.add((x, y))),
    );
    final start = tester.getCenter(bolt);
    await tester.dragFrom(start, const Offset(-300, 300));
    await tester.pumpAndSettle();
    final at = tester.getTopLeft(bolt);
    expect(at.dx, closeTo(10, 1));
    expect(at.dy, greaterThan(300));
    expect(moves, hasLength(1));
    expect(moves.single.$1, closeTo(0, 0.01));
    expect(moves.single.$2, inInclusiveRange(0, 1));
    expect(taps, 0);
  });

  testWidgets('a small drag to the right half goes to the right edge', (
    tester,
  ) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final moves = <(double, double)>[];
    await tester.pumpWidget(host(onMoved: (x, y) => moves.add((x, y))));
    await tester.dragFrom(tester.getCenter(bolt), const Offset(-40, 40));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(bolt).dx, closeTo(screen.width - 52 - 10, 1));
    expect(moves.single.$1, closeTo(1, 0.01));
  });

  testWidgets('it cannot be dragged off the screen or under the bars', (
    tester,
  ) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    await tester.dragFrom(tester.getCenter(bolt), const Offset(900, -900));
    await tester.pumpAndSettle();
    var at = tester.getTopLeft(bolt);
    expect(at.dx, greaterThanOrEqualTo(10));
    expect(at.dy, greaterThanOrEqualTo(50 + 10));
    await tester.dragFrom(tester.getCenter(bolt), const Offset(-900, 2000));
    await tester.pumpAndSettle();
    at = tester.getTopLeft(bolt);
    expect(at.dy + 52, lessThanOrEqualTo(screen.height - 30 - 10 + 1));
  });

  testWidgets('a disabled button does not open', (tester) async {
    var taps = 0;
    await tester.pumpWidget(host(onTap: () => taps++, enabled: false));
    await tester.tap(bolt);
    expect(taps, 0);
  });

  testWidgets('the rest of the screen still gets its touches', (tester) async {
    var hits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => hits++,
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
              Positioned.fill(
                child: DraggableBolt(onTap: () {}, onMoved: (_, _) {}),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(100, 300));
    expect(hits, 1);
  });
}
