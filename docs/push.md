# الإشعارات الدفعية (FCM)

## الدفعة 5: تسجيل الجهاز (منجزة)
- `services/push/device_registration_service.dart`: منطق خالص (اختباراته في `test/services/push/`).
  - معرّف جهاز ثابت يُولَّد مرة ويُحفظ (`DeviceIdStore`، تنفيذه `PrefsDeviceIdStore`).
  - لا يسجّل إن رُفض إذن الإشعارات، ولا يكتب إن لم يتغيّر الرمز.
  - فشل الكتابة لا يُفقد الرمز: يُعاد عند عودة الإنترنت (`retryPending` موصول بـ`connectionStatusProvider`).
  - الكتابات متسلسلة فآخر رمز هو الذي يبقى.
  - `unregister()` يحذف مستند الجهاز والرمز (لا شاشة تسجيل خروج بعد، فغير موصول).
- `FcmTokenSource` فوق `firebase_messaging`؛ `FirestoreDeviceGateway` يكتب `fcmToken/platform/updatedAt` (merge).
- `deviceRegistrationProvider` يعمل لمستخدم مسجّل أكمل ملفه، ويبقى حيًّا بـ`ref.watch` في `app.dart`.
- أذن `POST_NOTIFICATIONS` (أندرويد 13+) يضيفه `tool/apply_permissions.py`.

## الدفعة 6: استقبال الإشعارات (منجزة)
- `PushPayload.parse`: يقبل `{type: message, conversationId}` فقط، ويرفض المعرّفات التي فيها محارف مسارات (المعرّف يدخل في التنقل).
- `PushNotificationService` (فوق `PushEventSource`/`FcmEventSource`):
  - **foreground**: شريط علوي عابر (4 ثوانٍ) "رسالة جديدة" بلا محتوى (`PushBannerHost` في `app.dart`)، ولا يظهر للمحادثة المفتوحة حاليًا. الضغط عليه يفتح المحادثة.
  - **background**: الضغط على إشعار النظام يفتح المحادثة (`onMessageOpenedApp`).
  - **terminated**: الإشعار الذي فتح التطبيق يُعالج مرة واحدة (`getInitialMessage`).
- فتح المحادثة بـ`router.push` بعد أول إطار (الموجّه جاهز)، ويُتجاهل إن كانت مفتوحة أصلًا.
- **عرض الإشعار في الخلفية يتولاه النظام** بشرط أن يرسل الخادم كتلة `notification` (لا data فقط)، فلا حاجة لمعالج خلفية ولا `flutter_local_notifications`.

## الدفعة 7: المرسِل السحابي (منجزة، لم يُنشر)
`functions/` (Node 20، Cloud Functions الجيل الثاني): الدالة `onMessageCreated` تعمل عند إنشاء مستند في `conversations/{id}/messages/{id}`:
1. تقرأ `memberIds` من المحادثة وتستثني المرسل.
2. تجمع رموز `users/{uid}/devices/*` وتزيل المكرر.
3. ترسل **إشعارًا عامًا** ("MyChat: رسالة جديدة") مع `data: {type: message, conversationId}` فقط، بدفعات ≤ 500 (`sendEach`). الرسائل مشفّرة فلا يخرج نص ولا اسم مرسل.
4. تحذف مستندات الأجهزة ذات الرموز الميّتة (`registration-token-not-registered`/`invalid-registration-token`)؛ أخطاء الشبكة والحصص لا تحذف شيئًا.
- أندرويد: `priority: high` ووسم باسم المحادثة (إشعارات المحادثة الواحدة تُدمج). iOS: `thread-id`.
- المنطق الخالص في `functions/lib/push.js` واختباراته في `functions/test/` (`cd functions && npm test`، 13 اختبارًا تعمل بلا Firebase). يشغّلها `functions.yml` عند أي تغيير.

