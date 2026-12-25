import 'package:demoapp/app.dart';
import 'package:demoapp/application/usecases/announce_answer.dart';
import 'package:demoapp/application/usecases/delete_conversation.dart';
import 'package:demoapp/application/usecases/list_conversations.dart';
import 'package:demoapp/application/usecases/save_appearance.dart';
import 'package:demoapp/application/usecases/save_conversation.dart';
import 'package:demoapp/application/usecases/send_message.dart';
import 'package:demoapp/application/usecases/sign_in.dart';
import 'package:demoapp/application/usecases/sign_out.dart';
import 'package:demoapp/application/usecases/sign_up.dart';
import 'package:demoapp/application/usecases/speak_message.dart';
import 'package:demoapp/application/usecases/start_listening.dart';
import 'package:demoapp/application/usecases/stop_listening.dart';
import 'package:demoapp/application/usecases/stop_speaking.dart';
import 'package:demoapp/application/usecases/watch_session.dart';
import 'package:demoapp/core/dependencies.dart';
import 'package:demoapp/core/theme/palette.dart';
import 'package:demoapp/domain/entities/appearance.dart';
import 'package:demoapp/presentation/state/appearance_controller.dart';
import 'package:demoapp/presentation/state/auth_controller.dart';
import 'package:demoapp/presentation/state/chat_controller.dart';
import 'package:demoapp/presentation/state/reader_controller.dart';
import 'package:demoapp/presentation/state/saved_controller.dart';
import 'package:demoapp/presentation/state/voice_controller.dart';
import 'dart:async';

import 'package:demoapp/presentation/widgets/typing_dots.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void widgetTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}

