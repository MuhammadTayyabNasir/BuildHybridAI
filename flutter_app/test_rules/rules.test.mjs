// Firestore rules tests (run with `npm test` in this folder; needs Java).
// Each case is a write a tampered web client could attempt.
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertFails, assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, deleteDoc, updateDoc } from 'firebase/firestore';

let env;
const now = Date.now();
const entry = (over = {}) => ({
  section: 'chips', shift: 'morning', grossWeight: 50, price: 20,
  productName: 'Chips Masala', weightStatus: 'pass', operatorId: 'op1',
  machineId: 'm1', productId: 'p1', updatedAt: now, ...over,
});
const report = (row, over = {}) => ({
  sectionId: 'chips', shift: 'morning', preparedBy: 'op1', updatedAt: now,
  rows: [row], ...over,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-pma',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8089 },
  });
});
after(async () => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, 'users/admin1'), { role: 'admin', username: 'admin' });
    await setDoc(doc(db, 'users/op1'), { role: 'operator', username: 'op1' });
    await setDoc(doc(db, 'users/viewer1'), { role: 'viewer', username: 'viewer1' });
    await setDoc(doc(db, 'users/op2'), { role: 'operator', username: 'op2' });
    await setDoc(doc(db, 'packing_entries/old'), entry({ operatorId: 'someoneElse', updatedAt: now - 3600e3 }));
    await setDoc(doc(db, 'temp_humidity/fresh'), report({ temperature: 30, humidity: 45 }, { ownerUid: 'op1' }));
    await setDoc(doc(db, 'temp_humidity/othersFresh'), report({ temperature: 30 }, { ownerUid: 'op2' }));
    await setDoc(doc(db, 'packing_entries/theirs'), entry({ operatorId: 'op2' }));
    await setDoc(doc(db, 'temp_humidity/stale'), report({ temperature: 30 }, { updatedAt: now - 3600e3 }));
  });
});
const as = (uid) => env.authenticatedContext(uid).firestore();

test('valid reading and entry are accepted', async () => {
  await assertSucceeds(setDoc(doc(as('op1'), 'temp_humidity/r1'), report({ temperature: 30, humidity: 45 })));
  await assertSucceeds(setDoc(doc(as('op1'), 'packing_entries/e1'), entry()));
});

test('humidity boundaries: 0 and 100 accepted, -0.01 and 100.01 rejected', async () => {
  const db = as('op1');
  await assertSucceeds(setDoc(doc(db, 'temp_humidity/h0'), report({ humidity: 0 })));
  await assertSucceeds(setDoc(doc(db, 'temp_humidity/h100'), report({ humidity: 100 })));
  await assertFails(setDoc(doc(db, 'temp_humidity/hneg'), report({ humidity: -0.01 })));
  await assertFails(setDoc(doc(db, 'temp_humidity/hbig'), report({ humidity: 100.01 })));
});

test('temperature boundaries: -50 and 200 accepted, outside rejected', async () => {
  const db = as('op1');
  await assertSucceeds(setDoc(doc(db, 'temp_humidity/t1'), report({ temperature: -50 })));
  await assertSucceeds(setDoc(doc(db, 'temp_humidity/t2'), report({ temperature: 200 })));
  await assertFails(setDoc(doc(db, 'temp_humidity/t3'), report({ temperature: 200.5 })));
  await assertFails(setDoc(doc(db, 'temp_humidity/t4'), report({ temperature: -51 })));
});

test('NaN and Infinity are rejected', async () => {
  const db = as('op1');
  await assertFails(setDoc(doc(db, 'temp_humidity/n1'), report({ humidity: NaN })));
  await assertFails(setDoc(doc(db, 'temp_humidity/n2'), report({ temperature: Infinity })));
  await assertFails(setDoc(doc(db, 'temp_humidity/n3'), report({ temperature: -Infinity })));
  await assertFails(setDoc(doc(db, 'packing_entries/n4'), entry({ grossWeight: NaN })));
  await assertFails(setDoc(doc(db, 'packing_entries/n5'), entry({ grossWeight: Infinity })));
});

test('wrong types and unknown values are rejected', async () => {
  const db = as('op1');
  await assertFails(setDoc(doc(db, 'temp_humidity/w1'), report({ humidity: '45' })));
  await assertFails(setDoc(doc(db, 'temp_humidity/w2'), report({ humidity: 45 }, { sectionId: 'hacked' })));
  await assertFails(setDoc(doc(db, 'temp_humidity/w3'), report({ humidity: 45 }, { shift: 'midnight' })));
  await assertFails(setDoc(doc(db, 'packing_entries/w4'), entry({ grossWeight: -1 })));
  await assertFails(setDoc(doc(db, 'packing_entries/w5'), entry({ grossWeight: 100001 })));
  await assertFails(setDoc(doc(db, 'packing_entries/w6'), entry({ productName: 'x'.repeat(121) })));
});

