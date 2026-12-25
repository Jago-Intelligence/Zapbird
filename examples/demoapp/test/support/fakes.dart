import 'dart:async';

import 'package:demoapp/domain/entities/app_user.dart';
import 'package:demoapp/domain/entities/appearance.dart';
import 'package:demoapp/domain/entities/chat_mode.dart';
import 'package:demoapp/domain/entities/conversation.dart';
import 'package:demoapp/domain/entities/message.dart';
import 'package:demoapp/domain/failures/failure.dart';
import 'package:demoapp/domain/repositories/appearance_repository.dart';
import 'package:demoapp/domain/repositories/auth_repository.dart';
import 'package:demoapp/domain/repositories/chat_repository.dart';
import 'package:demoapp/domain/repositories/conversation_repository.dart';
import 'package:demoapp/domain/repositories/notifier.dart';
import 'package:demoapp/domain/repositories/speech_recognizer.dart';
import 'package:demoapp/domain/repositories/speech_synthesizer.dart';

const testUser = AppUser(id: '1', email: 'me@example.com');

class FakeAuthRepository implements AuthRepository {
  final changes = StreamController<AppUser?>.broadcast();
  AppUser? signedIn;
  Failure? failure;
  bool needsConfirmation = false;

  @override
  AppUser? get currentUser => signedIn;

  @override
  Stream<AppUser?> watchUser() => changes.stream;

  @override
  Future<AppUser?> signIn(String email, String password) async {
    if (failure != null) throw failure!;
    return signedIn = testUser;
  }

  @override
  Future<AppUser?> signUp(String email, String password) async {
    if (failure != null) throw failure!;
    return needsConfirmation ? null : signedIn = testUser;
  }

  @override
  Future<void> signOut() async {
    signedIn = null;
    changes.add(null);
  }
}

class FakeChatRepository implements ChatRepository {
  List<String> pieces = ['Hel', 'lo'];
  Object? error;
  final received = <List<Message>>[];
  final modes = <ChatMode>[];
  Completer<void>? gate;

  @override
  Stream<String> reply(List<Message> history, ChatMode mode) async* {
    received.add(history);
    modes.add(mode);
    await gate?.future;
    for (final piece in pieces) {
      yield piece;
    }
    if (error != null) throw error!;
  }
}

class FakeConversationRepository implements ConversationRepository {
  final items = <Conversation>[];
  Object? error;

  @override
  Future<List<Conversation>> all() async => List.of(items);

  @override
  Future<void> save(Conversation conversation) async {
    if (error != null) throw error!;
    items.removeWhere((item) => item.id == conversation.id);
    items.add(conversation);
  }

  @override
  Future<void> remove(String id) async {
    items.removeWhere((item) => item.id == id);
  }
}

class FakeAppearanceRepository implements AppearanceRepository {
  Appearance stored = Appearance.light;

  @override
  Future<Appearance> load() async => stored;

  @override
  Future<void> save(Appearance appearance) async => stored = appearance;
}

class FakeRecognizer implements SpeechRecognizer {
  void Function(String text, bool done)? onText;
  Failure? failure;
  bool stopped = false;

  @override
  bool get listening => onText != null && !stopped;

  @override
  Future<void> start({
    required void Function(String text, bool done) onText,
  }) async {
    if (failure != null) throw failure!;
    stopped = false;
    this.onText = onText;
  }

  @override
  Future<void> stop() async => stopped = true;
}

class FakeSynthesizer implements SpeechSynthesizer {
  final spoken = <String>[];
  void Function()? onDone;
  bool stopped = false;

  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    spoken.add(text);
    this.onDone = onDone;
  }

  @override
  Future<void> stop() async {
    stopped = true;
    onDone?.call();
  }
}

class FakeNotifier implements Notifier {
  final announced = <({String title, String body})>[];
  bool prepared = false;
  Object? error;

  @override
  Future<void> prepare() async => prepared = true;

  @override
  Future<void> announce({required String title, required String body}) async {
    if (error != null) throw error!;
    announced.add((title: title, body: body));
  }
}
