import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  test('a batch survives the wire', () {
    final batch = ProjectLogBatch.of([
      const ProjectLogEntry(ProjectLogLevel.log, 'hello'),
      const ProjectLogEntry(ProjectLogLevel.error, 'bad'),
    ]);
    final back = ProjectLogBatch.decode(
      utf8.encode(jsonEncode(batch.toJson())),
    );
    expect(back.entries.map((e) => e.text), ['hello', 'bad']);
    expect(back.entries.last.level, ProjectLogLevel.error);
  });

  test('control characters cannot reach the terminal', () {
    final batch = ProjectLogBatch.of([
      const ProjectLogEntry(ProjectLogLevel.log, 'a\x1b[2Jb\x07'),
    ]);
    expect(batch.entries.single.text, 'a [2Jb ');
  });

  test('long text and long batches are cut, not refused', () {
    final batch = ProjectLogBatch.of([
      for (var i = 0; i < 80; i++)
        ProjectLogEntry(ProjectLogLevel.log, 'x' * 5000),
    ]);
    expect(batch.entries, hasLength(ProjectLogBatch.maxEntries));
    expect(batch.entries.first.text.length, ProjectLogBatch.maxTextLength);
  });

  test('a batch from the wire is checked', () {
    ProjectLogBatch bad(Object? value) =>
        ProjectLogBatch.decode(utf8.encode(jsonEncode(value)));
    expect(
      () => bad({'schemaVersion': 1, 'entries': 'no'}),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => bad({
        'schemaVersion': 1,
        'entries': [
          {'level': 'fatal', 'text': 'x'},
        ],
      }),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => bad({
        'schemaVersion': 1,
        'entries': [
          {'level': 'log', 'text': 'x' * 2000},
        ],
      }),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => bad({
        'schemaVersion': 1,
        'entries': List.filled(51, {'level': 'log', 'text': 'x'}),
      }),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => ProjectLogBatch.decode(utf8.encode('{')),
      throwsA(isA<ContractException>()),
    );
  });
}
