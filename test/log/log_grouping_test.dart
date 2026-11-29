import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_grouping.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:dmployee/log/roll_record.dart';
import 'package:flutter_test/flutter_test.dart';

final roll = FreeRollEvent(
  roll: RollRecord(
    count: 1,
    sides: 20,
    rolls: const [10],
    mode: RollMode.normal,
  ),
);

LogEntry entry(int id, int sessionId, DateTime timestamp) =>
    LogEntry(id: id, sessionId: sessionId, timestamp: timestamp, event: roll);

final sessions = {
  1: Session(
    id: 1,
    name: 'Session 22.11.2026',
    startedAt: DateTime(2026, 11, 22, 19),
  ),
  2: Session(
    id: 2,
    name: 'Die Mine von Phandelver',
    startedAt: DateTime(2026, 11, 29, 11),
  ),
};

void main() {
  group('Log: Überschriften je Tag und Session', () {
    test('Die Überschrift nennt Wochentag und Datum', () {
      expect(
        logHeading(DateTime(2026, 11, 29, 11, 30), null),
        'Sonntag, 29.11.2026',
      );
      expect(
        logHeading(DateTime(2026, 11, 23, 0, 10), null),
        'Montag, 23.11.2026',
      );
    });

    test('Der Session-Name steht dabei, außer es ist der automatische Name '
        'für diesen Tag', () {
      expect(
        logHeading(DateTime(2026, 11, 22, 20), sessions[1]),
        'Sonntag, 22.11.2026',
      );
      expect(
        logHeading(DateTime(2026, 11, 23, 0, 10), sessions[1]),
        'Montag, 23.11.2026 · Session 22.11.2026',
      );
      expect(
        logHeading(DateTime(2026, 11, 29, 11), sessions[2]),
        'Sonntag, 29.11.2026 · Die Mine von Phandelver',
      );
    });

    test('Einträge desselben Tags und derselben Session stehen unter einer '
        'Überschrift; ein neuer Tag oder eine neue Session beginnt eine '
        'neue', () {
      // Neueste zuerst, wie der Log sie liefert.
      final entries = [
        entry(5, 2, DateTime(2026, 11, 29, 11, 31)),
        entry(4, 2, DateTime(2026, 11, 29, 11, 30)),
        entry(3, 1, DateTime(2026, 11, 29, 10)),
        entry(2, 1, DateTime(2026, 11, 23, 0, 10)),
        entry(1, 1, DateTime(2026, 11, 22, 20)),
      ];

      final groups = groupLogEntries(entries, sessions);

      expect(groups.map((g) => g.heading), [
        'Sonntag, 29.11.2026 · Die Mine von Phandelver',
        'Sonntag, 29.11.2026 · Session 22.11.2026',
        'Montag, 23.11.2026 · Session 22.11.2026',
        'Sonntag, 22.11.2026',
      ]);
      expect(groups.map((g) => g.entries.map((e) => e.id).toList()), [
        [5, 4],
        [3],
        [2],
        [1],
      ]);
    });

    test('Ohne Einträge gibt es keine Überschrift', () {
      expect(groupLogEntries(const [], sessions), isEmpty);
    });

    test('Eine unbekannte Session zeigt nur das Datum', () {
      final groups = groupLogEntries([
        entry(1, 9, DateTime(2026, 11, 29, 11)),
      ], sessions);

      expect(groups.single.heading, 'Sonntag, 29.11.2026');
    });
  });
}
