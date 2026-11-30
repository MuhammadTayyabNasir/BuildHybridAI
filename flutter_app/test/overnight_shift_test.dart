import 'package:flutter_test/flutter_test.dart';
import 'package:pma/assistant/assistant_service.dart';

import 'assistant_test.dart' show FakeStore, OfflineAi;

void main() {
  test('shift day changes at the morning boundary across months', () {
    const times = ShiftTimes();
    expect(
      shiftDay(DateTime(2026, 12, 1, 7, 59), times),
      DateTime(2026, 11, 30),
    );
    expect(shiftDay(DateTime(2026, 12, 1, 8), times), DateTime(2026, 12, 1));
  });

  test(
    'Today checks the active night and an overnight save completes it',
    () async {
      final store = FakeStore();
      var now = DateTime(2026, 11, 30, 22);
      final service = AssistantService(
        store: store,
        ai: OfflineAi(),
        clock: () => now,
      );
      await store.setMeta(
        AssistantService.scheduleKey,
        const ThSchedule(
          sectionIds: ['chips'],
          shifts: ['morning', 'night'],
        ).toJson(),
      );
      await service.handle('chips temperature 30');
      await service.handle('yes');

      now = DateTime(2026, 12, 1, 2);
      expect(service.missingReadings(now).single, (
        sectionId: 'chips',
        shift: 'night',
        missing: 'humidity',
      ));
      await service.handle('chips humidity 45');
      await service.handle('yes');
      final report = store.reports.values.single;
      expect(report.shift, 'night');
      expect(report.date, DateTime(2026, 11, 30));
      expect(report.rows, hasLength(2));
      expect(service.missingReadings(now), isEmpty);

      now = DateTime(2026, 12, 1, 8);
      expect(service.missingReadings(now).single.shift, 'morning');
    },
  );
}
