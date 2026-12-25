abstract interface class SpeechRecognizer {
  bool get listening;

  Future<void> start({required void Function(String text, bool done) onText});

  Future<void> stop();
}
