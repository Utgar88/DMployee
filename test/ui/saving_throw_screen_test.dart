import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/combat/buff.dart';
import 'package:dmployee/combat/combatant.dart';
import 'package:dmployee/combat/condition.dart';
import 'package:dmployee/combat/encounter.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:dmployee/ui/combat_screen.dart';
import 'package:dmployee/ui/saving_throw_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fixed_random.dart';

/// Combat screen with dice showing [faces] in order and Aria (player
/// character, 20 TP; GE +2, WE +1), a Goblin (7 TP; GE +2) and an Oger
/// (59 TP; GE -1), in this order.
class Scene {
  Scene(List<int> faces) {
    encounter = Encounter(log: log, roller: DiceRoller(FixedRandom(faces)));
    aria = encounter.add(
      name: 'Aria',
      armorClass: 16,
      maxHp: 20,
      isPlayer: true,
      saveBonuses: {Ability.dexterity: 2, Ability.wisdom: 1},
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
      saveBonuses: {Ability.dexterity: -1},
    );
  }

  final log = InMemoryLogRepository();
  late final Encounter encounter;
  late final Combatant aria;
  late final Combatant goblin;
  late final Combatant ogre;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: CombatScreen(encounter: encounter)),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the saving throw page from the combat screen.
  Future<void> open(WidgetTester tester) async {
    await pump(tester);
    await tapKey(tester, 'saving-throw');
  }

  Future<List<SavingThrowEvent>> saves() async => [
    for (final entry in (await log.entries()).reversed)
      if (entry.event case final SavingThrowEvent event) event,
  ];
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

