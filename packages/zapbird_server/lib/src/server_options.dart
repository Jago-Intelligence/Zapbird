import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';

final class ServerOptions {
  ServerOptions._(
    this.project,
    this.address,
    this.port,
    this.sessionLifetime,
    this.flutterApplication,
    this.kernel,
    this.flutterExecutable,
    this.bytecode,
    this.hostSdk,
    this.defines,
    this.defineFile,
    this.allowSecrets,
    this.allowPhoneEdit,
    this.qrLifetime,
    this.singleUseQr,
    this.verbose,
    this.showLink,
    this.tailscale,
  );
  final Directory project;
  final InternetAddress address;
  final int port;
  final Duration sessionLifetime;
  final bool flutterApplication;

  /// Serve the project compiled by the Flutter tool, with no widget limits.
  final bool kernel;
  final String flutterExecutable;

  /// Serve the project compiled to bytecode for a release build of the runner.
  final bool bytecode;

  /// The folder that describes that runner build, for [bytecode].
  final Directory? hostSdk;

  /// `NAME=value` pairs for `String.fromEnvironment`, from `--dart-define`.
  final List<String> defines;

  /// A JSON or `.env` file of the same, from `--dart-define-from-file`.
  final String? defineFile;

  /// Send a project that holds keys which belong on a server.
  final bool allowSecrets;

  /// Let the phone read and change the project's Dart files.
  final bool allowPhoneEdit;

  /// How long the QR code and link keep working. The default is a day.
  final Duration qrLifetime;

  /// The QR code and link work once.
  final bool singleUseQr;

  /// Print every request the phone makes, with its status and time.
  final bool verbose;

  /// Print the long pairing link too. It holds the QR secret, so it is off by default.
  final bool showLink;

  /// Also serve on this computer's Tailscale address, when it has one, so a
  /// phone on another network reaches it. On unless --no-tailscale.
  final bool tailscale;
  factory ServerOptions.parse(
    List<String> args, {
    Map<String, String>? environment,
  }) {
    final values = <String, String>{};
    final defines = <String>[];
    final allowSecrets = args.contains('--allow-secrets');
    final allowPhoneEdit = args.contains('--allow-phone-edit');
    final singleUseQr = args.contains('--single-use-qr');
    final verbose = args.contains('--verbose');
    final showLink = args.contains('--show-link');
    final tailscale = !args.contains('--no-tailscale');
    args = [
      for (final arg in args)
        if (arg != '--allow-secrets' &&
            arg != '--allow-phone-edit' &&
            arg != '--single-use-qr' &&
            arg != '--verbose' &&
            arg != '--show-link' &&
            arg != '--no-tailscale')
          arg,
    ];
    if (args.length.isOdd)
      throw ArgumentError(
        'Each option needs a value, for example --project examples/demoapp. Remove stray spaces after line-continuation backslashes.',
      );
    for (var i = 0; i < args.length; i += 2) {
      if (!{
            '--project',
            '--host',
            '--port',
            '--session-seconds',
            '--runtime',
            '--flutter',
            '--host-sdk',
            '--dart-define',
            '--dart-define-from-file',
            '--qr-hours',
          }.contains(args[i]) ||
          (args[i] != '--dart-define' && values.containsKey(args[i]))) {
        throw ArgumentError('Unknown or duplicate option: ${args[i]}');
      }
      if (args[i] == '--dart-define') {
        defines.add(args[i + 1]);
      } else {
        values[args[i]] = args[i + 1];
      }
    }
    final sessionSeconds = int.tryParse(values['--session-seconds'] ?? '900');
    if (sessionSeconds == null || sessionSeconds < 1 || sessionSeconds > 900) {
      throw ArgumentError('Session duration must be between 1 and 900 seconds');
    }
    final qrHours = int.tryParse(values['--qr-hours'] ?? '24');
    if (qrHours == null || qrHours < 1 || qrHours > 24) {
      throw ArgumentError('--qr-hours must be a whole number from 1 to 24.');
    }
    final runtime = values['--runtime'] ?? 'kernel';
    if (!{'widgets', 'flutter', 'kernel', 'bytecode'}.contains(runtime))
      throw ArgumentError(
        'Use --runtime kernel, bytecode, flutter or widgets.',
      );
    final hostSdk =
        values['--host-sdk'] ??
        (environment ?? Platform.environment)['ZAPBIRD_HOST_SDK'];
    if (runtime == 'bytecode' && (hostSdk == null || hostSdk.isEmpty)) {
      throw ArgumentError(
        'Use --host-sdk with the runner host folder, or set ZAPBIRD_HOST_SDK.',
      );
    }
    if (runtime != 'bytecode' && values.containsKey('--host-sdk')) {
      throw ArgumentError('--host-sdk is only for --runtime bytecode.');
    }
    if (runtime != 'bytecode' &&
        (defines.isNotEmpty ||
            values.containsKey('--dart-define-from-file') ||
            allowSecrets ||
            allowPhoneEdit)) {
      throw ArgumentError(
        '--dart-define, --dart-define-from-file, --allow-secrets and --allow-phone-edit are only for --runtime bytecode.',
      );
    }
    final host = values['--host'] ?? '127.0.0.1';
    final port = int.tryParse(values['--port'] ?? '8443');
    final address = InternetAddress.tryParse(host);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        port == null ||
        port < 1024 ||
        port > 65535 ||
        !isLocalEndpoint(Uri.parse('https://$host:$port'))) {
      throw ArgumentError('Use a local IPv4 interface and port 1024–65535');
    }
    return ServerOptions._(
      Directory(values['--project'] ?? '.'),
      InternetAddress(host),
      port,
      Duration(seconds: sessionSeconds),
      runtime == 'flutter',
      runtime == 'kernel',
      values['--flutter'] ?? 'flutter',
      runtime == 'bytecode',
      runtime == 'bytecode' ? Directory(hostSdk!) : null,
      List.unmodifiable(defines),
      values['--dart-define-from-file'],
      allowSecrets,
      allowPhoneEdit,
      Duration(hours: qrHours),
      singleUseQr,
      verbose,
      showLink,
      tailscale,
    );
  }
}
