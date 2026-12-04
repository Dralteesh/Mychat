import 'package:connectivity_plus/connectivity_plus.dart';

enum ConnectionStatus { online, nearby, offline }

/// منطق خالص قابل للاختبار. ملاحظة: وجود شبكة لا يضمن وصول الإنترنت فعليًا،
/// الوصول الفعلي يُحسم بنجاح/فشل الإرسال: فشل الإرسال المؤقت يبقي الرسالة pending ويُعاد لاحقًا.
ConnectionStatus resolveConnectionStatus({
  required List<ConnectivityResult> results,
  required int nearbyPeers,
}) {
  final hasNetwork = results.any((r) => r != ConnectivityResult.none);
  if (hasNetwork) return ConnectionStatus.online;
  if (nearbyPeers > 0) return ConnectionStatus.nearby;
  return ConnectionStatus.offline;
}
