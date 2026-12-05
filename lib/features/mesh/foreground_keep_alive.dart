import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../../services/mesh/mesh_runtime.dart';

/// خدمة أمامية (نوع connectedDevice) كي لا يوقف أندرويد عملية التطبيق والاتصال القريب قائم.
/// الإشعار دائم وهادئ. المانيفست والأذونات يضيفها tool/apply_permissions.py.
class ForegroundTaskKeepAlive implements MeshKeepAlive {
  static const _serviceId = 4101;
  static const _title = 'MyChat';
  static const _text = 'الاتصال القريب يعمل · Nearby is on';

  bool _inited = false;

  void _init() {
    if (_inited) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'mychat_nearby',
        channelName: 'Nearby',
        channelDescription: 'الاتصال القريب · Nearby connection',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    _inited = true;
  }

  @override
  Future<void> start() async {
    _init();
    if (await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      notificationTitle: _title,
      notificationText: _text,
    );
  }

  @override
  Future<void> stop() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
