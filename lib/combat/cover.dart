import '../characters/ability.dart';

/// Cover of a creature against an effect it saves against. It depends on
/// where everyone stands, so the game master sets it. Total cover is left
/// out: such a creature cannot be targeted at all.
enum Cover {
  none('Keine Deckung', 0),
  half('Halbe Deckung', 2),
  threeQuarters('Dreivierteldeckung', 5);

  const Cover(this.label, this.bonus);

  /// German name shown in the app and in the log.
  final String label;

  /// Bonus on dexterity saving throws (and armor class).
  final int bonus;

  /// Cover counts for saving throws on this ability only.
  static const ability = Ability.dexterity;
}
