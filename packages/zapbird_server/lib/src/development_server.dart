import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

import 'app_info_reader.dart';
import 'artifact_source.dart';
import 'bytecode/bytecode_host.dart';
import 'bytecode/bytecode_project_source.dart';
import 'bytecode/dart_defines.dart';
import 'bytecode/module_validator.dart';
import 'bytecode/package_fix.dart';
import 'bytecode/project_assets.dart';
import 'connect_requests.dart';
import 'console.dart';
import 'editor_opener.dart';
import 'kernel/flutter_toolchain.dart';
import 'kernel/kernel_bundle_source.dart';
import 'kernel/kernel_project_source.dart';
import 'kernel/project_files.dart';
import 'kernel/vm_session.dart';
import 'pairing_presentation.dart';
import 'pairing_store.dart';
import 'phone_editor.dart';
import 'project_artifact_source.dart';
import 'project_watcher.dart';
import 'secure_server.dart';
import 'server_exception.dart';
import 'server_options.dart';
import 'startup/development_check.dart';
import 'startup/environment_check.dart';
import 'startup/local_address.dart';
import 'startup/server_watchdog.dart';
import 'tls_identity.dart';
import 'trace.dart';

/// What the server offers: the small interpreted artifacts, or a compiled
/// Flutter project.
final class _Target {
  _Target({
    required this.runtime,
    required this.project,
    required this.status,
    required this.watcher,
    this.artifacts = const NoArtifactSource(),
    this.assets,
    this.kernel,
    this.reload,
    this.attach,
    this.keys = const {},
    this.diagnostics,
    this.restart,
    this.editor,
    this.close,
    this.opener,
    this.ready,
  });

  /// Done when the first build is, whether it worked or not.
  final Future<void>? ready;
  final RuntimeDescriptor runtime;
  final String project;
  final PreviewStatus Function() status;
  final ProjectWatcher watcher;
  final ArtifactSource artifacts;
  final AssetBundleSource? assets;
  final KernelBundleSource? kernel;
  final Future<KernelReloadResult> Function(KernelReloadRequest)? reload;
  final Future<void> Function(KernelAttachRequest)? attach;

  /// Keys typed in the terminal, with what each does.
  final Map<String, ({String help, Future<void> Function() run})> keys;
  final String? Function()? diagnostics;
  final Future<PreviewStatus> Function(RestartMode)? restart;
  final PhoneEditor? editor;
  final Future<void> Function()? close;
  final EditorOpener? opener;
}

Future<_Target> _artifactTarget(ServerOptions options) async {
  final source = await ProjectArtifactSource.open(
    options.project,
    flutterApplication: options.flutterApplication,
    onDiagnostic: (message) => Console.shared.error(
      'Compilation failed: $message\nCorrect the entrypoint and save. Keeping the previous valid preview.',
    ),
  );
  try {
    await source.currentManifest();
  } catch (_) {}
  return _Target(
    runtime: source.runtime,
    project: source.project.name,
    status: () => source.status,
    watcher: ProjectWatcher(source),
    artifacts: source,
  );
}

