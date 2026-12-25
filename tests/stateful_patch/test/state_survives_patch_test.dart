import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart' hide Consumer;
import 'package:stateful_patch_tests/fake_target.dart';

import '../../../apps/runner/lib/bytecode/tree_reassembler.dart';

// What these show: with bodies replaced in place and the tree rebuilt through
// the coordinator, no object the project holds is replaced. They do not show
// that the custom engine can replace these bodies; its proven limit is in
// docs/stateful-reload.md.

var initCount = 0;
var liveStates = 0;

class Home extends StatefulWidget {
  const Home({required this.code, super.key});
  final Code code;
  @override
  State<Home> createState() => HomeState();
}

class HomeState extends State<Home> {
  int count = 0;
  final text = TextEditingController();
  final scroll = ScrollController();
  late final Object? Function() onTap = widget.code.callback('Home.tap');
  var taps = 0;

  @override
  void initState() {
    super.initState();
    initCount++;
    liveStates++;
  }

  @override
  void dispose() {
    liveStates--;
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.code;
    return Scaffold(
      appBar: AppBar(title: Text(code.call('Home.title') as String)),
      body: ListView(
        controller: scroll,
        children: [
          Text('count $count'),
          TextField(controller: text),
          TextButton(
            onPressed: () {
              taps++;
              setState(() => count++);
              onTap();
            },
            child: Text(code.call('Home.button') as String),
          ),
          TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => Second(code: code))),
            child: const Text('go'),
          ),
          for (var i = 0; i < 60; i++)
            SizedBox(height: 50, child: Text('row $i')),
        ],
      ),
    );
  }
}

class Second extends StatelessWidget {
  const Second({required this.code, super.key});
  final Code code;
  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(code.call('Second.title') as String)));
}

Code makeCode({Map<String, Body> extra = const {}}) {
  final tapped = <String>[];
  return Code({
    'Home.title': (_) => 'home v0',
    'Home.button': (_) => 'tap',
    'Home.tap': (_) => tapped.add('v0'),
    'Second.title': (_) => 'second v0',
    ...extra,
  });
}

/// Applies [verdict]. The coordinator draws frames through [coordinatorFor]'s
/// settle, so nothing else may pump while it runs.
Future<PatchResult> save(
  WidgetTester tester,
  PatchCoordinator coordinator,
  PatchVerdict verdict,
) => coordinator.apply(verdict, () => Uint8List(0));

PatchCoordinator coordinatorFor(WidgetTester tester, Code code, Saves saves) =>
    PatchCoordinator(
      target: code,
      digest: saves.digest,
      module: saves.module,
      reassemble: () => reassembleTree(
        WidgetsBinding.instance,
        settle: () async {
          for (var i = 0; i < 4; i++) {
            await tester.pump();
          }
        },
      ),
    );

