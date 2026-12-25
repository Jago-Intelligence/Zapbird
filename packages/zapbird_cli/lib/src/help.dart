const cliVersion = '0.2.3';

const _commands = <String, String>{
  'start': 'Serve your project to the Zapbird runner on your phone',
  'doctor': 'Check your computer, project and runner (add --fix to repair)',
  'versions': 'Show every version in play: tool, Flutter, runner, packages',
  'sdk': 'Install and manage runner SDKs',
  'upgrade': 'Update zapbird and the runner SDK to the newest versions',
  'create': 'Make a new Flutter app, ready for Zapbird',
  'init': 'Write zapbird.yaml: the permissions your store build needs',
  'config':
      'Write zapbird.yaml into Info.plist and AndroidManifest.xml (apply, check)',
  'release':
      'Check a project before you upload it to the stores (release check)',
  'help': 'Show help for a command or topic',
};

List<String> commandNames() => _commands.keys.toList();

String overview() =>
    '''Zapbird $cliVersion: run your Flutter app on your phone in milliseconds.

Usage: zapbird <command> [options]

Commands:
${_commands.entries.map((e) => '  ${e.key.padRight(10)}${e.value}').join('\n')}

Topics:
  install   How to install zapbird, the runner SDK and the runner
  security  What protects your project and your phone

Run zapbird help <command or topic> for details.
Run zapbird --version to print the version.

First time:
  1. zapbird sdk install             (downloads the SDK for this computer)
  2. cd your_app
  3. zapbird doctor
  4. zapbird start                   then scan the QR code with the runner

Before a store build:
  zapbird config apply               write zapbird.yaml into the project
  zapbird release check              what is still missing before upload

More: zapbird help install''';

const _startHelp =
    '''zapbird start: serve your project to the runner on your phone.

Usage: zapbird start [options]

Run it inside your app folder, or pass --project. It prints a QR code and a link.
The QR code and link keep working for 24 hours while the server runs, also after
you close and reopen the runner. Type p and press Enter for a new one.

With a runner SDK installed it starts the fast bytecode mode on its own. Without
one it serves the full Flutter (kernel) mode.

Options:
  --project <folder>          The app folder. Default: the current folder.
  --host <ip>                 The network address of this computer. Default: found for you.
  --port <number>             Port 1024-65535. Default: 8443.
  --runtime <name>            bytecode (fast, needs an SDK), kernel (full Flutter),
                              flutter or widgets (smaller previews).
  --sdk <build>               Choose an installed SDK by runner build or name. Without
                              it, start uses the SDK your phone matched last, else the
                              one installed last. If the phone runs another installed
                              build, start switches to it by itself and the QR code
                              stays the same (see zapbird sdk list).
  --host-sdk <folder>         Use this SDK folder instead of an installed one.
  --flutter <path>            The flutter command to use. Default: flutter on PATH.
  --dart-define NAME=value    Like flutter run. Can be repeated.
  --dart-define-from-file <f> A JSON or .env file of defines.
  --qr-hours <1-24>           How long the QR code and link work. Default: 24.
  --single-use-qr             The QR code and link work only once.
  --show-link                 Also print the long pairing link. It holds the QR secret, so
                              it is hidden unless you ask. The QR code and the typed
                              address are enough.
  --no-tailscale              Do not also serve on this computer's Tailscale address. With
                              Tailscale on in the computer and the phone, the phone stays
                              connected on any network, not only the same Wi-Fi.
  --verbose                   Print every request the phone makes, with its status and time.
                              Use it to find out why a phone loses its connection.
  --allow-phone-edit          Let the phone edit the Dart files in lib/.
  --allow-secrets             Send a project that holds server-side keys. Not advised.
  --session-seconds <1-900>   How long a phone session lasts before it renews. Default: 900.

While it runs, press Enter after typing: p for a new QR code, y or n to allow or
refuse a phone that asks to connect. In bytecode mode every save updates the phone
by itself; in kernel mode r is hot reload and R is restart.

Examples:
  zapbird start
  zapbird start --project ../shop --qr-hours 4
  zapbird start --dart-define-from-file .env''';

const _doctorHelp = '''zapbird doctor: check that everything is ready.

Usage: zapbird doctor [--fix] [options]

Checks the network address, the project, Flutter, the runner SDK, the package
versions, the native packages and the keys in your project. Each line says what
is wrong and how to fix it.

  --fix       Lower a Dart version that is newer than the runner's, and set
              packages that differ from the runner to the runner's versions
              in pubspec.yaml, then run flutter pub get. It prints every change.

It takes the same options as start (--project, --host, --port, --flutter,
--runtime, --host-sdk, --dart-define, --dart-define-from-file).

Exit code: 0 when ready, 1 when something must be fixed.''';

