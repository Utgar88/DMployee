import 'ruleset.dart';

/// Rules for initiative that differ between the rule books. Initiative is
/// a Dexterity check in both, so everything that affects ability checks
/// affects it too (e.g. Poisoned). Sources: SRD 5.2.1 rules glossary
/// "Incapacitated" (Surprised) and "Invisible" (Surprise); SRD 5.1 has no
/// such rules.
extension InitiativeRules on Ruleset {
  /// Disadvantage on initiative while incapacitated (2024 only).
  bool get incapacitatedDisadvantageOnInitiative => switch (this) {
    Ruleset.dnd2014 => false,
    Ruleset.dnd2024 => true,
  };

  /// Advantage on initiative while invisible (2024 only).
  bool get invisibleAdvantageOnInitiative => switch (this) {
    Ruleset.dnd2014 => false,
    Ruleset.dnd2024 => true,
  };
}
