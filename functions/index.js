'use strict';

// PMA Cloud Functions (needs the Blaze plan).
//
// pushAlert      alerts/{id} created  -> FCM push to admins' and managers'
//                                       registered phones (role checked here).
// shiftEndCheck  every 30 min         -> missed scheduled readings become
//                                       alerts, so the manager is told even
//                                       if no phone opens the app.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { setGlobalOptions } = require('firebase-functions/v2');
const logger = require('firebase-functions/logger');
const { SECTIONS, DEFAULT_RULES, dueChecks, missingFor, alertDocId, describe } = require('./shift_check');

// Keep the region next to the Firestore database (set FUNCTION_REGION in
// functions/.env if the database is not in a US location).
setGlobalOptions({ region: process.env.FUNCTION_REGION || 'us-central1', maxInstances: 5 });

initializeApp();
const db = getFirestore();

const TZ_OFFSET_MINUTES = Number(process.env.FACTORY_UTC_OFFSET_MINUTES || 300); // Asia/Karachi
const WINDOW_MINUTES = 30;

const MANAGER_ROLES = ['admin', 'manager'];

// Registered phones of users whose stored role is admin or manager. Roles are
// read on the server, so a client cannot opt itself into manager alerts.
async function managerTokens() {
  const snap = await db.collection('push_tokens').get();
  const roles = new Map();
  const tokens = [];
  for (const d of snap.docs) {
    const uid = d.get('uid');
    if (!uid) continue;
    if (!roles.has(uid)) {
      const u = await db.collection('users').doc(uid).get();
      roles.set(uid, u.exists ? u.get('role') : null);
    }
    if (MANAGER_ROLES.includes(roles.get(uid))) tokens.push(d.id);
  }
  return tokens;
}

// Retries transient failures. `pushedAt` makes a retry after a successful
// send a no-op, so managers are not notified twice.
exports.pushAlert = onDocumentCreated({ document: 'alerts/{id}', retry: true }, async (event) => {
  const a = event.data && event.data.data();
  if (!a || a.notifyManager === false) return;
  // Give up on events older than a day instead of retrying forever.
  if (Date.now() - Date.parse(event.time) > 86400000) {
    logger.warn('Dropping stale alert push', event.params.id);
    return;
  }
  const fresh = await event.data.ref.get();
  if (fresh.get('pushedAt')) return;
  const tokens = await managerTokens();
  if (tokens.length === 0) {
    await event.data.ref.update({ pushedAt: FieldValue.serverTimestamp(), pushedTo: 0 });
    return;
  }
  const title = a.severity === 'critical' ? 'PMA alert'
    : a.severity === 'warning' ? 'PMA warning' : 'PMA reminder';
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title, body: String(a.en || '').slice(0, 240) },
    data: {
      alertId: event.params.id,
      ruleId: String(a.ruleId || ''),
      severity: String(a.severity || 'info'),
      ur: String(a.ur || '').slice(0, 240),
    },
    android: { priority: 'high' },
  });
  // Remove tokens FCM says are gone; retry (throw) only when nothing was delivered.
  const stale = [];
  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;
    if (code === 'messaging/registration-token-not-registered' ||
        code === 'messaging/invalid-registration-token') stale.push(tokens[i]);
  });
  await Promise.all(stale.map((t) => db.collection('push_tokens').doc(t).delete()));
  if (res.successCount === 0 && res.failureCount > stale.length) {
    throw new Error(`Push failed for alert ${event.params.id}; will retry`);
  }
  await event.data.ref.update({ pushedAt: FieldValue.serverTimestamp(), pushedTo: res.successCount });
  logger.info('Pushed alert', event.params.id, res.successCount);
});

exports.shiftEndCheck = onSchedule(
  { schedule: 'every 30 minutes', timeZone: 'Asia/Karachi' },
  async () => {
    const settings = await db.collection('global_settings').doc('automations').get();
    const rules = settings.exists && Array.isArray(settings.get('rules'))
      ? settings.get('rules')
      : DEFAULT_RULES;
    const checks = dueChecks(rules, Date.now(), TZ_OFFSET_MINUTES, WINDOW_MINUTES);
    for (const { rule, dayStartUtc, dayKey } of checks) {
      const snap = await db.collection('temp_humidity')
        .where('date', '>=', dayStartUtc)
        .where('date', '<', dayStartUtc + 86400000)
        .get();
      const reports = snap.docs.map((d) => d.data());
      const sections = rule.sectionId ? [rule.sectionId] : SECTIONS;
      const miss = missingFor(reports, rule.shift, sections);
      if (miss.length === 0) continue;
      const key = `${rule.id}|${dayKey}`;
      try {
        // create() fails when a phone already raised the same alert.
        await db.collection('alerts').doc(alertDocId(key)).create({
          ruleId: rule.id,
          key,
          en: describe(rule, miss),
          ur: '',
          severity: 'warning',
          notifyManager: rule.notifyManager !== false,
          at: Date.now(),
          from: 'cloud-function',
          createdAt: FieldValue.serverTimestamp(),
        });
      } catch (e) {
        if (e.code !== 6) throw e; // 6 = ALREADY_EXISTS
      }
    }
  },
);
