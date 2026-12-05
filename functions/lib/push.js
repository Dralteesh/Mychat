'use strict';

// منطق خالص (بلا Firebase) لمرسِل الإشعارات، قابل للاختبار بـ node --test.
// الرسائل مشفّرة من طرف إلى طرف، فالإشعار عام: لا نص ولا اسم مرسل. فيه معرّف المحادثة فقط.

const MAX_BATCH = 500; // حد sendEach

/** أعضاء المحادثة ما عدا المرسل، بلا تكرار. يعيد [] لبيانات غير صالحة. */
function recipientsOf(conversation, senderId) {
  if (!conversation || !Array.isArray(conversation.memberIds)) return [];
  const out = [];
  for (const uid of conversation.memberIds) {
    if (typeof uid === 'string' && uid && uid !== senderId && !out.includes(uid)) out.push(uid);
  }
  return out;
}

/** يستثني من كتموا هذه المحادثة. mutedUids: Set أو مصفوفة (أو غير معرّف). */
function filterUnmuted(recipients, mutedUids) {
  const muted = new Set(mutedUids || []);
  return recipients.filter((uid) => !muted.has(uid));
}

/** رسالة FCM لرمز واحد. */
function buildMessage(token, conversationId) {
  return {
    token,
    notification: {
      title: 'MyChat',
      body: 'رسالة جديدة · New message',
    },
    data: { type: 'message', conversationId },
    android: {
      priority: 'high',
      // الوسم يدمج إشعارات المحادثة الواحدة بدل تراكمها.
      notification: { tag: conversationId },
    },
    apns: {
      headers: { 'apns-priority': '10' },
      payload: { aps: { sound: 'default', 'thread-id': conversationId } },
    },
  };
}

// مهلة رنين المكالمة (تطابق CallConstants.ringTimeout في التطبيق).
const CALL_RING_SECONDS = 45;

/** هل المستند مكالمة جديدة تستحق إشعارًا؟ ترجع معرّف المستدعى أو null. */
function incomingCalleeOf(call) {
  if (!call || call.state !== 'ringing') return null;
  const { callerId, calleeId } = call;
  if (typeof calleeId !== 'string' || !calleeId) return null;
  if (typeof callerId !== 'string' || !callerId || callerId === calleeId) return null;
  return calleeId;
}

/**
 * رسالة FCM لمكالمة واردة. عامة بلا اسم المتصل (الخصوصية)، وتنتهي صلاحيتها بانتهاء الرنين
 * كي لا يصل إشعار "مكالمة واردة" بعد فواتها. nowSeconds للاختبار.
 */
function buildCallMessage(token, callId, nowSeconds = Math.floor(Date.now() / 1000)) {
  return {
    token,
    notification: {
      title: 'MyChat',
      body: 'مكالمة واردة · Incoming call',
    },
    data: { type: 'call', callId },
    android: {
      priority: 'high',
      ttl: CALL_RING_SECONDS * 1000,
      notification: { tag: callId },
    },
    apns: {
      headers: {
        'apns-priority': '10',
        'apns-expiration': String(nowSeconds + CALL_RING_SECONDS),
      },
      payload: { aps: { sound: 'default', 'thread-id': callId } },
    },
  };
}

const DEAD_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

/** رمز لن يعمل أبدًا (يُحذف مستند جهازه). أخطاء الشبكة والحصص لا تُحذف. */
function isDeadTokenError(code) {
  return DEAD_TOKEN_CODES.has(code);
}

function chunk(items, size = MAX_BATCH) {
  const out = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

/** يدمج الأهداف المكررة (نفس الرمز) محتفظًا بأول واحد. target = {token, ref}. */
function dedupeTargets(targets) {
  const seen = new Set();
  return targets.filter((t) => {
    if (!t || typeof t.token !== 'string' || !t.token || seen.has(t.token)) return false;
    seen.add(t.token);
    return true;
  });
}

/** أهداف فشل إرسالها بسبب رمز ميّت. responses بنفس ترتيب targets. */
function findDeadTargets(targets, responses) {
  const dead = [];
  responses.forEach((r, i) => {
    if (!r.success && r.error && isDeadTokenError(r.error.code)) dead.push(targets[i]);
  });
  return dead;
}

module.exports = { MAX_BATCH, CALL_RING_SECONDS, incomingCalleeOf, buildCallMessage, recipientsOf, filterUnmuted, buildMessage, isDeadTokenError, chunk, dedupeTargets, findDeadTargets };
