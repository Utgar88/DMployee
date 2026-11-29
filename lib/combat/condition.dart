import '../characters/ability.dart';
import '../dice/dice_roller.dart';

const _cannotAct = 'kann keine Aktionen ausführen';
const _whileFearInSight =
    'Nachteil, solange die Quelle der Furcht in Sicht ist '
    '(selbst einstellen)';
const _strengthAndDexterity = {Ability.strength, Ability.dexterity};
const _criticalUpClose =
    'Treffer aus höchstens 1,5 m sind kritisch (nicht automatisch)';

/// The conditions of the D&D 5e rules.
///
/// Only effects that hold in every situation are applied by the app:
/// advantage or disadvantage on attack rolls, failed or disadvantaged saving
/// throws, disadvantage on ability checks, effects on initiative, and the
/// damage resistance of petrified creatures. Everything that depends on distance or line of
/// sight is given as a hint, and the game master sets it by hand.
enum Condition {
  blinded(
    'Blind',
    attackerEffect: RollMode.disadvantage,
    targetEffect: RollMode.advantage,
    checkHint: 'scheitert automatisch, wenn Sehen nötig ist',
  ),
  charmed('Bezaubert', attackerHint: 'kann den Bezaubernden nicht angreifen'),
  deafened('Taub', checkHint: 'scheitert automatisch, wenn Hören nötig ist'),
  frightened(
    'Verängstigt',
    attackerHint: _whileFearInSight,
    checkHint: _whileFearInSight,
  ),
  grappled('Gepackt'),
  incapacitated('Kampfunfähig', attackerHint: _cannotAct, incapacitates: true),
  invisible(
    'Unsichtbar',
    attackerEffect: RollMode.advantage,
    targetEffect: RollMode.disadvantage,
  ),
  paralyzed(
    'Gelähmt',
    targetEffect: RollMode.advantage,
    failedSaves: _strengthAndDexterity,
    attackerHint: _cannotAct,
    targetHint: _criticalUpClose,
    incapacitates: true,
  ),
  petrified(
    'Versteinert',
    targetEffect: RollMode.advantage,
    failedSaves: _strengthAndDexterity,
    attackerHint: _cannotAct,
    incapacitates: true,
  ),
  poisoned(
    'Vergiftet',
    attackerEffect: RollMode.disadvantage,
    checkDisadvantage: true,
  ),
  prone(
    'Liegend',
    attackerEffect: RollMode.disadvantage,
    targetHint:
        'Vorteil aus höchstens 1,5 m, sonst Nachteil (selbst einstellen)',
  ),
  restrained(
    'Festgesetzt',
    attackerEffect: RollMode.disadvantage,
    targetEffect: RollMode.advantage,
    saveDisadvantage: {Ability.dexterity},
  ),
  stunned(
    'Betäubt',
    targetEffect: RollMode.advantage,
    failedSaves: _strengthAndDexterity,
    attackerHint: _cannotAct,
    incapacitates: true,
  ),
  unconscious(
    'Bewusstlos',
    targetEffect: RollMode.advantage,
    failedSaves: _strengthAndDexterity,
    attackerHint: _cannotAct,
    targetHint: _criticalUpClose,
    incapacitates: true,
  );

  const Condition(
    this.label, {
    this.attackerEffect,
    this.targetEffect,
    this.attackerHint,
    this.targetHint,
    this.failedSaves = const {},
    this.saveDisadvantage = const {},
    this.checkDisadvantage = false,
    this.checkHint,
    this.incapacitates = false,
  });

  /// German name shown in the app.
  final String label;

  /// Advantage or disadvantage on attack rolls made by a creature with
  /// this condition; null if there is none.
  final RollMode? attackerEffect;

  /// Advantage or disadvantage on attack rolls made against a creature
  /// with this condition; null if there is none.
  final RollMode? targetEffect;

  /// Rule for attacking with this condition that the app does not apply.
  final String? attackerHint;

  /// Rule for attacks against this condition that the app does not apply.
  final String? targetHint;

  /// Saving throws on these abilities fail without a roll.
  final Set<Ability> failedSaves;

  /// Saving throws on these abilities have disadvantage.
  final Set<Ability> saveDisadvantage;

  /// Disadvantage on every ability check, including initiative.
  final bool checkDisadvantage;

  /// Rule for ability checks that the app does not apply.
  final String? checkHint;

  /// The creature is (also) incapacitated, which matters for initiative
  /// under the 2024 rules.
  final bool incapacitates;

  /// The condition stored under [name], or null for an unknown name.
  static Condition? fromName(Object? name) => values.asNameMap()[name];
}

/// A condition a combatant currently has.
class ActiveCondition {
  ActiveCondition(this.condition, {this.roundsLeft});

  /// Restores a condition saved with [toJson]; null for an unknown one.
  static ActiveCondition? fromJson(Map<String, Object?> json) {
    final condition = Condition.fromName(json['condition']);
    if (condition == null) return null;
    return ActiveCondition(condition, roundsLeft: json['roundsLeft'] as int?);
  }

  final Condition condition;

  /// Turns of the combatant until the condition ends; null if it lasts
  /// until it is removed.
  int? roundsLeft;

  Map<String, Object?> toJson() => {
    'condition': condition.name,
    'roundsLeft': roundsLeft,
  };
}
