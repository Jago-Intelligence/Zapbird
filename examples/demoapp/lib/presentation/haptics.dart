import 'package:flutter/services.dart';

abstract final class Haptics {
  static void tap() => _fire(HapticFeedback.lightImpact);

  static void select() => _fire(HapticFeedback.selectionClick);

  static void done() => _fire(HapticFeedback.mediumImpact);

  static void _fire(Future<void> Function() action) {
    action().catchError((Object _) {});
  }
}
