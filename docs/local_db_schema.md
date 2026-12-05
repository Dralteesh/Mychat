# مخطط قاعدة البيانات المحلية (Drift/SQLite)

التعريف الفعلي: `lib/data/local/database.dart`. توليد الكود: `dart run build_runner build`.

| الجدول | الغرض |
|---|---|
| users | نسخة محلية من ملفات المستخدمين وأسرارهم العامة |
| conversations | المحادثات، آخر رسالة، غير المقروء، كتم |
| messages | كل الرسائل. `status in (pending, failed)` = طابور الإرسال (Outbox) |
| attachments | مرفقات الرسائل (مسار محلي + مسار Storage بعيد + مفتاح الملف + الاسم الأصلي) |
| drafts | مسودة واحدة لكل محادثة |
| mesh_relay_queue | رسائل الآخرين التي نحملها لتمريرها (مشفّرة، لا نقرؤها) |
| seen_messages | معرّفات شوهدت لمنع التكرار وحلقات الـMesh (`messageId` = `type:id`) |
| peer_sign_keys | آخر مفتاح تحقق Ed25519 معروف لكل مستخدم، للتحقق من الـMesh بلا إنترنت |

## قواعد
1. الكتابة المحلية أولًا دائمًا، ثم الإرسال (status = pending).
2. `messages.id` هو المفتاح الأساسي، فإدخال نفس الرسالة مرتين يُتجاهل (`insertOrIgnore`).
3. تنظيف دوري: حذف `seen_messages` الأقدم من `dedupeWindow` و`mesh_relay_queue` المنتهية.
4. تشفير القاعدة عند الراحة (SQLCipher) مؤجَّل للمرحلة 7، والمفتاح في `flutter_secure_storage`.

## الإصدارات
- v1: المرحلة 0 إلى 3.
- v2 (المرحلة 4): عمود `attachments.file_name` (الاسم الأصلي للملفات). الترحيل `addColumn` في `AppDatabase.migration`.
- v3 (المرحلة 5): عمود `conversations.admin_ids` (JSON، افتراضي `[]`). الترحيل `addColumn` في `AppDatabase.migration`.
- v4 (المرحلة 6): جدول `peer_sign_keys` (`createTable`). تنفيذ `MeshStore` الدائم: `lib/data/local/drift_mesh_store.dart`.
- v6: جدولا `deleted_messages` (معرّفات رسائل «حذف لدي») و`cleared_chats` (وقت آخر حذف لكل محادثة) يمنعان عودة المحذوف عندما تعيد المزامنة قراءته من Firestore. الترحيل `createTable`.
- v5 (تحسينات الواجهة): عمودا `conversations.pinned_at` (0 = غير مثبّتة، وإلا وقت التثبيت بالميلي ثانية) و`conversations.is_archived` (افتراضي false). الترحيل `addColumn`. التثبيت والأرشفة محليان لهذا الجهاز ولا يُزامنان.
