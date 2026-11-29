import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../storage/app_database.dart';
import 'log_event.dart';
import 'log_repository.dart';

/// Stores the log permanently in a SQLite database.
///
/// Each entry keeps its event as a type name plus a JSON payload, so new
/// event types need no change to the database structure.
class SqliteLogRepository implements LogRepository {
  /// Uses an already opened app database (see [openAppDatabase]).
  ///
  /// [dailySessions] is asked before every entry whether each play day gets
  /// its own session; without it sessions only change by hand.
  SqliteLogRepository(
    this._database, {
    DateTime Function()? now,
    bool Function()? dailySessions,
  }) : _now = now ?? DateTime.now,
       _dailySessions = dailySessions ?? _never;

  static bool _never() => false;

  /// Opens (and if needed creates) the app database at [path] and returns
  /// its log.
  ///
  /// [factory] defaults to the device database; tests pass an FFI factory.
  static Future<SqliteLogRepository> open({
    required String path,
    DatabaseFactory? factory,
    DateTime Function()? now,
    bool Function()? dailySessions,
  }) async {
    final database = await openAppDatabase(path: path, factory: factory);
    return SqliteLogRepository(
      database,
      now: now,
      dailySessions: dailySessions,
    );
  }

  final Database _database;
  final DateTime Function() _now;
  final bool Function() _dailySessions;

  @override
  Future<Session> startSession(String name) async {
    final startedAt = _now();
    final id = await _database.insert('sessions', {
      'name': name,
      'started_at': startedAt.millisecondsSinceEpoch,
    });
    return Session(id: id, name: name, startedAt: startedAt);
  }

  @override
  Future<List<Session>> sessions() async {
    final rows = await _database.query('sessions', orderBy: 'id DESC');
    return rows.map(_sessionFromRow).toList();
  }

  @override
  Future<Session> activeSession() async {
    final rows = await _database.query(
      'sessions',
      orderBy: 'id DESC',
      limit: 1,
    );
    final latest = rows.isEmpty ? null : _sessionFromRow(rows.single);
    final now = _now();
    if (needsNewSession(latest, now, daily: _dailySessions())) {
      return startSession(defaultSessionName(playDay(now)));
    }
    return latest!;
  }

  @override
  Future<LogEntry> add(LogEvent event) async {
    final session = await activeSession();
    final timestamp = _now();
    final id = await _database.insert('log_entries', {
      'session_id': session.id,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'type': event.type,
      'payload': jsonEncode(event.toJson()),
    });
    return LogEntry(
      id: id,
      sessionId: session.id,
      timestamp: timestamp,
      event: event,
    );
  }

  @override
  Future<List<LogEntry>> entries({int? sessionId}) async {
    final rows = await _database.query(
      'log_entries',
      where: sessionId == null ? null : 'session_id = ?',
      whereArgs: sessionId == null ? null : [sessionId],
      orderBy: 'id DESC',
    );
    return [
      for (final row in rows)
        LogEntry(
          id: row['id']! as int,
          sessionId: row['session_id']! as int,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            row['timestamp']! as int,
          ),
          event: LogEvent.fromJson(
            row['type']! as String,
            (jsonDecode(row['payload']! as String) as Map)
                .cast<String, Object?>(),
          ),
        ),
    ];
  }

  @override
  Future<void> close() => _database.close();

  static Session _sessionFromRow(Map<String, Object?> row) {
    return Session(
      id: row['id']! as int,
      name: row['name']! as String,
      startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at']! as int),
    );
  }
}
