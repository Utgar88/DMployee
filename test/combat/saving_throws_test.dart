import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/combat/buff.dart';
import 'package:dmployee/combat/combatant.dart';
import 'package:dmployee/combat/condition.dart';
import 'package:dmployee/combat/cover.dart';
import 'package:dmployee/combat/damage.dart';
import 'package:dmployee/combat/encounter.dart';
import 'package:dmployee/combat/encounter_store.dart';
import 'package:dmployee/dice/dice_expression.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/dice/modifier.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:dmployee/rules/ruleset.dart';
import 'package:dmployee/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixed_random.dart';

/// An encounter under [ruleset] whose dice show [faces] in order, with
/// the player character Aria (20 TP; Rettungswürfe ST +1, GE +2, KO +3),
/// a Goblin (7 TP; GE +2) and an Oger (59 TP; ST +4, GE -1).
class Scene {
  Scene({List<int> faces = const [], Ruleset ruleset = Ruleset.dnd2014}) {
    settings.setRuleset(ruleset);
    encounter = Encounter(
      log: log,
      store: store,
      settings: settings,
      roller: DiceRoller(FixedRandom(faces)),
    );
    aria = encounter.add(
      name: 'Aria',
      armorClass: 16,
      maxHp: 20,
      isPlayer: true,
      saveBonuses: {
        Ability.strength: 1,
        Ability.dexterity: 2,
        Ability.constitution: 3,
      },
    );
    goblin = encounter.add(
      name: 'Goblin',
      armorClass: 15,
      maxHp: 7,
      saveBonuses: {Ability.dexterity: 2},
    );
    ogre = encounter.add(
      name: 'Oger',
      armorClass: 11,
      maxHp: 59,
      saveBonuses: {Ability.strength: 4, Ability.dexterity: -1},
    );
  }

  final log = InMemoryLogRepository();
  final store = InMemoryEncounterStore();
  final settings = AppSettings();
  late final Encounter encounter;
  late final Combatant aria;
  late final Combatant goblin;
  late final Combatant ogre;

  /// Logged events, oldest first.
  Future<List<LogEvent>> events() async =>
      (await log.entries()).reversed.map((entry) => entry.event).toList();
}

final fireballDice = DiceExpression.parse('8d6');

