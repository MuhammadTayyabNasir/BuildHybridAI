// Boundary-value tests: each limit is checked exactly at the limit, just
// inside and just outside it.
import 'package:flutter_test/flutter_test.dart';
import 'package:pma/assistant/assistant_service.dart';
import 'package:pma/assistant/cloud_models.dart';
import 'package:pma/models/packing_entry_model.dart';
import 'package:pma/models/th_threshold_model.dart';
import 'package:pma/presentation/weekly_report.dart';

PackingEntryModel _entry(DateTime at) => PackingEntryModel(
  id: 'e${at.microsecondsSinceEpoch}',
  machineId: 'm1',
  machineNumber: 1,
  section: 'chips',
  productId: 'p1',
  productName: 'Chips Masala',
  price: 20,
  shift: 'morning',
  operatorId: 'u1',
  operatorName: 'op',
  dateCodingManufacture: at,
  dateCodingExpiry: at,
  grossWeight: 20,
  weightStatus: 'pass',
  printingStatus: 'pass',
  leakageStatus: 'pass',
  moistureStatus: 'pass',
  createdAt: at,
  updatedAt: at,
);

void main() {
  group('temperature thresholds (defaults: green ≤ 35, yellow ≤ 40)', () {
    final th = ThThreshold.defaults('chips');
    test('at and around the green limit', () {
      expect(th.classifyTemp(34.99), 'green');
      expect(th.classifyTemp(35), 'green');
      expect(th.classifyTemp(35.01), 'yellow');
    });
    test('at and around the yellow limit', () {
      expect(th.classifyTemp(39.99), 'yellow');
      expect(th.classifyTemp(40), 'yellow');
      expect(th.classifyTemp(40.01), 'red');
    });
    test('very low and very high values are still classified', () {
      expect(th.classifyTemp(-10), 'green');
      expect(th.classifyTemp(70), 'red');
    });
  });

  group('humidity thresholds (defaults: green ≤ 50, yellow ≤ 55)', () {
    final th = ThThreshold.defaults('chips');
    test('physical minimum', () {
      expect(th.classifyHumidity(-0.01), 'red');
      expect(th.classifyHumidity(0), 'green');
    });
    test('at and around the green limit', () {
      expect(th.classifyHumidity(49.99), 'green');
      expect(th.classifyHumidity(50), 'green');
      expect(th.classifyHumidity(50.01), 'yellow');
    });
    test('at and around the yellow limit', () {
      expect(th.classifyHumidity(55), 'yellow');
      expect(th.classifyHumidity(55.01), 'red');
      expect(th.classifyHumidity(100), 'red');
    });
    test('custom limits move the boundaries', () {
      final custom = th.copyWith(humGreenMax: 40, humYellowMax: 45);
      expect(custom.classifyHumidity(40), 'green');
      expect(custom.classifyHumidity(40.01), 'yellow');
      expect(custom.classifyHumidity(45.01), 'red');
    });
  });

  group('shift changeover (morning 08:00, night 20:00)', () {
    const times = ShiftTimes();
    test('a night reading before 08:00 belongs to the previous day', () {
      expect(
        shiftDay(DateTime(2026, 11, 29, 7, 59), times),
        DateTime(2026, 11, 28),
      );
      expect(
        shiftDay(DateTime(2026, 11, 29, 8, 0), times),
        DateTime(2026, 11, 29),
      );
      expect(
        shiftDay(DateTime(2026, 11, 29, 0, 0), times),
        DateTime(2026, 11, 28),
      );
      expect(
        shiftDay(DateTime(2026, 11, 29, 23, 59), times),
        DateTime(2026, 11, 29),
      );
    });
    test('a shift counts as started from its first minute', () {
      expect(
        ThSchedule.started('morning', DateTime(2026, 11, 29, 7, 59)),
        isFalse,
      );
      expect(
        ThSchedule.started('morning', DateTime(2026, 11, 29, 8, 0)),
        isTrue,
      );
      expect(
        ThSchedule.started('night', DateTime(2026, 11, 29, 19, 59)),
        isFalse,
      );
      expect(
        ThSchedule.started('night', DateTime(2026, 11, 29, 20, 0)),
        isTrue,
      );
    });
    test('the year boundary keeps the right day', () {
      expect(
        shiftDay(DateTime(2027, 1, 1, 2, 0), times),
        DateTime(2026, 12, 31),
      );
    });
  });

  group('weekly report week edges (Monday 00:00 to Sunday 23:59)', () {
    final mon = DateTime(2026, 11, 23);
    WeeklyStats stats(List<DateTime> at) => WeeklyStats.compute(
      start: mon,
      entries: [for (final t in at) _entry(t)],
      reports: const [],
      threshold: ThThreshold.defaults,
    );
    test('first and last moment of the week are included', () {
      expect(
        stats([mon, mon.add(const Duration(days: 7, microseconds: -1))]).checks,
        2,
      );
    });
    test('the moment before and the next Monday are excluded', () {
      final s = stats([
        mon.subtract(const Duration(microseconds: 1)),
        mon.add(const Duration(days: 7)),
      ]);
      expect(s.checks, 0);
      expect(s.prevChecks, 1);
    });
    test('an empty week has no pass rate instead of dividing by zero', () {
      final s = stats(const []);
      expect(s.isEmpty, isTrue);
      expect(s.passRate, 0);
    });
    test('weekStart works on Sunday night and Monday morning', () {
      expect(weekStart(DateTime(2026, 11, 29, 23, 59)), mon);
      expect(weekStart(DateTime(2026, 11, 30, 0, 0)), DateTime(2026, 11, 30));
    });
  });

  group('cloud model cooldown (5 minutes)', () {
    test(
      'the newest model is skipped until exactly 5 minutes have passed',
      () async {
        var now = DateTime(2026, 11, 29, 9);
        final fb = CloudModelFallback(now: () => now);
        final asked = <String>[];
        Future<String> call(String m) async {
          asked.add(m);
          if (m == pmaCloudModelName) throw Exception('overloaded');
          return 'ok';
        }

        await fb.run(call);
        now = now.add(const Duration(minutes: 4, seconds: 59));
        expect(fb.usingFallback, isTrue);
        now = now.add(const Duration(seconds: 1));
        expect(fb.usingFallback, isFalse);
        asked.clear();
        await fb.run(call);
        expect(asked.first, pmaCloudModelName);
      },
    );
  });
}
