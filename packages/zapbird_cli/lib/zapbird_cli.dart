import 'dart:convert';
import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';

export 'src/cli.dart';
export 'src/help.dart' show cliVersion;
export 'src/self_update.dart';
export 'src/startup_errors.dart';

final class StartCommand {
  StartCommand._(this.arguments);
  final List<String> arguments;
  factory StartCommand.parse(List<String> args) {
    if (args.isEmpty || args.first != 'start') {
      throw ArgumentError(
        'Use zapbird start. Run zapbird --help for the commands.',
      );
    }
    return StartCommand._(List.unmodifiable(args.skip(1)));
  }
}

/// Adds `--host-sdk` from the installed SDK when a bytecode project is started
/// without one, so that `zapbird start --runtime bytecode` just works after
/// `zapbird sdk install`.
Future<List<String>> withInstalledSdk(
  List<String> args, {
  SdkStore? store,
  Map<String, String>? environment,
}) async {
  final env = environment ?? Platform.environment;
  final index = args.indexOf('--runtime');
  final bytecode = index >= 0 && index + 1 < args.length
      ? args[index + 1] == 'bytecode'
      : false;
  if (!bytecode ||
      args.contains('--host-sdk') ||
      (env['ZAPBIRD_HOST_SDK'] ?? '').isNotEmpty) {
    return args;
  }
  final sdk = await (store ?? SdkStore.standard(env)).resolve();
  return [...args, '--host-sdk', sdk.directory.path];
}

/// `zapbird sdk install|available|list|path|remove`. Returns the text to print.
Future<String> runSdkCommand(
  List<String> args, {
  SdkStore? store,
  SdkDownloader? downloader,
  Map<String, String>? environment,
  void Function(String line)? progress,
  String? computer,
  String builtInKey = sdkPublicKeyPem,
  List<String> backupKeys = sdkBackupPublicKeysPem,
}) async {
  final sdks = store ?? SdkStore.standard();
  final env = environment ?? Platform.environment;
  const usage =
      'Use zapbird sdk upgrade, install [<archive|url>], available, list, path or remove <name>.';
  if (args.isEmpty) throw ArgumentError(usage);
  switch (args.first) {
    case 'install':
      return _install(
        args.skip(1).toList(),
        sdks,
        downloader ?? SdkDownloader(),
        env,
        progress ?? stdout.writeln,
        computer ?? thisComputer(),
        builtInKey,
        backupKeys,
      );
    case 'upgrade':
      final options = _options(args.skip(1).toList(), {'--index'});
      final where = computer ?? thisComputer();
      final listing = await _readIndex(
        options['--index'],
        env,
        downloader ?? SdkDownloader(),
        builtInKey,
        backupKeys,
        state: sdks.root,
      );
      final newest = _newestOfEachBuild(listing.forComputer(where));
      if (newest.isEmpty) {
        return 'No SDK is published for this computer yet ($where).';
      }
      final have = {for (final s in await sdks.list()) s.name};
      if (newest.every((s) => have.contains(s.name))) {
        return newest.length == 1
            ? 'You have the newest SDK: ${newest.first.name}.'
            : 'You have the newest SDKs: ${newest.map((s) => s.name).join(', ')}.';
      }
      return _install(
        args.skip(1).toList(),
        sdks,
        downloader ?? SdkDownloader(),
        env,
        progress ?? stdout.writeln,
        where,
        builtInKey,
        backupKeys,
      );
    case 'available':
      final options = _options(args.skip(1).toList(), {'--index'});
      final listing = await _readIndex(
        options['--index'],
        env,
        downloader ?? SdkDownloader(),
        builtInKey,
        backupKeys,
        state: sdks.root,
      );
      final mine = listing.forComputer(computer ?? thisComputer());
      if (mine.isEmpty) {
        return 'No SDK is listed for this computer (${computer ?? thisComputer()}).';
      }
      final installed = {for (final s in await sdks.list()) s.name};
      return mine
          .map(
            (s) =>
                '${s.name}  version ${s.version}  ${s.target == 'android' ? 'Android' : 'iOS'}  '
                'runner build ${s.host.substring(0, 12)}  ${(s.size / (1 << 20)).round()} MB'
                '${installed.contains(s.name) ? '  (installed)' : ''}',
          )
          .join('\n');
    case 'list':
      final all = await sdks.list();
      if (all.isEmpty) return 'No SDK is installed.';
      return all
          .map(
            (sdk) =>
                '${sdk.name}  version ${sdk.version}  runner build ${sdk.host.substring(0, 12)}',
          )
          .join('\n');
    case 'path':
      return (await sdks.resolve(
        args.length > 1 ? args[1] : null,
      )).directory.path;
    case 'remove':
      if (args.length != 2) {
        throw ArgumentError('Use zapbird sdk remove <name>.');
      }
      await sdks.remove(args[1]);
      return 'Removed ${args[1]}.';
    default:
      throw ArgumentError(usage);
  }
}

