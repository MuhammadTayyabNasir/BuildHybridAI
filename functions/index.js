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

const { createHash } = require('node:crypto');
const BATCH = 500; // FCM multicast limit
const tokenKey = (t) => createHash('sha256').update(t).digest('hex').slice(0, 32);
const GONE = ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'];

// Retries transient failures. Delivered recipients are recorded on the alert
// (as token hashes, never the tokens), so a retry only sends to phones that
// have not received it yet. This is best-effort duplicate suppression: if a
// send succeeds but the write after it fails, a retry can repeat that batch.
exports.pushAlert = onDocumentCreated({ document: 'alerts/{id}', retry: true }, async (event) => {
  const a = event.data && event.data.data();
  if (!a || a.notifyManager === false) return;
  // Give up on events older than a day instead of retrying forever.
  if (Date.now() - Date.parse(event.time) > 86400000) {
    logger.warn('Dropping stale alert push', event.params.id);
    return;
  }
  const ref = event.data.ref;
  const fresh = await ref.get();
  if (fresh.get('pushedAt')) return;
  const delivered = new Set(fresh.get('deliveredTo') || []);
  const pending = (await managerTokens()).filter((t) => !delivered.has(tokenKey(t)));
  const title = a.severity === 'critical' ? 'PMA alert'
    : a.severity === 'warning' ? 'PMA warning' : 'PMA reminder';
  let failed = 0;
  for (let i = 0; i < pending.length; i += BATCH) {
    const tokens = pending.slice(i, i + BATCH);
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
    const ok = [];
    const stale = [];
    res.responses.forEach((r, j) => {
      if (r.success) ok.push(tokenKey(tokens[j]));
      else if (GONE.includes(r.error && r.error.code)) stale.push(tokens[j]);
      else failed++;
    });
    if (ok.length) await ref.update({ deliveredTo: FieldValue.arrayUnion(...ok) });
    await Promise.all(stale.map((t) => db.collection('push_tokens').doc(t).delete()));
  }
  // Throwing makes Functions retry; only the phones still pending are tried.
  if (failed > 0) throw new Error(`Push to ${failed} phone(s) failed for alert ${event.params.id}; will retry`);
  await ref.update({ pushedAt: FieldValue.serverTimestamp() });
  logger.info('Pushed alert', event.params.id, pending.length);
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