const _versionsHelp =
    '''zapbird versions: show what is installed and whether it fits together.

Usage: zapbird versions [--packages] [--project <folder>] [--flutter <path>]

  --packages   Also list every package built into the runner, with its version.

Shows the zapbird version, your Flutter and Dart, each installed runner SDK
with its runner build, and, for a project, which packages differ from the runner.''';

const _sdkHelp = '''zapbird sdk: install and manage runner SDKs.

An SDK is the set of files that match one build of the Zapbird runner. Your
computer needs the SDK that matches the runner on your phone.

Usage:
  zapbird sdk upgrade                            Install the newest SDK for this computer, if you do not have it
  zapbird sdk install                            Download and install the newest SDK for this computer
  zapbird sdk install <archive>                  Install an SDK archive (.tar.gz) from your computer
  zapbird sdk install <url> --sha256 <checksum>  Download over https, check the checksum, install
  zapbird sdk install --build <build>            Download the SDK for a runner build from the published list
  zapbird sdk available                          Show the SDKs on the published list for this computer
  zapbird sdk list                               Show installed SDKs and their runner builds
  zapbird sdk path [name]                        Print the folder of an SDK
  zapbird sdk remove <name>                      Delete an installed SDK

The published list is set with --index <url> or ZAPBIRD_SDK_INDEX. It is signed by
the publisher, and a list whose signature does not check is not used. Every
download is checked against its checksum, and every file in it against the
hashes inside, before anything is installed.

SDKs live in ~/.zapbird/sdk. Set ZAPBIRD_HOME to put them elsewhere.''';

const _initHelp = '''zapbird init: write zapbird.yaml for your store build.

Usage: zapbird init [--force] [--project <folder>]

While you develop, the Zapbird runner already has every permission. Your own
app does not: before it goes to the App Store or Google Play, its Info.plist and
AndroidManifest.xml must ask for what your code uses. zapbird.yaml lists that
in one place, found from the packages your code imports.

zapbird start creates the file the first time and adds to it when your code
starts using a package that needs a permission. Nothing is ever removed for you.
Run init yourself to see what it found, or with --force to write it again.

Each permission iOS asks the user about needs a reason in your words. Zapbird
writes a TODO in its place; config apply skips it until you write one.

  --force    Write the file again from your packages. Reasons in Info.plist are kept.''';

const _configHelp = '''zapbird config: put zapbird.yaml into your project files.

Usage:
  zapbird config apply [--force] [--project <folder>]
  zapbird config check [--project <folder>]

apply writes the permissions, reasons and app name from zapbird.yaml into
ios/Runner/Info.plist and android/app/src/main/AndroidManifest.xml. It changes
only those entries and leaves the rest of each file as it is. A value someone
changed by hand is left alone and reported; --force replaces it. A permission
you removed from zapbird.yaml is taken out again if apply added it.
Running apply twice changes nothing the second time.

check changes nothing. It fails when the files do not match zapbird.yaml, a
reason is still a TODO, or your code imports a package whose permission is not
listed. It also names setup only you can do, such as API keys and Xcode
capabilities. Exit code 1 means something must be fixed.

Other entries go in as written:
  ios:
    info_plist:
      LSApplicationQueriesSchemes: [https]
  android:
    permissions: [WAKE_LOCK]''';

const _createHelp = '''zapbird create: make a new Flutter app with zapbird.yaml.

Usage: zapbird create <folder> [--org <com.yourcompany>] [--flutter <path>]

Runs flutter create, then writes zapbird.yaml. Use --org for your own app id
prefix, so the stores accept it later.''';

const _releaseHelp = '''zapbird release check: is the project ready to upload?

Usage: zapbird release check [--project <folder>]

Runs config check, then looks at what stores refuse: a missing version, an app id
still starting with com.example, and an Android release build signed with the
debug key. Exit code 1 means something must be fixed.''';

const _helpHelp = '''zapbird help: show help.

Usage: zapbird help [command]''';

