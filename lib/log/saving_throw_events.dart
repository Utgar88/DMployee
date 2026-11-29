part of 'log_event.dart';

/// A saving throw of one combatant against a difficulty class, e.g. a
/// dexterity save against Feuerball, and the damage it took from it.
///
/// When several combatants save against the same effect, each gets an event
/// of their own; the damage roll is the same in all of them.
class SavingThrowEvent extends LogEvent {
  const SavingThrowEvent({
    required this.name,
    required this.ability,
    required this.dc,
    required this.success,
    this.roll,
    this.autoFailCondition,
    this.source,
    this.chosenMode = RollMode.normal,
    this.conditionDisadvantages = const [],
    this.disadvantageFromExhaustion,
    this.damageType,
    this.damageRoll,
    this.onSuccess,
    this.damage = 0,
    this.damageEffect,
    this.tempHpAbsorbed = 0,
  });

  factory SavingThrowEvent.fromJson(Map<String, Object?> json) {
    return SavingThrowEvent(
      name: json['name']! as String,
      ability: Ability.values.byName(json['ability']! as String),
      dc: json['dc']! as int,
      success: json['success']! as bool,
      roll: json['roll'] == null ? null : _roll(json['roll']),
      autoFailCondition: json['autoFailCondition'] as String?,
      source: json['source'] as String?,
      chosenMode:
          RollMode.values.asNameMap()[json['chosenMode']] ?? RollMode.normal,
      conditionDisadvantages: [
        for (final name in json['conditionDisadvantages'] as List? ?? const [])
          name as String,
      ],
      disadvantageFromExhaustion: json['disadvantageFromExhaustion'] as int?,
      damageType: json['damageType'] as String?,
      damageRoll: json['damageRoll'] == null ? null : _roll(json['damageRoll']),
      onSuccess: DamageOnSave.fromName(json['onSuccess']),
      damage: json['damage'] as int? ?? 0,
      damageEffect: DamageEffect.fromName(json['damageEffect']),
      tempHpAbsorbed: json['tempHpAbsorbed'] as int? ?? 0,
    );
  }

  static const typeName = 'savingThrow';

  final String name;
  final Ability ability;
  final int dc;
  final bool success;

  /// The d20 roll; null if the combatant failed automatically.
  final RollRecord? roll;

  /// Name of the `Condition` value that made the save fail without a roll,
  /// e.g. `paralyzed`; null if the combatant rolled.
  final String? autoFailCondition;

  /// What the combatant saved against, e.g. `Feuerball`.
  final String? source;

  /// What the game master selected for the roll.
  final RollMode chosenMode;

  /// Names of the `Condition` values that gave disadvantage, e.g.
  /// `restrained` on a dexterity save.
  final List<String> conditionDisadvantages;

  /// Exhaustion level that gave disadvantage; null if none did.
  final int? disadvantageFromExhaustion;

  /// Null for damage without a type, or if there was no damage.
  final String? damageType;

  /// The damage as rolled for everyone; null if the effect dealt none.
  final RollRecord? damageRoll;

  /// What a success does to the damage; null if there was no damage.
  final DamageOnSave? onSuccess;

  /// Damage dealt, after the save and [damageEffect].
  final int damage;

  /// Resistance, vulnerability or immunity against [damageType].
  final DamageEffect? damageEffect;

  /// Part of [damage] taken by temporary hit points.
  final int tempHpAbsorbed;

  /// The damage as rolled; never negative.
  int get rolledDamage {
    final total = damageRoll?.total ?? 0;
    return total < 0 ? 0 : total;
  }

  /// The damage after the saving throw, before [damageEffect].
  int get damageAfterSave => success && onSuccess != null
      ? onSuccess!.apply(rolledDamage)
      : rolledDamage;

  @override
  String get type => typeName;

  @override
  Map<String, Object?> toJson() => {
    'name': name,
    'ability': ability.name,
    'dc': dc,
    'success': success,
    'roll': ?roll?.toJson(),
    'autoFailCondition': ?autoFailCondition,
    'source': ?source,
    'chosenMode': chosenMode.name,
    if (conditionDisadvantages.isNotEmpty)
      'conditionDisadvantages': conditionDisadvantages,
    'disadvantageFromExhaustion': ?disadvantageFromExhaustion,
    'damageType': ?damageType,
    'damageRoll': ?damageRoll?.toJson(),
    'onSuccess': ?onSuccess?.name,
    if (damage > 0) 'damage': damage,
    'damageEffect': ?damageEffect?.name,
    if (tempHpAbsorbed > 0) 'tempHpAbsorbed': tempHpAbsorbed,
  };
}
