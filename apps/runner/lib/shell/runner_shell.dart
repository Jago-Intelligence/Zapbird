import 'dart:async';

import 'package:flutter/material.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import '../bytecode/bytecode_environment.dart';
import '../connection/enter_link_screen.dart';
import '../connection/pair_project.dart';
import '../connection/preview_controller.dart';
import '../learn/playground/playground_page.dart';
import '../preview/preview_screen.dart';
import 'diagnostics_page.dart';
import 'home_page.dart';
import 'learn_page.dart';
import 'settings_page.dart';
import 'ui/common/responsive.dart';
import 'ui/navigation/runner_bottom_bar.dart';
import 'ui/navigation/runner_destinations.dart';
import 'ui/navigation/runner_side_rail.dart';
import 'ui/sheets/account_sheet.dart';
import 'ui/sheets/error_sheet.dart';

class RunnerShell extends StatefulWidget {
  const RunnerShell({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    this.bytecode,
  });
  final BytecodeEnvironment? bytecode;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  @override
  State<RunnerShell> createState() => _RunnerShellState();
}

class _RunnerShellState extends State<RunnerShell> with WidgetsBindingObserver {
  late final _controller = PreviewController(bytecode: widget.bytecode);
  int _tab = 0;
  bool _scanning = false;
  final _errors = ErrorWatcher();
  bool _errorSheetOpen = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_announceError);
    unawaited(_controller.loadRecentProjects());
    unawaited(_controller.loadSettings());
    final state = WidgetsBinding.instance.lifecycleState;
    _controller.setActive(state == null || state == AppLifecycleState.resumed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _controller.setActive(state == AppLifecycleState.resumed);

  /// A failure is told in a bottom sheet, once, and not as red text in the page.
  void _announceError() {
    if (!_errors.isNew(_controller.diagnostic) || _errorSheetOpen) return;
    final message = _controller.status;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _errorSheetOpen) return;
      _errorSheetOpen = true;
      try {
        await showErrorSheet(context, message: message);
      } finally {
        _errorSheetOpen = false;
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_announceError);
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    if (_controller.isKernel) {
      unawaited(_controller.showKernel());
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => PreviewScreen(controller: _controller)),
    );
  }

  /// Opening a project needs Trusted Flutter apps. When it is off, the person is
  /// told before the scanner or the link screen opens, and can go to the setting from the sheet.
  Future<bool> _trusted() async {
    if (_controller.allowApplications) return true;
    await showEnableTrustedAppsSheet(
      context,
      onOpenSettings: () => _select(
        runnerDestinations.indexWhere((item) => item.label == 'Settings'),
      ),
    );
    return false;
  }

  Future<void> _scan() async {
    if (_scanning || _controller.busy) return;
    _scanning = true;
    try {
      if (!await _trusted()) return;
      final opened = await pairProject(context, _controller);
      if (mounted && opened && _controller.canOpen) _open();
    } finally {
      _scanning = false;
    }
  }

  void _openPlayground() => Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => const PlaygroundPage()),
  );

  Future<void> _enterLink() async {
    if (_scanning || _controller.busy) return;
    _scanning = true;
    try {
      if (!await _trusted()) return;
      final opened = await pairProject(
        context,
        _controller,
        scan: () => Navigator.push<PairingTicket>(
          context,
          MaterialPageRoute(builder: (_) => const EnterLinkScreen()),
        ),
      );
      if (mounted && opened && _controller.canOpen) _open();
    } finally {
      _scanning = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= RunnerBreakpoints.rail;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Scaffold(
        extendBody: true,
        body: Row(
          children: [
            if (wide) RunnerSideRail(selected: _tab, onSelect: _select),
            Expanded(
              child: SafeArea(
                top: false,
                bottom: false,
                child: IndexedStack(
                  index: _tab,
                  children: [
                    HomePage(
                      controller: _controller,
                      onScan: _scan,
                      onOpen: _open,
                      onLink: _enterLink,
                      onPlayground: _openPlayground,
                      onAccount: () => showAccountSheet(context, _controller),
                    ),
                    LearnPage(
                      onScan: _scan,
                      onAccount: () => showAccountSheet(context, _controller),
                    ),
                    DiagnosticsPage(
                      controller: _controller,
                      onAccount: () => showAccountSheet(context, _controller),
                    ),
                    SettingsPage(
                      themeMode: widget.themeMode,
                      onThemeChanged: widget.onThemeChanged,
                      controller: _controller,
                      onAccount: () => showAccountSheet(context, _controller),
                      onAllowApplications: (enabled) => setState(
                        () => _controller.allowApplications = enabled,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : RunnerBottomBar(selected: _tab, onSelect: _select),
      ),
    );
  }

  void _select(int index) => setState(() => _tab = index);
}
