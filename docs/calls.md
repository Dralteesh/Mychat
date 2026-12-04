# المكالمات (المرحلة 7): الدفعة 1 من 3

وحدة مستقلة (ملفات جديدة فقط) لسهولة الدمج مع بقية المشروع.

## الملفات
- `domain/entities/call.dart`: `CallSession`, `CallType`, `CallState`, `IceCandidateData`.
- `domain/repositories/call_signaling_gateway.dart` + `data/remote/firestore_call_signaling_gateway.dart`: التشوير عبر `calls/{id}` (المخطط في `firestore_schema.md`).
- `services/calls/call_state_machine.dart`: آلة حالات خالصة.
- `services/calls/call_engine.dart`: واجهة المحرّك (WebRTC لاحقًا).
- `services/calls/call_controller.dart`: ينسّق التشوير والمحرّك والآلة.
- `core/constants/call_constants.dart`.
- اختبارات: `test/services/calls/`.

## الدمج (الدفعة 3)
1. `providers.dart`: `callSignalingGatewayProvider` و`callControllerProvider` (عند جاهزية Firebase).
2. `routes.dart`: `/call` و`/incoming-call`.
3. `chat_screen.dart`: زر اتصال صوتي/فيديو في الشريط العلوي.
4. إدراج المكالمة (فائتة/صادرة/واردة) كرسالة نظام في المحادثة.

## ملاحظات
- الـSDP غير مشفّر بـE2EE لكن الوسائط مشفّرة بـDTLS-SRTP من WebRTC نفسه.
- المشغول يرفض الواردة تلقائيًا. المهلة 45 ثانية ثم `missed`.
- المحاولة الثانية بعد فشل الوسائط: لاحقًا (إعادة اتصال ICE restart).

## الدفعتان التاليتان
- 2: `WebRtcCallEngine` (فوق flutter_webrtc الأحدث) + شاشتا المكالمة والواردة + STUN/TURN من `.env`.
- 3: الدمج + إشعار FCM للمكالمة الواردة + سجل المكالمات.
