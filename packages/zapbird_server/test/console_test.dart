import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late StringBuffer out;
  late StringBuffer err;
  Console make({bool? color, Map<String, String> env = const {}}) {
    out = StringBuffer();
    err = StringBuffer();
    return Console(
      out: out,
      err: err,
      environment: env,
      colorOut: color,
      colorErr: color,
    );
  }

  const green = '\x1b[32m';
  const yellow = '\x1b[33m';
  const red = '\x1b[31m';
  const grey = '\x1b[90m';
  const reset = '\x1b[0m';

  test('with colour off the words are printed as they are', () {
    final console = make(color: false);
    console
      ..success('Compiled 10 bytes in 5 ms')
      ..warning('Warning: x')
      ..error('Compilation failed')
      ..debug('[server] x')
      ..info('plain');
    expect(out.toString(), 'Compiled 10 bytes in 5 ms\n[server] x\nplain\n');
    expect(err.toString(), 'Warning: x\nCompilation failed\n');
  });

  test('with colour on each kind of line has its own colour', () {
    final console = make(color: true);
    console
      ..success('ok')
      ..warning('careful')
      ..error('bad')
      ..debug('detail')
      ..info('plain');
    expect(out.toString(), '${green}ok$reset\n${grey}detail$reset\nplain\n');
    expect(err.toString(), '${yellow}careful$reset\n${red}bad$reset\n');
  });

  test('every line of a message is coloured on its own', () {
    final console = make(color: true);
    console.error('first\n\nsecond');
    expect(err.toString(), '${red}first$reset\n\n${red}second$reset\n');
  });

  test('NO_COLOR and FORCE_COLOR decide over the stream', () {
    expect(
      make(color: true, env: {'NO_COLOR': '1'}).paint(LogLevel.error, 'x'),
      'x',
    );
    expect(
      make(color: false, env: {'FORCE_COLOR': '1'}).paint(LogLevel.error, 'x'),
      '${red}x$reset',
    );
    expect(
      make(color: true, env: {'FORCE_COLOR': '0'}).paint(LogLevel.error, 'x'),
      'x',
    );
  });

  test('a stream that is not the terminal gets no colour', () {
    // Captured output, as tests and pipes get it, is never coloured.
    final console = Console(
      out: StringBuffer(),
      err: StringBuffer(),
      environment: {},
    );
    expect(console.paint(LogLevel.success, 'x'), 'x');
  });

  test('phone lines are tagged, and coloured by how serious they are', () {
    final console = make(color: true);
    console
      ..phone('hello', isError: false)
      ..phone('Warning: slow frame', isError: false)
      ..phone('Exception: boom', isError: false)
      ..phone('stack trace', isError: true);
    expect(
      out.toString(),
      '${grey}[phone]$reset hello\n${grey}[phone]$reset ${yellow}Warning: slow frame$reset\n',
    );
    expect(
      err.toString(),
      '${grey}[phone]$reset ${red}Exception: boom$reset\n${grey}[phone]$reset ${red}stack trace$reset\n',
    );
  });

  test('build and server lines are coloured by what they say', () {
    expect(
      Console.reportLevel('Patched 1 method in place (130 ms)'),
      LogLevel.success,
    );
    expect(
      Console.reportLevel('Compiled 5501 bytes in 12 ms'),
      LogLevel.success,
    );
    expect(
      Console.reportLevel('Full reload needed: new field'),
      LogLevel.warning,
    );
    expect(Console.reportLevel('No code change to apply'), LogLevel.debug);
    expect(Console.reportLevel('Could not reload: x'), LogLevel.error);
    expect(Console.reportLevel('Compiling demo to bytecode…'), LogLevel.info);
  });
}
