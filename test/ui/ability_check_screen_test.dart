import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/characters/character.dart';
import 'package:dmployee/characters/character_repository.dart';
import 'package:dmployee/characters/skill.dart';
import 'package:dmployee/checks/ability_check.dart';
import 'package:dmployee/combat/condition.dart';
import 'package:dmployee/combat/encounter.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:dmployee/ui/ability_check_screen.dart';
import 'package:dmployee/ui/characters_screen.dart';
import 'package:dmployee/ui/combat_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fixed_random.dart';

/// Aria (Stufe 1, GE 14, geübt in Heimlichkeit) and Borin (Stufe 5, WE 16,
/// Expertise in Wahrnehmung) are stored; the list sorts them by name.
class Scene {
  Scene(List<int> faces) {
    checks = AbilityCheckService(
      log: log,
      roller: DiceRoller(FixedRandom(faces)),
    );
  }

  final log = InMemoryLogRepository();
  final characters = InMemoryCharacterRepository();
  late final encounter = Encounter(log: log, characters: characters);
  late final AbilityCheckService checks;
  late Character aria;
  late Character borin;

  Future<void> saveCharacters() async {
    aria = await characters.save(
      Character(
        name: 'Aria',
        abilityScores: {Ability.dexterity: 14},
        maxHp: 12,
        armorClass: 16,
        skills: {Skill.stealth: Proficiency.proficient},
      ),
    );
    borin = await characters.save(
      Character(
        name: 'Borin',
        level: 5,
        abilityScores: {Ability.wisdom: 16},
        maxHp: 38,
        armorClass: 18,
        skills: {Skill.perception: Proficiency.expertise},
      ),
    );
  }

