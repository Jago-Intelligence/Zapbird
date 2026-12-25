import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';

void main() {
  late Directory work;
  setUp(() async {
    work = await Directory.systemTemp.createTemp('zapbird_assets_');
  });
  tearDown(() => work.delete(recursive: true));

  Future<ProjectAssets> build(Map<String, String> files) =>
      FakeAssetBuilder(files).build(work, work);

  test('assets are described by path, digest and size', () async {
    final assets = await build({
      'assets/a.txt': 'hello',
      'AssetManifest.bin': 'xyz',
    });
    expect(assets.manifest.files.map((f) => f.path), [
      'AssetManifest.bin',
      'assets/a.txt',
    ]);
    final file = assets.manifest.files.last;
    expect(file.size, 5);
    expect(file.digest, hashOf('hello'.codeUnits));
    expect(await assets.fileFor(file.digest)!.readAsString(), 'hello');
    expect(assets.fileFor('0' * 64), isNull);
  });

  test('bookkeeping, notices and shaders are not assets', () async {
    final assets = await build({'assets/a.txt': 'a'});
    expect(assets.manifest.files.map((f) => f.path), ['assets/a.txt']);
  });

  test('the Material icon font is left to the runner', () async {
    final assets = await build({
      'fonts/MaterialIcons-Regular.otf': 'big',
      'fonts/Other.ttf': 'font',
    });
    expect(assets.manifest.files.map((f) => f.path), ['fonts/Other.ttf']);
  });

  test('the digest follows the content and the paths', () async {
    final first = await build({'a.txt': '1'});
    final same = await build({'a.txt': '1'});
    final changed = await build({'a.txt': '2'});
    final moved = await build({'b.txt': '1'});
    expect(same.manifest.digest, first.manifest.digest);
    expect(changed.manifest.digest, isNot(first.manifest.digest));
    expect(moved.manifest.digest, isNot(first.manifest.digest));
    expect(first.manifest.digest, kernelBundleDigest(first.manifest.files));
  });

  test('a link in the assets is refused', () async {
    final output = await work.createTemp('assets_');
    await File('${output.path}/real.txt').writeAsString('x');
    await Link('${output.path}/link.txt').create('${output.path}/real.txt');
    expect(ProjectAssets.describe(output), throwsStateError);
  });

  test('deleting removes the files', () async {
    final assets = await build({'a.txt': '1'});
    await assets.delete();
    expect(assets.directory.existsSync(), isFalse);
    await assets.delete();
  });
}
