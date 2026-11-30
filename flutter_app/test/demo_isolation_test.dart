import 'package:flutter_test/flutter_test.dart';
import 'package:pma/assistant/app_assistant_store.dart';
import 'package:pma/models/packing_entry_model.dart';
import 'package:pma/models/temp_humidity_model.dart';
import 'package:pma/providers/entries_provider.dart';
import 'package:pma/services/connectivity_service.dart';
import 'package:pma/services/demo_data.dart';
import 'package:pma/services/firestore_service.dart';
import 'package:pma/services/local_storage_service.dart';
import 'package:pma/services/sync_service.dart';
import 'package:pma/services/test_data_service.dart';
import 'package:pma/services/th_threshold_service.dart';

import 'assistant_test.dart' show entry;

void main() {
  test('demo assistant writes stay local and keep the undo IDs', () async {
    final local = _Local();
    final cloud = _Cloud();
    final store = AppAssistantStore(
      local: local,
      firestore: cloud,
      thresholds: _Thresholds(),
      isOnline: () => throw StateError('Demo must bypass cloud writes'),
      userId: DemoData.user.id,
      userName: DemoData.user.username,
    );
    final now = DateTime(2026, 11, 29);
    final id = await store.savePackingEntry(entry(now));
    await store.saveThReport(_report('assistant-reading', now));
    expect(local.getUnsyncedEntries(), isEmpty);
    expect(local.getUnsyncedTempReports(), isEmpty);
    expect(DemoData.isDemoId(id), isTrue);
    expect(DemoData.isDemoReport(local.reports.values.single), isTrue);

    await store.deletePackingEntry(id);
    await store.deleteThReport('assistant-reading');
    expect(local.entries, isEmpty);
    expect(local.reports, isEmpty);
    expect(cloud.uploads, isEmpty);
  });

  test(
    'ordinary-ID demo rows never sync and are removed before sign-in',
    () async {
      final now = DateTime(2026, 11, 29);
      final local = _Local();
      final cloud = _Cloud();
      final sync = SyncService(cloud, local, _Online());
      await local.saveEntry(
        entry(now, op: DemoData.user.id).copyWith(id: 'manual-entry'),
      );
      await local.saveEntry(
        entry(now, op: 'seed').copyWith(id: 'settings-test-entry'),
      );
      await local.saveTempHumidityReport(
        _report(
          'manual-reading',
          now,
        ).copyWith(preparedBy: DemoData.user.username),
      );
      await local.saveTempHumidityReport(
        _report('legacy-reading', now).copyWith(preparedBy: 'demo'),
      );
      final sample = _report('${TestDataService.readingPrefix}chips', now);
      expect(DemoData.isDemoReport(sample), isFalse);
      await local.saveTempHumidityReport(sample);
      await local.saveEntry(entry(now).copyWith(id: 'real-entry'));
      await local.saveTempHumidityReport(_report('real-reading', now));
      await local.setMeta('pma_demo_seeded', '1');
      await sync.syncPendingEntries();
      expect(cloud.uploads, isEmpty);

      await DemoData.clear(local);
      expect(local.entries.keys, ['real-entry']);
      expect(local.reports.keys, ['real-reading']);

      // The queue also rejects stale demo rows if the session marker is absent.
      await local.saveEntry(
        entry(now, op: DemoData.user.id).copyWith(id: 'stale-demo-entry'),
      );
      await local.saveTempHumidityReport(
        _report(
          'stale-demo-reading',
          now,
        ).copyWith(preparedBy: DemoData.user.username),
      );
      await sync.syncPendingEntries();
      expect(cloud.uploads, ['real-entry', 'real-reading']);
    },
  );

  test(
    'sample reading deletes use the reading collection and retry on failure',
    () async {
      final local = _Local();
      final cloud = _Cloud()..failReadingDelete = true;
      final online = _Online();
      final sync = SyncService(cloud, local, online);
      final entries = EntriesProvider(cloud, local, online, sync);
      addTearDown(entries.dispose);
      const id = '${TestDataService.readingPrefix}chips';
      const readingKey = 'th:$id';
      await local.saveTempHumidityReport(_report(id, DateTime(2026, 11, 29)));

      expect(await TestDataService(entries, local).wipeReadings(), 1);
      expect(local.reports, isEmpty);
      expect(local.getPendingDeletes(), {readingKey});
      // A packing entry with the same document ID is an independent delete.
      await local.addPendingDelete(id);
      await sync.syncPendingEntries();
      expect(local.getPendingDeletes(), {readingKey});
      expect(cloud.packingDeletes, [id]);
      expect(cloud.readingDeletes, isEmpty);

      cloud.failReadingDelete = false;
      await sync.syncPendingEntries();
      expect(local.getPendingDeletes(), isEmpty);
      expect(cloud.readingDeletes, [id]);
    },
  );
}

