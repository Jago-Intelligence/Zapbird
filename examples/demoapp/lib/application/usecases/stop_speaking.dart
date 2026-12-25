import '../../domain/repositories/speech_synthesizer.dart';

class StopSpeaking {
  const StopSpeaking(this._repository);

  final SpeechSynthesizer _repository;

  Future<void> call() => _repository.stop();
}
