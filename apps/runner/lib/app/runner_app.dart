import 'dart:async';
import 'package:flutter/material.dart';
import '../bytecode/bytecode_environment.dart';
import '../shell/runner_shell.dart';
import 'app_splash.dart';
import 'appearance.dart';
import 'appearance_store.dart';
import 'branding.dart';
import 'text_scale.dart';

class RunnerApp extends StatefulWidget {
  /// [bytecode] is what this build can do with bytecode projects. The release
  /// build supplies it; others leave it out and report that bytecode cannot run.
  const RunnerApp({
    super.key,
    this.bytecode,
    this.showSplash = false,
    this.initialThemeMode,
    this.branding = Branding.openSource,
  });
  final BytecodeEnvironment? bytecode;

  /// The appearance the person chose last time. The app starts in it, so the
  /// first frames are not drawn in the phone's own light or dark mode and then
  /// switched.
  final ThemeMode? initialThemeMode;

  /// The addresses and name of the store build. None in the open-source one.
  final Branding branding;

  /// Plays the opening animation over the app. Off unless the app turns it on.
  final bool showSplash;
  @override
  State<RunnerApp> createState() => _RunnerAppState();
}

class _RunnerAppState extends State<RunnerApp> {
  late ThemeMode _themeMode = widget.initialThemeMode ?? ThemeMode.system;
  final _store = AppearanceStore();
  bool _appearanceChanged = false;
  @override
  void initState() {
    super.initState();
    unawaited(_restoreAppearance());
  }

  Future<void> _restoreAppearance() async {
    final mode = await _store.load();
    if (mounted && !_appearanceChanged && mode != null)
      setState(() => _themeMode = mode);
  }

  void _changeAppearance(ThemeMode mode) {
    _appearanceChanged = true;
    setState(() => _themeMode = mode);
    unawaited(_store.save(mode));
  }

  Widget _wrap(Widget shell) =>
      widget.showSplash ? AppSplash(child: shell) : shell;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Zapbird',
    debugShowCheckedModeBanner: false,
    theme: runnerTheme(Brightness.light),
    darkTheme: runnerTheme(Brightness.dark),
    themeMode: _themeMode,
    builder: (context, child) => BrandingScope(
      branding: widget.branding,
      child: withFixedTextSize(context, child),
    ),
    home: _wrap(
      RunnerShell(
        themeMode: _themeMode,
        onThemeChanged: _changeAppearance,
        bytecode: widget.bytecode,
      ),
    ),
  );
}