void main() {
  late FakeAuthRepository auth;
  late FakeChatRepository chat;
  late FakeConversationRepository conversations;
  late FakeAppearanceRepository appearance;
  late FakeRecognizer recognizer;
  late FakeSynthesizer synthesizer;
  late FakeNotifier notifier;

  Widget app() {
    return DemoApp(
      dependencies: Dependencies(
        appearance: AppearanceController(
          initial: Appearance.light,
          save: SaveAppearance(appearance),
        ),
        auth: AuthController(
          signIn: SignIn(auth),
          signUp: SignUp(auth),
          signOut: SignOut(auth),
          watchSession: WatchSession(auth),
        ),
        chat: ChatController(
          send: SendMessage(chat),
          announce: AnnounceAnswer(notifier),
          save: SaveConversation(conversations),
        ),
        saved: SavedController(
          list: ListConversations(conversations),
          delete: DeleteConversation(conversations),
        ),
        voice: VoiceController(
          start: StartListening(recognizer),
          stop: StopListening(recognizer),
        ),
        reader: ReaderController(
          speak: SpeakMessage(synthesizer),
          stop: StopSpeaking(synthesizer),
        ),
      ),
    );
  }

  setUp(() {
    auth = FakeAuthRepository();
    chat = FakeChatRepository();
    conversations = FakeConversationRepository();
    appearance = FakeAppearanceRepository();
    recognizer = FakeRecognizer();
    synthesizer = FakeSynthesizer();
    notifier = FakeNotifier();
  });

  Future<void> signedIn(WidgetTester tester) async {
    auth.signedIn = testUser;
    await tester.pumpWidget(app());
  }

  widgetTest('signed out shows the sign in form', (tester) async {
    await tester.pumpWidget(app());
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  widgetTest('a wrong email is explained on the page', (tester) async {
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(CupertinoTextField).first, 'nope');
    await tester.enterText(find.byType(CupertinoTextField).last, 'secret1');
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
  });

  widgetTest('the form switches to creating an account', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('New here? Create account'));
    await tester.pump();
    expect(find.text('Create your account'), findsOneWidget);
  });

  widgetTest('signing in opens the chat', (tester) async {
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(CupertinoTextField).first, 'a@b.co');
    await tester.enterText(find.byType(CupertinoTextField).last, 'secret1');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('What do you want'), findsOneWidget);
    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('Task'), findsOneWidget);
  });

  widgetTest('tapping a suggestion shows the answer and notifies', (
    tester,
  ) async {
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(notifier.announced, hasLength(1));
    expect(conversations.items, hasLength(1));
  });

  widgetTest('typing a message sends it', (tester) async {
    await signedIn(tester);
    await tester.pump();
    await tester.enterText(find.byType(CupertinoTextField), 'hi there');
    await tester.tap(find.byIcon(CupertinoIcons.arrow_up));
    await tester.pumpAndSettle();
    expect(find.text('hi there'), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
  });

  widgetTest('the microphone fills the message with what was heard', (
    tester,
  ) async {
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.byIcon(CupertinoIcons.mic));
    await tester.pump();
    recognizer.onText!('read me a poem', false);
    await tester.pump();
    expect(find.text('read me a poem'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.stop_fill), findsOneWidget);
    recognizer.onText!('read me a poem', true);
    await tester.pump();
    expect(find.byIcon(CupertinoIcons.mic), findsOneWidget);
  });

  widgetTest('an answer can be read aloud and stopped', (tester) async {
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.speaker_2_fill));
    await tester.pump();
    expect(synthesizer.spoken, ['Hello']);
    expect(find.byIcon(CupertinoIcons.stop_fill), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.stop_fill));
    await tester.pump();
    expect(find.byIcon(CupertinoIcons.speaker_2_fill), findsOneWidget);
  });

  widgetTest('the dark mode switch changes the colours', (tester) async {
    await signedIn(tester);
    await tester.pump();
    final scaffold = find.byType(CupertinoPageScaffold);
    expect(
      scaffold.evaluate().single.palette.background,
      Palette.light.background,
    );
    await tester.tap(find.byIcon(CupertinoIcons.person));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    expect(appearance.stored, Appearance.dark);
    expect(
      scaffold.evaluate().single.palette.background,
      Palette.dark.background,
    );
  });

  widgetTest('saved shows earlier chats and opens one', (tester) async {
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.bookmark));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Plan a week of healthy dinners'), findsOneWidget);
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.textContaining('What do you want'), findsNothing);
  });

  widgetTest('saved can search and delete', (tester) async {
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.bookmark));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoSearchTextField), 'zzz');
    await tester.pump();
    expect(find.text('Nothing saved yet'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoSearchTextField), 'dinners');
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing saved yet'), findsOneWidget);
    expect(conversations.items, isEmpty);
  });

  widgetTest('a failed answer is shown under the question', (tester) async {
    chat.pieces = [];
    chat.error = StateError('x');
    await signedIn(tester);
    await tester.pump();
    await tester.enterText(find.byType(CupertinoTextField), 'hi');
    await tester.tap(find.byIcon(CupertinoIcons.arrow_up));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });

  widgetTest('an answer is shown as formatted text, not raw markdown', (
    tester,
  ) async {
    chat.pieces = [
      'Here is **bold** text.\n\n',
      '1. first\n2. second\n\n',
      '`code`',
    ];
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    expect(find.textContaining('bold', findRichText: true), findsOneWidget);
    expect(find.textContaining('**', findRichText: true), findsNothing);
    expect(find.textContaining('`', findRichText: true), findsNothing);
    expect(find.text('first', findRichText: true), findsOneWidget);
  });

  widgetTest('dots show while waiting for the answer and go when it comes', (
    tester,
  ) async {
    chat.gate = Completer<void>();
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(TypingDots), findsOneWidget);
    chat.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(TypingDots), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
  });

  widgetTest('the page has a collapsing large title', (tester) async {
    await signedIn(tester);
    await tester.pump();
    expect(find.byType(CupertinoSliverNavigationBar), findsOneWidget);
    expect(find.text('Assistant'), findsWidgets);
  });

  widgetTest('buttons give haptic feedback', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          calls.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.byIcon(CupertinoIcons.add));
    await tester.pump();
    expect(calls, contains('HapticFeedbackType.lightImpact'));
    await tester.tap(find.text('Goal'));
    await tester.pump();
    expect(calls, contains('HapticFeedbackType.selectionClick'));
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    expect(calls, contains('HapticFeedbackType.mediumImpact'));
  });

  widgetTest('the chat follows the answer to the end', (tester) async {
    chat.pieces = List.generate(40, (i) => 'Line $i of the long answer.\n\n');
    await signedIn(tester);
    await tester.pump();
    await tester.tap(find.text('Plan a week of healthy dinners'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Line 39', findRichText: true), findsOneWidget);
  });
}
