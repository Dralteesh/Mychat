'use strict';

const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const push = require('./lib/push');

initializeApp();

/**
 * عند إنشاء رسالة: إشعار عام لأجهزة بقية الأعضاء (المحتوى مشفّر فلا يُرسل منه شيء).
 * الرموز الميّتة تُحذف مستندات أجهزتها.
 */
exports.onMessageCreated = onDocumentCreated(
  { document: 'conversations/{conversationId}/messages/{messageId}', region: 'us-central1' },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const { conversationId } = event.params;
    const message = snap.data() || {};
    const db = getFirestore();

    const conv = await db.doc(`conversations/${conversationId}`).get();
    const members = push.recipientsOf(conv.data(), message.senderId);
    if (members.length === 0) return;

    // من كتم المحادثة (users/{uid}/muted/{conversationId}) لا يصله إشعار.
    const mutedSnaps = await Promise.all(members.map((uid) => db.doc(`users/${uid}/muted/${conversationId}`).get()));
    const mutedUids = members.filter((_, i) => mutedSnaps[i].exists);
    const recipients = push.filterUnmuted(members, mutedUids);
    if (recipients.length === 0) return;

    const deviceSnaps = await Promise.all(recipients.map((uid) => db.collection(`users/${uid}/devices`).get()));
    const targets = [];
    for (const devices of deviceSnaps) {
      devices.forEach((d) => {
        const token = d.get('fcmToken');
        if (typeof token === 'string' && token) targets.push({ token, ref: d.ref });
      });
    }
    const unique = push.dedupeTargets(targets);
    if (unique.length === 0) return;

    let sent = 0;
    let dead = 0;
    for (const batch of push.chunk(unique)) {
      const res = await getMessaging().sendEach(batch.map((t) => push.buildMessage(t.token, conversationId)));
      sent += res.successCount;
      const deadTargets = push.findDeadTargets(batch, res.responses);
      dead += deadTargets.length;
      await Promise.all(deadTargets.map((t) => t.ref.delete().catch(() => {})));
    }
    logger.info('push sent', { conversationId, recipients: recipients.length, muted: mutedUids.length, devices: unique.length, sent, dead });
  },
);

/**
 * عند إنشاء مكالمة ringing: إشعار عالي الأولوية لأجهزة المستدعى فقط.
 * كتم المحادثة لا يسري على المكالمات. الرموز الميّتة تُحذف كما في الرسائل.
 */
exports.onCallCreated = onDocumentCreated(
  { document: 'calls/{callId}', region: 'us-central1' },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const { callId } = event.params;
    const calleeId = push.incomingCalleeOf(snap.data());
    if (!calleeId) return;

    const devices = await getFirestore().collection(`users/${calleeId}/devices`).get();
    const targets = [];
    devices.forEach((d) => {
      const token = d.get('fcmToken');
      if (typeof token === 'string' && token) targets.push({ token, ref: d.ref });
    });
    const unique = push.dedupeTargets(targets);
    if (unique.length === 0) return;

    let sent = 0;
    let dead = 0;
    for (const batch of push.chunk(unique)) {
      const res = await getMessaging().sendEach(batch.map((t) => push.buildCallMessage(t.token, callId)));
      sent += res.successCount;
      const deadTargets = push.findDeadTargets(batch, res.responses);
      dead += deadTargets.length;
      await Promise.all(deadTargets.map((t) => t.ref.delete().catch(() => {})));
    }
    logger.info('call push sent', { callId, devices: unique.length, sent, dead });
  },
);