Future<_Target> _bytecodeTarget(ServerOptions options) async {
  final BytecodeHost host;
  try {
    host = await BytecodeHost.open(options.hostSdk!);
  } on BytecodeHostException catch (error) {
    throw DevelopmentException('Runner host: ${error.message}');
  }
  // A project made with a newer Flutter asks for a Dart the runner's compiler
  // cannot read. It is set to the runner's before anything is compiled.
  final dart = await matchDartToRunner(
    options.project,
    flutter: options.flutterExecutable,
  );
  for (final line in dart.lines) {
    Console.shared.info(line);
  }
  final warning = options.defineFile == null
      ? null
      : await DartDefines.commitWarning(options.defineFile!, options.project);
  if (warning != null) Console.shared.warning('Warning: $warning');
  // Once the server stops, a build still finishing says nothing.
  var closed = false;
  final source = await BytecodeProjectSource.open(
    options.project,
    host: host,
    // Read again on every build, so a new key is picked up when the file changes.
    defines: () =>
        DartDefines.read(pairs: options.defines, file: options.defineFile),
    allowSecrets: options.allowSecrets,
    onPatch: Console.shared.report,
    refused: _refusedFolder(),
    patchMode:
        const {
          'off',
          'on-request',
        }.contains(Platform.environment['ZAPBIRD_PATCHES'])
        ? Platform.environment['ZAPBIRD_PATCHES']
        : null,
    patchValidator: host.moduleCheck == null
        ? null
        : ResidentModuleValidator(
            executable: host.moduleCheck!.host.path,
            arguments: (path) => host.moduleCheck!.arguments([path]),
          ),
    assets: FlutterProjectAssetBuilder(
      FlutterCommandToolchain(executable: options.flutterExecutable),
    ),
    onDiagnostic: (message) {
      if (closed) return;
      Console.shared.error(
        'Compilation failed:\n$message\nCorrect the error and save. Keeping the previous valid build.',
      );
    },
  );
  Console.shared.info('Compiling ${source.name} to bytecode…');
  String? lastAssets;
  String? lastBuild;
  Future<Object?> compile() async {
    final timer = Stopwatch()..start();
    final manifest = await source.currentManifest();
    if (closed) return null;
    // The first build and the watcher's first look can end on the same one.
    if (manifest != null && manifest.digest != lastBuild) {
      lastBuild = manifest.digest;
      Console.shared.success(
        'Compiled ${manifest.size} bytes in ${timer.elapsedMilliseconds} ms',
      );
      final assets = await source.currentAssets();
      if (assets != null && assets.digest != lastAssets) {
        lastAssets = assets.digest;
        final size = assets.files.fold<int>(0, (sum, f) => sum + f.size);
        Console.shared.debug(
          'Assets: ${assets.files.length} files, $size bytes',
        );
      }
    }
    return null;
  }

  // A first build that takes long says where it is, so it is never mistaken
  // for a server that stopped.
  final waited = Stopwatch()..start();
  final slow = Timer.periodic(const Duration(seconds: 20), (_) {
    Console.shared.warning(
      'Still building ${source.name} (${waited.elapsed.inSeconds} s). '
      'Last step done: ${source.lastStep}.',
      toErr: false,
    );
  });
  final first = compile()
      .then<void>((_) {}, onError: (Object _) {})
      .whenComplete(slow.cancel);
  return _Target(
    ready: first,
    runtime: bytecodeProfile,
    project: source.name,
    status: () => source.status,
    watcher: ProjectWatcher.of(
      root: source.root.path,
      refresh: compile,
      extraRoots: () => localPackageLibraries(source.root),
    ),
    artifacts: source,
    assets: source,
    diagnostics: () => source.diagnostics,
    keys: {
      'R': (
        help: 'restart the app',
        run: () async {
          // The phone sees the new build and loads it from the start.
          await source.restart(full: false);
        },
      ),
    },
    restart: (mode) async {
      final full = mode == RestartMode.full;
      final timer = Stopwatch()..start();
      await source.restart(full: full);
      Console.shared.success(
        '${full ? 'Full restart' : 'Hot restart'} built in ${timer.elapsedMilliseconds} ms',
      );
      return source.status;
    },
    editor: options.allowPhoneEdit ? PhoneEditor(source.root) : null,
    opener: EditorOpener(source.root, package: source.name),
    close: () async {
      closed = true;
      await first;
      await source.close();
    },
  );
}

Future<_Target> _kernelTarget(ServerOptions options) async {
  final source = await KernelProjectSource.open(
    options.project,
    toolchain: FlutterCommandToolchain(executable: options.flutterExecutable),
    onDiagnostic: (message) => stderr.writeln(
      'Build failed:\n$message\nCorrect the error and save. Keeping the previous valid build.',
    ),
  );
  stdout.writeln('Building ${source.name} with Flutter…');
  try {
    await source.refresh();
  } catch (_) {}
  // Output of the project, which arrives over the VM service, goes to the
  // terminal like `flutter run` shows it.
  final session = VmSession(onOutput: stdout.writeln);
  return _Target(
    runtime: kernelProfile,
    project: source.name,
    status: () => source.status,
    watcher: ProjectWatcher.of(
      root: source.root.path,
      refresh: () async {
        final base = source.status.digest;
        final before = (await source.updates())?.updates.length ?? 0;
        final timer = Stopwatch()..start();
        await source.refresh();
        final list = await source.updates();
        final seconds = (timer.elapsedMilliseconds / 1000).toStringAsFixed(1);
        if (list == null) return null;
        if (list.base != base) {
          Console.shared.success(
            'Built ${list.base.substring(0, 12)} in ${seconds}s',
          );
        } else if (list.updates.length > before) {
          final update = list.updates.last;
          Console.shared.success(
            'Hot reload ready: ${update.size} bytes in ${timer.elapsedMilliseconds} ms',
          );
        }
        return null;
      },
    ),
    kernel: source,
    reload: session.reload,
    attach: session.attach,
    keys: {
      'r': (
        help: 'hot reload',
        run: () async {
          final result = await session.reassemble();
          if (result.ok) {
            Console.shared.success('Hot reloaded.');
          } else {
            Console.shared.error('Could not reload: ${result.reason}');
          }
        },
      ),
      'R': (
        help: 'restart the app',
        run: () async {
          source.restart();
          stdout.writeln('Restarting the app on the phone…');
        },
      ),
    },
    close: () async {
      await session.close();
      await source.close();
    },
  );
}

