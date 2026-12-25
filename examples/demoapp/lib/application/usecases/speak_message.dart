import '../../domain/failures/failure.dart';
import '../../domain/repositories/speech_synthesizer.dart';

class SpeakMessage {
  const SpeakMessage(this._synthesizer);

  final SpeechSynthesizer _synthesizer;

  Future<void> call(String text, void Function() onDone) {
    if (text.trim().isEmpty) throw const Failure('Nothing to read.');
    return _synthesizer.speak(text, onDone: onDone);
  }
}
