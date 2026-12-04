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
1. تنفيذ `EnvelopeSigner` بمفتاح Ed25519 (مفتاح الهوية الحالي X25519 لا يوقّع) ونشر مفتاح التحقق في `users/{uid}`.
2. تنفيذ `MeshStore` على Drift (`seen_messages` و`mesh_relay_queue`؛ عمود `messageId` يحمل `dedupeKey`).
3. في `SyncEngine`: عند غياب الإنترنت ووجود أقران، أرسل عبر `MeshRouter.send` (`transport = nearby/mesh`)، واربط `onMessageForMe` بفك التشفير + `insertMessageIfAbsent` وتحويل الحالة إلى delivered عند `onAck`.
4. تغذية `nearbyPeerCount` من `NearbyConnectionsLink.peersChanged`، وأذونات Android 13+ والخدمة الأمامية.