### النشر (مرة واحدة)
يتطلب خطة **Blaze** (الجيل الثاني من Cloud Functions لا يعمل على Spark).
- **من GitHub (الأسهل من الهاتف):** أنشئ حساب خدمة في Google Cloud للمشروع بأدوار *Cloud Functions Admin* و*Service Account User* و*Artifact Registry Writer* و*Cloud Build Editor* و*Firebase Admin*، ثم أضف الأسرار `FIREBASE_SERVICE_ACCOUNT` (محتوى JSON) و`FIREBASE_PROJECT_ID`، وشغّل **Deploy functions** من تبويب Actions.
- **من Termux:** `pkg install nodejs`، `npm i -g firebase-tools`، `firebase login --no-localhost`، ثم `cd functions && npm install && cd .. && firebase deploy --only functions --project <المشروع>`.
- أول نشر قد يطلب تفعيل واجهات Cloud Build وEventarc وArtifact Registry (يعرض الخطأ رابط التفعيل).

## الدفعة 8: كتم المحادثات (منجزة)
- السحابة مصدر الحقيقة: وجود `users/{uid}/muted/{conversationId}` = مكتومة (القواعد: المالك فقط). ينتقل الكتم بين أجهزة المستخدم، والدالة `onMessageCreated` تستثني من كتم قبل جمع الرموز (`filterUnmuted` في `functions/lib/push.js`، 3 اختبارات جديدة). **يلزم إعادة نشر القواعد والدالة.**
- التطبيق: `MuteService` يكتب للسحابة فقط، ويزامن الحالة المحلية (`conversations.isMuted`) من بثّ السحابة (`computeMuteChanges` منطق خالص). الكتابة دون اتصال تظهر فورًا لأن SDK يعرض الكتابات المعلّقة في البث. لا يُمسح كتم محلي قبل أول لقطة بعيدة.
- الواجهة: زر كتم/إلغاء في شريط المحادثة، وأيقونة كتم في قائمة المحادثات.
- الكتم يمنع الإشعار الدفعي فقط؛ الرسائل تصل وتُحسب كغير مقروءة كالمعتاد.

## الدفعة 9: إشعار المكالمة الواردة (جانب السحابة منجز)
- `onCallCreated` في `functions/index.js`: عند إنشاء `calls/{id}` بحالة `ringing` ترسل إشعارًا عالي الأولوية لأجهزة المستدعى فقط (`incomingCalleeOf` و`buildCallMessage` في `functions/lib/push.js`، اختباران جديدان).
- عام بلا اسم المتصل، `data: {type: call, callId}`، وتنتهي صلاحيته بعد 45 ثانية (TTL أندرويد و`apns-expiration`) كي لا يصل بعد فوات المكالمة. كتم المحادثة لا يسري على المكالمات.
- **التطبيق لا يحتاج معالجة خاصة للإشعار:** `PushPayload.parse` يتجاهل `type: call` عمدًا (لا شريط ولا فتح محادثة). الضغط على الإشعار يشغّل التطبيق، ومستمع `incomingCalls` في `callRuntimeProvider` يلتقط المكالمة الراننة ويفتح `/call` من تلقاء نفسه.
- **مكالمة قديمة عالقة:** `CallController.onIncoming` يتجاهل الواردة الأقدم من الرنين + 15 ث (`CallConstants.staleGrace`) ويعلّمها `missed`، كي لا ترنّ مكالمة فاتت منذ ساعات عند فتح التطبيق (اختباران جديدان). **يلزم إعادة نشر الدوال.**
- المتبقي من التطبيق: لا رنين والتطبيق مغلق (إشعار نظام عادي، لا شاشة اتصال كاملة)؛ يحتاج CallKit/ConnectionService لاحقًا.

## المتبقي
1. نشر الدالة واختبارها على جهازين فعليين (لم أجرّبها على Firebase حقيقي).
2. iOS: تفعيل Push Notifications وAPNs key في Firebase.
3. قنوات إشعار أندرويد وصوت مخصص (اختياري).
4. المكالمات الواردة والتطبيق مغلق: شاشة اتصال كاملة (CallKit/ConnectionService).
