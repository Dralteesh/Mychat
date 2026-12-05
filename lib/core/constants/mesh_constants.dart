/// ثوابت بروتوكول الاتصال القريب والـMesh. التفاصيل في docs/mesh_protocol.md.
class MeshConstants {
  const MeshConstants._();

  static const serviceId = 'app.mychat.nearby';
  static const defaultTtl = 5;
  static const maxRelayQueue = 500;
  static const relayExpiry = Duration(hours: 24);
  static const dedupeWindow = Duration(days: 3);

  /// أقصى طول لنص مشفّر (base64) يُرسل عبر الـMesh؛ الأطول يذهب عبر الإنترنت فقط (حد الظرف 32KB).
  static const maxCiphertextChars = 16 * 1024;
}
