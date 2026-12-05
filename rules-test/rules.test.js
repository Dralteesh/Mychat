// اختبارات القواعد على محاكي Firebase. تُشغَّل بـ: npm run test:emulator (من مجلد rules-test).
// لا تعمل بلا المحاكيات (firestore + storage)، ولذلك هي منفصلة عن functions/test.
const { test, before, after, beforeEach } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');
const {
  doc, getDoc, setDoc, updateDoc, deleteDoc, collection, addDoc, getDocs, query, where, serverTimestamp,
} = require('firebase/firestore');
const { ref, uploadBytes, getBytes } = require('firebase/storage');

const root = path.join(__dirname, '..');
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-mychat',
    firestore: { rules: fs.readFileSync(path.join(root, 'firestore.rules'), 'utf8') },
    storage: { rules: fs.readFileSync(path.join(root, 'storage.rules'), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
});

const A = 'uidA';
const B = 'uidB';
const C = 'uidC';
const asUser = (uid) => env.authenticatedContext(uid, { phone_number: `+100${uid}` });
const db = (uid) => asUser(uid).firestore();
const st = (uid) => asUser(uid).storage();
const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));

const directDoc = (extra = {}) => ({
  kind: 'direct', memberIds: [A, B], adminIds: [], updatedAt: serverTimestamp(), ...extra,
});

// ── المحادثات الفردية ──

test('فردية: عضوان وعرّف uidA_uidB بأي ترتيب', async () => {
  await assertSucceeds(setDoc(doc(db(A), 'conversations', `${A}_${B}`), directDoc()));
  await assertSucceeds(setDoc(doc(db(B), 'conversations', `${A}_${B}`), directDoc({ memberIds: [B, A] })));
});

test('فردية: ثلاثة أعضاء أو معرّف لا يطابق الزوج أو غير عضو ← مرفوض', async () => {
  await assertFails(setDoc(doc(db(A), 'conversations', `${A}_${B}`), directDoc({ memberIds: [A, B, C] })));
  await assertFails(setDoc(doc(db(A), 'conversations', 'whatever'), directDoc()));
  await assertFails(setDoc(doc(db(C), 'conversations', `${A}_${B}`), directDoc()));
  await assertFails(setDoc(doc(db(A), 'conversations', `${A}_${A}`), directDoc({ memberIds: [A, A] })));
});

