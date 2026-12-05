# بروتوكول الاتصال القريب والـMesh (v1)

الطبقات: `NearbyTransport` (Nearby Connections، `P2P_CLUSTER`) ← `MeshRouter` (منطق خالص قابل للاختبار) ← `MessageRepository`.

## الظرف (Envelope)، يُرسل كـBYTES JSON/CBOR
```
{ v:1, type:"msg"|"ack", id:<uuid>, from:<uid>, to:<uid>,
  ttl:<int>, hop:<int>, ts:<epoch ms>, nonce, ciphertext, sig }
```
- `ciphertext` مشفّر E2EE للمستلم؛ الوسيط لا يقرؤه.
- `sig` توقيع المرسل للتحقق من سلامة الظرف (يمنع التلاعب من الوسطاء).
- حد الحجم للـBYTES ≈ 32KB؛ الملفات الكبيرة عبر `Payload.FILE` بين طرفين متصلين مباشرة فقط (لا تمرير).

## قواعد الاستقبال
1. إن كان `id` في `seen_messages` ← تجاهل (منع تكرار).
2. سجّل `id` في `seen_messages`.
3. إن كان `to == أنا` ← فك التشفير، احفظ، أرسل `ack` عائدًا (بنفس مسار الوصول أو عبر المش).
4. وإلا، إن كان `ttl > 0` ← خزّنه في `mesh_relay_queue` (`ttl-1`, `hop+1`).
5. إن كان المستلم بين الأقران المتصلين الآن ← أرسله فورًا وأبقه حتى يصل ACK أو ينتهي `expiresAt`.

## ACK
`ack` يحمل `id` الرسالة الأصلية ويُرسل للمرسل. عند وصوله: status = delivered. عند وصول ACK، يحذف الوسطاء الرسالة من طابورهم.

## الحدود
- `defaultTtl = 5` قفزات، انتهاء الصلاحية 24 ساعة، سقف الطابور 500 ظرف (الأقدم يُحذف أولًا).
- مزامنة لاحقة: عند عودة الإنترنت تُرسل الرسالة pending عبر Firestore، والمعرّف الواحد يمنع التكرار.

## قيود المنصات
- iOS: لا تدعم Nearby Connections (Google). الاتصال القريب Android-إلى-Android في v1. بديل iOS: MultipeerConnectivity (مرحلة لاحقة).
- Android 13+: `NEARBY_WIFI_DEVICES` و`BLUETOOTH_SCAN/ADVERTISE/CONNECT` بدل الموقع (`neverForLocation`)؛ الخدمة الأمامية `connectedDevice`.

## التنفيذ (المرحلة 6، الدفعة الأولى)
- `lib/services/mesh/`: `MeshEnvelope` (تسلسل/تحقق)، `MeshRouter` (منطق خالص)، `MeshStore` (+`InMemoryMeshStore`)، `MeshLink`، `EnvelopeSigner`، `MeshService`.
- `lib/services/nearby/nearby_connections_link.dart`: النقل الفعلي فوق `nearby_connections` (لم يُجرَّب على جهاز).
- مفتاح dedupe = `type:id` (الرسالة وACK لها يتشاركان `id`). التوقيع يغطي `v,type,id,from,to,ts,nonce,ciphertext` دون `ttl/hop` ليستطيع الوسيط إنقاصهما.
- التحقق من التوقيع يسبق تسجيل المعرّف في seen، حتى لا يُحرق معرّف حقيقي بظرف مزوَّر.
- التمرير: المستلم متصل ← إليه فقط؛ وإلا فيضان لكل الأقران عدا المصدر؛ وعند اتصال قرين جديد يُفرَّغ الطابور إليه.

### خطوات الدمج المتبقية
1. ✅ `EnvelopeSigner` بمفتاح Ed25519 (انظر "التوقيع" أدناه).
2. ✅ `DriftMeshStore` على Drift (`seen_messages` و`mesh_relay_queue`؛ عمود `messageId` يحمل `dedupeKey`) عبر `meshStoreProvider`. مفاتيح الأقران تُحفظ في `peer_sign_keys`.
3. ✅ ربط `SyncEngine` بالـMesh (انظر "ربط المزامن" أدناه).
4. ✅ (جزئيًا، الدفعة 5) تغذية `nearbyPeersProvider` وأذونات Android 12/13 وتفعيل الـMesh في `app.dart`. المتبقي: الخدمة الأمامية `connectedDevice` (انظر "التشغيل" أدناه).

### التوقيع (الدفعة 2: منجز)
- `SignatureAlgorithm` (+`SodiumEd25519` فوق `crypto.sign.detached`) و`SigningKeyService`: زوج Ed25519 منفصل عن مفتاح الهوية X25519، يُولَّد مرة واحدة ويُحفظ في التخزين الآمن (`signing.secretKey`/`signing.publicKey`).
- `Ed25519EnvelopeSigner`: التوقيع base64. `verify` يعيد false (ولا يرمي) عند ترميز تالف أو طول خاطئ أو موقّع بلا مفتاح معروف.
- `SignKeyResolver`: يجلب `users/{uid}.signPublicKey` مع ذاكرة مؤقتة 15 دقيقة، وعند فشل الشبكة يستعمل آخر مفتاح معروف (الـMesh يعمل بلا إنترنت).
- `SignKeyPublisher`: ينشر المفتاح لمن أكمل ملفه، ويعيد المحاولة عند عودة الإنترنت، ويستبدل المنشور إن تغيّر المحلي.
- مفاتيح الأقران تُحفظ أيضًا في Drift (`SignKeyCache`)، فيعمل التحقق بلا إنترنت بعد إعادة التشغيل لكل قرين سبق جلب مفتاحه. قرين لم يُجلب مفتاحه قط يفشل التحقق من ظروفه حتى أول اتصال بالإنترنت.

