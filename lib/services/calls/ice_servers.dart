/// يبني قائمة خوادم ICE من إعدادات البيئة (.env). منطق خالص قابل للاختبار.
///
/// STUN دائمًا إن وُجد. TURN فقط إن اكتملت بياناته وليس القيمة النموذجية من `.env.example`،
/// فلا نرسل بيانات اعتماد فارغة ولا نحاول خادمًا وهميًا.
List<Map<String, Object>> buildIceServers({
  required String stunUrl,
  String? turnUrl,
  String? turnUsername,
  String? turnCredential,
}) {
  final servers = <Map<String, Object>>[];

  final stun = stunUrl.trim();
  if (stun.isNotEmpty) servers.add({'urls': stun});

  final turn = (turnUrl ?? '').trim();
  final user = (turnUsername ?? '').trim();
  final credential = (turnCredential ?? '').trim();
  final isPlaceholder = turn.contains('example.com');
  if (turn.isNotEmpty && user.isNotEmpty && credential.isNotEmpty && !isPlaceholder) {
    servers.add({'urls': turn, 'username': user, 'credential': credential});
  }
  return servers;
}
