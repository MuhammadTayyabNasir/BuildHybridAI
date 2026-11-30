import 'package:flutter/foundation.dart';
import 'connectivity_service.dart';
import 'demo_data.dart';
import 'firestore_service.dart';
import 'local_storage_service.dart';

class SyncService {
  final FirestoreService _firestore;
  final LocalStorageService _local;
  final ConnectivityService _connectivity;

  SyncService(this._firestore, this._local, this._connectivity);

  /// Pulls and delete flushes run one at a time: if a flush deleted a report
  /// remotely while a pull was restoring it, the pull could leave a local
  /// copy that no longer exists in the cloud.
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() task) {
    final run = _tail.then((_) => task());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Pull all machines, products, and entries from Firestore into local DB.
  /// Only saves items not already present locally to avoid clobbering unsynced edits.
  Future<void> pullFromFirestore() => _serial(_pull);

  Future<void> _pull() async {
    if (!await _connectivity.isOnline() || DemoData.isActive(_local)) return;
    try {
      final machines = await _firestore.fetchMachines();
      if (machines.isNotEmpty) await _local.saveMachines(machines);

      final products = await _firestore.fetchProducts();
      if (products.isNotEmpty) await _local.saveProducts(products);

      // Pull all entries — only new ones are written to local DB
      final remote = await _firestore.fetchAllEntries();
      int pulled = 0;
      for (final e in remote) {
        if (!_local.hasEntry(e.id)) {
          await _local.saveEntry(e.copyWith(isSynced: true));
          pulled++;
        }
      }
      // Pull all temp/humidity reports
      final remoteReports = await _firestore.fetchTempHumidityReports();
      final restoredReportIds = <String>[];
      int pulledReports = 0;
      try {
        for (final r in remoteReports) {
          final deleteKey = LocalStorageService.tempHumidityDeleteKey(r.id);
          if (!_local.hasTempHumidityReport(r.id) &&
              !_local.getPendingDeletes().contains(deleteKey)) {
            restoredReportIds.add(r.id);
            await _local.saveTempHumidityReport(r.copyWith(isSynced: true));
            pulledReports++;
          }
        }
      } finally {
        // A delete can be queued while a report is being written.
        for (final id in restoredReportIds) {
          final deleteKey = LocalStorageService.tempHumidityDeleteKey(id);
          if (_local.getPendingDeletes().contains(deleteKey)) {
            await _local.deleteTempHumidityReport(id);
            pulledReports--;
          }
        }
      }
      debugPrint(
        '[Sync] pull: ${machines.length} machines, '
        '${products.length} products, $pulled new entries, '
        '$pulledReports temp-humidity reports',
      );
    } catch (e) {
      debugPrint('[Sync] pull failed: $e');
    }
  }

  /// Flushes queued deletes when called by an online sync path.
  Future<void> syncPendingDeletes() => _serial(_flushDeletes);

  Future<void> _flushDeletes() async {
    if (DemoData.isActive(_local)) return;
    final pendingDeletes = _local.getPendingDeletes();
    if (pendingDeletes.isNotEmpty) {
      debugPrint('[Sync] retrying ${pendingDeletes.length} pending deletes');
    }
    for (final key in pendingDeletes) {
      const prefix = LocalStorageService.tempHumidityDeletePrefix;
      final isReading = key.startsWith(prefix);
      final id = isReading ? key.substring(prefix.length) : key;
      try {
        if (!DemoData.isDemoId(id)) {
          if (isReading) {
            await _firestore.deleteTempHumidityReport(id);
          } else {
            await _firestore.deleteEntry(id);
          }
        }
        await _local.removePendingDelete(key);
        debugPrint('[Sync] delete OK: $key');
      } catch (e) {
        debugPrint('[Sync] delete FAILED $key: $e');
      }
    }
  }

  Future<int> syncPendingEntries() async {
    if (!await _connectivity.isOnline()) {
      debugPrint('[Sync] offline — skipping sync');
      return 0;
    }
    if (DemoData.isActive(_local)) return 0;

    await syncPendingDeletes();

    // Then upload unsynced entries
    final pending = _local.getUnsyncedEntries();
    debugPrint('[Sync] found ${pending.length} unsynced entries');
    int synced = 0;
    for (final entry in pending) {
      if (DemoData.isDemoEntry(entry)) continue;
      debugPrint(
        '[Sync] uploading entry id=${entry.id} section=${entry.section} product=${entry.productName}',
      );
      try {
        await _firestore.saveEntry(entry);
        await _local.markSynced(entry.id);
        synced++;
        debugPrint('[Sync] upload OK: ${entry.id}');
      } catch (e) {
        debugPrint('[Sync] upload FAILED ${entry.id}: $e');
      }
    }
    if (synced > 0) {
      await _local.setLastSyncAll(DateTime.now());
      debugPrint('[Sync] synced $synced entries');
    }

    // Sync unsynced temp/humidity reports
    final unsyncedReports = _local.getUnsyncedTempReports();
    for (final report in unsyncedReports) {
      if (DemoData.isDemoReport(report)) continue;
      try {
        await _firestore.saveTempHumidityReport(report);
        await _local.markTempReportSynced(report.id);
      } catch (e) {
        debugPrint('[Sync] temp report upload FAILED ${report.id}: $e');
      }
    }

    return synced;
  }
}