test('every row is checked: a bad first, middle or last row is rejected', async () => {
  const db = as('op1');
  const bad = { humidity: 1000 };
  const ok = { humidity: 40 };
  await assertFails(setDoc(doc(db, 'temp_humidity/m1'), report(ok, { rows: [bad, ok, ok] })));
  await assertFails(setDoc(doc(db, 'temp_humidity/m2'), report(ok, { rows: [ok, bad, ok] })));
  await assertFails(setDoc(doc(db, 'temp_humidity/m3'), report(ok, { rows: [ok, ok, bad] })));
  await assertSucceeds(setDoc(doc(db, 'temp_humidity/m4'), report(ok, { rows: Array(16).fill(ok) })));
  await assertFails(setDoc(doc(db, 'temp_humidity/m5'), report(ok, { rows: Array(17).fill(ok) })));
});

test('ownership is set by the creator and cannot be changed', async () => {
  const db = as('op1');
  await assertFails(setDoc(doc(db, 'packing_entries/x1'), entry({ operatorId: 'op2' })));
  await assertFails(updateDoc(doc(db, 'packing_entries/theirs'), { operatorId: 'op1' }));
  await assertFails(setDoc(doc(db, 'temp_humidity/x2'), report({ humidity: 40 }, { ownerUid: 'op2' })));
  await assertFails(updateDoc(doc(db, 'temp_humidity/othersFresh'), { ownerUid: 'op1' }));
  await assertSucceeds(updateDoc(doc(as('admin1'), 'packing_entries/theirs'), { operatorId: 'op1' }));
});

test('viewers cannot write; demo data cannot be uploaded', async () => {
  await assertFails(setDoc(doc(as('viewer1'), 'temp_humidity/v1'), report({ humidity: 45 })));
  await assertFails(setDoc(doc(as('op1'), 'temp_humidity/demo-1'), report({ humidity: 45 })));
});

test('nobody can grant themselves admin; self sign-up as operator works', async () => {
  await assertFails(setDoc(doc(as('newbie'), 'users/newbie'), { role: 'admin', username: 'newbie' }));
  await assertSucceeds(setDoc(doc(as('newbie2'), 'users/newbie2'), { role: 'operator', username: 'newbie2' }));
  await assertFails(updateDoc(doc(as('op1'), 'users/op1'), { role: 'admin' }));
});

test('undo: operators delete their own fresh reports and their own entries only', async () => {
  const db = as('op1');
  await assertFails(deleteDoc(doc(db, 'temp_humidity/othersFresh')));
  await assertSucceeds(deleteDoc(doc(db, 'temp_humidity/fresh')));
  await assertFails(deleteDoc(doc(db, 'temp_humidity/stale')));
  await assertFails(deleteDoc(doc(db, 'packing_entries/old')));
  await setDoc(doc(db, 'packing_entries/mine'), entry());
  await assertSucceeds(deleteDoc(doc(db, 'packing_entries/mine')));
  await assertSucceeds(deleteDoc(doc(as('admin1'), 'packing_entries/old')));
});

test('push tokens: only for your own user, never readable', async () => {
  const db = as('op1');
  await assertSucceeds(setDoc(doc(db, 'push_tokens/tokA'), { uid: 'op1', updatedAt: now }));
  await assertFails(setDoc(doc(db, 'push_tokens/tokB'), { uid: 'admin1', updatedAt: now }));
  await assertFails(setDoc(doc(db, 'push_tokens/tokC'), { uid: 'op1', role: 'admin' }));
  await assertFails(getDoc(doc(db, 'push_tokens/tokA')));
  await assertSucceeds(deleteDoc(doc(db, 'push_tokens/tokA')));
});

test('operators edit only their own packing entries; managers edit any', async () => {
  await assertFails(setDoc(doc(as('op1'), 'packing_entries/theirs'), entry({ operatorId: 'op2', grossWeight: 51 })));
  await assertSucceeds(setDoc(doc(as('op2'), 'packing_entries/theirs'), entry({ operatorId: 'op2', grossWeight: 51 })));
  await assertSucceeds(setDoc(doc(as('admin1'), 'packing_entries/theirs'), entry({ operatorId: 'op2', grossWeight: 52 })));
});
