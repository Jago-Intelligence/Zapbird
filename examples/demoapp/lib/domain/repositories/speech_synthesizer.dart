abstract interface class SpeechSynthesizer {
  Future<void> speak(String text, {required void Function() onDone});

  Future<void> stop();
}
