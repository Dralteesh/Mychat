'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const push = require('../lib/push');

test('recipientsOf: يستثني المرسل ويزيل التكرار', () => {
  assert.deepEqual(push.recipientsOf({ memberIds: ['a', 'b', 'c', 'b'] }, 'a'), ['b', 'c']);
});

test('recipientsOf: بيانات غير صالحة تعطي قائمة فارغة', () => {
  assert.deepEqual(push.recipientsOf(undefined, 'a'), []);
  assert.deepEqual(push.recipientsOf({}, 'a'), []);
  assert.deepEqual(push.recipientsOf({ memberIds: 'a_b' }, 'a'), []);
  assert.deepEqual(push.recipientsOf({ memberIds: [1, null, '', 'x'] }, 'a'), ['x']);
});

test('recipientsOf: مرسل وحيد لا مستلمين', () => {
  assert.deepEqual(push.recipientsOf({ memberIds: ['a'] }, 'a'), []);
});

test('buildMessage: عامة بلا أي محتوى، والبيانات نوع ومعرّف المحادثة فقط', () => {
  const m = push.buildMessage('tok', 'a_b');
  assert.equal(m.token, 'tok');
  assert.deepEqual(m.data, { type: 'message', conversationId: 'a_b' });
  assert.equal(m.notification.title, 'MyChat');
  assert.equal(m.android.priority, 'high');
  assert.equal(m.android.notification.tag, 'a_b');
  assert.equal(m.apns.payload.aps['thread-id'], 'a_b');
  // لا شيء آخر يتسرب (نص، مرسل...).
  assert.deepEqual(Object.keys(m.data).sort(), ['conversationId', 'type']);
});

test('isDeadTokenError: الرموز الميّتة فقط', () => {
  assert.equal(push.isDeadTokenError('messaging/registration-token-not-registered'), true);
  assert.equal(push.isDeadTokenError('messaging/invalid-registration-token'), true);
  assert.equal(push.isDeadTokenError('messaging/internal-error'), false);
  assert.equal(push.isDeadTokenError('messaging/quota-exceeded'), false);
  assert.equal(push.isDeadTokenError(undefined), false);
});

test('chunk: يقسم بالحد الأقصى', () => {
  const items = Array.from({ length: 1201 }, (_, i) => i);
  const parts = push.chunk(items);
  assert.deepEqual(parts.map((p) => p.length), [500, 500, 201]);
  assert.deepEqual(push.chunk([], 500), []);
  assert.deepEqual(push.chunk([1, 2, 3], 2), [[1, 2], [3]]);
});

test('dedupeTargets: يحتفظ بأول رمز مكرر ويتجاهل الفارغ', () => {
  const r1 = { id: 1 };
  const r2 = { id: 2 };
  const out = push.dedupeTargets([
    { token: 't1', ref: r1 },
    { token: 't1', ref: r2 },
    { token: '', ref: r2 },
    { token: 't2', ref: r2 },
    null,
  ]);
  assert.deepEqual(out.map((t) => t.token), ['t1', 't2']);
  assert.equal(out[0].ref, r1);
});

test('findDeadTargets: يطابق الاستجابات بالأهداف بالترتيب', () => {
  const targets = [{ token: 'a' }, { token: 'b' }, { token: 'c' }, { token: 'd' }];
  const responses = [
    { success: true },
    { success: false, error: { code: 'messaging/registration-token-not-registered' } },
    { success: false, error: { code: 'messaging/internal-error' } },
    { success: false, error: { code: 'messaging/invalid-registration-token' } },
  ];
  assert.deepEqual(push.findDeadTargets(targets, responses).map((t) => t.token), ['b', 'd']);
});

test('filterUnmuted: يستثني من كتموا فقط ويحفظ الترتيب', () => {
  assert.deepEqual(push.filterUnmuted(['a', 'b', 'c'], ['b']), ['a', 'c']);
  assert.deepEqual(push.filterUnmuted(['a', 'b'], new Set(['a', 'b'])), []);
});

test('filterUnmuted: بلا كتم أو قيمة غير معرّفة يعيد الجميع', () => {
  assert.deepEqual(push.filterUnmuted(['a', 'b'], []), ['a', 'b']);
  assert.deepEqual(push.filterUnmuted(['a', 'b'], undefined), ['a', 'b']);
  assert.deepEqual(push.filterUnmuted([], ['a']), []);
});

test('filterUnmuted: كتم مستخدم غير مستلم لا يؤثر', () => {
  assert.deepEqual(push.filterUnmuted(['a'], ['zzz']), ['a']);
});

test('incomingCalleeOf: ringing فقط وببيانات صالحة', () => {
  assert.equal(push.incomingCalleeOf({ state: 'ringing', callerId: 'a', calleeId: 'b' }), 'b');
  assert.equal(push.incomingCalleeOf({ state: 'ended', callerId: 'a', calleeId: 'b' }), null);
  assert.equal(push.incomingCalleeOf({ state: 'ringing', callerId: 'a', calleeId: 'a' }), null);
  assert.equal(push.incomingCalleeOf({ state: 'ringing', callerId: 'a' }), null);
  assert.equal(push.incomingCalleeOf({ state: 'ringing', calleeId: 'b' }), null);
  assert.equal(push.incomingCalleeOf(undefined), null);
});

test('buildCallMessage: عامة، عالية الأولوية، وتنتهي بانتهاء الرنين', () => {
  const m = push.buildCallMessage('tok', 'c1', 1000);
  assert.equal(m.token, 'tok');
  assert.deepEqual(m.data, { type: 'call', callId: 'c1' });
  assert.equal(m.android.priority, 'high');
  assert.equal(m.android.ttl, 45000);
  assert.equal(m.apns.headers['apns-expiration'], '1045');
  assert.equal(m.apns.headers['apns-priority'], '10');
  // لا اسم متصل ولا غيره يتسرب.
  assert.deepEqual(Object.keys(m.data).sort(), ['callId', 'type']);
});
