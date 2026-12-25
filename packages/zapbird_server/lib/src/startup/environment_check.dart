import 'dart:io';
import '../bytecode/bytecode_host.dart';
import '../bytecode/dart_constraint.dart';
import '../bytecode/dart_defines.dart';
import '../bytecode/package_fix.dart';
import '../kernel/flutter_toolchain.dart';
import '../server_options.dart';
import '../tls_identity.dart';
import '../trace.dart';
import 'bytecode_check.dart';
import 'development_check.dart';
import 'local_address.dart';
import 'project_check.dart';

Future<void> checkPort(InternetAddress address, int port) async {
  final socket = await ServerSocket.bind(address, port, shared: false);
  await socket.close();
}

Future<DevelopmentReport> inspectDevelopmentEnvironment(
  List<String> args, {
  bool requireProject = true,
  FlutterToolchain? toolchain,
  Future<List<LocalAddress>> Function()? addresses,
  Future<void> Function()? tls,
  Future<void> Function(InternetAddress, int)? portCheck,
}) async {
  var options = ServerOptions.parse(args);
  final checks = <DevelopmentCheck>[];
  void add(String name, CheckLevel level, String message) =>
      checks.add(DevelopmentCheck(name, level, message));
  if (!args.contains('--host')) {
    try {
      final candidates = preferredAddresses(
        await (addresses ?? localAddresses)(),
      );
      if (candidates.isEmpty)
        throw const DevelopmentException(
          'No private LAN address found. Connect to Wi-Fi or pass --host with a local IPv4 address. Use --host 127.0.0.1 for computer-only checks.',
        );
      options = ServerOptions.parse([...args, '--host', candidates.first.host]);
      add(
        'Network',
        CheckLevel.pass,
        '${candidates.first.host} on ${candidates.first.interface}',
      );
      if (candidates.length > 1)
        add(
          'Network choice',
          CheckLevel.warning,
          'Other addresses: ${candidates.skip(1).map((a) => a.host).join(', ')}. Use --host to select your phone-facing network.',
        );
    } catch (error) {
      add(
        'Network',
        CheckLevel.fail,
        error is DevelopmentException
            ? error.message
            : 'Could not list network interfaces. Pass --host with your private IPv4 address.',
      );
    }
  } else {
    add(
      'Network',
      options.address.isLoopback ? CheckLevel.warning : CheckLevel.pass,
      options.address.isLoopback
          ? '127.0.0.1 is computer-only. Use a private LAN IP to connect your phone.'
          : 'Using ${options.address.address} from --host.',
    );
  }
  traceStep('  network');
  if (requireProject) {
    try {
      add('Project', CheckLevel.pass, await checkProject(options));
    } catch (error) {
      add(
        'Project',
        CheckLevel.fail,
        error is DevelopmentException
            ? error.message
            : 'Cannot read the project. Check its files and permissions.',
      );
    }
  } else {
    add(
      'Project',
      CheckLevel.warning,
      'No project checked. Add --project path to check an app.',
    );
  }
  traceStep('  project');
  if (options.kernel || options.flutterApplication || options.bytecode) {
    try {
      final build =
          await (toolchain ??
                  FlutterCommandToolchain(
                    executable: options.flutterExecutable,
                    timeout: const Duration(seconds: 20),
                  ))
              .describe();
      add(
        'Flutter SDK',
        CheckLevel.pass,
        'Flutter ${build.version} · Dart ${build.dartVersion} · engine ${build.engineRevision}',
      );
      if (build.version != '3.41.7' || !build.dartVersion.startsWith('3.11.5'))
        add(
          'SDK baseline',
          CheckLevel.warning,
          'Zapbird is built for Flutter 3.41.7 / Dart 3.11.5, and this is Flutter ${build.version} / Dart ${build.dartVersion}. '
              'Projects made with another Flutter can ask for a Dart version the runner does not have. '
              'To switch, run git checkout 3.41.7 in your Flutter folder, then flutter doctor.',
        );
    } catch (_) {
      add(
        'Flutter SDK',
        CheckLevel.fail,
        'Could not read ${options.flutterExecutable}. Install Flutter, add its bin folder to PATH, or pass --flutter /path/to/flutter.',
      );
    }
  } else {
    add('Dart SDK', CheckLevel.pass, Platform.version.split(' ').first);
  }
  traceStep('  flutter');
  if (options.bytecode) {
    try {
      final host = await BytecodeHost.open(options.hostSdk!);
      traceStep('  runner host');
      add(
        'Runner host',
        CheckLevel.pass,
        '${host.targetPlatform == 'android' ? 'Android' : 'iOS'} build ${host.digest.substring(0, 12)} · ${host.bundled.length} packages built in (zapbird versions --packages lists them)',
      );
      if (requireProject &&
          !checks.any(
            (c) => c.name == 'Project' && c.level == CheckLevel.fail,
          )) {
        try {
          final manifest = File('${options.project.path}/pubspec.yaml');
          if (await manifest.exists()) {
            final text = await manifest.readAsString();
            if (dartTooNew(text)) {
              add(
                'Dart version',
                CheckLevel.fail,
                'pubspec.yaml needs Dart ${dartLowerBound(text)} or newer, and this '
                    'runner reads up to Dart $runnerDartLanguage (Flutter '
                    '$runnerFlutterVersion). Run zapbird doctor --fix to set it, '
                    'or use Flutter $runnerFlutterVersion.',
              );
            } else {
              final resolved = await resolvedLanguageVersion(options.project);
              if (resolved != null && languageTooNew(resolved)) {
                add(
                  'Dart version',
                  CheckLevel.fail,
                  'The project is set up for Dart $resolved, and this runner '
                      'reads up to Dart $runnerDartLanguage. Run zapbird doctor '
                      '--fix, or flutter pub get, to refresh it.',
                );
              }
            }
          }
          final defines = await DartDefines.read(
            pairs: options.defines,
            file: options.defineFile,
          );
          checks.addAll(
            await checkBytecodeProject(
              host,
              options.project,
              defines: defines,
              allowSecrets: options.allowSecrets,
            ),
          );
        } on Object catch (error) {
          add('Project check', CheckLevel.fail, error.toString());
        }
      }
    } on BytecodeHostException catch (error) {
      add('Runner host', CheckLevel.fail, error.message);
    }
  }
  traceStep('  bytecode project check');
  try {
    if (tls != null) {
      await tls();
    } else {
      await TlsIdentity.generate(options.address.address);
    }
    add(
      'OpenSSL / TLS',
      CheckLevel.pass,
      'Local TLS certificate generation works.',
    );
  } catch (_) {
    add(
      'OpenSSL / TLS',
      CheckLevel.fail,
      'Cannot generate local certificates. Install a working OpenSSL with req -addext support and add it to PATH.',
    );
  }
  if (!checks.any((c) => c.name == 'Network' && c.level == CheckLevel.fail)) {
    try {
      await (portCheck ?? checkPort)(options.address, options.port);
      add(
        'Server port',
        CheckLevel.pass,
        '${options.address.address}:${options.port} is available.',
      );
    } on SocketException {
      if (await _zapbirdAnswers(options.address, options.port)) {
        add(
          'Server port',
          CheckLevel.warning,
          'zapbird is already running on port ${options.port}, probably in another terminal. '
              'Stop it with Ctrl+C before starting another, or use --port.',
        );
      } else {
        add(
          'Server port',
          CheckLevel.fail,
          'Cannot bind ${options.address.address}:${options.port}. Check that this IP belongs to your computer; stop the program using the port or choose another --port.',
        );
      }
    }
  }
  return DevelopmentReport(options, List.unmodifiable(checks));
}

/// True when what listens on [port] is a Zapbird server, which signs its
/// certificate as "Zapbird local session".
Future<bool> _zapbirdAnswers(InternetAddress address, int port) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2)
    ..findProxy = (_) => 'DIRECT';
  var ours = false;
  client.badCertificateCallback = (certificate, host, _) {
    ours = certificate.issuer.contains('Zapbird local session');
    return false;
  };
  try {
    final request = await client
        .getUrl(Uri.parse('https://${address.address}:$port/'))
        .timeout(const Duration(seconds: 3));
    await request.close();
  } on Object {
    // A refused certificate is how a Zapbird server answers here.
  } finally {
    client.close(force: true);
  }
  return ours;
}