void main() {
  setUp(() {
    initCount = 0;
    liveStates = 0;
  });

  testWidgets(
    'navigation, setState, controller, scroll and callbacks survive',
    (tester) async {
      final code = makeCode();
      final saves = Saves(code);
      final coordinator = coordinatorFor(tester, code, saves);
      await tester.pumpWidget(MaterialApp(home: Home(code: code)));
      final state = tester.state<HomeState>(find.byType(Home));
      final controller = state.text;
      final scroll = state.scroll;
      final tap = state.onTap;

      await tester.tap(find.text('tap'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'draft');
      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pump();
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(MaterialPageRoute<void>(builder: (_) => Second(code: code))),
      );
      await tester.pumpAndSettle();
      expect(find.text('second v0'), findsOneWidget);
      // The route push settled the position; the patch must not move it.
      final offset = scroll.offset;
      expect(offset, greaterThan(0));

      final result = await save(
        tester,
        coordinator,
        saves.next({
          'Home.title': (_) => 'home v1',
          'Second.title': (_) => 'second v1',
          'Home.tap': (_) => 'v1',
        }),
      );
      expect(
        result.outcome,
        PatchOutcome.applied,
        reason: '${result.error} ${result.causes}',
      );
      // Still on the second page, now showing new code.
      expect(find.text('second v1'), findsOneWidget);
      expect(find.text('second v0'), findsNothing);
      Navigator.of(tester.element(find.text('second v1'))).pop();
      await tester.pumpAndSettle();

      expect(tester.state<HomeState>(find.byType(Home)), same(state));
      expect(state.text, same(controller));
      expect(state.scroll, same(scroll));
      expect(state.text.text, 'draft');
      expect(state.count, 1);
      expect(state.scroll.offset, offset);
      expect(find.text('home v1'), findsOneWidget);
      expect(initCount, 1);
      // A callback captured before the save runs the new body.
      expect(tap(), 'v1');
      expect(state.onTap, same(tap));
    },
  );

  testWidgets('a callback fired after a patch still mutates the same State', (
    tester,
  ) async {
    final code = makeCode();
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    await tester.pumpWidget(MaterialApp(home: Home(code: code)));
    await tester.tap(find.text('tap'));
    await save(tester, coordinator, saves.next({'Home.button': (_) => 'tap!'}));
    await tester.tap(find.text('tap!'));
    await tester.pump();
    expect(find.text('count 2'), findsOneWidget);
    expect(tester.state<HomeState>(find.byType(Home)).taps, 2);
  });

  testWidgets('Provider ChangeNotifier keeps its value and is created once', (
    tester,
  ) async {
    var created = 0;
    final code = Code({'View.label': (a) => 'v0:${a[0]}'});
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) {
          created++;
          return _Notifier();
        },
        child: MaterialApp(
          home: Builder(
            builder: (context) => Text(
              code.call('View.label', [context.watch<_Notifier>().value])
                  as String,
            ),
          ),
        ),
      ),
    );
    final notifier = tester.element(find.byType(Text)).read<_Notifier>();
    notifier.increment();
    notifier.increment();
    await tester.pump();
    expect(find.text('v0:2'), findsOneWidget);
    await save(
      tester,
      coordinator,
      saves.next({'View.label': (a) => 'v1:${a[0]}'}),
    );
    expect(find.text('v1:2'), findsOneWidget);
    expect(tester.element(find.byType(Text)).read<_Notifier>(), same(notifier));
    expect(created, 1);
  });

  testWidgets('Riverpod provider state is kept', (tester) async {
    final counter = NotifierProvider<_RiverCounter, int>(_RiverCounter.new);
    var built = 0;
    final code = Code({'View.label': (a) => 'v0:${a[0]}'});
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              built++;
              return Text(
                code.call('View.label', [ref.watch(counter)]) as String,
              );
            },
          ),
        ),
      ),
    );
    container.read(counter.notifier).set(5);
    await tester.pump();
    expect(find.text('v0:5'), findsOneWidget);
    final before = built;
    await save(
      tester,
      coordinator,
      saves.next({'View.label': (a) => 'v1:${a[0]}'}),
    );
    expect(find.text('v1:5'), findsOneWidget);
    expect(container.read(counter), 5);
    expect(built, greaterThan(before));
  });

  testWidgets('Bloc keeps its state and is created once', (tester) async {
    var created = 0;
    final code = Code({'View.label': (a) => 'v0:${a[0]}'});
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    await tester.pumpWidget(
      BlocProvider(
        create: (_) {
          created++;
          return _CounterCubit();
        },
        child: MaterialApp(
          home: BlocBuilder<_CounterCubit, int>(
            builder: (_, state) =>
                Text(code.call('View.label', [state]) as String),
          ),
        ),
      ),
    );
    final cubit = tester.element(find.byType(Text)).read<_CounterCubit>();
    cubit.increment();
    cubit.increment();
    cubit.increment();
    await tester.pump();
    await save(
      tester,
      coordinator,
      saves.next({'View.label': (a) => 'v1:${a[0]}'}),
    );
    expect(find.text('v1:3'), findsOneWidget);
    expect(
      tester.element(find.byType(Text)).read<_CounterCubit>(),
      same(cubit),
    );
    expect(cubit.state, 3);
    expect(created, 1);
  });

  testWidgets('GetX controller and observable keep their values', (
    tester,
  ) async {
    Get.testMode = true;
    final controller = Get.put(_GetCounter());
    addTearDown(Get.reset);
    final code = Code({'View.label': (a) => 'v0:${a[0]}'});
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    await tester.pumpWidget(
      MaterialApp(
        home: Obx(
          () =>
              Text(code.call('View.label', [controller.count.value]) as String),
        ),
      ),
    );
    controller.count.value = 4;
    await tester.pump();
    await save(
      tester,
      coordinator,
      saves.next({'View.label': (a) => 'v1:${a[0]}'}),
    );
    expect(find.text('v1:4'), findsOneWidget);
    expect(Get.find<_GetCounter>(), same(controller));
    expect(controller.count.value, 4);
  });

  testWidgets('async work started before a patch finishes with the new code', (
    tester,
  ) async {
    final code = Code({
      'Job.finish': (_) => 'old finish',
      'Job.start': (_) => 'start',
    });
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    var runs = 0;
    String? result;
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    Future<void> job() async {
      runs++;
      await Future<void>.delayed(const Duration(seconds: 1));
      // The method is looked up when the await resumes, as a call is.
      result = code.call('Job.finish') as String;
    }

    final running = job();
    await tester.pump(const Duration(milliseconds: 300));
    final r = await save(
      tester,
      coordinator,
      saves.next({'Job.finish': (_) => 'new finish'}),
    );
    expect(r.outcome, PatchOutcome.applied, reason: '${r.causes} | ${r.error}');
    await tester.pump(const Duration(seconds: 1));
    await running;
    expect(result, 'new finish');
    expect(runs, 1);
  });

  testWidgets('repeated saves keep one State and bounded history', (
    tester,
  ) async {
    final code = makeCode();
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    await tester.pumpWidget(MaterialApp(home: Home(code: code)));
    final state = tester.state<HomeState>(find.byType(Home));
    state.text.text = 'keep';
    for (var i = 1; i <= 150; i++) {
      final previous = saves.module;
      final result = await save(
        tester,
        coordinator,
        saves.next({'Home.title': (_) => 'home v$i'}),
      );
      expect(result.outcome, PatchOutcome.applied, reason: 'save $i');
      // The runtime drops the module it no longer runs from.
      code.modules.remove(previous);
    }
    expect(find.text('home v150'), findsOneWidget);
    expect(tester.state<HomeState>(find.byType(Home)), same(state));
    expect(state.text.text, 'keep');
    expect(initCount, 1);
    expect(liveStates, 1);
    expect(coordinator.patchesApplied, PatchCoordinator.maxHistory);
    expect(code.modules.length, 1);
  });

  testWidgets('a build that throws is reverted and the screen keeps working', (
    tester,
  ) async {
    final code = makeCode();
    final saves = Saves(code);
    final coordinator = coordinatorFor(tester, code, saves);
    await tester.pumpWidget(MaterialApp(home: Home(code: code)));
    final state = tester.state<HomeState>(find.byType(Home));
    state.text.text = 'draft';
    final result = await save(
      tester,
      coordinator,
      saves.next({'Home.title': (_) => throw StateError('typo in build')}),
    );
    expect(result.outcome, PatchOutcome.failed);
    expect(result.error, isA<ReassembleFailed>());
    expect(find.text('home v0'), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(tester.state<HomeState>(find.byType(Home)), same(state));
    expect(state.text.text, 'draft');
    expect(coordinator.digest, isNot(saves.digest));
    expect(coordinator.patchesApplied, 0);

    // The next good save applies against the build that is still running.
    saves.discardLast();
    expect(coordinator.digest, saves.digest);
    final good = await save(
      tester,
      coordinator,
      saves.next({'Home.title': (_) => 'home v2'}),
    );
    expect(good.outcome, PatchOutcome.applied, reason: '${good.error}');
    expect(find.text('home v2'), findsOneWidget);
    expect(tester.state<HomeState>(find.byType(Home)), same(state));
    expect(state.text.text, 'draft');
  });
}

class _Notifier extends ChangeNotifier {
  int value = 0;
  void increment() {
    value++;
    notifyListeners();
  }
}

class _CounterCubit extends Cubit<int> {
  _CounterCubit() : super(0);
  void increment() => emit(state + 1);
}

class _GetCounter extends GetxController {
  final count = 0.obs;
}

class _RiverCounter extends Notifier<int> {
  @override
  int build() => 0;
  void set(int value) => state = value;
}
