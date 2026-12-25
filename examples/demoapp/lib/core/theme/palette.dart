import 'package:flutter/cupertino.dart';

class Palette {
  const Palette({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.inverse,
    required this.line,
    required this.danger,
  });

  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color inverse;
  final Color line;
  final Color danger;

  static const light = Palette(
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFF2F2F5),
    ink: Color(0xFF111111),
    muted: Color(0xFF8A8A90),
    inverse: Color(0xFFFFFFFF),
    line: Color(0x14000000),
    danger: Color(0xFFD7263D),
  );

  static const dark = Palette(
    background: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    ink: Color(0xFFF5F5F7),
    muted: Color(0xFF9A9AA0),
    inverse: Color(0xFF000000),
    line: Color(0x1FFFFFFF),
    danger: Color(0xFFFF6B6B),
  );
}

extension PaletteContext on BuildContext {
  Palette get palette {
    final dark = CupertinoTheme.brightnessOf(this) == Brightness.dark;
    return dark ? Palette.dark : Palette.light;
  }
}
