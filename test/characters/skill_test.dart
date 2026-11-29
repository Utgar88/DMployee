import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/characters/character.dart';
import 'package:dmployee/characters/skill.dart';
import 'package:dmployee/rules/ruleset.dart';
import 'package:flutter_test/flutter_test.dart';

/// Borin, Kleriker 5 (Übungsbonus +3): WE 16 (+3), GE 8 (-1), IN 12 (+1);
/// geübt in Motiv erkennen, Expertise in Wahrnehmung.
Character borin({Map<Skill, Proficiency>? skills}) => Character(
  name: 'Borin',
  level: 5,
  abilityScores: {
    Ability.wisdom: 16,
    Ability.dexterity: 8,
    Ability.intelligence: 12,
  },
  maxHp: 38,
  armorClass: 18,
  skills:
      skills ??
      {
        Skill.insight: Proficiency.proficient,
        Skill.perception: Proficiency.expertise,
      },
);

void main() {
  group('Fertigkeiten', () {
    test('Es gibt die 18 Fertigkeiten des SRD, jede mit ihrem Attribut', () {
      expect(Skill.values, hasLength(18));
      expect(Skill.acrobatics.label, 'Akrobatik');
      expect(Skill.acrobatics.ability, Ability.dexterity);
      expect(Skill.athletics.ability, Ability.strength);
      expect(Skill.perception.label, 'Wahrnehmung');
      expect(Skill.perception.ability, Ability.wisdom);
      expect(Skill.stealth.label, 'Heimlichkeit');
      expect(Skill.persuasion.ability, Ability.charisma);
      expect(Skill.arcana.ability, Ability.intelligence);
      for (final ability in [Ability.constitution]) {
        expect(Skill.values.where((s) => s.ability == ability), isEmpty);
      }
    });

    test('Für die Anzeige gibt es die Fertigkeiten nach dem deutschen '
        'Alphabet; Umlaute zählen wie der Grundbuchstabe', () {
      expect(Skill.alphabetical.map((s) => s.label), [
        'Akrobatik',
        'Arkane Kunde',
        'Athletik',
        'Auftreten',
        'Einschüchtern',
        'Fingerfertigkeit',
        'Geschichte',
        'Heilkunde',
        'Heimlichkeit',
        'Mit Tieren umgehen',
        'Motiv erkennen',
        'Nachforschungen',
        'Naturkunde',
        'Religion',
        'Täuschen',
        'Überlebenskunst',
        'Überzeugen',
        'Wahrnehmung',
      ]);
    });

    test('Ungeübt zählt nur der Modifikator, geübt kommt der Übungsbonus '
        'dazu, Expertise verdoppelt ihn', () {
      final character = borin();

      expect(character.skillBonus(Skill.stealth), -1);
      expect(character.skillBonus(Skill.arcana), 1);
      expect(character.skillBonus(Skill.insight), 6);
      expect(character.skillBonus(Skill.perception), 9);
      expect(character.proficiencyIn(Skill.perception), Proficiency.expertise);
      expect(character.proficiencyIn(Skill.stealth), Proficiency.none);
    });

    test('Ein Attributswurf ohne Fertigkeit nutzt nur den Modifikator', () {
      expect(borin().abilityCheckBonus(Ability.wisdom), 3);
      expect(borin().abilityCheckBonus(Ability.dexterity), -1);
    });

    test('Die passive Wahrnehmung ist 10 plus der Bonus auf Wahrnehmung', () {
      expect(borin().passivePerception(Ruleset.dnd2014), 19);
      expect(borin(skills: const {}).passivePerception(Ruleset.dnd2024), 13);
    });

    test('2014: Erschöpfung gibt Nachteil auf Attributswürfe, die passive '
        'Wahrnehmung sinkt um 5', () {
      final character = borin()..exhaustion = 1;

      expect(character.passivePerception(Ruleset.dnd2014), 14);
    });

    test('2024: Erschöpfung ändert die passive Wahrnehmung nicht', () {
      final character = borin()..exhaustion = 3;

      expect(character.passivePerception(Ruleset.dnd2024), 19);
    });

    test('Fertigkeiten werden gespeichert und geladen', () {
      final restored = Character.fromJson(borin().toJson());

      expect(restored.proficiencyIn(Skill.insight), Proficiency.proficient);
      expect(restored.proficiencyIn(Skill.perception), Proficiency.expertise);
      expect(restored.proficiencyIn(Skill.stealth), Proficiency.none);
    });

    test('Ältere Charaktere ohne Fertigkeiten laden ungeübt', () {
      final json = borin().toJson()..remove('skills');

      final restored = Character.fromJson(json);

      expect(Skill.values.map(restored.proficiencyIn).toSet(), {
        Proficiency.none,
      });
    });

    test('Ein geänderter Bogen ersetzt die Fertigkeiten; ohne Angabe bleiben '
        'sie', () {
      final character = borin();

      expect(
        character.withValues(level: 6).proficiencyIn(Skill.perception),
        Proficiency.expertise,
      );
      final changed = character.withValues(
        skills: {Skill.stealth: Proficiency.proficient},
      );
      expect(changed.proficiencyIn(Skill.stealth), Proficiency.proficient);
      expect(changed.proficiencyIn(Skill.perception), Proficiency.none);
    });
  });
}
