import 'package:permission_handler/permission_handler.dart';

import '../../services/mesh/mesh_runtime.dart';

/// أذونات Nearby على أندرويد. البلوتوث والأجهزة القريبة لازمة؛ الموقع يُطلب أيضًا
/// (لازم أندرويد 11 وما قبل) لكنه لا يُشترط للنجاح، فإن فشل التشغيل بدونه ظهر كـ failed.
/// الأذونات غير المنطبقة على نسخة النظام يعيدها permission_handler ممنوحة.
class PermissionHandlerMeshPermissions implements MeshPermissions {
  static const _required = [
    Permission.bluetoothScan,
    Permission.bluetoothAdvertise,
    Permission.bluetoothConnect,
    Permission.nearbyWifiDevices,
  ];

  @override
  Future<bool> ensure() async {
    final statuses = await [..._required, Permission.locationWhenInUse].request();
    return _required.every((p) {
      final s = statuses[p];
      return s != null && (s.isGranted || s.isLimited);
    });
  }
}
