import 'package:flutter/foundation.dart';

import '../../application/usecases/delete_conversation.dart';
import '../../application/usecases/list_conversations.dart';
import '../../domain/entities/chat_mode.dart';
import '../../domain/entities/conversation.dart';

class SavedController extends ChangeNotifier {
  SavedController({
    required ListConversations list,
    required DeleteConversation delete,
  }) : _list = list,
       _delete = delete;

  final ListConversations _list;
  final DeleteConversation _delete;

  List<Conversation> _items = [];
  String _query = '';
  ChatMode? _filter;
  String? _expanded;

  ChatMode? get filter => _filter;
  String? get expanded => _expanded;

  List<Conversation> get visible {
    final query = _query.trim().toLowerCase();
    return _items.where((item) {
      if (_filter != null && item.mode != _filter) return false;
      if (query.isEmpty) return true;
      final text = item.messages.map((m) => m.text).join(' ').toLowerCase();
      return text.contains(query);
    }).toList();
  }

  Future<void> load() async {
    _items = await _list();
    notifyListeners();
  }

  void search(String query) {
    _query = query;
    notifyListeners();
  }

  void filterBy(ChatMode? mode) {
    _filter = mode;
    notifyListeners();
  }

  void toggle(String id) {
    _expanded = _expanded == id ? null : id;
    notifyListeners();
  }

  Future<void> remove(String id) async {
    await _delete(id);
    if (_expanded == id) _expanded = null;
    await load();
  }
}
