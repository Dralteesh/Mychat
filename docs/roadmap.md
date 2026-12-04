# خطة المراحل

| # | المرحلة | المخرجات |
|---|---|---|
| 0 | الهيكل (هذه الدفعة) | مجلدات، pubspec، نماذج، مخطط DB وFirestore، بروتوكول Mesh |
| 1 ✅ | الأساس | تهيئة Firebase، go_router، الثيم والتعريب RTL/ليلي، توليد Drift، DI بـRiverpod |
| 2 ✅ | الهوية | Onboarding، OTP، الملف الشخصي، توليد مفاتيح E2EE وتخزينها |
| 3 ✅ | المحادثات النصية | قائمة المحادثات، شاشة الدردشة، Outbox وSyncEngine (pending→sent→delivered→read) |
| 4 ✅ | الوسائط | صور، فيديو، صوت، ملفات، موقع، رد على رسالة (رفع مشفّر) |
| 5 | المجموعات والإشعارات | مجموعات، FCM (foreground/background/terminated) |
| 6 | الاتصال القريب | NearbyTransport، MeshRouter، ACK/TTL/dedupe، شاشة حالة الاتصال |
| 7 (دفعة 1 ✅) | المكالمات | WebRTC 1:1، signaling عبر Firestore، STUN/TURN، إعادة الاتصال. الدفعة 1: التشوير والمتحكم والآلة (انظر docs/calls.md) |
| 8 | التقوية | SQLCipher، قواعد الأمان، اختبارات، تحسين البطارية، iOS للقريب (اختياري) |

كل مرحلة تنتهي بـzip كامل واختبارات وحدة لمنطقها.
