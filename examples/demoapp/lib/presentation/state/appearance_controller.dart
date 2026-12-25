import 'package:flutter/foundation.dart';

import '../../application/usecases/save_appearance.dart';
import '../../domain/entities/appearance.dart';

class AppearanceController extends ChangeNotifier {
  AppearanceController({
    required Appearance initial,
    required SaveAppearance save,
  }) : _appearance = initial,
       _save = save;

  final SaveAppearance _save;
  Appearance _appearance;

  Appearance get appearance => _appearance;
  bool get isDark => _appearance == Appearance.dark;

  Future<void> toggle() {
    _appearance = _appearance.toggled;
    notifyListeners();
    return _save(_appearance);
  }
}