/// Picks [condition] in the drop-down for the condition on a failed save.
Future<void> pickCondition(WidgetTester tester, Condition condition) async {
  await tapKey(tester, 'save-condition');
  await tester.tap(find.text(condition.label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('Rettungswurf-Seite: Aufruf', () {
    testWidgets('Der Knopf "Rettungswurf" im Kampf öffnet die Seite', (
      tester,
    ) async {
      await Scene([]).open(tester);

      expect(find.byType(SavingThrowScreen), findsOneWidget);
    });

    testWidgets('Ohne Kämpfer gibt es den Knopf nicht', (tester) async {
      final encounter = Encounter(log: InMemoryLogRepository());
      await tester.pumpWidget(
        MaterialApp(home: CombatScreen(encounter: encounter)),
      );

      expect(find.byKey(const Key('saving-throw')), findsNothing);
    });

    testWidgets('Tote Kämpfer stehen nicht zur Auswahl', (tester) async {
      final scene = Scene([]);
      scene.goblin.isDead = true;
      await scene.open(tester);

      expect(find.byKey(const Key('save-target-0')), findsOneWidget);
      expect(find.byKey(const Key('save-target-1')), findsNothing);
      expect(find.byKey(const Key('save-target-2')), findsOneWidget);
    });
  });

  group('Rettungswurf-Seite: Würfeln', () {
    testWidgets('GE-Rettungswurf SG 15 für zwei Betroffene: Ergebnis im Log '
        'und als letzte Aktion im Kampf', (tester) async {
      final scene = Scene([13, 12]);
      await scene.open(tester);

      await type(tester, 'save-dc', '15');
      await type(tester, 'save-source', 'Falle');
      await tapKey(tester, 'save-target-0');
      await tapKey(tester, 'save-target-1');
      await tapKey(tester, 'save-roll');

      final saves = await scene.saves();
      expect(saves.map((e) => e.name), ['Aria', 'Goblin']);
      expect(saves.map((e) => e.success), [true, false]);
      expect(saves.first.ability, Ability.dexterity);
      expect(find.byType(SavingThrowScreen), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('last-action'))).data,
        'Aria schafft den GE-Rettungswurf gegen Falle mit 15\n'
        'Goblin scheitert am GE-Rettungswurf gegen Falle mit 14',
      );
    });

    testWidgets('Das Attribut lässt sich wählen; die Liste zeigt den Bonus '
        'dafür', (tester) async {
      final scene = Scene([10]);
      await scene.open(tester);

      expect(find.text('GE +2'), findsNWidgets(2));
      await tapKey(tester, 'save-ability-wisdom');
      expect(find.text('WE +1'), findsOneWidget);
      await type(tester, 'save-dc', '11');
      await tapKey(tester, 'save-target-0');
      await tapKey(tester, 'save-roll');

      final save = (await scene.saves()).single;
      expect(save.ability, Ability.wisdom);
      expect(save.roll!.total, 11);
    });

    testWidgets('Am Tisch gewürfelte W20 und Vorteil gelten je '
        'Betroffenem', (tester) async {
      final scene = Scene([4, 17]);
      await scene.open(tester);

      await type(tester, 'save-dc', '15');
      await tapKey(tester, 'save-target-0');
      await tapKey(tester, 'save-target-1');
      await type(tester, 'save-manual-0', '18');
      await tapKey(tester, 'save-mode-1-advantage');
      await tapKey(tester, 'save-roll');

      final saves = await scene.saves();
      expect(saves[0].roll!.manual, isTrue);
      expect(saves[0].roll!.total, 20);
      expect(saves[1].roll!.mode, RollMode.advantage);
      expect(saves[1].roll!.total, 19);
    });

    testWidgets('Deckung gibt es nur bei GE und zählt als Bonus', (
      tester,
    ) async {
      final scene = Scene([10]);
      await scene.open(tester);

      await tapKey(tester, 'save-target-2');
      expect(find.byKey(const Key('save-cover-2-half')), findsOneWidget);
      await tapKey(tester, 'save-ability-strength');
      expect(find.byKey(const Key('save-cover-2-half')), findsNothing);
      await tapKey(tester, 'save-ability-dexterity');
      await tapKey(tester, 'save-cover-2-threeQuarters');
      await type(tester, 'save-dc', '15');
      await tapKey(tester, 'save-roll');

      expect((await scene.saves()).single.roll!.total, 14);
    });

    testWidgets('Für Effekte mit Bonuswürfeln auf Rettungswürfe gibt es ein '
        'Feld für den Wurf am Tisch', (tester) async {
      final scene = Scene([10]);
      await scene.encounter.addBuff(
        scene.aria,
        name: 'Segen',
        saveBonus: Bonus.parse('1d4'),
      );
      await scene.open(tester);

      await tapKey(tester, 'save-target-0');
      await type(tester, 'save-buff-0-0', '3');
      await type(tester, 'save-dc', '15');
      await tapKey(tester, 'save-roll');

      expect((await scene.saves()).single.roll!.total, 15);
    });
  });

  group('Rettungswurf-Seite: Schaden und Zustand', () {
    testWidgets('Schaden 8d6 Feuer: Gescheiterte voll, Geschaffte halb', (
      tester,
    ) async {
      // 8d6 = 27, dann Aria 14 (+2 = 16, geschafft), Oger 10 (-1 = 9).
      final scene = Scene([6, 5, 4, 3, 3, 2, 2, 2, 14, 10]);
      await scene.open(tester);

      await type(tester, 'save-dc', '15');
      await type(tester, 'save-source', 'Feuerball');
      await tapKey(tester, 'save-target-0');
      await tapKey(tester, 'save-target-2');
      await type(tester, 'save-damage', '8W6');
      await type(tester, 'save-damage-type', 'Feuer');
      await tapKey(tester, 'save-roll');

      expect(scene.aria.hp, 7);
      expect(scene.ogre.hp, 32);
      expect((await scene.saves()).first.damageType, 'Feuer');
    });

    testWidgets('Mit "kein Schaden" bleibt ein Erfolg ohne Schaden; '
        'Schaden am Tisch als Summe', (tester) async {
      final scene = Scene([14, 10]);
      await scene.open(tester);

      await type(tester, 'save-dc', '15');
      await tapKey(tester, 'save-target-0');
      await tapKey(tester, 'save-target-2');
      await type(tester, 'save-damage', '3d6');
      await type(tester, 'save-manual-damage', '12');
      await tapKey(tester, 'save-on-success-none');
      await tapKey(tester, 'save-roll');

      expect(scene.aria.hp, 20);
      expect(scene.ogre.hp, 47);
    });

    testWidgets('Wer scheitert, bekommt den gewählten Zustand mit Dauer', (
      tester,
    ) async {
      final scene = Scene([3, 18]);
      await scene.open(tester);

      await tapKey(tester, 'save-ability-wisdom');
      await type(tester, 'save-dc', '13');
      await tapKey(tester, 'save-target-1');
      await tapKey(tester, 'save-target-0');
      await pickCondition(tester, Condition.paralyzed);
      await type(tester, 'save-condition-rounds', '10');
      await tapKey(tester, 'save-roll');

      expect(scene.goblin.hasCondition(Condition.paralyzed), isFalse);
      expect(scene.aria.conditions.single.condition, Condition.paralyzed);
      expect(scene.aria.conditions.single.roundsLeft, 10);
    });
  });

  group('Rettungswurf-Seite: Hinweise und Zustände', () {
    testWidgets('Die Liste nennt, was Zustände bewirken: automatisches '
        'Scheitern und Nachteil', (tester) async {
      final scene = Scene([]);
      await scene.encounter.addCondition(scene.goblin, Condition.paralyzed);
      await scene.encounter.addCondition(scene.ogre, Condition.restrained);
      await scene.open(tester);

      expect(
        find.textContaining('Gelähmt: scheitert automatisch'),
        findsOneWidget,
      );
      expect(find.textContaining('Festgesetzt: Nachteil'), findsOneWidget);
    });

    testWidgets('Mit "Zustände berücksichtigen" aus wird auch ein Gelähmter '
        'gewürfelt', (tester) async {
      final scene = Scene([12]);
      await scene.encounter.addCondition(scene.goblin, Condition.paralyzed);
      await scene.open(tester);

      await type(tester, 'save-dc', '10');
      await tapKey(tester, 'save-target-1');
      await tapKey(tester, 'save-apply-conditions');
      await tapKey(tester, 'save-roll');

      expect((await scene.saves()).single.roll!.total, 14);
    });
  });

  group('Rettungswurf-Seite: Eingaben prüfen', () {
    Future<void> expectRejected(
      WidgetTester tester,
      Scene scene,
      Future<void> Function() fill,
    ) async {
      await scene.open(tester);
      await fill();
      await tapKey(tester, 'save-roll');

      expect(find.byKey(const Key('form-error')), findsOneWidget);
      expect(find.byType(SavingThrowScreen), findsOneWidget);
      expect(await scene.saves(), isEmpty);
    }

    testWidgets('Ohne Betroffene wird nicht gewürfelt', (tester) async {
      await expectRejected(tester, Scene([]), () async {
        await type(tester, 'save-dc', '15');
      });
    });

    testWidgets('Ohne SG wird nicht gewürfelt', (tester) async {
      await expectRejected(tester, Scene([]), () async {
        await tapKey(tester, 'save-target-0');
      });
    });

    testWidgets('Ein Schaden, der kein Würfelausdruck ist, wird '
        'abgelehnt', (tester) async {
      await expectRejected(tester, Scene([]), () async {
        await type(tester, 'save-dc', '15');
        await tapKey(tester, 'save-target-0');
        await type(tester, 'save-damage', 'viel');
      });
    });

    testWidgets('Ein unmöglicher W20 wird abgelehnt', (tester) async {
      await expectRejected(tester, Scene([]), () async {
        await type(tester, 'save-dc', '15');
        await tapKey(tester, 'save-target-0');
        await type(tester, 'save-manual-0', '25');
      });
    });

    testWidgets('Schaden am Tisch ohne Schadenswürfel wird abgelehnt', (
      tester,
    ) async {
      await expectRejected(tester, Scene([]), () async {
        await type(tester, 'save-dc', '15');
        await tapKey(tester, 'save-target-0');
        await type(tester, 'save-manual-damage', '12');
      });
    });
  });
}
