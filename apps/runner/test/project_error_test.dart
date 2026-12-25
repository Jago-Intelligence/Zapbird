import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/bytecode/project_error.dart';

const trace = '''
#0      StatelessElement.build (package:flutter/src/widgets/framework.dart:5889)
#1      ComponentElement.performRebuild (package:flutter/src/widgets/framework.dart:5817)
#2      _AuthFormState._submit (package:demoapp/presentation/widgets/auth_form.dart#m1abc:42:7)
#3      AuthForm.build.<anonymous closure> (package:demoapp/presentation/widgets/auth_form.dart:88:21)
#4      _LinkedHashMapMixin.putIfAbsent (dart:_compact_hash:675)
#5      main (file:///Users/me/app/lib/main.dart:7:3)
#6      _delayEntrypointInvocation.<anonymous closure> (dart:isolate-patch/isolate_patch.dart:314)
This line is not a frame.
#7      broken line without a location
''';

void main() {
  ProjectError error() => ProjectError.fromObject(
    StateError('Null check operator used on a null value'),
    StackTrace.fromString(trace),
  );

  test('every frame with a location is found, other lines are not', () {
    expect(error().frames, hasLength(7));
  });

  test('a frame gives its function, file, line and column', () {
    final frame = error().frames[2];
    expect(frame.function, '_AuthFormState._submit');
    expect(frame.file, 'package:demoapp/presentation/widgets/auth_form.dart');
    expect(frame.line, 42);
    expect(frame.column, 7);
    expect(
      frame.location,
      'package:demoapp/presentation/widgets/auth_form.dart:42:7',
    );
  });

  test('a frame may have a line and no column, or neither', () {
    final frames = error().frames;
    expect(frames[0].line, 5889);
    expect(frames[0].column, isNull);
    expect(frames[4].file, 'dart:_compact_hash');
    expect(frames[4].line, 675);
  });

  test('the module marker is not shown in the file name', () {
    expect(error().frames[2].file, isNot(contains('#')));
  });

  test(
    'the frames of the project are the ones in its package and its files',
    () {
      final mine = error().projectFrames('demoapp');
      expect(mine.map((f) => f.line), [42, 88, 7]);
      expect(
        mine.every((f) => !f.location.startsWith('package:flutter')),
        isTrue,
      );
    },
  );

  test('the summary is the first line of the message', () {
    expect(error().summary, contains('Null check operator'));
    final multi = ProjectError.fromObject('first\nsecond');
    expect(multi.summary, 'first');
  });

  test('a long first line is cut for the summary only', () {
    final long = ProjectError.fromObject('x' * 1000);
    expect(long.summary.length, lessThan(310));
    expect(long.details.length, greaterThan(900));
  });

  test('a build error reports the line with the error as its summary', () {
    final build = ProjectError.build(
      'These errors involve: a_pkg\n  lib/main.dart:3:5: Error: Expected a value.\n  int x = ;',
    );
    expect(build.kind, ProjectErrorKind.build);
    expect(build.summary, contains('lib/main.dart:3:5'));
    expect(build.title, 'Build failed');
  });

  test('Flutter details carry the library and the thing being built', () {
    final details = FlutterErrorDetails(
      exception: Exception('oops'),
      library: 'rendering library',
      context: ErrorDescription('during layout'),
    );
    final built = ProjectError.fromFlutter(details);
    expect(built.title, 'Exception caught');
    expect(built.details, contains('rendering library'));
    expect(built.details, contains('during layout'));
    expect(built.details, isNot(contains('═════')));
  });

  test('details stay within a bounded size', () {
    expect(ProjectError.fromObject('y' * 100000).details.length, 24000);
  });

  test('a build error names its file and line, so it can be opened', () {
    final build = ProjectError.build(
      'lib/main.dart:3:5: Error: Expected a value.\n'
      'package:demo/src/view.dart:12:1: Error: Undefined name x.',
    );
    final frames = build.projectFrames('demo');
    expect(frames.map((f) => f.location), [
      'lib/main.dart:3:5',
      'package:demo/src/view.dart:12:1',
    ]);
    expect(frames.every((f) => f.canOpen), isTrue);
    expect(frames.first.function, 'Error: Expected a value.');
  });
}