TempHumidityReport _report(String id, DateTime now) => TempHumidityReport(
  id: id,
  sectionId: 'chips',
  date: now,
  shift: 'morning',
  rows: const [],
  preparedBy: 'operator1',
  createdAt: now,
  updatedAt: now,
);

class _Local extends LocalStorageService {
  final entries = <String, PackingEntryModel>{};
  final reports = <String, TempHumidityReport>{};
  final _meta = <String, String>{};
  final _deletes = <String>{};

  @override
  Set<String> getPendingDeletes() => Set.unmodifiable(_deletes);
  @override
  Future<void> addPendingDelete(String id) async => _deletes.add(id);
  @override
  Future<void> removePendingDelete(String id) async => _deletes.remove(id);

  @override
  String? getMeta(String key) => _meta[key];
  @override
  Future<void> setMeta(String key, String value) async => _meta[key] = value;
  @override
  List<PackingEntryModel> getEntries({String? section}) =>
      entries.values.toList();
  @override
  List<TempHumidityReport> getTempHumidityReports({String? sectionId}) =>
      reports.values.toList();
  @override
  List<PackingEntryModel> getUnsyncedEntries() =>
      getEntries().where((e) => !e.isSynced).toList();
  @override
  List<TempHumidityReport> getUnsyncedTempReports() =>
      getTempHumidityReports().where((r) => !r.isSynced).toList();
  @override
  Future<void> saveEntry(PackingEntryModel entry) async =>
      entries[entry.id] = entry;
  @override
  Future<void> saveTempHumidityReport(TempHumidityReport report) async =>
      reports[report.id] = report;
  @override
  Future<void> deleteEntry(String id) async => entries.remove(id);
  @override
  Future<void> deleteTempHumidityReport(String id) async => reports.remove(id);
  @override
  Future<void> markSynced(String id) async =>
      entries[id] = entries[id]!.copyWith(isSynced: true);
  @override
  Future<void> markTempReportSynced(String id) async =>
      reports[id] = reports[id]!.copyWith(isSynced: true);
  @override
  Future<void> setLastSyncAll(DateTime time) async {}
  @override
  Future<void> clearProductsCache() async {}
  @override
  Future<void> clearMachinesCache() async {}
}

class _Cloud implements FirestoreService {
  final uploads = <String>[];
  final packingDeletes = <String>[];
  final readingDeletes = <String>[];
  bool failReadingDelete = false;

  @override
  Future<void> deleteEntry(String id) async => packingDeletes.add(id);

  @override
  Future<void> deleteTempHumidityReport(String id) async {
    if (failReadingDelete) throw StateError('Temporary delete failure');
    readingDeletes.add(id);
  }

  @override
  Future<String> saveEntry(PackingEntryModel entry) async {
    uploads.add(entry.id);
    return entry.id;
  }

  @override
  Future<String> saveTempHumidityReport(TempHumidityReport report) async {
    uploads.add(report.id);
    return report.id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Online implements ConnectivityService {
  @override
  Stream<bool> get onChanged => const Stream<bool>.empty();

  @override
  Future<bool> isOnline() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Thresholds implements ThThresholdService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
