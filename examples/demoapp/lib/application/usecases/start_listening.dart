import '../../domain/repositories/speech_recognizer.dart';

class StartListening {
  const StartListening(this._recognizer);

  final SpeechRecognizer _recognizer;

  bool get listening => _recognizer.listening;

  Future<void> call(void Function(String text, bool done) onText) {
    return _recognizer.start(onText: onText);
  }
}