/// Where refused patches are kept, next to the installed SDKs.
Directory? _refusedFolder() {
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  return home == null || home.isEmpty
      ? null
      : Directory('$home/.zapbird/refused');
}

/// The key that shows a new QR code: `r`, unless the project uses it.
String _rotateKey(_Target target) => target.keys.containsKey('r') ? 'p' : 'r';

/// The keys the terminal listens for, in one line.
String _hint(_Target target) {
  final keys = [
    for (final entry in target.keys.entries)
      'Enter ${entry.key} to ${entry.value.help}',
    'Enter ${_rotateKey(target)} for a new QR code',
    'Ctrl+C to stop',
  ];
  return '${keys.join(' · ')}.';
}

String _clock() {
  final t = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// This computer's Tailscale address, when Tailscale runs and the port is free
/// there too.
Future<String?> _tailscaleHost(ServerOptions options) async {
  try {
    final found = tailscaleAddress(await localAddresses());
    if (found == null || found.host == options.address.address) return null;
    final probe = await ServerSocket.bind(found.host, options.port);
    await probe.close();
    return found.host;
  } on Object {
    return null;
  }
}

String _span(Duration d) => d.inHours == 1 ? '1 hour' : '${d.inHours} hours';

/// The phone runs another runner build than the SDK this server compiles for.
/// The server has stopped; starting it again with the SDK for [build] and the
/// same [carry] lets the phone go on without a new QR code.
final class RunnerBuildMismatch implements Exception {
  const RunnerBuildMismatch(this.build, this.carry);

  /// The start of the phone's runner build, as the phone reported it.
  final String build;
  final DevelopmentCarry carry;
  @override
  String toString() => 'The phone runs runner build $build';
}

/// What a server hands to the next one when it restarts for another runner
/// build: the certificate the phone trusts and the pairing it holds, so its QR
/// code and session stay good.
final class DevelopmentCarry {
  const DevelopmentCarry(this.identity, this.pairing);
  final TlsIdentity identity;
  final PairingStore pairing;
}

/// The phone says so when the build it got was made for another runner. That
/// line is the only place an older runner names its build.
final _runnerBuild = RegExp(
  r'This runner \(build ([0-9a-f]{12})\) is not the one your computer is',
);

/// The terminal's lines. stdin can be listened to only once, and a server that
/// restarts for another runner build listens again.
final Stream<String> _terminalLines = stdin
    .transform(utf8.decoder)
    .transform(const LineSplitter())
    .asBroadcastStream();

/// Serves the project until it is stopped.
///
/// [switchRunner] is asked when the phone reports a runner build this server
/// does not compile for. When it returns true the server stops and throws
/// [RunnerBuildMismatch], so the caller can start it again with that build's
/// SDK and the [carry] it holds.
Future<void> runDevelopmentServer(
  List<String> args, {
  bool Function(String build)? switchRunner,
  DevelopmentCarry? carry,
}) async {
  traceStart();
  // The certificate the start makes next is the real test of OpenSSL.
  final report = await inspectDevelopmentEnvironment(args, tls: () async {});
  traceStep('checked the computer');
  if (!report.ready) throw DevelopmentException(report.failures);
  for (final check in report.checks) {
    if (check.name == 'Server port' && check.level == CheckLevel.warning) {
      throw DevelopmentException(check.message);
    }
  }
  final options = report.options;
  for (final check in report.checks.where(
    (c) => c.name.startsWith('Network'),
  )) {
    stdout.writeln(check.message);
  }
  // With Tailscale on, the phone can also reach this computer from any network.
  final tailnet = options.tailscale && !options.address.isLoopback
      ? await _tailscaleHost(options)
      : null;
  traceStep('looked for Tailscale');
  // The certificate and the project are independent, so they are made together.
  final (identity, target) = await (
    () async {
      final made =
          carry?.identity ??
          await TlsIdentity.generate(options.address.address, also: [?tailnet]);
      traceStep('made the certificate');
      return made;
    }(),
    () async {
      final made = options.kernel
          ? await _kernelTarget(options)
          : options.bytecode
          ? await _bytecodeTarget(options)
          : await _artifactTarget(options);
      traceStep('opened the project');
      return made;
    }(),
  ).wait;
  final pairing =
      carry?.pairing ??
      PairingStore(
        runtime: target.runtime,
        sessionLifetime: options.sessionLifetime,
        pairingLifetime: options.qrLifetime,
        singleUse: options.singleUseQr,
        hardExpiry: DateTime.now().toUtc().add(
          const Duration(days: TlsIdentity.validDays) -
              const Duration(hours: 1),
        ),
      );
  late final SecureDevServer server;
  String? otherRunner;
  final stop = Completer<void>();
  void stopping(Object? _) {
    if (!stop.isCompleted) stop.complete();
  }

  /// The runner build of the phone, from the User-Agent of its requests or from a
  /// line it printed. When it is not the build this server compiles for, the server
  /// stops, so the caller can start it again with the SDK for that build. The QR code
  /// and the session carry over. True when it switches.
  String? namedRunner;
  bool noteRunner(String build) {
    if (otherRunner != null || build == namedRunner) return false;
    namedRunner = build;
    if (!(switchRunner?.call(build) ?? false)) return false;
    otherRunner = build;
    Console.shared.warning(
      'Your phone runs runner build $build. Switching to the SDK for it. The QR code stays the same: scan it again.',
      toErr: false,
    );
    stopping(null);
    return true;
  }

  final requests = ConnectRequests(certificate: identity.certificate);
  PairingTicket ticketNow() => PairingTicket.fromJson({
    'schemaVersion': 1,
    'endpoint': 'https://${options.address.address}:${server.port}',
    'project': target.project,
    'runtime': target.runtime.toJson(),
    'secret': pairing.secret,
    'expiresAt': pairing.pairingExpiresAt.millisecondsSinceEpoch,
    'certificate': base64Encode(identity.certificate),
    if (tailnet != null) 'alternates': ['https://$tailnet:${server.port}'],
  });
  requests.onRequest = (request) {
    stdout.writeln(
      '\nA phone asks to connect: ${request.device} at ${request.address}.\n'
      '  Look at the code on the phone. If it is the same as this one (${request.shownCode}),\n'
      '  type the code from the phone here and press Enter to allow it. Type n to refuse.',
    );
  };
  try {
    server = await SecureDevServer.bind(
      connect: ({required nonce, required device, required address}) async {
        if (!requests.hasRoom) throw const ServerException(429);
        final outcome = await requests.submit(
          nonce: nonce,
          device: device,
          address: address,
        );
        switch (outcome) {
          case ConnectOutcome.approved:
            if (options.singleUseQr) pairing.rotate();
            return ticketNow();
          case ConnectOutcome.refused:
            throw const ServerException(403);
          case ConnectOutcome.expired:
            throw const ServerException(408);
        }
      },
      paired: (address) =>
          Console.shared.success('A phone connected from $address.'),
      trace: options.verbose
          ? (line) => Console.shared.debug('[server] ${_clock()} $line')
          : null,
      context: identity.context,
      source: target.artifacts,
      assets: target.assets,
      kernel: target.kernel,
      reload: target.reload,
      attach: target.attach,
      pairing: pairing,
      address: options.address,
      also: [if (tailnet != null) InternetAddress(tailnet)],
      port: options.port,
      previewStatus: target.status,
      diagnostics: target.diagnostics,
      restart: target.restart,
      editor: target.editor,
      opener: target.opener,
      appInfo: () => readAppInfo(options.project),
      runnerSeen: noteRunner,
      log: (batch) {
        for (final entry in batch.entries) {
          final build = _runnerBuild.firstMatch(entry.text)?.group(1);
          if (build != null && noteRunner(build)) continue;
          Console.shared.phone(
            entry.text,
            isError: entry.level == ProjectLogLevel.error,
          );
        }
      },
    );
  } catch (_) {
    await target.close?.call();
    rethrow;
  }
  final watcher = target.watcher..start();
  PairingPresentation? presentation;

  final watchdog = ServerWatchdog(
    address: options.address.address,
    certificateExpires: identity.expiresAt,
    notice: (message) => Console.shared.warning(message, toErr: false),
    onProblem: (String message) {
      Console.shared.error(message);
      stopping(null);
    },
  )..start();
  final signals = <StreamSubscription<ProcessSignal>>[
    ProcessSignal.sigint.watch().listen(stopping),
  ];
  if (!Platform.isWindows)
    signals.add(ProcessSignal.sigterm.watch().listen(stopping));
  Future<void> showPairing() async {
    await presentation?.close();
    final ticket = ticketNow();
    presentation = await PairingPresentation.create(ticket);
    stdout.writeln(
      'Project: ${target.project} · ${options.kernel
          ? 'Full Flutter'
          : options.bytecode
          ? 'Bytecode'
          : options.flutterApplication
          ? 'Interpreted Flutter'
          : 'Bounded widgets'}',
    );
    stdout.writeln(
      'Phone: open Zapbird, enable Trusted Flutter apps for full apps, scan this QR and approve ${target.project}.',
    );
    stdout.writeln(
      options.bytecode
          ? 'Keep the phone on the same network. The runner must be the release build made for this host.'
          : 'Keep the phone on the same network. On iPhone, keep the runner debug session attached.',
    );
    stdout.writeln('Pairing QR: ${presentation!.path}');
    stdout.writeln(
      options.singleUseQr
          ? 'This QR code works once. Type p and press Enter for a new one.'
          : 'This QR code and link keep working for ${_span(options.qrLifetime)} while this server runs, including after you close and reopen the runner. Type p and press Enter for a new one; stopping the server ends it.',
    );
    stdout.writeln(
      'Without the QR code: in Zapbird choose Enter link and type ${options.address.address}:${server.port}, then type the code shown on the phone here.',
    );
    if (options.showLink) {
      stdout.writeln('Pairing link: ${PairingLink.encode(ticket)}');
    }
    if (target.editor != null) {
      stdout.writeln(
        'Phone editing is on: the phone can change the Dart files in ${target.project}/lib.',
      );
    }
    if (stdout.hasTerminal &&
        stdout.terminalColumns >= presentation!.terminalWidth) {
      stdout.writeln(presentation!.terminalQr);
    }
  }

  var rotating = false;
  final input = _terminalLines.listen((line) {
    final key = line.trim();
    if (key == 'n') {
      if (requests.refuse()) stdout.writeln('Refused.');
      return;
    }
    if (key == 'y') {
      stdout.writeln(
        requests.pending.isEmpty
            ? 'No phone is waiting.'
            : 'To allow it, type the 6-digit code that the phone shows, not y.',
      );
      return;
    }
    if (RegExp(r'^[0-9]{3} ?[0-9]{3}$').hasMatch(key)) {
      if (requests.approveCode(key)) {
        Console.shared.success('Allowed.');
      } else {
        Console.shared.warning(
          'No waiting phone has that code. Check the number on the phone.',
          toErr: false,
        );
      }
      return;
    }
    final action = target.keys[key];
    if (action != null) {
      unawaited(action.run());
      return;
    }
    // Projects with their own `r` key keep `p` for a new QR code.
    final rotateKey = _rotateKey(target);
    if ((key == rotateKey || key == 'p') && !rotating) {
      rotating = true;
      pairing.rotate();
      unawaited(
        showPairing()
            .catchError((Object _) {
              stopping(null);
            })
            .whenComplete(() => rotating = false),
      );
    }
  });
  traceStep('server is up');
  try {
    // The QR code waits for the first build, so a project that does not compile
    // never shows one. After a failed first build it is shown once a save builds.
    await target.ready;
    if (target.ready != null && target.status().error != null) {
      Console.shared.warning(
        'No QR code yet: the project does not compile. Fix the error above and '
        'save. The QR code appears when it builds.',
        toErr: false,
      );
      while (target.status().error != null && !stop.isCompleted) {
        await Future.any<void>([
          stop.future,
          Future<void>.delayed(const Duration(milliseconds: 500)),
        ]);
      }
    }
    if (!stop.isCompleted) await showPairing();
    traceStep('QR code shown');
    Console.shared.success(
      'Serving ${target.project} on ${options.address.address}:${server.port}. Session lifetime: ${options.sessionLifetime.inSeconds}s. ${_hint(target)}',
    );
    if (tailnet != null) {
      stdout.writeln(
        'Tailscale: also on $tailnet:${server.port}. With Tailscale on in the phone too, '
        'it stays connected on any network. Turn this off with --no-tailscale.',
      );
    }
    await stop.future;
  } finally {
    watchdog.stop();
    await input.cancel();
    for (final signal in signals) {
      await signal.cancel();
    }
    await watcher.close();
    // A switch to another runner build keeps the QR code and the sessions for
    // the server that starts next; any other stop ends them.
    await server.close(keepPairing: otherRunner != null);
    await target.close?.call();
    await presentation?.close();
  }
  final build = otherRunner;
  if (build != null) {
    throw RunnerBuildMismatch(build, DevelopmentCarry(identity, pairing));
  }
}
