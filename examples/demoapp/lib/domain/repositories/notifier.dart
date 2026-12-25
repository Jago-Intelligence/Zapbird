abstract interface class Notifier {
  Future<void> prepare();

  Future<void> announce({required String title, required String body});
}
