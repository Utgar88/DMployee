import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/characters/character.dart';
import 'package:dmployee/characters/skill.dart';
import 'package:dmployee/checks/ability_check.dart';
import 'package:dmployee/combat/combatant.dart';
import 'package:dmployee/combat/condition.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/dice/modifier.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:dmployee/rules/ruleset.dart';
import 'package:dmployee/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixed_random.dart';

/// Borin, Kleriker 5 (Übungsbonus +3): WE 16, GE 8; Expertise in
/// Wahrnehmung, geübt in Motiv erkennen.
final borin = Character(
  id: 1,
  name: 'Borin',
  level: 5,
  abilityScores: {Ability.wisdom: 16, Ability.dexterity: 8},
  maxHp: 38,
  armorClass: 18,
  skills: {
    Skill.perception: Proficiency.expertise,
    Skill.insight: Proficiency.proficient,
  },
);

/// Aria, Kämpferin 1 (Übungsbonus +2): GE 14, ungeübt in Wahrnehmung.
final aria = Character(
  id: 2,
  name: 'Aria',
  abilityScores: {Ability.dexterity: 14},
  maxHp: 12,
  armorClass: 16,
  skills: {Skill.stealth: Proficiency.proficient},
);

class Scene {
  Scene({List<int> faces = const [], Ruleset ruleset = Ruleset.dnd2014}) {
    settings.setRuleset(ruleset);
    checks = AbilityCheckService(
      log: log,
      settings: settings,
      roller: DiceRoller(FixedRandom(faces)),
    );
  }

  final log = InMemoryLogRepository();
  final settings = AppSettings();
  late final AbilityCheckService checks;

  Future<List<AbilityCheckEvent>> logged() async => [
    for (final entry in (await log.entries()).reversed)
      if (entry.event case final AbilityCheckEvent event) event,
  ];
}

