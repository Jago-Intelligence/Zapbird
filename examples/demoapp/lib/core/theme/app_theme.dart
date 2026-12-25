import 'package:flutter/cupertino.dart';

import 'palette.dart';

abstract final class AppTheme {
  static final light = _build(Brightness.light, Palette.light);
  static final dark = _build(Brightness.dark, Palette.dark);

  static CupertinoThemeData _build(Brightness brightness, Palette palette) {
    return CupertinoThemeData(
      brightness: brightness,
      primaryColor: palette.ink,
      scaffoldBackgroundColor: palette.background,
      barBackgroundColor: palette.background,
      textTheme: CupertinoTextThemeData(
        textStyle: TextStyle(
          fontSize: 16,
          color: palette.ink,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
