import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/src/startup/bytecode_check.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

void main() {
  late Directory project;
  late BytecodeHost host;
  setUp(() async {
    project = await flutterProject(name: 'demo');
    host = await BytecodeHost.open(await hostFixture());
  });
  tearDown(() async => project.delete(recursive: true));

  CheckLevel? level(List<DevelopmentCheck> checks, String name) {
    for (final check in checks) {
      if (check.name == name) return check.level;
    }
    return null;
  }

  test('a project the runner can run passes every check', () async {
    final checks = await checkBytecodeProject(host, project);
    expect(checks.where((c) => c.level == CheckLevel.fail), isEmpty);
    expect(level(checks, 'Keys'), CheckLevel.pass);
    expect(level(checks, 'Native packages'), CheckLevel.pass);
  });

  test('missing dependencies are reported first', () async {
    await File('${project.path}/.dart_tool/package_config.json').delete();
    final checks = await checkBytecodeProject(host, project);
    expect(level(checks, 'Dependencies'), CheckLevel.fail);
    expect(checks, hasLength(1));
  });

  test('a server key in the code fails, unless it was allowed', () async {
    await File(
      '${project.path}/lib/keys.dart',
    ).writeAsString("const k = 'sk_live_${'a' * 24}';\n");
    expect(
      level(await checkBytecodeProject(host, project), 'Keys'),
      CheckLevel.fail,
    );
    expect(
      level(
        await checkBytecodeProject(host, project, allowSecrets: true),
        'Keys',
      ),
      CheckLevel.warning,
    );
  });
}