void main() {
  group('Rettungswurf gegen SG: Würfe', () {
    test('Für jeden Betroffenen wird ein W20 plus Rettungswurf-Bonus '
        'gewürfelt; erreicht die Summe den SG, ist er geschafft', () async {
      final scene = Scene(faces: [13, 12]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin],
        ability: Ability.dexterity,
        dc: 15,
      );

      expect(events, hasLength(2));
      expect(events[0].name, 'Aria');
      expect(events[0].roll!.total, 15);
      expect(events[0].roll!.modifiers, [const Modifier('Rettungswurf GE', 2)]);
      expect(events[0].success, isTrue);
      expect(events[1].name, 'Goblin');
      expect(events[1].roll!.total, 14);
      expect(events[1].success, isFalse);
      expect(events.every((e) => e.dc == 15), isTrue);
      expect(events.every((e) => e.ability == Ability.dexterity), isTrue);
    });

    test('Eine natürliche 20 oder 1 hat keine Sonderwirkung, es zählt nur '
        'die Summe', () async {
      final scene = Scene(faces: [20, 1]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre, scene.aria],
        ability: Ability.dexterity,
        dc: 20,
      );

      // Oger: 20 - 1 = 19 gegen SG 20.
      expect(events[0].success, isFalse);

      final second = Scene(faces: [1]);
      final low = await second.encounter.savingThrow(
        targets: [second.aria],
        ability: Ability.constitution,
        dc: 4,
      );
      // Aria: 1 + 3 = 4 gegen SG 4.
      expect(low.single.success, isTrue);
    });

    test('Ohne Bonus auf das Attribut steht kein Modifier im Wurf', () async {
      final scene = Scene(faces: [11]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.goblin],
        ability: Ability.wisdom,
        dc: 10,
      );

      expect(events.single.roll!.modifiers, isEmpty);
    });

    test('Ein am Tisch gewürfelter W20 gilt nur für diesen Betroffenen und '
        'wird als "von Hand" protokolliert', () async {
      final scene = Scene(faces: [4]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin],
        ability: Ability.dexterity,
        dc: 15,
        manualRolls: {scene.aria: 17},
      );

      expect(events[0].roll!.manual, isTrue);
      expect(events[0].roll!.total, 19);
      expect(events[1].roll!.manual, isFalse);
      expect(events[1].roll!.total, 6);
    });

    test('Vorteil oder Nachteil kann je Betroffenem gewählt werden', () async {
      final scene = Scene(faces: [3, 18, 15, 6]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin],
        ability: Ability.dexterity,
        dc: 12,
        modes: {
          scene.aria: RollMode.advantage,
          scene.goblin: RollMode.disadvantage,
        },
      );

      expect(events[0].roll!.mode, RollMode.advantage);
      expect(events[0].roll!.total, 20);
      expect(events[0].chosenMode, RollMode.advantage);
      expect(events[1].roll!.mode, RollMode.disadvantage);
      expect(events[1].roll!.total, 8);
    });

    test('Jeder Rettungswurf steht mit Quelle im Log, in der Reihenfolge der '
        'Betroffenen', () async {
      final scene = Scene(faces: [13, 12]);

      await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin],
        ability: Ability.wisdom,
        dc: 13,
        source: ' Person festhalten ',
      );

      final events = (await scene.events()).cast<SavingThrowEvent>();
      expect(events.map((e) => e.name), ['Aria', 'Goblin']);
      expect(events.every((e) => e.source == 'Person festhalten'), isTrue);
    });

    test('Unmögliche Werte werden abgelehnt und ändern nichts', () async {
      final scene = Scene();

      for (final call in <Future<void> Function()>[
        () => scene.encounter.savingThrow(
          targets: [scene.aria],
          ability: Ability.dexterity,
          dc: 15,
          manualRolls: {scene.aria: 21},
        ),
        () => scene.encounter.savingThrow(
          targets: const [],
          ability: Ability.dexterity,
          dc: 15,
        ),
        () => scene.encounter.savingThrow(
          targets: [scene.aria],
          ability: Ability.dexterity,
          dc: 0,
        ),
        () => scene.encounter.savingThrow(
          targets: [scene.aria],
          ability: Ability.dexterity,
          dc: 15,
          manualRolls: {scene.aria: 10},
          damage: fireballDice,
          manualDamage: 49,
        ),
      ]) {
        await expectLater(call, throwsArgumentError);
      }
      expect(await scene.events(), isEmpty);
      expect(scene.aria.hp, 20);
    });

    test('Tote Kämpfer machen keine Rettungswürfe', () async {
      final scene = Scene();
      scene.aria.isDead = true;

      await expectLater(
        scene.encounter.savingThrow(
          targets: [scene.aria],
          ability: Ability.dexterity,
          dc: 15,
        ),
        throwsStateError,
      );
      expect(await scene.events(), isEmpty);
    });
  });

  group('Rettungswurf gegen SG: Schaden', () {
    test('Der Schaden wird einmal für alle gewürfelt: voller Schaden bei '
        'Misserfolg, halber (abgerundet) bei Erfolg', () async {
      // 8d6 = 27, dann Oger (GE -1) 10 → 9 gescheitert, Aria 14 → 16
      // geschafft.
      final scene = Scene(faces: [6, 5, 4, 3, 3, 2, 2, 2, 10, 14]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre, scene.aria],
        ability: Ability.dexterity,
        dc: 15,
        source: 'Feuerball',
        damage: fireballDice,
        damageType: 'Feuer',
      );

      expect(events[0].damageRoll!.total, 27);
      expect(events[1].damageRoll!.total, 27);
      expect(events[0].damage, 27);
      expect(scene.ogre.hp, 32);
      expect(events[1].damage, 13);
      expect(scene.aria.hp, 7);
      expect(events.every((e) => e.onSuccess == DamageOnSave.half), isTrue);
      expect(events.every((e) => e.damageType == 'Feuer'), isTrue);
    });

    test('Bei "kein Schaden" bleibt ein geschaffter Rettungswurf ohne '
        'Schaden', () async {
      final scene = Scene(faces: [4, 14]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria],
        ability: Ability.dexterity,
        dc: 15,
        damage: DiceExpression.parse('1d6'),
        onSuccess: DamageOnSave.none,
      );

      expect(events.single.success, isTrue);
      expect(events.single.damage, 0);
      expect(scene.aria.hp, 20);
    });

    test('Resistenz wirkt nach dem Halbieren, Immunität und Anfälligkeit '
        'ebenso', () async {
      // 8d6 = 27; alle drei schaffen den Wurf (halb: 13).
      final scene = Scene(faces: [6, 5, 4, 3, 3, 2, 2, 2, 20, 20, 20]);
      scene.encounter
        ..setDamageTrait(scene.aria, 'Feuer', DamageEffect.resistance)
        ..setDamageTrait(scene.goblin, 'Feuer', DamageEffect.immunity)
        ..setDamageTrait(scene.ogre, 'Feuer', DamageEffect.vulnerability);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin, scene.ogre],
        ability: Ability.dexterity,
        dc: 15,
        damage: fireballDice,
        damageType: 'feuer',
      );

      expect(events[0].damage, 6);
      expect(events[0].damageEffect, DamageEffect.resistance);
      expect(events[1].damage, 0);
      expect(events[1].damageEffect, DamageEffect.immunity);
      expect(events[2].damage, 26);
      expect(events[2].damageEffect, DamageEffect.vulnerability);
    });

    test('Temporäre TP fangen den Schaden zuerst ab', () async {
      final scene = Scene(faces: [6, 1]);
      await scene.encounter.grantTempHp(scene.aria, 4);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria],
        ability: Ability.dexterity,
        dc: 15,
        damage: DiceExpression.parse('1d6'),
      );

      expect(events.single.tempHpAbsorbed, 4);
      expect(scene.aria.tempHp, 0);
      expect(scene.aria.hp, 18);
    });

    test('Ein Schadensbonus im Ausdruck zählt mit und steht als Modifier im '
        'Schadenswurf', () async {
      final scene = Scene(faces: [4, 5, 1]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.dexterity,
        dc: 15,
        damage: DiceExpression.parse('2d10+3'),
      );

      expect(events.single.damageRoll!.modifiers, [
        const Modifier('Schadensbonus', 3),
      ]);
      expect(events.single.damage, 12);
    });

    test('Am Tisch gewürfelter Schaden wird als Summe der Würfel '
        'eingetragen', () async {
      final scene = Scene(faces: [1]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.dexterity,
        dc: 15,
        damage: fireballDice,
        manualDamage: 30,
      );

      expect(events.single.damageRoll!.manual, isTrue);
      expect(events.single.damage, 30);
      expect(scene.ogre.hp, 29);
    });

    test('Ein Monster auf 0 TP geht zu Boden; der Eintrag folgt direkt auf '
        'seinen Rettungswurf', () async {
      final scene = Scene(faces: [6, 5, 4, 3, 3, 2, 2, 2, 1, 1]);

      await scene.encounter.savingThrow(
        targets: [scene.goblin, scene.ogre],
        ability: Ability.dexterity,
        dc: 15,
        damage: fireballDice,
      );

      final events = await scene.events();
      expect(events[0], isA<SavingThrowEvent>());
      expect(events[1], isA<CombatantDownEvent>());
      expect((events[1] as CombatantDownEvent).name, 'Goblin');
      expect((events[2] as SavingThrowEvent).name, 'Oger');
      expect(scene.goblin.hp, 0);
    });

    test('Ein Spielercharakter am Boden ist bewusstlos: GE-Rettungswurf '
        'scheitert automatisch und der Schaden zählt als Fehlschlag beim '
        'Todesrettungswurf', () async {
      final scene = Scene(faces: [3]);
      await scene.encounter.damage(scene.aria, 20);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria],
        ability: Ability.dexterity,
        dc: 15,
        damage: DiceExpression.parse('1d6'),
      );

      expect(events.single.roll, isNull);
      expect(events.single.autoFailCondition, 'unconscious');
      expect(scene.aria.deathSaveFailures, 1);
      expect((await scene.events()).last, isA<DyingDamageEvent>());
    });

    test('Der Kampfstand wird danach gespeichert', () async {
      final scene = Scene(faces: [6, 1]);

      await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.dexterity,
        dc: 15,
        damage: DiceExpression.parse('1d6'),
      );
      await scene.encounter.flush();

      final saved = await scene.store.load();
      final ogre = (saved!['combatants']! as List)[2] as Map;
      expect(ogre['hp'], 53);
    });
  });

  group('Rettungswurf gegen SG: Zustände und Effekte', () {
    for (final condition in [
      Condition.paralyzed,
      Condition.stunned,
      Condition.unconscious,
      Condition.petrified,
    ]) {
      test('${condition.label}: ST- und GE-Rettungswürfe scheitern ohne Wurf, '
          'KO wird normal gewürfelt', () async {
        final scene = Scene(faces: [10]);
        await scene.encounter.addCondition(scene.ogre, condition);

        final strength = await scene.encounter.savingThrow(
          targets: [scene.ogre],
          ability: Ability.strength,
          dc: 5,
        );
        final dexterity = await scene.encounter.savingThrow(
          targets: [scene.ogre],
          ability: Ability.dexterity,
          dc: 5,
        );
        final constitution = await scene.encounter.savingThrow(
          targets: [scene.ogre],
          ability: Ability.constitution,
          dc: 5,
        );

        for (final event in [strength.single, dexterity.single]) {
          expect(event.success, isFalse);
          expect(event.roll, isNull);
          expect(event.autoFailCondition, condition.name);
        }
        expect(constitution.single.roll!.total, 10);
        expect(constitution.single.success, isTrue);
      });
    }

    test('Festgesetzt gibt Nachteil auf GE-Rettungswürfe, nicht auf '
        'ST', () async {
      final scene = Scene(faces: [15, 4, 9]);
      await scene.encounter.addCondition(scene.ogre, Condition.restrained);

      final dexterity = await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.dexterity,
        dc: 10,
      );
      final strength = await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.strength,
        dc: 10,
      );

      expect(dexterity.single.roll!.mode, RollMode.disadvantage);
      expect(dexterity.single.roll!.total, 3);
      expect(dexterity.single.conditionDisadvantages, ['restrained']);
      expect(strength.single.roll!.mode, RollMode.normal);
      expect(strength.single.conditionDisadvantages, isEmpty);
    });

    test('Gewählter Vorteil und Nachteil durch Festgesetzt heben sich '
        'auf', () async {
      final scene = Scene(faces: [8]);
      await scene.encounter.addCondition(scene.ogre, Condition.restrained);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.dexterity,
        dc: 10,
        modes: {scene.ogre: RollMode.advantage},
      );

      expect(events.single.roll!.mode, RollMode.normal);
      expect(events.single.chosenMode, RollMode.advantage);
    });

    test('Mit "Zustände berücksichtigen" aus gibt es weder automatisches '
        'Scheitern noch Nachteil', () async {
      final scene = Scene(faces: [12, 12]);
      await scene.encounter.addCondition(scene.ogre, Condition.paralyzed);
      await scene.encounter.addCondition(scene.goblin, Condition.restrained);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre, scene.goblin],
        ability: Ability.dexterity,
        dc: 10,
        applyConditions: false,
      );

      expect(events[0].roll!.total, 11);
      expect(events[0].autoFailCondition, isNull);
      expect(events[1].roll!.mode, RollMode.normal);
    });

    test('Effekte mit Rettungswurfbonus zählen mit; Bonuswürfel kommen vor '
        'dem W20 und sind von Hand eintragbar', () async {
      final scene = Scene(faces: [3, 10, 10]);
      final bless = await scene.encounter.addBuff(
        scene.aria,
        name: 'Segen',
        saveBonus: Bonus.parse('1d4'),
      );
      await scene.encounter.addBuff(
        scene.goblin,
        name: 'Segen',
        saveBonus: Bonus.parse('1d4'),
      );

      final rolled = await scene.encounter.savingThrow(
        targets: [scene.aria],
        ability: Ability.dexterity,
        dc: 15,
      );
      final typedIn = await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin],
        ability: Ability.dexterity,
        dc: 15,
        manualRolls: {scene.aria: 10, scene.goblin: 10},
        manualBuffRolls: {
          scene.aria: {bless: 4},
          scene.goblin: {scene.goblin.buffs.single: 1},
        },
      );

      expect(rolled.single.roll!.modifiers, [
        const Modifier('Rettungswurf GE', 2),
        const Modifier('Segen (1d4)', 3),
      ]);
      expect(rolled.single.roll!.total, 15);
      expect(
        typedIn[0].roll!.modifiers.last,
        const Modifier('Segen (1d4 von Hand)', 4),
      );
      expect(typedIn[0].roll!.total, 16);
      expect(typedIn[1].roll!.total, 13);
    });

    test(
      '2014: Erschöpfung ab Stufe 3 gibt Nachteil, darunter nicht',
      () async {
        final scene = Scene(faces: [14, 5, 14]);
        await scene.encounter.setExhaustion(scene.aria, 3);
        await scene.encounter.setExhaustion(scene.goblin, 2);

        final events = await scene.encounter.savingThrow(
          targets: [scene.aria, scene.goblin],
          ability: Ability.dexterity,
          dc: 10,
        );

        expect(events[0].roll!.mode, RollMode.disadvantage);
        expect(events[0].disadvantageFromExhaustion, 3);
        expect(events[0].roll!.modifiers, [
          const Modifier('Rettungswurf GE', 2),
        ]);
        expect(events[1].roll!.mode, RollMode.normal);
        expect(events[1].disadvantageFromExhaustion, isNull);
      },
    );

    test('2024: Erschöpfung zieht 2 je Stufe ab, ohne Nachteil', () async {
      final scene = Scene(faces: [14], ruleset: Ruleset.dnd2024);
      await scene.encounter.setExhaustion(scene.aria, 3);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria],
        ability: Ability.dexterity,
        dc: 10,
      );

      expect(events.single.roll!.mode, RollMode.normal);
      expect(events.single.roll!.modifiers, [
        const Modifier('Rettungswurf GE', 2),
        const Modifier('Erschöpfung', -6),
      ]);
      expect(events.single.roll!.total, 10);
      expect(events.single.disadvantageFromExhaustion, isNull);
    });
  });

  group('Rettungswurf gegen SG: Deckung', () {
    test('Halbe Deckung gibt +2, Dreivierteldeckung +5 auf '
        'GE-Rettungswürfe', () async {
      final scene = Scene(faces: [10, 10, 10]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.aria, scene.goblin, scene.ogre],
        ability: Ability.dexterity,
        dc: 15,
        cover: {scene.aria: Cover.half, scene.goblin: Cover.threeQuarters},
      );

      expect(events[0].roll!.modifiers, [
        const Modifier('Rettungswurf GE', 2),
        const Modifier('Halbe Deckung', 2),
      ]);
      expect(events[0].roll!.total, 14);
      expect(
        events[1].roll!.modifiers.last,
        const Modifier('Dreivierteldeckung', 5),
      );
      expect(events[1].roll!.total, 17);
      expect(events[2].roll!.total, 9);
    });

    test('Bei anderen Attributen zählt Deckung nicht', () async {
      final scene = Scene(faces: [10]);

      final events = await scene.encounter.savingThrow(
        targets: [scene.ogre],
        ability: Ability.strength,
        dc: 15,
        cover: {scene.ogre: Cover.threeQuarters},
      );

      expect(events.single.roll!.modifiers, [
        const Modifier('Rettungswurf ST', 4),
      ]);
    });
  });

  group('Rettungswurf gegen SG: Zustand bei Misserfolg', () {
    test('Wer scheitert, bekommt den Zustand mit Dauer; wer schafft, nicht. '
        'Der Zustand steht direkt nach dem Rettungswurf im Log', () async {
      final scene = Scene(faces: [3, 18]);

      await scene.encounter.savingThrow(
        targets: [scene.goblin, scene.aria],
        ability: Ability.wisdom,
        dc: 13,
        source: 'Person festhalten',
        conditionOnFailure: Condition.paralyzed,
        conditionRounds: 10,
      );

      expect(scene.goblin.hasCondition(Condition.paralyzed), isTrue);
      expect(scene.goblin.conditions.single.roundsLeft, 10);
      expect(scene.aria.hasCondition(Condition.paralyzed), isFalse);
      final events = await scene.events();
      expect(events[0], isA<SavingThrowEvent>());
      expect(events[1], isA<ConditionEvent>());
      expect((events[1] as ConditionEvent).name, 'Goblin');
      expect((events[1] as ConditionEvent).rounds, 10);
      expect(events[2], isA<SavingThrowEvent>());
      expect(events, hasLength(3));
    });

    test('Wer durch den Schaden stirbt, bekommt keinen Zustand', () async {
      // 8d6 = 48 ist massiver Schaden für Aria (20 TP).
      final scene = Scene(faces: [6, 6, 6, 6, 6, 6, 6, 6, 2]);

      await scene.encounter.savingThrow(
        targets: [scene.aria],
        ability: Ability.dexterity,
        dc: 15,
        damage: fireballDice,
        conditionOnFailure: Condition.prone,
      );

      expect(scene.aria.isDead, isTrue);
      expect(scene.aria.conditions, isEmpty);
    });

    test('Eine Dauer unter 1 Runde wird abgelehnt und ändert nichts', () async {
      final scene = Scene();

      await expectLater(
        scene.encounter.savingThrow(
          targets: [scene.goblin],
          ability: Ability.wisdom,
          dc: 13,
          conditionOnFailure: Condition.paralyzed,
          conditionRounds: 0,
        ),
        throwsArgumentError,
      );
      expect(await scene.events(), isEmpty);
    });
  });
}
