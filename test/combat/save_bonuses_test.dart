import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/characters/character.dart';
import 'package:dmployee/characters/character_repository.dart';
import 'package:dmployee/combat/combatant.dart';
import 'package:dmployee/combat/encounter.dart';
import 'package:dmployee/combat/encounter_store.dart';
import 'package:dmployee/log/log_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Rettungswurf-Boni der Kämpfer', () {
    test('Ein neuer Kämpfer hat auf jedes Attribut +0', () {
      final encounter = Encounter(log: InMemoryLogRepository());

      final goblin = encounter.add(name: 'Goblin', armorClass: 15, maxHp: 7);

      for (final ability in Ability.values) {
        expect(goblin.saveBonus(ability), 0);
      }
    });

    test('Beim Anlegen eingetragene Boni gelten, fehlende Attribute '
        'bleiben bei +0', () {
      final encounter = Encounter(log: InMemoryLogRepository());

      final ogre = encounter.add(
        name: 'Oger',
        armorClass: 11,
        maxHp: 59,
        saveBonuses: {Ability.strength: 4, Ability.intelligence: -3},
      );

      expect(ogre.saveBonus(Ability.strength), 4);
      expect(ogre.saveBonus(Ability.intelligence), -3);
      expect(ogre.saveBonus(Ability.dexterity), 0);
    });

    test('Bearbeiten ersetzt die Boni; ohne Angabe bleiben sie', () {
      final encounter = Encounter(log: InMemoryLogRepository());
      final ogre = encounter.add(
        name: 'Oger',
        armorClass: 11,
        maxHp: 59,
        saveBonuses: {Ability.strength: 4},
      );

      encounter.edit(ogre, name: 'Großer Oger');
      expect(ogre.saveBonus(Ability.strength), 4);

      encounter.edit(ogre, saveBonuses: {Ability.constitution: 3});
      expect(ogre.saveBonus(Ability.constitution), 3);
      expect(ogre.saveBonus(Ability.strength), 0);
    });

    test('Die Boni überstehen Speichern und Laden', () {
      final combatant = Combatant(
        name: 'Oger',
        armorClass: 11,
        maxHp: 59,
        saveBonuses: {Ability.strength: 4, Ability.wisdom: -2},
      );

      final restored = Combatant.fromJson(combatant.toJson());

      expect(restored.saveBonus(Ability.strength), 4);
      expect(restored.saveBonus(Ability.wisdom), -2);
      expect(restored.saveBonus(Ability.charisma), 0);
    });

    test('Ein Kampfstand von vor den Rettungswurf-Boni lädt mit +0', () {
      final json = Combatant(name: 'Goblin', armorClass: 15, maxHp: 7).toJson()
        ..remove('saveBonuses');

      final restored = Combatant.fromJson(json);

      expect(restored.saveBonus(Ability.dexterity), 0);
    });
  });

  group('Rettungswurf-Boni von Charakteren', () {
    late CharacterRepository characters;
    late Encounter encounter;

    setUp(() {
      characters = InMemoryCharacterRepository();
      encounter = Encounter(
        log: InMemoryLogRepository(),
        store: InMemoryEncounterStore(),
        characters: characters,
      );
    });

    /// Aria, Kämpferin 5 (Übungsbonus +3): ST 16, GE 14, KO 14, IN 8;
    /// geübt in ST und KO.
    Future<Character> saveAria() => characters.save(
      Character(
        name: 'Aria',
        characterClass: 'Kämpferin',
        level: 5,
        abilityScores: {
          Ability.strength: 16,
          Ability.dexterity: 14,
          Ability.constitution: 14,
          Ability.intelligence: 8,
        },
        saveProficiencies: {Ability.strength, Ability.constitution},
        maxHp: 44,
        armorClass: 18,
      ),
    );

    test('Ein Charakter im Kampf übernimmt die Rettungswürfe seines Bogens '
        '(Modifikator plus Übungsbonus, wenn geübt)', () async {
      final aria = await saveAria();

      final combatant = encounter.addCharacter(aria);

      expect(combatant.saveBonus(Ability.strength), 6);
      expect(combatant.saveBonus(Ability.dexterity), 2);
      expect(combatant.saveBonus(Ability.constitution), 5);
      expect(combatant.saveBonus(Ability.intelligence), -1);
      expect(combatant.saveBonus(Ability.wisdom), 0);
    });

    test('Ein Charakter, der schon vor den Rettungswurf-Boni im Kampf war, '
        'bekommt sie beim Laden des Kampfstands von seinem Bogen', () async {
      final aria = await saveAria();
      final store = InMemoryEncounterStore();
      final old = Combatant(
        name: 'Aria',
        armorClass: 18,
        maxHp: 44,
        isPlayer: true,
      )..characterId = aria.id;
      await store.save({
        'round': 0,
        'current': null,
        'combatants': [old.toJson()..remove('saveBonuses')],
      });

      final loaded = await Encounter.load(
        log: InMemoryLogRepository(),
        store: store,
        characters: characters,
      );

      final combatant = loaded.combatants.single;
      expect(combatant.saveBonus(Ability.strength), 6);
      expect(combatant.saveBonus(Ability.dexterity), 2);
    });

    test('Ein geänderter Bogen ändert die Rettungswürfe im Kampf', () async {
      final aria = await saveAria();
      final combatant = encounter.addCharacter(aria);

      final changed = aria.withValues(saveProficiencies: {Ability.dexterity});
      encounter.applyCharacter(changed);

      expect(combatant.saveBonus(Ability.strength), 3);
      expect(combatant.saveBonus(Ability.dexterity), 5);
    });
  });
}
