import 'package:demoapp/application/usecases/speak_message.dart';
import 'package:demoapp/application/usecases/start_listening.dart';
import 'package:demoapp/application/usecases/stop_listening.dart';
import 'package:demoapp/application/usecases/stop_speaking.dart';
import 'package:demoapp/domain/failures/failure.dart';
import 'package:demoapp/presentation/state/reader_controller.dart';
import 'package:demoapp/presentation/state/voice_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  group('voice', () {
    late FakeRecognizer recognizer;
    late VoiceController voice;

    setUp(() {
      recognizer = FakeRecognizer();
      voice = VoiceController(
        start: StartListening(recognizer),
        stop: StopListening(recognizer),
      );
    });

    test('listening passes the words on until the speech ends', () async {
      final heard = <String>[];
      await voice.toggle(heard.add);
      expect(voice.listening, isTrue);
      recognizer.onText!('hel', false);
      recognizer.onText!('hello there', true);
      expect(heard, ['hel', 'hello there']);
      expect(voice.listening, isFalse);
    });

    test('tapping again stops listening', () async {
      await voice.toggle((_) {});
      await voice.toggle((_) {});
      expect(voice.listening, isFalse);
      expect(recognizer.stopped, isTrue);
    });

    test('missing permission is explained and listening stops', () async {
      recognizer.failure = const Failure('Allow the microphone.');
      await voice.toggle((_) {});
      expect(voice.listening, isFalse);
      expect(voice.error, 'Allow the microphone.');
    });

    test('the next try clears the old error', () async {
      recognizer.failure = const Failure('Allow the microphone.');
      await voice.toggle((_) {});
      recognizer.failure = null;
      await voice.toggle((_) {});
      expect(voice.error, isNull);
      expect(voice.listening, isTrue);
    });
  });

  group('reader', () {
    late FakeSynthesizer synthesizer;
    late ReaderController reader;

    setUp(() {
      synthesizer = FakeSynthesizer();
      reader = ReaderController(
        speak: SpeakMessage(synthesizer),
        stop: StopSpeaking(synthesizer),
      );
    });

    test('reading a message marks it until it is finished', () async {
      await reader.toggle('a', 'Hello');
      expect(reader.speakingId, 'a');
      expect(synthesizer.spoken, ['Hello']);
      synthesizer.onDone!();
      expect(reader.speakingId, isNull);
    });

    test('tapping the same message again stops it', () async {
      await reader.toggle('a', 'Hello');
      await reader.toggle('a', 'Hello');
      expect(reader.speakingId, isNull);
      expect(synthesizer.stopped, isTrue);
    });

    test('reading another message moves the marker', () async {
      await reader.toggle('a', 'One');
      await reader.toggle('b', 'Two');
      expect(reader.speakingId, 'b');
    });

    test('an empty message is not read and leaves no marker', () async {
      await reader.toggle('a', ' ');
      expect(reader.speakingId, isNull);
    });
  });
}
