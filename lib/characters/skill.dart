import 'ability.dart';

/// The 18 skills of the SRD (5.1 and 5.2.1 alike), each with the ability it
/// usually applies to.
enum Skill {
  acrobatics('Akrobatik', Ability.dexterity),
  animalHandling('Mit Tieren umgehen', Ability.wisdom),
  arcana('Arkane Kunde', Ability.intelligence),
  athletics('Athletik', Ability.strength),
  deception('Täuschen', Ability.charisma),
  history('Geschichte', Ability.intelligence),
  insight('Motiv erkennen', Ability.wisdom),
  intimidation('Einschüchtern', Ability.charisma),
  investigation('Nachforschungen', Ability.intelligence),
  medicine('Heilkunde', Ability.wisdom),
  nature('Naturkunde', Ability.intelligence),
  perception('Wahrnehmung', Ability.wisdom),
  performance('Auftreten', Ability.charisma),
  persuasion('Überzeugen', Ability.charisma),
  religion('Religion', Ability.intelligence),
  sleightOfHand('Fingerfertigkeit', Ability.dexterity),
  stealth('Heimlichkeit', Ability.dexterity),
  survival('Überlebenskunst', Ability.wisdom);

  const Skill(this.label, this.ability);

  /// German name shown in the app.
  final String label;
  final Ability ability;

  /// The skill stored under [name], or null for an unknown name.
  static Skill? fromName(Object? name) => values.asNameMap()[name];

  /// All skills in German alphabetical order, for showing them. The
  /// declaration order follows the English names of the SRD.
  static final List<Skill> alphabetical = List.unmodifiable(
    [...values]..sort((a, b) => _sortKey(a.label).compareTo(_sortKey(b.label))),
  );

  /// Umlauts sort like their base letter, as in German dictionaries.
  static String _sortKey(String label) => label
      .toLowerCase()
      .replaceAll('ä', 'a')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ß', 'ss');
}

/// How well a character knows a skill.
enum Proficiency {
  none('ungeübt', 0),
  proficient('geübt', 1),

  /// The proficiency bonus counts twice (SRD 5.2.1 glossary "Expertise";
  /// in 5.1 a class feature with the same effect).
  expertise('Expertise', 2);

  const Proficiency(this.label, this.factor);

  final String label;

  /// How often the proficiency bonus is added.
  final int factor;

  static Proficiency? fromName(Object? name) => values.asNameMap()[name];
}
