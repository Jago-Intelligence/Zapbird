import 'package:flutter/foundation.dart';

import '../../application/usecases/start_listening.dart';
import '../../application/usecases/stop_listening.dart';
import '../../domain/failures/failure.dart';

class VoiceController extends ChangeNotifier {
  VoiceController({required StartListening start, required StopListening stop})
    : _start = start,
      _stop = stop;

  final StartListening _start;
  final StopListening _stop;

  bool _listening = false;
  String? _error;

  bool get listening => _listening;
  String? get error => _error;

  Future<void> toggle(void Function(String text) onText) async {
    if (_listening) return stop();
    _error = null;
    _listening = true;
    notifyListeners();
    try {
      await _start((text, done) {
        onText(text);
        if (done) _finish();
      });
    } on Failure catch (failure) {
      _fail(failure.message);
    } on Object {
      _fail('Voice input stopped. Try again.');
    }
  }

  Future<void> stop() async {
    _finish();
    try {
      await _stop();
    } on Object {
      return;
    }
  }

  void _fail(String message) {
    _error = message;
    _finish();
  }

  void _finish() {
    if (!_listening) return;
    _listening = false;
    notifyListeners();
  }
}
