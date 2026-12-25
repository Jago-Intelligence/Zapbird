import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../domain/repositories/notifier.dart';

class LocalNotifier implements Notifier {
  LocalNotifier([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;
  int _next = 0;

  @override
  Future<void> prepare() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        iOS: DarwinInitializationSettings(),
      ),
    );
    _ready = true;
  }

  @override
  Future<void> announce({required String title, required String body}) async {
    await prepare();
    await _plugin.show(
      id: ++_next,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      ),
    );
  }
}
