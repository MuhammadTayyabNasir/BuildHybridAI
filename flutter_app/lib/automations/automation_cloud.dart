import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'automation_engine.dart';
import 'automation_rule.dart';

/// Firestore + FCM side of automations.
///
/// * The phone writes fired manager alerts to `alerts/{key}` (the dedupe key
///   is the document id, so a retried send never pushes twice).
/// * Cloud Function `pushAlert` (see /functions) sends each new alert to the
///   registered phones of users whose stored role is admin or manager.
/// * Admin rules are mirrored to `global_settings/automations`, so the
///   scheduled Cloud Function `shiftEndCheck` can check missed readings even
///   when nobody opens the app.
class AutomationCloud {
  AutomationCloud({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const legacyManagersTopic = 'managers';

  static String docId(String key) =>
      key.replaceAll(RegExp(r'[^A-Za-z0-9_\-|.]'), '_').replaceAll('|', '__');

  Future<void> sendAlert(AutomationEvent e, {required String from}) =>
      _db.collection('alerts').doc(docId(e.key)).set({
        ...e.toMap(),
        'from': from,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<void> publishRules(List<AutomationRule> rules, {required String by}) =>
      _db.collection('global_settings').doc('automations').set({
        'rules': [for (final r in rules) r.toMap()],
        'updatedBy': by,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// Managers / admins receive pushes. The phone registers its FCM token in
  /// `push_tokens/{token}` under the signed-in user's id; the `pushAlert`
  /// Cloud Function checks that user's role on the server before sending, so
  /// a client cannot opt itself into manager alerts. Other roles remove the
  /// token, so a shared phone stops getting alerts after a manager signs out.
  static Future<void> configurePush({
    required bool manager,
    required String uid,
  }) async {
    if (kIsWeb) return; // Web push needs a service worker; not set up yet.
    // Each call (and stopPush) starts a new generation; a call that is still
    // awaiting when a newer one or stopPush runs never installs a listener.
    final gen = ++_generation;
    await _refresh?.cancel();
    _refresh = null;
    try {
      final fcm = FirebaseMessaging.instance;
      final db = FirebaseFirestore.instance;
      // Older builds subscribed to a topic; leave it.
      await fcm.unsubscribeFromTopic(legacyManagersTopic);
      if (manager) await fcm.requestPermission();
      if (gen != _generation || uid.isEmpty) return;
      // Listen before fetching the current token so a rotation in between
      // is not missed (the refresh stream does not replay).
      if (manager) {
        // ignore: deprecated_member_use
        _refresh = fcm.onTokenRefresh.listen((t) {
          if (gen != _generation) return;
          _register(db, t, manager: true, uid: uid).catchError(
            (Object e) => debugPrint('FCM token refresh not saved: $e'),
          );
        });
      }
      // getToken() still works; the register() stream API is newer than our FCM plugin baseline.
      // ignore: deprecated_member_use
      final token = await fcm.getToken();
      if (token == null || gen != _generation) return;
      await _register(db, token, manager: manager, uid: uid);
    } catch (e) {
      debugPrint('FCM not available: $e');
    }
  }

  static int _generation = 0;
  static StreamSubscription<String>? _refresh;

  /// Stops listening for token changes (the host is gone or the user signed out).
  static Future<void> stopPush() async {
    _generation++;
    final sub = _refresh;
    _refresh = null;
    await sub?.cancel();
  }

  static Future<void> _register(
    FirebaseFirestore db,
    String token, {
    required bool manager,
    required String uid,
  }) async {
    final doc = db.collection('push_tokens').doc(token);
    if (manager) {
      await doc.set({'uid': uid, 'updatedAt': FieldValue.serverTimestamp()});
    } else {
      await doc.delete();
    }
  }
}
