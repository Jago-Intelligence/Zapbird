import '../../domain/repositories/speech_recognizer.dart';

class StopListening {
  const StopListening(this._repository);

  final SpeechRecognizer _repository;

  Future<void> call() => _repository.stop();
}
