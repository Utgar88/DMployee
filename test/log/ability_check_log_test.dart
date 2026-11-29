import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/characters/skill.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/dice/modifier.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_formatter.dart';
import 'package:dmployee/log/roll_record.dart';
import 'package:flutter_test/flutter_test.dart';

const formatter = LogFormatter();

RollRecord d20(List<int> rolls, {RollMode mode = RollMode.normal}) =>
    RollRecord(
      count: 1,
      sides: 20,
      rolls: rolls,
      mode: mode,
      modifiers: const [Modifier('Geschicklichkeit', 2), Modifier('Übung', 2)],
    );

List<String> detailsOf(LogEvent event) =>
    formatter.format(event).spans.firstWhere((s) => s.hasDetails).details;

void main() {
  group('Log: Proben', () {
    test('Ohne SG nennt die Zeile Fertigkeit, Attribut und Summe', () {
      final event = AbilityCheckEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        skill: Skill.stealth,
        roll: d20([12]),
      );

      expect(
        formatter.format(event).text,
        'Aria würfelt eine Probe auf Heimlichkeit (GE): 16',
      );
    });

    test('Mit SG und Quelle: geschafft oder gescheitert', () {
      final success = AbilityCheckEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        skill: Skill.sleightOfHand,
        dc: 15,
        source: 'Schloss knacken',
        roll: d20([12]),
      );
      final failure = AbilityCheckEvent(
        name: 'Borin',
        ability: Ability.strength,
        dc: 15,
        roll: d20([3]),
      );

      expect(
        formatter.format(success).text,
        'Aria schafft die Probe auf Fingerfertigkeit (GE) für Schloss '
        'knacken mit 16',
      );
      expect(
        formatter.format(failure).text,
        'Borin scheitert an der Probe auf Stärke mit 7',
      );
    });

    test('Die Details nennen Würfel, Modifier, Gründe für Vorteil und '
        'Nachteil und den SG', () {
      final event = AbilityCheckEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        skill: Skill.stealth,
        dc: 12,
        roll: d20([14, 5], mode: RollMode.disadvantage),
        conditionDisadvantages: const ['poisoned'],
        disadvantageFromExhaustion: 1,
      );

      expect(detailsOf(event), [
        '1d20 mit Nachteil: 14 | 5 → 5',
        '+2 Geschicklichkeit',
        '+2 Übung',
        'Summe: 9',
        'Nachteil: Aria ist vergiftet',
        'Nachteil: erschöpft (Stufe 1)',
        'Gescheitert gegen SG 12',
      ]);
    });

    test('Proben werden gespeichert und geladen', () {
      final event = AbilityCheckEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        skill: Skill.stealth,
        dc: 12,
        source: 'Wache',
        roll: d20([14, 5], mode: RollMode.advantage),
        chosenMode: RollMode.advantage,
        conditionDisadvantages: const ['poisoned'],
        disadvantageFromExhaustion: 1,
      );

      final restored =
          LogEvent.fromJson(event.type, event.toJson()) as AbilityCheckEvent;

      expect(restored.name, 'Aria');
      expect(restored.ability, Ability.dexterity);
      expect(restored.skill, Skill.stealth);
      expect(restored.dc, 12);
      expect(restored.source, 'Wache');
      expect(restored.roll.total, 18);
      expect(restored.chosenMode, RollMode.advantage);
      expect(restored.conditionDisadvantages, ['poisoned']);
      expect(restored.disadvantageFromExhaustion, 1);
    });
  });
}
