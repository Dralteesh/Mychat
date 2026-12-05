# MyChat

تطبيق مراسلة Android/iOS offline-first: الإنترنت عند توفره، والاتصال القريب (Bluetooth/Wi-Fi Direct) مع Mesh بسيط عند غيابه.

## التشغيل
```bash
cp .env.example .env          # عبّئ قيم TURN محليًا
flutter create . --org app.mychat --project-name mychat   # يولّد android/ و ios/ (مرة واحدة)
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutterfire configure         # ينشئ lib/firebase_options.dart (غير مرفوع)
flutter run
```

## الوثائق
`docs/firestore_schema.md` · `docs/local_db_schema.md` · `docs/mesh_protocol.md` · `docs/roadmap.md` · `docs/groups.md`

## ملاحظات
- أذونات Android 13+ وiOS تُضاف في المرحلة 6 (الاتصال القريب) و7 (المكالمات).
- الاتصال القريب Android-إلى-Android في الإصدار الأول (Nearby Connections لا تدعم iOS).

## البناء التلقائي
كل دفع إلى `main` يشغّل `.github/workflows/build.yml` ويبني APK تجريبيًا. تجده في GitHub: Actions ← آخر تشغيل ← Artifacts ← `mychat-debug-apk`.

## إعداد Firebase (مرة واحدة)
بدون ملفات Firebase يعمل التطبيق في وضع محلي فقط (لا يسقط). لتفعيله: ضع `android/app/google-services.json` و`ios/Runner/GoogleService-Info.plist` (غير مرفوعين إلى git). يُطبَّق Gradle plugin الخاص بـgoogle-services في المرحلة 2 مع OTP.

## الهوية (المرحلة 2)
- التدفق: ترحيب ← رقم الهاتف ← رمز OTP ← الملف الشخصي ← التطبيق. التفاصيل في `docs/identity.md`.
- بدون إعداد Firebase: بعد الترحيب يعمل التطبيق محليًا دون تسجيل دخول.
- لبناء CI مع Firebase: أضف سر GitHub باسم `GOOGLE_SERVICES_JSON` (محتوى `google-services.json` بصيغة base64). السكربت `tool/apply_google_services.py` يطبّق الـplugin.
- في وحدة تحكم Firebase: فعّل Phone من Authentication، وأضف أرقام اختبار وبصمات SHA-1/SHA-256 للتطوير.

## المحادثات (المرحلة 3)
- قائمة محادثات، شاشة دردشة، محادثة جديدة برقم الهاتف. التفاصيل في `docs/sync.md`.
- فهارس Firestore: لا يلزم فهرس مركّب لهذه المرحلة (الاستعلامات دون ترتيب مركّب).

## الوسائط (المرحلة 4)
- صور، فيديو، رسائل صوتية، ملفات، موقع، ورد على رسالة (ضغط مطوّل على الرسالة). تُشفَّر الملفات قبل الرفع. التفاصيل في `docs/media.md`.
- الإرسال يتطلب Firebase (Storage). بعد `flutter create` شغّل `python3 tool/apply_permissions.py` لإضافة الأذونات.
- ترحيل قاعدة البيانات المحلية إلى v2 تلقائي (عمود اسم الملف).

## الاتصال القريب والمكالمات (دفعات أولى)
- `lib/services/mesh/` و`lib/services/nearby/`: منطق الـMesh والنقل (التفاصيل وخطوات الدمج المتبقية في `docs/mesh_protocol.md`).
- `lib/services/calls/`: آلة حالة المكالمة والمتحكم والتشوير عبر Firestore (انظر `docs/calls.md`). `flutter_webrtc` معطّل في `pubspec.yaml` حتى تنفيذ محرّك الوسائط.

## توقيع ظروف الـMesh (المرحلة 6، الخطوة 1)
- `lib/services/crypto/signing_key_service.dart` و`lib/services/mesh/ed25519_envelope_signer.dart`: توقيع Ed25519 ونشر مفتاح التحقق في `users/{uid}.signPublicKey`. انظر `docs/mesh_protocol.md`.
- بعد النشر حدّث قواعد Firestore (`firestore.rules`) لأنها تتحقق من الحقل الجديد.

## الإشعارات الدفعية (المرحلة 5، دفعة 5)
- يُسجَّل رمز FCM لكل جهاز في `users/{uid}/devices/{id}` ويتجدد تلقائيًا. التفاصيل والمتبقي في `docs/push.md`.
- `functions/`: مرسِل الإشعارات السحابي (Node 20) واختباراته `cd functions && npm test`. النشر وخطة Blaze في `docs/push.md`.
