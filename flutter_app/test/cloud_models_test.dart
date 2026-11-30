import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pma/assistant/cloud_models.dart';

void main() {
  late DateTime now;
  late CloudModelFallback fallback;

  setUp(() {
    now = DateTime(2026, 11, 29, 9);
    fallback = CloudModelFallback(now: () => now);
  });

  test('uses the newest model when it answers', () async {
    final asked = <String>[];
    final r = await fallback.run((m) async {
      asked.add(m);
      return 'ok';
    });
    expect(r, 'ok');
    expect(asked, [pmaCloudModelName]);
    expect(fallback.usingFallback, isFalse);
  });

  test(
    'server error switches to the fallback model and remembers it',
    () async {
      final asked = <String>[];
      Future<String> call(String m) async {
        asked.add(m);
        if (m == pmaCloudModelName) {
          throw Exception('ServerException: high demand');
        }
        return 'from $m';
      }

      expect(await fallback.run(call), 'from $pmaCloudFallbackModelName');
      expect(fallback.usingFallback, isTrue);

      // Second call skips the overloaded model entirely.
      asked.clear();
      await fallback.run(call);
      expect(asked, [pmaCloudFallbackModelName]);

      // After the cooldown the newest model is tried again.
      now = now.add(const Duration(minutes: 6));
      asked.clear();
      await fallback.run(call);
      expect(asked, [pmaCloudModelName, pmaCloudFallbackModelName]);
    },
  );

  test('a stalled newest model times out and falls back', () async {
    final r = await fallback.run(
      (m) => m == pmaCloudModelName
          ? Completer<String>().future
          : Future.value('fast'),
      primaryTimeout: const Duration(milliseconds: 20),
    );
    expect(r, 'fast');
    expect(fallback.usingFallback, isTrue);
  });

  test('fallback errors reach the caller', () async {
    expect(
      fallback.run<String>((m) async => throw Exception('down: $m')),
      throwsA(isA<Exception>()),
    );
  });
}
