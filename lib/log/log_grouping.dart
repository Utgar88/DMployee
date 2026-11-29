import 'log_repository.dart';

/// Log entries of one day and one session, under a common [heading].
class LogGroup {
  const LogGroup(this.heading, this.entries);

  /// E.g. `Sonntag, 29.11.2026 · Die Mine von Phandelver`.
  final String heading;
  final List<LogEntry> entries;
}

const _weekdays = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];

/// `Sonntag, 29.11.2026`, followed by the name of [session] unless it is the
/// automatic name for that very day.
String logHeading(DateTime day, Session? session) {
  String two(int value) => value.toString().padLeft(2, '0');
  final date =
      '${_weekdays[day.weekday - 1]}, '
      '${two(day.day)}.${two(day.month)}.${day.year}';
  final name = session?.name;
  if (name == null || name == defaultSessionName(day)) return date;
  return '$date · $name';
}

/// Splits [entries] (newest first, as the log returns them) into groups of
/// consecutive entries from the same day and session.
List<LogGroup> groupLogEntries(
  List<LogEntry> entries,
  Map<int, Session> sessions,
) {
  final groups = <LogGroup>[];
  LogEntry? previous;
  for (final entry in entries) {
    final sameGroup =
        previous != null &&
        previous.sessionId == entry.sessionId &&
        _sameDay(previous.timestamp, entry.timestamp);
    if (sameGroup) {
      groups.last.entries.add(entry);
    } else {
      groups.add(
        LogGroup(logHeading(entry.timestamp, sessions[entry.sessionId]), [
          entry,
        ]),
      );
    }
    previous = entry;
  }
  return groups;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
