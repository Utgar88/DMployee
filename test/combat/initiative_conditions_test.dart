import 'package:dmployee/combat/combatant.dart';
import 'package:dmployee/combat/condition.dart';
import 'package:dmployee/combat/encounter.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:dmployee/rules/ruleset.dart';
import 'package:dmployee/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixed_random.dart';

/// An encounter under [ruleset] whose dice show [faces] in order, with Aria
/// (player character, Initiative +2) and a Goblin (Initiative +1), in this
/// order.
class Scene {
  Scene({List<int> faces = const [], Ruleset ruleset = Ruleset.dnd2014}) {
    settings.setRuleset(ruleset);
    encounter = Encounter(
      log: log,
      settings: settings,
      roller: DiceRoller(FixedRandom(faces)),
    );
    aria = encounter.add(
      name: 'Aria',
      armorClass: 16,
      maxHp: 20,
      initiativeBonus: 2,
      isPlayer: true,
    );
    goblin = encounter.add(
      name: 'Goblin',
      armorClass: 13,
      maxHp: 7,
      initiativeBonus: 1,
    );
  }

  final log = InMemoryLogRepository();
  final settings = AppSettings();
  late final Encounter encounter;
  late final Combatant aria;
  late final Combatant goblin;

  Future<InitiativeEntry> entryOf(String name) async {
    final event = (await log.entries())
        .map((entry) => entry.event)
        .whereType<InitiativeEvent>()
        .single;
    return event.entries.firstWhere((entry) => entry.name == name);
  }
}

void main() {
  group(
    'Initiative und Zustände (die Initiative ist ein GE-Attributswurf)',
    () {
      for (final ruleset in Ruleset.values) {
        test('${ruleset.label}: Vergiftet gibt Nachteil', () async {
          final scene = Scene(faces: [15, 4, 10], ruleset: ruleset);
          await scene.encounter.addCondition(scene.aria, Condition.poisoned);

          await scene.encounter.rollInitiative();

          final aria = await scene.entryOf('Aria');
          expect(aria.roll.mode, RollMode.disadvantage);
          expect(aria.roll.total, 6);
          expect(aria.disadvantageFrom, ['poisoned']);
          expect((await scene.entryOf('Goblin')).roll.mode, RollMode.normal);
        });
      }

      test('2024: Kampfunfähig gibt Nachteil, auch über Gelähmt, Betäubt, '
          'Bewusstlos und Versteinert', () async {
        for (final condition in [
          Condition.incapacitated,
          Condition.paralyzed,
          Condition.stunned,
          Condition.unconscious,
          Condition.petrified,
        ]) {
          final scene = Scene(faces: [15, 4, 10], ruleset: Ruleset.dnd2024);
          await scene.encounter.addCondition(scene.aria, condition);

          await scene.encounter.rollInitiative();

          final aria = await scene.entryOf('Aria');
          expect(aria.roll.mode, RollMode.disadvantage, reason: condition.name);
          expect(aria.disadvantageFrom, [condition.name]);
        }
      });

      test('2024: Wer bei 0 TP Initiative würfelt, ist bewusstlos und hat '
          'Nachteil', () async {
        final scene = Scene(faces: [15, 4, 10], ruleset: Ruleset.dnd2024);
        await scene.encounter.damage(scene.aria, 20);

        await scene.encounter.rollInitiative();

        expect((await scene.entryOf('Aria')).disadvantageFrom, ['unconscious']);
      });

      test('2024: Unsichtbar gibt Vorteil', () async {
        final scene = Scene(faces: [4, 15, 10], ruleset: Ruleset.dnd2024);
        await scene.encounter.addCondition(scene.aria, Condition.invisible);

        await scene.encounter.rollInitiative();

        final aria = await scene.entryOf('Aria');
        expect(aria.roll.mode, RollMode.advantage);
        expect(aria.roll.total, 17);
        expect(aria.advantageFrom, ['invisible']);
      });

      test('2014: Kampfunfähig und Unsichtbar wirken nicht auf die '
          'Initiative', () async {
        final scene = Scene(faces: [12, 10]);
        await scene.encounter.addCondition(scene.aria, Condition.invisible);
        await scene.encounter.addCondition(scene.goblin, Condition.stunned);

        await scene.encounter.rollInitiative();

        expect((await scene.entryOf('Aria')).roll.mode, RollMode.normal);
        expect((await scene.entryOf('Goblin')).roll.mode, RollMode.normal);
      });

      test('2024: Unsichtbar und vergiftet heben sich auf', () async {
        final scene = Scene(faces: [12, 10], ruleset: Ruleset.dnd2024);
        await scene.encounter.addCondition(scene.aria, Condition.invisible);
        await scene.encounter.addCondition(scene.aria, Condition.poisoned);

        await scene.encounter.rollInitiative();

        final aria = await scene.entryOf('Aria');
        expect(aria.roll.mode, RollMode.normal);
        expect(aria.advantageFrom, ['invisible']);
        expect(aria.disadvantageFrom, ['poisoned']);
      });

      test('Von Hand eingetragen gilt der Nachteil ebenso', () async {
        final scene = Scene(faces: [10]);
        await scene.encounter.addCondition(scene.aria, Condition.poisoned);

        await scene.encounter.rollInitiative(manual: {scene.aria: 9});

        final aria = await scene.entryOf('Aria');
        expect(aria.roll.manual, isTrue);
        expect(aria.roll.mode, RollMode.disadvantage);
      });
    },
  );
}