  /// The character list with the button for checks.
  Future<void> pumpCharacters(WidgetTester tester) async {
    await saveCharacters();
    await tester.pumpWidget(
      MaterialApp(
        home: CharactersScreen(
          characters: characters,
          encounter: encounter,
          checks: checks,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The combat with Aria (character) and a Goblin (monster), in this
  /// order.
  Future<void> pumpCombat(WidgetTester tester) async {
    await saveCharacters();
    encounter
      ..addCharacter(aria)
      ..add(name: 'Goblin', armorClass: 15, maxHp: 7);
    await tester.pumpWidget(
      MaterialApp(
        home: CombatScreen(
          encounter: encounter,
          characters: characters,
          checks: checks,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<AbilityCheckEvent>> logged() async => [
    for (final entry in (await log.entries()).reversed)
      if (entry.event case final AbilityCheckEvent event) event,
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

/// Picks the check called [label] in the drop-down.
Future<void> pickCheck(WidgetTester tester, String label) async {
  await tapKey(tester, 'check-kind');
  // The menu opens at the selected check; scroll it until [label] shows.
  final menu = find.byType(Scrollable).last;
  for (final step in [const Offset(0, 300), const Offset(0, -300)]) {
    for (
      var i = 0;
      i < 10 && find.text(label).hitTestable().evaluate().isEmpty;
      i++
    ) {
      await tester.drag(menu, step);
      await tester.pumpAndSettle();
    }
  }
  await tester.tap(find.text(label).hitTestable().last);
  await tester.pumpAndSettle();
}

void main() {
  group('Probe aus der Charakterliste', () {
    testWidgets('Der Knopf "Probe" öffnet die Seite; Wahrnehmung ist '
        'voreingestellt und jeder zeigt seinen Bonus', (tester) async {
      await Scene([]).pumpCharacters(tester);

      await tapKey(tester, 'ability-check');

      expect(find.byType(AbilityCheckScreen), findsOneWidget);
      expect(find.text('Wahrnehmung (WE)'), findsOneWidget);
      expect(find.text('Wahrnehmung +0'), findsOneWidget);
      expect(find.text('Wahrnehmung +9'), findsOneWidget);
    });

    testWidgets('"Alle auswählen" und Würfeln: das Ergebnis steht in einem '
        'Fenster und im Log', (tester) async {
      final scene = Scene([7, 11]);
      await scene.pumpCharacters(tester);

      await tapKey(tester, 'ability-check');
      await tapKey(tester, 'check-select-all');
      await tapKey(tester, 'check-roll');

      expect((await scene.logged()).map((e) => e.name), ['Aria', 'Borin']);
      expect(find.byType(AbilityCheckScreen), findsNothing);
      expect(
        find.text('Aria würfelt eine Probe auf Wahrnehmung (WE): 7'),
        findsOneWidget,
      );
      expect(
        find.text('Borin würfelt eine Probe auf Wahrnehmung (WE): 20'),
        findsOneWidget,
      );
      await tapKey(tester, 'check-results-close');
      expect(find.byType(CharactersScreen), findsOneWidget);
    });

    testWidgets('Fertigkeit wählen, SG und Quelle eintragen', (tester) async {
      final scene = Scene([12]);
      await scene.pumpCharacters(tester);

      await tapKey(tester, 'ability-check');
      await pickCheck(tester, 'Heimlichkeit (GE)');
      expect(find.text('Heimlichkeit +4'), findsOneWidget);
      await type(tester, 'check-dc', '15');
      await type(tester, 'check-source', 'Wache');
      await tapKey(tester, 'check-target-0');
      await tapKey(tester, 'check-roll');

      final event = (await scene.logged()).single;
      expect(event.skill, Skill.stealth);
      expect(event.dc, 15);
      expect(event.success, isTrue);
      expect(event.source, 'Wache');
    });

    testWidgets('Auch reine Attributswürfe lassen sich wählen', (tester) async {
      final scene = Scene([12]);
      await scene.pumpCharacters(tester);

      await tapKey(tester, 'ability-check');
      await pickCheck(tester, 'Stärke');
      await tapKey(tester, 'check-target-1');
      await tapKey(tester, 'check-roll');

      final event = (await scene.logged()).single;
      expect(event.skill, isNull);
      expect(event.ability, Ability.strength);
    });

    testWidgets('Vorteil und am Tisch gewürfelter d20 je Beteiligtem', (
      tester,
    ) async {
      final scene = Scene([3, 18]);
      await scene.pumpCharacters(tester);

      await tapKey(tester, 'ability-check');
      await tapKey(tester, 'check-target-0');
      await tapKey(tester, 'check-target-1');
      await tapKey(tester, 'check-mode-0-advantage');
      await type(tester, 'check-manual-1', '5');
      await tapKey(tester, 'check-roll');

      final events = await scene.logged();
      expect(events[0].roll.mode, RollMode.advantage);
      expect(events[0].roll.total, 18);
      expect(events[1].roll.manual, isTrue);
      expect(events[1].roll.total, 14);
    });

    testWidgets('Ein Charakter im Kampf bringt seine Zustände mit; die Seite '
        'nennt den Nachteil', (tester) async {
      final scene = Scene([15, 4]);
      await scene.saveCharacters();
      final combatant = scene.encounter.addCharacter(scene.aria);
      await scene.encounter.addCondition(combatant, Condition.poisoned);
      await tester.pumpWidget(
        MaterialApp(
          home: CharactersScreen(
            characters: scene.characters,
            encounter: scene.encounter,
            checks: scene.checks,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'ability-check');
      expect(find.text('Vergiftet: Nachteil'), findsOneWidget);
      await tapKey(tester, 'check-target-0');
      await tapKey(tester, 'check-roll');

      expect((await scene.logged()).single.roll.mode, RollMode.disadvantage);
    });

    testWidgets('Ohne Beteiligte wird nicht gewürfelt', (tester) async {
      final scene = Scene([]);
      await scene.pumpCharacters(tester);

      await tapKey(tester, 'ability-check');
      await tapKey(tester, 'check-roll');

      expect(find.byKey(const Key('form-error')), findsOneWidget);
      expect(await scene.logged(), isEmpty);
    });

    testWidgets('Ein unmöglicher d20 wird abgelehnt', (tester) async {
      final scene = Scene([]);
      await scene.pumpCharacters(tester);

      await tapKey(tester, 'ability-check');
      await tapKey(tester, 'check-target-0');
      await type(tester, 'check-manual-0', '21');
      await tapKey(tester, 'check-roll');

      expect(find.byKey(const Key('form-error')), findsOneWidget);
      expect(await scene.logged(), isEmpty);
    });

    testWidgets('Ohne Proben-Logik gibt es keinen Knopf', (tester) async {
      final scene = Scene([]);
      await tester.pumpWidget(
        MaterialApp(
          home: CharactersScreen(
            characters: scene.characters,
            encounter: scene.encounter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ability-check')), findsNothing);
    });
  });

  group('Probe im Kampf', () {
    testWidgets('Monster bekommen ein Feld für den Bonus aus dem Werteblock, '
        'Charaktere nutzen ihren Bogen; das Ergebnis steht als letzte '
        'Aktion da', (tester) async {
      final scene = Scene([10, 10]);
      await scene.pumpCombat(tester);

      await tapKey(tester, 'ability-check');
      await pickCheck(tester, 'Heimlichkeit (GE)');
      expect(find.byKey(const Key('check-bonus-0')), findsNothing);
      await tapKey(tester, 'check-select-all');
      await type(tester, 'check-bonus-1', '+6');
      await tapKey(tester, 'check-roll');

      final events = await scene.logged();
      expect(events.map((e) => e.roll.total), [14, 16]);
      expect(
        tester.widget<Text>(find.byKey(const Key('last-action'))).data,
        'Aria würfelt eine Probe auf Heimlichkeit (GE): 14\n'
        'Goblin würfelt eine Probe auf Heimlichkeit (GE): 16',
      );
    });

    testWidgets('Ein Bonus, der keine Zahl ist, wird abgelehnt', (
      tester,
    ) async {
      final scene = Scene([]);
      await scene.pumpCombat(tester);

      await tapKey(tester, 'ability-check');
      await tapKey(tester, 'check-target-1');
      await type(tester, 'check-bonus-1', '+-');
      await tapKey(tester, 'check-roll');

      expect(find.byKey(const Key('form-error')), findsOneWidget);
      expect(await scene.logged(), isEmpty);
    });
  });
}
