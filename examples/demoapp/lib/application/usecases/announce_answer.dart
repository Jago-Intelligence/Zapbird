import '../../domain/repositories/notifier.dart';

class AnnounceAnswer {
  const AnnounceAnswer(this._notifier);

  final Notifier _notifier;

  Future<void> call(String answer) {
    final text = answer.trim().replaceAll(RegExp(r'\s+'), ' ');
    final body = text.length > 140 ? '${text.substring(0, 140)}...' : text;
    return _notifier.announce(title: 'Your answer is ready', body: body);
  }
}
