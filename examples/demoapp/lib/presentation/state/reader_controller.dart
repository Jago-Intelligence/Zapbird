import 'package:flutter/foundation.dart';

import '../../application/usecases/speak_message.dart';
import '../../application/usecases/stop_speaking.dart';

class ReaderController extends ChangeNotifier {
  ReaderController({required SpeakMessage speak, required StopSpeaking stop})
    : _speak = speak,
      _stop = stop;

  final SpeakMessage _speak;
  final StopSpeaking _stop;

  String? _speakingId;

  String? get speakingId => _speakingId;

  Future<void> toggle(String id, String text) async {
    if (_speakingId == id) return stop();
    _speakingId = id;
    notifyListeners();
    try {
      await _speak(text, () => _clear(id));
    } on Object {
      _clear(id);
    }
  }

  Future<void> stop() async {
    _clear(_speakingId);
    try {
      await _stop();
    } on Object {
      return;
    }
  }

  void _clear(String? id) {
    if (id == null || _speakingId != id) return;
    _speakingId = null;
    notifyListeners();
  }
}
