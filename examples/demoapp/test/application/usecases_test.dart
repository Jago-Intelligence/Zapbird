import 'package:demoapp/application/usecases/announce_answer.dart';
import 'package:demoapp/application/usecases/send_message.dart';
import 'package:demoapp/application/usecases/sign_in.dart';
import 'package:demoapp/application/usecases/sign_up.dart';
import 'package:demoapp/application/usecases/speak_message.dart';
import 'package:demoapp/domain/entities/chat_mode.dart';
import 'package:demoapp/domain/entities/message.dart';
import 'package:demoapp/domain/failures/failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository());

  test('sign in rejects a bad email before asking the server', () {
    expect(() => SignIn(auth)('nope', 'secret1'), throwsA(isA<Failure>()));
    expect(auth.signedIn, isNull);
  });

  test('sign in rejects a short password', () {
    expect(
      () => SignIn(auth)('me@example.com', '123'),
      throwsA(isA<Failure>()),
    );
  });

  test('sign in trims the email and returns the user', () async {
    final user = await SignIn(auth)(' me@example.com ', 'secret1');
    expect(user?.email, 'me@example.com');
  });

  test('sign up returns no user when the email needs confirming', () async {
    auth.needsConfirmation = true;
    expect(await SignUp(auth)('me@example.com', 'secret1'), isNull);
  });

  test('a message needs some text', () {
    final chat = FakeChatRepository();
    expect(
      () => SendMessage(chat)([
        const Message(role: Role.user, text: '  '),
      ], ChatMode.task),
      throwsA(isA<Failure>()),
    );
  });

  test('a message goes to the chat with its mode', () async {
    final chat = FakeChatRepository();
    final text = await SendMessage(chat)([
      const Message(role: Role.user, text: 'hi'),
    ], ChatMode.goal).join();
    expect(text, 'Hello');
    expect(chat.modes.single, ChatMode.goal);
  });

  test('the notification shows a short one-line preview', () async {
    final notifier = FakeNotifier();
    await AnnounceAnswer(notifier)('line one\n\n${'word ' * 80}');
    final shown = notifier.announced.single;
    expect(shown.title, 'Your answer is ready');
    expect(shown.body, startsWith('line one word'));
    expect(shown.body, endsWith('...'));
    expect(shown.body.length, lessThanOrEqualTo(143));
  });

  test('there is nothing to read in an empty message', () {
    expect(
      () => SpeakMessage(FakeSynthesizer())('  ', () {}),
      throwsA(isA<Failure>()),
    );
  });
}
