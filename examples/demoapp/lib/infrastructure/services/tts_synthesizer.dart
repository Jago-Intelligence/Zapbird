import 'package:flutter_tts/flutter_tts.dart';

import '../../domain/repositories/speech_synthesizer.dart';

class TtsSynthesizer implements SpeechSynthesizer {
  TtsSynthesizer([FlutterTts? engine]) : _engine = engine ?? FlutterTts();

  final FlutterTts _engine;
  void Function()? _onDone;
  bool _ready = false;

  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    if (!_ready) {
      _engine.setCompletionHandler(_finish);
      _engine.setCancelHandler(_finish);
      _engine.setErrorHandler((_) => _finish());
      _ready = true;
    }
    _onDone = onDone;
    await _engine.speak(text);
  }

  @override
  Future<void> stop() async {
    await _engine.stop();
    _finish();
  }

  void _finish() {
    final done = _onDone;
    _onDone = null;
    done?.call();
  }
}
