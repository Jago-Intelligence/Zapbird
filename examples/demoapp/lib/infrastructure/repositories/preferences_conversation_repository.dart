import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/conversation.dart';
import '../../domain/repositories/conversation_repository.dart';
import '../mappers/conversation_mapper.dart';

class PreferencesConversationRepository implements ConversationRepository {
  const PreferencesConversationRepository(this._prefs);

  static const _key = 'conversations';

  final SharedPreferences _prefs;

  @override
  Future<List<Conversation>> all() async {
    final raw = _prefs.getString(_key);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((item) => ConversationMapper.fromJson(item))
          .toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    } on Object {
      return [];
    }
  }

  @override
  Future<void> save(Conversation conversation) async {
    final items = await all();
    items.removeWhere((item) => item.id == conversation.id);
    items.add(conversation);
    await _write(items);
  }

  @override
  Future<void> remove(String id) async {
    final items = await all();
    items.removeWhere((item) => item.id == id);
    await _write(items);
  }

  Future<void> _write(List<Conversation> items) {
    final json = items.map(ConversationMapper.toJson).toList();
    return _prefs.setString(_key, jsonEncode(json));
  }
}
