import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pma/models/machine_model.dart';
import 'package:pma/models/packing_entry_model.dart';
import 'package:pma/models/product_model.dart';
import 'package:pma/models/temp_humidity_model.dart';
import 'package:pma/services/connectivity_service.dart';
import 'package:pma/services/firestore_service.dart';
import 'package:pma/services/local_storage_service.dart';
import 'package:pma/services/sync_service.dart';

void main() {
  test('pull respects report deletes queued during a restore', () async {
    final local = _Local();
    final cloud = _Cloud([
      _report('restoring'),
      _report('queued-before-restore'),
      _report('keep'),
    ]);
    final pull = SyncService(cloud, local, _Online()).pullFromFirestore();
    await local.firstWriteStarted.future;

    final deleteKeys = {
      LocalStorageService.tempHumidityDeleteKey('restoring'),
      LocalStorageService.tempHumidityDeleteKey('queued-before-restore'),
    };
    local.pendingDeletes.addAll(deleteKeys);
    local.finishFirstWrite.complete();
    await pull;

    expect(local.writes, ['restoring', 'keep']);
    expect(local.reports.keys, ['keep']);
    expect(local.reports['keep']?.isSynced, isTrue);
    expect(local.pendingDeletes, deleteKeys);
  });
}

TempHumidityReport _report(String id) {
  final date = DateTime(2026, 1, 1);
  return TempHumidityReport(
    id: id,
    sectionId: 'chips',
    date: date,
    shift: 'morning',
    rows: const [],
    preparedBy: 'operator',
    createdAt: date,
    updatedAt: date,
  );
}

class _Local extends LocalStorageService {
  final firstWriteStarted = Completer<void>();
  final finishFirstWrite = Completer<void>();
  final pendingDeletes = <String>{};
  final reports = <String, TempHumidityReport>{};
  final writes = <String>[];

  @override
  String? getMeta(String key) => null;

  @override
  Set<String> getPendingDeletes() => Set.unmodifiable(pendingDeletes);

  @override
  bool hasTempHumidityReport(String id) => reports.containsKey(id);

  @override
  Future<void> saveTempHumidityReport(TempHumidityReport report) async {
    writes.add(report.id);
    if (writes.length == 1) {
      firstWriteStarted.complete();
      await finishFirstWrite.future;
    }
    reports[report.id] = report;
  }

  @override
  Future<void> deleteTempHumidityReport(String id) async {
    reports.remove(id);
  }
}

class _Cloud implements FirestoreService {
  _Cloud(this.reports);

  final List<TempHumidityReport> reports;

  @override
  Future<List<MachineModel>> fetchMachines({String? section}) async => [];

  @override
  Future<List<ProductModel>> fetchProducts({String? section}) async => [];

  @override
  Future<List<PackingEntryModel>> fetchAllEntries({
    DateTime? from,
    DateTime? to,
  }) async => [];

  @override
  Future<List<TempHumidityReport>> fetchTempHumidityReports({
    String? sectionId,
  }) async => reports;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Online implements ConnectivityService {
  @override
  Future<bool> isOnline() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