Map<String, String> _options(List<String> args, Set<String> allowed) {
  final values = <String, String>{};
  for (var i = 0; i < args.length; i += 2) {
    if (i + 1 >= args.length || !allowed.contains(args[i])) {
      throw ArgumentError('Unknown or incomplete option: ${args[i]}');
    }
    values[args[i]] = args[i + 1];
  }
  return values;
}

Future<SdkIndex> _readIndex(
  String? address,
  Map<String, String> env,
  SdkDownloader downloader,
  String builtInKey,
  List<String> backupKeys, {
  Directory? state,
}) async {
  final fromEnvironment = env['ZAPBIRD_SDK_INDEX'];
  final given =
      address ??
      (fromEnvironment != null && fromEnvironment.isNotEmpty
          ? fromEnvironment
          : defaultSdkIndexUrl);
  final url = Uri.parse(given);
  var keys = [builtInKey, ...backupKeys];
  final keyFile = env['ZAPBIRD_SDK_KEY'];
  if (keyFile != null && keyFile.isNotEmpty) {
    keys = [await File(keyFile).readAsString()];
  }
  if (keys.first.isEmpty) {
    throw const SdkException(
      'This copy of zapbird has no signing key for the SDK list, so it cannot trust it. '
      'Install with a checksum instead: zapbird sdk install <url> --sha256 <checksum>, '
      'or set ZAPBIRD_SDK_KEY to the publisher\'s public key file.',
    );
  }
  final text = await downloader.text(url);
  final signature = base64.decode(
    (await downloader.text(Uri.parse('$url.sig'), maxBytes: 4096)).trim(),
  );
  var signed = false;
  for (final key in keys) {
    if (key.isNotEmpty &&
        await verifySignature(
          message: utf8.encode(text),
          signature: signature,
          publicKeyPem: key,
        )) {
      signed = true;
      break;
    }
  }
  if (!signed) {
    throw const SdkException(
      'The SDK list is not signed by the publisher, so it was not used.',
    );
  }
  final index = SdkIndex.parse(text, url);
  await _checkNotOlder(index, state);
  return index;
}

/// A list older than one already used is refused, so a copy of an old signed
/// list cannot bring back an SDK that was replaced.
Future<void> _checkNotOlder(SdkIndex index, Directory? folder) async {
  final serial = index.serial;
  if (serial == null || folder == null) return;
  final file = File('${folder.path}/.index-serial');
  int? seen;
  try {
    seen = int.tryParse((await file.readAsString()).trim());
  } on FileSystemException {
    seen = null;
  }
  if (seen != null && serial < seen) {
    throw const SdkException(
      'This SDK list is older than one that was already used, so it was not trusted.',
    );
  }
  if (seen == null || serial > seen) {
    try {
      await folder.create(recursive: true);
      await file.writeAsString('$serial');
    } on FileSystemException {
      // Not being able to remember it only weakens this check.
    }
  }
}

