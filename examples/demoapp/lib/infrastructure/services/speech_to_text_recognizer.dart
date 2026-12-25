import 'package:speech_to_text/speech_to_text.dart';

import '../../domain/failures/failure.dart';
import '../../domain/repositories/speech_recognizer.dart';

class SpeechToTextRecognizer implements SpeechRecognizer {
  SpeechToTextRecognizer([SpeechToText? engine])
    : _engine = engine ?? SpeechToText();

  final SpeechToText _engine;
  bool _ready = false;

  @override
  bool get listening => _engine.isListening;

  @override
  Future<void> start({
    required void Function(String text, bool done) onText,
  }) async {
    if (!_ready) _ready = await _engine.initialize();
    if (!_ready) {
      throw const Failure(
        'Voice input is not available. Allow the microphone and speech.',
      );
    }
    await _engine.listen(
      onResult: (result) => onText(result.recognizedWords, result.finalResult),
    );
  }

  @override
  Future<void> stop() => _engine.stop();
}
