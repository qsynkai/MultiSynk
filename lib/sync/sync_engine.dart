import 'dart:math' as math;
import 'package:flutter/foundation.dart' show debugPrint;
import '../database/database_helper.dart';
import '../models/map_utils.dart';

/// Cloud side of the sync. The server enforces last-write-wins on `updated_at`
/// and stamps every accepted write with an increasing `sync_seq`.
abstract class RemoteStore {
  Future<void> upsert(String table, String pk, String householdId, List<Map<String, dynamic>> rows);
  Future<void> markDeleted(String table, String pk, String householdId, String id, int deletedAt);

  /// Rows of [table] in the household with `sync_seq > afterSeq`, ascending by `sync_seq`.
  Future<List<Map<String, dynamic>>> pull(String table, String householdId, int afterSeq, int limit);

  /// Returns the column names the remote table accepts (minus sync infrastructure columns).
  Future<Set<String>?> remoteColumns(String table, String householdId);
}

abstract class CursorStore {
  Future<int> get(String key);
  Future<void> set(String key, int value);
  Future<void> clear();
}

class SyncReport {
  int pushedRows = 0;
  int pushedDeletions = 0;
  int pulledChanges = 0;
  final List<String> errors = [];

  @override
  String toString() => 'pushed=$pushedRows deleted=$pushedDeletions pulled=$pulledChanges errors=${errors.length}';
}

class SyncEngine {
  SyncEngine(this.db, this.remote, this.cursors);

  final DatabaseHelper db;
  final RemoteStore remote;
  final CursorStore cursors;

  static const pushBatch = 500;
  static const pageSize = 500;

  /// Re-reads a window of recent sequence numbers on every pull. A write that took a sequence
  /// number but committed after a later one was already read would otherwise be skipped forever.
  /// Re-applying rows is harmless: last-write-wins makes it a no-op.
  static const lookback = 200;

  /// Columns never sent to the cloud.
  static const _localOnly = {'dirty'};

  /// Columns managed by the server trigger — never include in push payload.
  static const _serverManaged = {'sync_seq', 'updated_by', 'household_id'};

  Future<SyncReport> run(String householdId) async {
    final report = SyncReport();

    // Deletions first, so a row deleted and re-created with the same id ends up alive.
    for (final d in await db.pendingDeletions()) {
      try {
        await remote.markDeleted(d.table, syncSpecFor(d.table).pk, householdId, d.id, d.deletedAt);
        await db.clearDeletion(d);
        report.pushedDeletions++;
      } catch (e) {
        debugPrint('[sync] delete error ${d.table}/${d.id}: $e');
        report.errors.add('delete:${d.table}:$e');
      }
    }

    // Push dirty rows per table — isolated so one table's failure doesn't block others
    for (final spec in syncTables) {
      try {
        final rows = await db.dirtyRows(spec.name);
        if (rows.isEmpty) continue;

        // Discover which columns the remote table accepts
        Set<String>? remoteCols;
        try {
          remoteCols = await remote.remoteColumns(spec.name, householdId);
        } catch (_) {
          // If we can't discover columns, skip server-managed only
        }

        for (var i = 0; i < rows.length; i += pushBatch) {
          final chunk = rows.sublist(i, math.min(i + pushBatch, rows.length));
          await remote.upsert(spec.name, spec.pk, householdId, [
            for (final r in chunk)
              {
                for (final e in r.entries)
                  if (!_localOnly.contains(e.key) &&
                      !_serverManaged.contains(e.key) &&
                      (remoteCols == null || remoteCols.contains(e.key)))
                    e.key: e.value,
                'deleted': false,
              }
          ]);
          for (final r in chunk) {
            await db.markClean(spec.name, spec.pk, r[spec.pk] as Object, asInt(r['updated_at']));
          }
          report.pushedRows += chunk.length;
        }
      } catch (e) {
        debugPrint('[sync] push error ${spec.name}: $e');
        report.errors.add('push:${spec.name}:$e');
      }
    }

    // Pull remote changes per table — isolated
    for (final spec in syncTables) {
      try {
        final key = '$householdId:${spec.name}';
        var cursor = await cursors.get(key);
        var after = math.max(0, cursor - lookback);
        while (true) {
          final page = await remote.pull(spec.name, householdId, after, pageSize);
          if (page.isEmpty) break;
          report.pulledChanges += await db.applyRemoteRows(spec.name, spec.pk, page);
          after = asInt(page.last['sync_seq']);
          cursor = math.max(cursor, after);
          if (page.length < pageSize) break;
        }
        await cursors.set(key, cursor);
      } catch (e) {
        debugPrint('[sync] pull error ${spec.name}: $e');
        report.errors.add('pull:${spec.name}:$e');
      }
    }

    return report;
  }
}