const _installHelp = '''Installing Zapbird

You need three things: the zapbird command, the runner SDK that matches the
runner on your phone, and the runner app on the phone.

1. The command. In the Zapbird folder run:
     sh bin/install                                         (macOS, Linux)
     powershell -ExecutionPolicy Bypass -File bin\\install.ps1   (Windows)
   It builds zapbird into ~/.zapbird/bin (%USERPROFILE%\\.zapbird\\bin on
   Windows) and puts it on PATH or says how. Windows also needs OpenSSL, which
   Git for Windows includes. Check it with: zapbird --version

2. The runner on the phone. Install Zapbird from TestFlight. In its Settings,
   turn on "Trusted Flutter apps". The runner shows its build number.

3. The SDK that matches that runner. One command downloads the newest one for
   this computer from the published list, checks it and installs it:
     zapbird sdk install
   When the runner on your phone updates, get the new SDK with:
     zapbird sdk upgrade
   For the SDK of one runner build, or when you were given an archive:
     zapbird sdk install --build <runner build>
     zapbird sdk install zapbird-sdk-0.3.0-abc123abc123.tar.gz
   or from a link the publisher gave you:
     zapbird sdk install https://host/zapbird-sdk-0.3.0-abc123abc123.tar.gz --sha256 <checksum>
   Check it with: zapbird versions
   With several builds installed, pick one: zapbird start --sdk <runner build>
   If your phone's runner is updated, install the SDK made for the new build.

4. Your app. In its folder:
     flutter pub get
     zapbird doctor          see what is ready and what is not
     zapbird doctor --fix    match the Dart version and package versions to the runner
     zapbird start           prints a QR code

5. On the phone, open Zapbird and scan the QR code. Saving a file in your editor
   updates the phone. The QR code keeps working for 24 hours while start runs.

If something fails, zapbird doctor says what and how to fix it.
SDKs live in ~/.zapbird/sdk (ZAPBIRD_HOME changes the place).''';

const _securityHelp = '''How Zapbird protects your project and your phone

Connection
  The server makes a new TLS certificate each time it starts. The QR code carries
  that certificate, and the phone trusts only it, so another computer on the
  Wi-Fi cannot pose as yours. The server accepts only local addresses.
Pairing
  The QR code (and the link) holds a secret. Anyone who has it can connect to
  your server until it expires, so treat it like a password: do not post it.
  It works for 24 hours (--qr-hours 1-24) and stops when you stop the server.
  A new QR code (type p) ends the old one. --single-use-qr makes it work once.
  Each phone that connects is printed in the terminal.
  Typing an address instead of scanning shows a 6-digit code on the phone. Type
  that code in the terminal to allow it, or n to refuse. y does not allow it.
Your code
  The phone gets compiled bytecode and your assets (images, fonts), not your
  source files, unless you turn on phone editing. Values you pass with
  --dart-define are compiled into the bytecode, so pass only keys that are safe
  in an app. A project that holds server-side keys
  (Stripe secret, AWS, service_role and so on) is refused before it is sent.
  --allow-secrets overrides that.
Phone editing
  Off unless you start with --allow-phone-edit. It reaches only lib/*.dart.
Reports
  Nothing is sent to anyone but your own computer. Output and errors the project
  prints are sent to your terminal with keys, tokens and passwords hidden.''';

const _upgradeHelp = '''zapbird upgrade: update zapbird and the runner SDK.

Usage: zapbird upgrade [--check]

Looks for a newer zapbird for this computer. If there is one, it downloads it,
checks the checksum and the publisher's signature, and replaces this program.
Then it installs the newest runner SDK, as zapbird sdk upgrade does.

  --check   Only say whether a newer zapbird is available. Changes nothing.

If zapbird was installed with Homebrew or Scoop, use brew upgrade zapbird or
scoop update zapbird for the program, and zapbird sdk upgrade for the SDK.
zapbird also tells you, at most once a day, when a newer one is available.
Set ZAPBIRD_NO_UPDATE_CHECK=1 to turn that note off.''';

String? helpFor(String command) => switch (command) {
  'install' => _installHelp,
  'security' => _securityHelp,
  'start' => _startHelp,
  'doctor' => _doctorHelp,
  'versions' => _versionsHelp,
  'sdk' => _sdkHelp,
  'upgrade' => _upgradeHelp,
  'init' => _initHelp,
  'config' => _configHelp,
  'create' => _createHelp,
  'release' => _releaseHelp,
  'help' => _helpHelp,
  _ => null,
};

/// The command closest to a mistyped [word], if one is close enough.
String? closestCommand(String word) {
  String? best;
  var bestDistance = 3;
  for (final name in commandNames()) {
    final d = _distance(word.toLowerCase(), name);
    if (d < bestDistance) {
      best = name;
      bestDistance = d;
    }
  }
  return best;
}

int _distance(String a, String b) {
  final row = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    var previous = row[0];
    row[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final next = row[j];
      row[j] = [
        row[j] + 1,
        row[j - 1] + 1,
        previous + (a[i - 1] == b[j - 1] ? 0 : 1),
      ].reduce((x, y) => x < y ? x : y);
      previous = next;
    }
  }
  return row[b.length];
}