void main() {
  group('Probe: Boni', () {
    test('Ein Charakter würfelt mit Attributsmodifikator und Übung bzw. '
        'Expertise; die Herkunft steht im Wurf', () async {
      final scene = Scene(faces: [10, 10]);

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.perception),
        participants: [
          CheckParticipant.character(
            borin,
            const CheckKind.skill(Skill.perception),
          ),
          CheckParticipant.character(
            aria,
            const CheckKind.skill(Skill.perception),
          ),
        ],
      );

      expect(events[0].roll.modifiers, const [
        Modifier('Weisheit', 3),
        Modifier('Expertise', 6),
      ]);
      expect(events[0].roll.total, 19);
      expect(events[1].roll.modifiers, isEmpty);
      expect(events[1].roll.total, 10);
    });

    test(
      'Ein Attributswurf ohne Fertigkeit nutzt nur den Modifikator',
      () async {
        final scene = Scene(faces: [10]);

        final events = await scene.checks.roll(
          check: const CheckKind.ability(Ability.dexterity),
          participants: [
            CheckParticipant.character(
              borin,
              const CheckKind.ability(Ability.dexterity),
            ),
          ],
        );

        expect(events.single.roll.modifiers, const [
          Modifier('Geschicklichkeit', -1),
        ]);
        expect(events.single.skill, isNull);
        expect(events.single.ability, Ability.dexterity);
      },
    );

    test('Ein Monster würfelt mit dem eingetragenen Bonus aus dem '
        'Werteblock', () async {
      final scene = Scene(faces: [10]);
      final goblin = Combatant(name: 'Goblin', armorClass: 15, maxHp: 7);

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.stealth),
        participants: [
          CheckParticipant.combatant(
            goblin,
            const CheckKind.skill(Skill.stealth),
            bonus: 6,
          ),
        ],
      );

      expect(events.single.roll.modifiers, const [Modifier('Heimlichkeit', 6)]);
      expect(events.single.roll.total, 16);
    });
  });

  group('Probe: Würfe', () {
    test('Mit SG: geschafft ab dem SG; natürliche 20 und 1 zählen nicht '
        'besonders', () async {
      final scene = Scene(faces: [1, 20]);

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.perception),
        dc: 10,
        source: ' Falle entdecken ',
        participants: [
          CheckParticipant.character(
            borin,
            const CheckKind.skill(Skill.perception),
          ),
          CheckParticipant(
            name: 'Wache',
            modifiers: const [Modifier('Wahrnehmung', -11)],
          ),
        ],
      );

      expect(events[0].roll.total, 10);
      expect(events[0].success, isTrue);
      expect(events[1].roll.total, 9);
      expect(events[1].success, isFalse);
      expect(events.every((e) => e.dc == 10), isTrue);
      expect(events.every((e) => e.source == 'Falle entdecken'), isTrue);
    });

    test('Ohne SG gibt es kein Ergebnis, nur die Summe', () async {
      final scene = Scene(faces: [12]);

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.stealth),
        participants: [
          CheckParticipant.character(
            aria,
            const CheckKind.skill(Skill.stealth),
          ),
        ],
      );

      expect(events.single.dc, isNull);
      expect(events.single.success, isNull);
      expect(events.single.roll.total, 16);
    });

    test('Vorteil, Nachteil und am Tisch gewürfelte W20 gelten je '
        'Beteiligtem', () async {
      final scene = Scene(faces: [3, 18]);

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.stealth),
        participants: [
          CheckParticipant.character(
            aria,
            const CheckKind.skill(Skill.stealth),
            mode: RollMode.advantage,
          ),
          CheckParticipant.character(
            borin,
            const CheckKind.skill(Skill.stealth),
            manualRoll: 15,
          ),
        ],
      );

      expect(events[0].roll.mode, RollMode.advantage);
      expect(events[0].roll.total, 22);
      expect(events[0].chosenMode, RollMode.advantage);
      expect(events[1].roll.manual, isTrue);
      expect(events[1].roll.total, 14);
    });

    test(
      'Jede Probe steht im Log, in der Reihenfolge der Beteiligten',
      () async {
        final scene = Scene(faces: [10, 11]);

        await scene.checks.roll(
          check: const CheckKind.skill(Skill.stealth),
          participants: [
            CheckParticipant.character(
              aria,
              const CheckKind.skill(Skill.stealth),
            ),
            CheckParticipant.character(
              borin,
              const CheckKind.skill(Skill.stealth),
            ),
          ],
        );

        expect((await scene.logged()).map((e) => e.name), ['Aria', 'Borin']);
      },
    );

    test(
      'Unmögliche Werte werden abgelehnt und nichts landet im Log',
      () async {
        final scene = Scene();

        for (final call in <Future<void> Function()>[
          () => scene.checks.roll(
            check: const CheckKind.skill(Skill.stealth),
            participants: const [],
          ),
          () => scene.checks.roll(
            check: const CheckKind.skill(Skill.stealth),
            dc: 0,
            participants: [CheckParticipant(name: 'Aria', manualRoll: 10)],
          ),
          () => scene.checks.roll(
            check: const CheckKind.skill(Skill.stealth),
            participants: [
              CheckParticipant(name: 'Aria', manualRoll: 10),
              CheckParticipant(name: 'Borin', manualRoll: 21),
            ],
          ),
        ]) {
          await expectLater(call, throwsArgumentError);
        }
        expect(await scene.logged(), isEmpty);
      },
    );
  });

  group('Probe: Zustände und Erschöpfung', () {
    test('Vergiftet gibt Nachteil; mit gewähltem Vorteil hebt es sich '
        'auf', () async {
      final scene = Scene(faces: [15, 4, 9]);
      final poisoned = Combatant(name: 'Goblin', armorClass: 15, maxHp: 7)
        ..conditions.add(ActiveCondition(Condition.poisoned));

      final events = await scene.checks.roll(
        check: const CheckKind.ability(Ability.strength),
        participants: [
          CheckParticipant.combatant(
            poisoned,
            const CheckKind.ability(Ability.strength),
            bonus: 0,
          ),
          CheckParticipant.combatant(
            poisoned,
            const CheckKind.ability(Ability.strength),
            bonus: 0,
            mode: RollMode.advantage,
          ),
        ],
      );

      expect(events[0].roll.mode, RollMode.disadvantage);
      expect(events[0].roll.total, 4);
      expect(events[0].conditionDisadvantages, ['poisoned']);
      expect(events[1].roll.mode, RollMode.normal);
    });

    test(
      'Ein Charakter im Kampf bringt die Zustände seines Kämpfers mit',
      () async {
        final scene = Scene(faces: [15, 4]);
        final combatant = Combatant(name: 'Aria', armorClass: 16, maxHp: 12)
          ..conditions.add(ActiveCondition(Condition.poisoned));

        final events = await scene.checks.roll(
          check: const CheckKind.skill(Skill.stealth),
          participants: [
            CheckParticipant.character(
              aria,
              const CheckKind.skill(Skill.stealth),
              combatant: combatant,
            ),
          ],
        );

        expect(events.single.roll.mode, RollMode.disadvantage);
      },
    );

    test('"Zustände berücksichtigen" aus: kein Nachteil', () async {
      final scene = Scene(faces: [15]);
      final poisoned = Combatant(name: 'Goblin', armorClass: 15, maxHp: 7)
        ..conditions.add(ActiveCondition(Condition.poisoned));

      final events = await scene.checks.roll(
        check: const CheckKind.ability(Ability.strength),
        participants: [
          CheckParticipant.combatant(
            poisoned,
            const CheckKind.ability(Ability.strength),
            bonus: 0,
          ),
        ],
        applyConditions: false,
      );

      expect(events.single.roll.mode, RollMode.normal);
    });

    test('2014: Erschöpfung ab Stufe 1 gibt Nachteil', () async {
      final scene = Scene(faces: [15, 4]);
      final tired = aria.withValues()..exhaustion = 1;

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.stealth),
        participants: [
          CheckParticipant.character(
            tired,
            const CheckKind.skill(Skill.stealth),
          ),
        ],
      );

      expect(events.single.roll.mode, RollMode.disadvantage);
      expect(events.single.disadvantageFromExhaustion, 1);
    });

    test('2024: Erschöpfung zieht 2 je Stufe ab', () async {
      final scene = Scene(faces: [15], ruleset: Ruleset.dnd2024);
      final tired = aria.withValues()..exhaustion = 2;

      final events = await scene.checks.roll(
        check: const CheckKind.skill(Skill.stealth),
        participants: [
          CheckParticipant.character(
            tired,
            const CheckKind.skill(Skill.stealth),
          ),
        ],
      );

      expect(events.single.roll.mode, RollMode.normal);
      expect(
        events.single.roll.modifiers.last,
        const Modifier('Erschöpfung', -4),
      );
      expect(events.single.roll.total, 15);
    });

    test('Hinweise: Verängstigt, Blind und Taub wirken nur je nach Lage', () {
      final scared = Combatant(name: 'Goblin', armorClass: 15, maxHp: 7)
        ..conditions.addAll([
          ActiveCondition(Condition.frightened),
          ActiveCondition(Condition.blinded),
        ]);

      expect(
        CheckParticipant.combatant(
          scared,
          const CheckKind.ability(Ability.wisdom),
          bonus: 0,
        ).hints,
        [
          'Verängstigt: Nachteil, solange die Quelle der Furcht in Sicht ist '
              '(selbst einstellen)',
          'Blind: scheitert automatisch, wenn Sehen nötig ist',
        ],
      );
    });
  });
}