### ربط المزامن (الدفعة 4: منجز)
- **الصادر:** نص فردي فقط (لا وسائط ولا مجموعات ولا رد على رسالة؛ الظرف لا يحمل نوعًا). `SyncEngine` يعطى `meshSend` (= `MeshRouter.send`) و`isOnline`.
  - دون إنترنت: بعد التشفير تُسلَّم الرسالة للـMesh فورًا (بلا انتظار مهلة السحابة 15ث)، وتبقى `pending` ولا توقف بقية المحادثة.
  - متصل وفشلت السحابة مؤقتًا: تُسلَّم للـMesh أيضًا مع زيادة `retryCount`.
  - الحمولة هي نفسها المشفّرة (`ciphertext`/`nonce`) المرسلة للسحابة، والمعرّف UUID نفسه، فلا تكرار عند وصولها من القناتين.
  - تبقى في الصندوق: عند عودة الإنترنت تُرسل للسحابة وتصبح `sent`. تُسلَّم للموجّه مرة واحدة لكل جلسة (والموجّه يحتفظ بها في طابوره حتى ACK).
  - نص مشفّر أطول من `MeshConstants.maxCiphertextChars` (16K محرف) لا يمرّ بالـMesh.
- **الوارد:** `handleMeshMessage`: يفك التشفير بمفتاح المرسل (من الكاش المحلي أو الدليل)، وينشئ المحادثة إن لزم، ويحفظ الرسالة `delivered` بـ`transport = mesh` و`hopCount`. يعيد true فيُرسل الموجّه ACK. إن تعذّر الفك أو لم يُعرف المفتاح يعيد false (لا ACK)؛ الموجّه سجّل المعرّف مشاهَدًا فلن تُعاد عبر الـMesh، لكن المرسل يرسلها عبر السحابة عند عودة الإنترنت.
- **ACK:** `onMeshAck` ينقل رسالتي إلى `delivered` (لا ينزل من `read`)، فتخرج من الصندوق ولا تُرفع للسحابة.
- **التركيب:** `meshRouterProvider` و`meshServiceProvider` في `lib/features/mesh/mesh_providers.dart`. الاستدعاءات بين المزامن والموجّه كسولة (`ref.read`) لتفادي دورة اعتماد. **الـMesh غير مفعّل بعد في `app.dart`**: يُفعَّل مع الأذونات في الخطوة 4.
- **قيد:** إيصالات القراءة لا تصل للمرسل عبر الـMesh (تبقى delivered حتى يصل إيصال القراءة من السحابة).

### التشغيل (الدفعة 5: منجز)
- `services/mesh/mesh_runtime.dart`: `MeshRuntime` (منطق خالص مختبَر): أذونات ← `MeshService.start` ← متابعة `peersChanged`. حالاته `stopped/starting/running/permissionDenied/failed`؛ `start()` آمن للتكرار ويمكن إعادته بعد الرفض أو الفشل؛ `dispose()` لا يستدعي أي رد نداء (المزوّدات قد تكون أُتلفت).
- `features/mesh/mesh_permissions.dart`: يطلب `bluetoothScan/Advertise/Connect` و`nearbyWifiDevices` (شرط النجاح) والموقع (يُطلب فقط؛ لازم لأندرويد 11 وما قبل). الأذونات غير المنطبقة على نسخة النظام يعيدها `permission_handler` ممنوحة (لم يُجرَّب على أجهزة).
- `meshRuntimeProvider` (أندرويد فقط) و`meshAutoStartProvider` يُشاهَد من `app.dart` فيبدأ الـMesh بعد اكتمال الملف الشخصي. عدد الأقران يغذّي `nearbyPeersProvider` فتتحول حالة الاتصال إلى "متصل قريبًا".
- `tool/apply_permissions.py` يضيف أذونات Nearby للمانيفست (`BLUETOOTH*` القديمة بـ`maxSdkVersion=30`، و`BLUETOOTH_SCAN` و`NEARBY_WIFI_DEVICES` بعلامة `neverForLocation`).
- الواجهة: شريط `ConnectionBanner` أعلى المحادثات عند غياب الإنترنت، وشاشة `ConnectionScreen` (الحالة، عدد الأقران، حالة الـMesh، إعادة المحاولة/فتح الإعدادات).
- **الخدمة الأمامية (الدفعة 6):** `MeshKeepAlive` (واجهة في `mesh_runtime.dart`) و`ForegroundTaskKeepAlive` فوق `flutter_foreground_task` (نوع `connectedDevice`، إشعار هادئ دائم). تبدأ بعد منح الأذونات وقبل `MeshService.start`، وتتوقف مع الإيقاف أو الفشل أو `dispose`. فشلها لا يمنع الـMesh. `tool/apply_permissions.py` يضيف `FOREGROUND_SERVICE` و`FOREGROUND_SERVICE_CONNECTED_DEVICE` و`WAKE_LOCK` وعنصر `<service>` في المانيفست (آمن للتكرار). لم تُجرَّب على جهاز: واجهة `flutter_foreground_task` (الإصدار ^8.17) كتبتها دون بناء، فإن اختلف توقيع `init`/`startService` في الإصدار المثبّت عدّل `foreground_keep_alive.dart` فقط.
- **المتبقي:** اختبار على جهازين أندرويد فعليين (اتصال، إغلاق التطبيق، أندرويد 12/13/14).

