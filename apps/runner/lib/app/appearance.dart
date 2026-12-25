import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The app's typeface, bundled in `assets/fonts`.
const runnerFontFamily = 'Poppins';

ThemeData runnerTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = dark
      ? const ColorScheme(
          brightness: Brightness.dark,
          primary: Colors.white,
          onPrimary: Colors.black,
          primaryContainer: Color(0xFF262626),
          onPrimaryContainer: Colors.white,
          secondary: Color(0xFF5BB2A8),
          onSecondary: Colors.black,
          secondaryContainer: Color(0xFF12332F),
          onSecondaryContainer: Color(0xFFCEF4EE),
          error: Color(0xFFFF6B6B),
          onError: Colors.black,
          surface: Colors.black,
          onSurface: Color(0xFFF5F5F5),
          onSurfaceVariant: Color(0xFFA3A3A3),
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: Color(0xFF0A0A0A),
          surfaceContainer: Color(0xFF111111),
          surfaceContainerHigh: Color(0xFF1A1A1A),
          surfaceContainerHighest: Color(0xFF242424),
          outline: Color(0xFF6E6E6E),
          outlineVariant: Color(0xFF2C2C2C),
        )
      : const ColorScheme(
          brightness: Brightness.light,
          primary: Colors.black,
          onPrimary: Colors.white,
          primaryContainer: Color(0xFFEDEDED),
          onPrimaryContainer: Colors.black,
          secondary: Color(0xFF14786D),
          onSecondary: Colors.white,
          secondaryContainer: Color(0xFFD5F0EC),
          onSecondaryContainer: Color(0xFF0B4A43),
          error: Color(0xFFD32F2F),
          onError: Colors.white,
          surface: Colors.white,
          onSurface: Color(0xFF0A0A0A),
          onSurfaceVariant: Color(0xFF5C5C5C),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Color(0xFFFAFAFA),
          surfaceContainer: Color(0xFFF5F5F5),
          surfaceContainerHigh: Color(0xFFEDEDED),
          surfaceContainerHighest: Color(0xFFE4E4E4),
          outline: Color(0xFF8A8A8A),
          outlineVariant: Color(0xFFDADADA),
        );
  // Every style starts from one that carries the colour, so no text ends up
  // with a default colour that clashes with the theme.
  final base = Typography.material2021().black.apply(
    fontFamily: runnerFontFamily,
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
  final textTheme = base.copyWith(
    headlineSmall: base.headlineSmall!.copyWith(
      fontSize: 26,
      fontWeight: FontWeight.w600,
      letterSpacing: -.4,
      height: 1.25,
    ),
    titleLarge: base.titleLarge!.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      letterSpacing: -.2,
      height: 1.25,
    ),
    titleMedium: base.titleMedium!.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.3,
    ),
    bodyLarge: base.bodyLarge!.copyWith(fontSize: 16, height: 1.45),
    bodyMedium: base.bodyMedium!.copyWith(fontSize: 14, height: 1.45),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: runnerFontFamily,
    textTheme: textTheme,
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    dividerColor: scheme.outlineVariant,
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 16,
      titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: scheme.primary.withValues(alpha: .16),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primary.withValues(alpha: .16),
      selectedIconTheme: IconThemeData(color: scheme.primary),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        color: scheme.primary,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      showDragHandle: false,
      constraints: BoxConstraints(maxWidth: 640),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      subtitleTextStyle: TextStyle(color: scheme.onSurfaceVariant),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primary
            : scheme.surfaceContainerHighest,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.secondary,
      linearTrackColor: scheme.surfaceContainerHighest,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.secondary,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.secondary,
        side: BorderSide(color: scheme.secondary.withValues(alpha: .5)),
      ),
    ),
  );
}
