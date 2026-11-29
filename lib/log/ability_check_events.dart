part of 'log_event.dart';

/// An ability check of one creature, with or without a skill, optionally
/// against a difficulty class.
class AbilityCheckEvent extends LogEvent {
  const AbilityCheckEvent({
    required this.name,
    required this.ability,
    required this.roll,
    this.skill,
    this.dc,
    this.source,
    this.chosenMode = RollMode.normal,
    this.conditionDisadvantages = const [],
    this.disadvantageFromExhaustion,
  });

  factory AbilityCheckEvent.fromJson(Map<String, Object?> json) {
    return AbilityCheckEvent(
      name: json['name']! as String,
      ability: Ability.values.byName(json['ability']! as String),
      skill: Skill.fromName(json['skill']),
      dc: json['dc'] as int?,
      source: json['source'] as String?,
      roll: _roll(json['roll']),
      chosenMode:
          RollMode.values.asNameMap()[json['chosenMode']] ?? RollMode.normal,
      conditionDisadvantages: [
        for (final name in json['conditionDisadvantages'] as List? ?? const [])
          name as String,
      ],
      disadvantageFromExhaustion: json['disadvantageFromExhaustion'] as int?,
    );
  }

  static const typeName = 'abilityCheck';

  final String name;
  final Ability ability;

  /// Null for a check without a skill.
  final Skill? skill;

  /// Difficulty class; null if the total is all that counts.
  final int? dc;

  /// What the check was for, e.g. `Schloss knacken`.
  final String? source;
  final RollRecord roll;

  /// What the game master selected for the roll.
  final RollMode chosenMode;

  /// Names of the `Condition` values that gave disadvantage.
  final List<String> conditionDisadvantages;

  /// Exhaustion level that gave disadvantage; null if none did.
  final int? disadvantageFromExhaustion;

  /// Whether the check met the [dc]; null without one.
  bool? get success => dc == null ? null : roll.total >= dc!;

  @override
  String get type => typeName;

  @override
  Map<String, Object?> toJson() => {
    'name': name,
    'ability': ability.name,
    'skill': ?skill?.name,
    'dc': ?dc,
    'source': ?source,
    'roll': roll.toJson(),
    'chosenMode': chosenMode.name,
    if (conditionDisadvantages.isNotEmpty)
      'conditionDisadvantages': conditionDisadvantages,
    'disadvantageFromExhaustion': ?disadvantageFromExhaustion,
  };
}
