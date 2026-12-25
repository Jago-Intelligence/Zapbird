import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/usecases/announce_answer.dart';
import '../application/usecases/delete_conversation.dart';
import '../application/usecases/list_conversations.dart';
import '../application/usecases/load_appearance.dart';
import '../application/usecases/save_appearance.dart';
import '../application/usecases/save_conversation.dart';
import '../application/usecases/send_message.dart';
import '../application/usecases/sign_in.dart';
import '../application/usecases/sign_out.dart';
import '../application/usecases/sign_up.dart';
import '../application/usecases/speak_message.dart';
import '../application/usecases/start_listening.dart';
import '../application/usecases/stop_listening.dart';
import '../application/usecases/stop_speaking.dart';
import '../application/usecases/watch_session.dart';
import '../infrastructure/datasources/deepseek_source.dart';
import '../infrastructure/datasources/supabase_auth_source.dart';
import '../infrastructure/repositories/auth_repository_impl.dart';
import '../infrastructure/repositories/chat_repository_impl.dart';
import '../infrastructure/repositories/preferences_appearance_repository.dart';
import '../infrastructure/repositories/preferences_conversation_repository.dart';
import '../infrastructure/services/local_notifier.dart';
import '../infrastructure/services/speech_to_text_recognizer.dart';
import '../infrastructure/services/tts_synthesizer.dart';
import '../presentation/state/appearance_controller.dart';
import '../presentation/state/auth_controller.dart';
import '../presentation/state/chat_controller.dart';
import '../presentation/state/reader_controller.dart';
import '../presentation/state/saved_controller.dart';
import '../presentation/state/voice_controller.dart';
import 'env.dart';

class Dependencies {
  const Dependencies({
    required this.appearance,
    required this.auth,
    required this.chat,
    required this.saved,
    required this.voice,
    required this.reader,
  });

  final AppearanceController appearance;
  final AuthController auth;
  final ChatController chat;
  final SavedController saved;
  final VoiceController voice;
  final ReaderController reader;

  static Future<Dependencies> create(Env env) async {
    final prefs = await SharedPreferences.getInstance();
    final notifier = LocalNotifier();
    await notifier.prepare();
    final auth = AuthRepositoryImpl(
      SupabaseAuthSource(Supabase.instance.client.auth),
    );
    final chat = ChatRepositoryImpl(
      DeepseekSource(client: http.Client(), apiKey: env.deepseekKey),
    );
    final conversations = PreferencesConversationRepository(prefs);
    final appearance = PreferencesAppearanceRepository(prefs);
    final recognizer = SpeechToTextRecognizer();
    final synthesizer = TtsSynthesizer();
    return Dependencies(
      appearance: AppearanceController(
        initial: await LoadAppearance(appearance)(),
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
    );
  }
}
