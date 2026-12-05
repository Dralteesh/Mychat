# مخطط Firestore

مبدأ عام: الخادم لا يرى محتوى الرسائل. كل حقل محتوى مشفّر (E2EE) والمفاتيح الخاصة لا تغادر الجهاز.

## `users/{uid}`
| الحقل | النوع | ملاحظة |
|---|---|---|
| displayName | string | |
| phone | string | بصيغة E.164 |
| photoUrl | string? | |
| about | string | |
| publicKey | string | base64، مفتاح الهوية العام |
| signPublicKey | string? | base64 (44 محرفًا)، مفتاح التحقق Ed25519 لظروف الـMesh |
| lastSeen | timestamp? | |
| createdAt | timestamp | |

### `users/{uid}/devices/{deviceId}`
`fcmToken`, `platform`, `updatedAt`. يُحدَّث عند تجديد الرمز.

### `users/{uid}/muted/{conversationId}`
وجود المستند = المحادثة مكتومة لهذا المستخدم (`mutedAt`). الدالة السحابية لا ترسل إشعارًا لمن كتم. الحذف = إلغاء الكتم.

## `conversations/{conversationId}`
| الحقل | النوع | ملاحظة |
|---|---|---|
| kind | `direct` \| `group` | |
| memberIds | array<string> | للاستعلام والقواعد |
| title, photoUrl | string? | للمجموعات |
| adminIds | array<string> | للمجموعات |
| lastMessage | map | `{id, senderId, type, createdAt}` بلا نص صريح |
| updatedAt | timestamp | للترتيب |

المحادثة الفردية: المعرّف = `uidA_uidB` مرتبين أبجديًا.

### `conversations/{id}/messages/{messageId}`
`messageId` = UUID العميل (يمنع التكرار تلقائيًا).
| الحقل | النوع | ملاحظة |
|---|---|---|
| senderId | string | |
| type | text/image/video/audio/file/location | |
| ciphertext | string | base64، النص أو بيانات الإرفاق مشفّرة |
| nonce | string | |
| keyEnvelopes | map<uid, string> | مفتاح الرسالة مشفّر لكل عضو (للمجموعات، المرحلة 5). الفردية لا تستخدمه |
| replyToId | string? | |
| createdAt | timestamp | من العميل (للترتيب المحلي) |
| serverTime | timestamp | `FieldValue.serverTimestamp()` |
| deliveredTo | map<uid, timestamp> | |
| readBy | map<uid, timestamp> | |
| transport | internet \| nearby \| mesh | |

## `calls/{callId}` (Signaling لـWebRTC)
`callerId`, `calleeId`, `type` (audio/video), `state` (ringing/accepted/ended/rejected/missed), `offer`, `answer` (SDP)، `createdAt`.
- إعادة تفاوض ICE أثناء المكالمة: `restartSeq` (int) و`restartOffer` (من المتصل)، و`restartAnswerSeq` و`restartAnswer` (من المستقبِل). 0/غائب = لا إعادة تفاوض.
- `calls/{id}/callerCandidates/*` و`calleeCandidates/*`: ICE candidates. تُحذف عند الانتهاء.

## Storage
`attachments/{conversationId}/{messageId}/{attachmentId}`: ملف مشفّر بمفتاح عشوائي (secretbox)؛ المفتاح ومسار الملف داخل الرسالة المشفّرة (انظر `docs/media.md`). الحد 25 MB قبل التشفير.
`avatars/{uid}.jpg`: عام القراءة للمصادقين.

## فهارس مطلوبة
- `conversations`: `memberIds` (array-contains) + `updatedAt` (desc).
- `messages`: `createdAt` (asc) داخل المجموعة الفرعية.

## المحادثة الفردية (المرحلة 3)
- التشفير: `crypto_box` بين المفتاح الخاص للمرسل والعام للمستلم؛ `nonce` عشوائي لكل رسالة. المرسل يحفظ النص الصريح محليًا.
- الإرسال: يُنشأ/يُدمج مستند المحادثة أولًا (القواعد تطلبه)، ثم تُنشأ الرسالة بـ`set` مرة واحدة. إعادة المحاولة تتحقق من وجودها (القواعد ترفض تعديل غير deliveredTo/readBy).
- `deliveredTo`/`readBy`: `{uid: timestamp}`، تكتبهما أجهزة المستلمين فقط عبر `ack`.

## المجموعات (المرحلة 5، الدفعة 2)
حقول إضافية في `conversations/{id}` عندما `kind == 'group'`:
| الحقل | ملاحظة |
|---|---|
| title | 1 إلى 40 حرفًا |
| memberIds | 1 إلى 256 |
| adminIds | مشرف واحد على الأقل، وكلهم أعضاء |
| createdBy | uid المنشئ، ثابت |

قواعد الأمان (`firestore.rules`):
- الإنشاء: صالحة، `createdBy` = أنا، و`adminIds == [أنا]`.
- التعديل: المشرف أي تعديل صالح (عدا `kind`/`createdBy`)؛ أي عضو يحدّث `lastMessage`/`updatedAt` فقط؛ العضو العادي يغادر بإزالة نفسه فقط.
- الحذف: لآخر عضو متبقٍ فقط. رسائل المجموعة المحذوفة تبقى يتيمة (تنظيفها لاحقًا في المرحلة 8).
- ملاحظة للدفعة 3: `FirestoreChatGateway.sendMessage` يكتب الآن `kind: 'direct'` عند الدمج؛ يجب أن يمرّر النوع الفعلي قبل تفعيل إرسال رسائل المجموعات.
- لم تُجرَّب القواعد على المحاكي بعد (`firebase emulators:exec`)؛ راجعها قبل النشر.