Future<String> _install(
  List<String> args,
  SdkStore sdks,
  SdkDownloader downloader,
  Map<String, String> env,
  void Function(String line) progress,
  String computer,
  String builtInKey,
  List<String> backupKeys,
) async {
  const usage =
      'Use zapbird sdk install, or zapbird sdk install <archive>, <url> --sha256 <checksum>, or --build <build> [--index <url>].';
  File? archive;
  var temporary = false;
  try {
    // With no argument, or --index alone, the newest SDK for this computer.
    final latest = args.isEmpty || args.first == '--index';
    if (latest || args.first == '--build') {
      final options = _options(args, {'--build', '--index'});
      final build = options['--build'];
      final listing = await _readIndex(
        options['--index'],
        env,
        downloader,
        builtInKey,
        backupKeys,
        state: sdks.root,
      );
      final found = listing
          .forComputer(computer)
          .where(
            (s) => build == null || s.host.startsWith(build) || s.name == build,
          )
          .toList();
      if (found.isEmpty) {
        throw SdkException(
          build == null
              ? 'No SDK is published for this computer yet ($computer).'
              : 'No SDK for runner build $build is listed for this computer ($computer). '
                    'Run zapbird sdk available to see what is.',
        );
      }
      if (build == null) {
        // One SDK for each runner build, such as the iPhone runner and the Android runner,
        // since a phone only works with the SDK of its own runner.
        final have = {for (final s in await sdks.list()) s.name};
        final lines = <String>[];
        // The newest overall goes last, so it is the one remembered.
        for (final sdk in _newestOfEachBuild(found).reversed) {
          if (have.contains(sdk.name)) {
            lines.add('Already installed: ${sdk.name}');
            continue;
          }
          lines.add(await _installListed(sdk, sdks, downloader, progress));
        }
        return lines.join('\n');
      }
      return _installListed(found.first, sdks, downloader, progress);
    } else if (args.first.startsWith('https://') ||
        args.first.startsWith('http://')) {
      final options = _options(args.skip(1).toList(), {'--sha256'});
      final sum = options['--sha256'];
      if (sum == null) {
        throw ArgumentError(
          'A download needs its checksum: zapbird sdk install <url> --sha256 <checksum>. '
          'The person who gave you the link has it.',
        );
      }
      archive = await _download(
        downloader,
        sdks,
        Uri.parse(args.first),
        sum.toLowerCase(),
        progress,
      );
      temporary = true;
    } else {
      if (args.length != 1) throw ArgumentError(usage);
      archive = File(args.first);
    }
    final sdk = await sdks.install(archive);
    await sdks.open(sdk);
    return 'Installed ${sdk.name} (version ${sdk.version}) in ${sdk.directory.path}';
  } finally {
    if (temporary && archive != null && await archive.exists()) {
      await archive.delete();
    }
  }
}

/// The newest SDK of each runner build in [listed], which is newest first.
List<SdkListing> _newestOfEachBuild(List<SdkListing> listed) {
  final seen = <String>{};
  return [
    for (final sdk in listed)
      if (seen.add(sdk.host)) sdk,
  ];
}

Future<String> _installListed(
  SdkListing sdk,
  SdkStore sdks,
  SdkDownloader downloader,
  void Function(String line) progress,
) async {
  progress('Downloading ${sdk.name} (${(sdk.size / (1 << 20)).round()} MB)');
  final archive = await _download(
    downloader,
    sdks,
    sdk.url,
    sdk.sha256,
    progress,
  );
  try {
    final installed = await sdks.install(archive);
    await sdks.open(installed);
    return 'Installed ${installed.name} (version ${installed.version}) in ${installed.directory.path}';
  } finally {
    if (await archive.exists()) await archive.delete();
  }
}

Future<File> _download(
  SdkDownloader downloader,
  SdkStore sdks,
  Uri url,
  String sha256,
  void Function(String line) progress,
) {
  var shown = -1;
  return downloader.file(
    url,
    sdks.root,
    sha256: sha256,
    progress: (received, total) {
      if (total == null || total == 0) return;
      final percent = received * 100 ~/ total;
      if (percent ~/ 10 != shown ~/ 10) {
        shown = percent;
        progress('  $percent%');
      }
    },
  );
}