test('فردية: تحديث آخر رسالة مسموح، وإضافة عضو ثالث مرفوضة', async () => {
  const id = `${A}_${B}`;
  await seed((f) => setDoc(doc(f, 'conversations', id), { kind: 'direct', memberIds: [A, B], adminIds: [] }));
  await assertSucceeds(updateDoc(doc(db(A), 'conversations', id), { lastMessage: { id: 'm1' }, updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(db(B), 'conversations', id), directDoc({ memberIds: [B, A], lastMessage: { id: 'm2' } }), { merge: true }));
  await assertFails(updateDoc(doc(db(A), 'conversations', id), { memberIds: [A, B, C] }));
  await assertFails(updateDoc(doc(db(A), 'conversations', id), { memberIds: [A, C] }));
});

// ── الرسائل ──

const seedDirect = (id = `${A}_${B}`) =>
  seed((f) => setDoc(doc(f, 'conversations', id), { kind: 'direct', memberIds: [A, B], adminIds: [] }));
const msg = (extra = {}) => ({ senderId: A, type: 'text', ciphertext: 'x', nonce: 'n', deliveredTo: {}, readBy: {}, ...extra });

test('رسالة: المرسل عضو، وإيصالات مزوّرة عند الإنشاء مرفوضة', async () => {
  const cid = `${A}_${B}`;
  await seedDirect();
  await assertSucceeds(setDoc(doc(db(A), 'conversations', cid, 'messages', 'm1'), msg()));
  await assertFails(setDoc(doc(db(A), 'conversations', cid, 'messages', 'm2'), msg({ senderId: B })));
  await assertFails(setDoc(doc(db(A), 'conversations', cid, 'messages', 'm3'), msg({ readBy: { [B]: 1 } })));
  await assertFails(setDoc(doc(db(C), 'conversations', cid, 'messages', 'm4'), msg({ senderId: C })));
});

test('إيصالات: كل عضو يكتب إيصاله هو فقط', async () => {
  const cid = `${A}_${B}`;
  await seedDirect();
  await seed((f) => setDoc(doc(f, 'conversations', cid, 'messages', 'm1'), msg()));
  const m = (uid) => doc(db(uid), 'conversations', cid, 'messages', 'm1');
  await assertSucceeds(updateDoc(m(B), { 'deliveredTo.uidB': serverTimestamp(), 'readBy.uidB': serverTimestamp() }));
  await assertFails(updateDoc(m(B), { 'readBy.uidA': serverTimestamp() }));
  await assertFails(updateDoc(m(B), { ciphertext: 'tampered' }));
  await assertFails(updateDoc(doc(db(C), 'conversations', cid, 'messages', 'm1'), { 'readBy.uidC': serverTimestamp() }));
  await assertFails(deleteDoc(m(B)));
});

// ── المكالمات ──

const call = (extra = {}) => ({
  callerId: A, calleeId: B, type: 'audio', state: 'ringing', offer: 'sdp', createdAt: new Date(), ...extra,
});

test('مكالمة: إنشاء المتصل بحالة ringing فقط وحقول معروفة فقط', async () => {
  await assertSucceeds(setDoc(doc(db(A), 'calls', 'c1'), call()));
  await assertFails(setDoc(doc(db(A), 'calls', 'c2'), call({ callerId: B })));
  await assertFails(setDoc(doc(db(A), 'calls', 'c3'), call({ state: 'accepted' })));
  await assertFails(setDoc(doc(db(A), 'calls', 'c4'), call({ calleeId: A })));
  await assertFails(setDoc(doc(db(A), 'calls', 'c5'), call({ type: 'hologram' })));
  await assertFails(setDoc(doc(db(A), 'calls', 'c6'), call({ extra: 1 })));
});

test('مكالمة: القراءة للطرفين فقط والاستعلام عن الواردة يعمل', async () => {
  await seed((f) => setDoc(doc(f, 'calls', 'c1'), call()));
  await assertSucceeds(getDoc(doc(db(A), 'calls', 'c1')));
  await assertSucceeds(getDoc(doc(db(B), 'calls', 'c1')));
  await assertFails(getDoc(doc(db(C), 'calls', 'c1')));
  const incoming = query(collection(db(B), 'calls'), where('calleeId', '==', B), where('state', '==', 'ringing'));
  await assertSucceeds(getDocs(incoming));
});

test('مكالمة: أدوار الجواب وإعادة التفاوض، ولا تغيير للطرفين ولا حذف', async () => {
  await seed((f) => setDoc(doc(f, 'calls', 'c1'), call()));
  const d = (uid) => doc(db(uid), 'calls', 'c1');
  await assertFails(updateDoc(d(A), { answer: 'sdp', state: 'accepted' })); // الجواب للمستقبِل
  await assertSucceeds(updateDoc(d(B), { answer: 'sdp', state: 'accepted' }));
  await assertSucceeds(updateDoc(d(A), { restartSeq: 1, restartOffer: 'sdp2' }));
  await assertFails(updateDoc(d(B), { restartSeq: 2, restartOffer: 'sdp3' })); // العرض للمتصل
  await assertSucceeds(updateDoc(d(B), { restartAnswerSeq: 1, restartAnswer: 'sdp4' }));
  await assertSucceeds(updateDoc(d(A), { state: 'ended' }));
  await assertFails(updateDoc(d(B), { callerId: B }));
  await assertFails(updateDoc(d(B), { state: 'banana' }));
  await assertFails(updateDoc(doc(db(C), 'calls', 'c1'), { state: 'ended' }));
  await assertFails(deleteDoc(d(A)));
});

test('مرشّحات ICE: للطرفين فقط وكل طرف يكتب جهته', async () => {
  await seed((f) => setDoc(doc(f, 'calls', 'c1'), call()));
  const side = (uid, s) => collection(db(uid), 'calls', 'c1', s);
  await assertSucceeds(addDoc(side(A, 'callerCandidates'), { candidate: 'x', sdpMid: '0', sdpMLineIndex: 0 }));
  await assertFails(addDoc(side(A, 'calleeCandidates'), { candidate: 'x' }));
  await assertSucceeds(addDoc(side(B, 'calleeCandidates'), { candidate: 'y' }));
  await assertFails(addDoc(side(C, 'callerCandidates'), { candidate: 'z' }));
  await assertSucceeds(getDocs(side(B, 'callerCandidates')));
  await assertFails(getDocs(side(C, 'callerCandidates')));
  await assertFails(addDoc(side(A, 'otherCandidates'), { candidate: 'x' }));
});

// ── Storage ──

const bytes = new Uint8Array([1, 2, 3]);

test('مرفق فردية: عضو الزوج يرفع حتى قبل وجود مستند المحادثة، والغريب لا', async () => {
  const p = `attachments/${A}_${B}/m1/a1`;
  await assertSucceeds(uploadBytes(ref(st(A), p), bytes));
  await assertSucceeds(getBytes(ref(st(B), p)));
  await assertFails(getBytes(ref(st(C), p)));
  await assertFails(uploadBytes(ref(st(C), `attachments/${A}_${B}/m2/a1`), bytes));
});

test('مرفق مجموعة: العضوية من مستند المحادثة', async () => {
  await seed((f) => setDoc(doc(f, 'conversations', 'g1'), { kind: 'group', memberIds: [A, B], adminIds: [A], title: 'g' }));
  const p = 'attachments/g1/m1/a1';
  await assertSucceeds(uploadBytes(ref(st(A), p), bytes));
  await assertSucceeds(getBytes(ref(st(B), p)));
  await assertFails(getBytes(ref(st(C), p)));
  await assertFails(uploadBytes(ref(st(C), 'attachments/g1/m2/a1'), bytes));
});

test('صورة شخصية: صاحبها فقط وبنوع صورة', async () => {
  const meta = { contentType: 'image/jpeg' };
  await assertSucceeds(uploadBytes(ref(st(A), `avatars/${A}.jpg`), bytes, meta));
  await assertFails(uploadBytes(ref(st(A), `avatars/${B}.jpg`), bytes, meta));
  await assertFails(uploadBytes(ref(st(A), `avatars/${A}.jpg`), bytes, { contentType: 'text/html' }));
});
