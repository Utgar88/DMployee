import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_formatter.dart';
import 'package:dmployee/log/roll_record.dart';
import 'package:flutter_test/flutter_test.dart';

const formatter = LogFormatter();

RollRecord d20(List<int> rolls, RollMode mode) =>
    RollRecord(count: 1, sides: 20, rolls: rolls, mode: mode);

void main() {
  group('Log: Initiative mit Zuständen', () {
    test('Die Details nennen, welche Zustände Vorteil oder Nachteil gaben', () {
      final event = InitiativeEvent([
        InitiativeEntry(
          name: 'Aria',
          roll: d20([15, 4], RollMode.disadvantage),
          disadvantageFrom: const ['poisoned'],
        ),
        InitiativeEntry(
          name: 'Goblin',
          roll: d20([12], RollMode.normal),
          advantageFrom: const ['invisible'],
          disadvantageFrom: const ['stunned'],
        ),
      ]);

      final spans = formatter.format(event).spans.where((s) => s.hasDetails);

      expect(spans.first.details, [
        '1d20 mit Nachteil: 15 | 4 → 4',
        'Summe: 4',
        'Nachteil: Aria ist vergiftet',
      ]);
      expect(spans.last.details, [
        '1d20: 12',
        'Summe: 12',
        'Vorteil: Goblin ist unsichtbar',
        'Nachteil: Goblin ist betäubt',
        'Vorteil und Nachteil heben sich auf',
      ]);
    });

    test('Die Gründe werden gespeichert und geladen; ältere Einträge haben '
        'keine', () {
      final event = InitiativeEvent([
        InitiativeEntry(
          name: 'Aria',
          roll: d20([12], RollMode.normal),
          advantageFrom: const ['invisible'],
          disadvantageFrom: const ['poisoned'],
        ),
      ]);

      final restored =
          LogEvent.fromJson(event.type, event.toJson()) as InitiativeEvent;
      final json = event.toJson();
      final entry = ((json['entries']! as List).single as Map)
        ..remove('advantageFrom')
        ..remove('disadvantageFrom');
      final old = LogEvent.fromJson(event.type, {
        'entries': [entry],
      }) as InitiativeEvent;

      expect(restored.entries.single.advantageFrom, ['invisible']);
      expect(restored.entries.single.disadvantageFrom, ['poisoned']);
      expect(old.entries.single.advantageFrom, isEmpty);
      expect(old.entries.single.disadvantageFrom, isEmpty);
    });
  });
}
