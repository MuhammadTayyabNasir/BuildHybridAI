import 'dart:async';

import 'package:flutter/foundation.dart';

/// Newest cloud model. Same names as the Kotlin bridge (MainActivity.kt).
const pmaCloudModelName = 'gemini-3.8-flash';

/// Used when the newest model is overloaded. Google returns HTTP 500
/// "This model is currently experiencing high demand" (surfaced as
/// `ServerException`) or simply stalls, so one slow model must not make every
/// assistant call fail.
const pmaCloudFallbackModelName = 'gemini-3.5-flash-lite';

/// Tries [pmaCloudModelName] with a short time limit, then
/// [pmaCloudFallbackModelName]. After a failure the newest model is skipped for
/// [cooldown] so the operator does not wait for the same timeout on every
/// command.
class CloudModelFallback {
  CloudModelFallback({
    DateTime Function()? now,
    this.cooldown = const Duration(minutes: 5),
  }) : _now = now ?? DateTime.now;

  /// One instance per app run, shared by every cloud caller.
  static final shared = CloudModelFallback();

  final DateTime Function() _now;
  final Duration cooldown;
  DateTime? _primaryBadUntil;

  /// True while the newest model is being skipped.
  bool get usingFallback {
    final until = _primaryBadUntil;
    return until != null && _now().isBefore(until);
  }

  Future<T> run<T>(
    Future<T> Function(String model) call, {
    Duration primaryTimeout = const Duration(seconds: 8),
    Duration fallbackTimeout = const Duration(seconds: 30),
  }) async {
    if (!usingFallback) {
      try {
        return await call(pmaCloudModelName).timeout(primaryTimeout);
      } catch (e) {
        _primaryBadUntil = _now().add(cooldown);
        debugPrint(
          'PMA-AI $pmaCloudModelName failed ($e); using $pmaCloudFallbackModelName',
        );
      }
    }
    return call(pmaCloudFallbackModelName).timeout(fallbackTimeout);
  }
}
