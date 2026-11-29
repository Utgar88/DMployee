import '../characters/ability.dart';
import '../characters/character.dart';
import '../characters/skill.dart';
import '../combat/combatant.dart';
import '../combat/condition.dart';
import '../dice/dice_roller.dart';
import '../dice/modifier.dart';
import '../log/log_event.dart';
import '../log/log_repository.dart';
import '../log/roll_record.dart';
import '../rules/exhaustion_rules.dart';
import '../rules/ruleset.dart';
import '../settings/app_settings.dart';

/// What an ability check is made with: a skill, or an ability alone.
class CheckKind {
  const CheckKind.skill(Skill this.skill) : _ability = null;
  const CheckKind.ability(Ability this._ability) : skill = null;

  /// Null for a check without a skill.
  final Skill? skill;
  final Ability? _ability;

  Ability get ability => skill?.ability ?? _ability!;

  /// `Heimlichkeit` or `Stärke`.
  String get label => skill?.label ?? ability.label;
}

/// Someone making an ability check, with everything the roll needs: the
/// bonus as modifiers with their origin, conditions and exhaustion, and
/// what the game master chose for this roll.
class CheckParticipant {
  CheckParticipant({
    required this.name,
    this.modifiers = const [],
    this.conditions = const [],
    this.exhaustion = 0,
    this.mode = RollMode.normal,
    this.manualRoll,
  });

  /// A stored character: the bonus comes from the sheet. While the
  /// character is in combat, pass its [combatant]; conditions and exhaustion
  /// then come from there.
  factory CheckParticipant.character(
    Character character,
    CheckKind check, {
    Combatant? combatant,
    RollMode mode = RollMode.normal,
    int? manualRoll,
  }) {
    final ability = check.ability;
    final modifier = character.modifier(ability);
    final skill = check.skill;
    final proficiency = skill == null
        ? Proficiency.none
        : character.proficiencyIn(skill);
    final training = proficiency.factor * character.proficiencyBonus;
    return CheckParticipant(
      name: character.name,
      modifiers: [
        if (modifier != 0) Modifier(ability.label, modifier),
        if (training != 0)
          Modifier(
            proficiency == Proficiency.expertise ? 'Expertise' : 'Übung',
            training,
          ),
      ],
      conditions: [
        for (final active in combatant?.conditions ?? const <ActiveCondition>[])
          active.condition,
      ],
      exhaustion: combatant?.exhaustion ?? character.exhaustion,
      mode: mode,
      manualRoll: manualRoll,
    );
  }

  /// A combatant without character sheet, e.g. a monster: the [bonus] is
  /// entered from its stat block.
  factory CheckParticipant.combatant(
    Combatant combatant,
    CheckKind check, {
    required int bonus,
    RollMode mode = RollMode.normal,
    int? manualRoll,
  }) => CheckParticipant(
    name: combatant.name,
    modifiers: [if (bonus != 0) Modifier(check.label, bonus)],
    conditions: [for (final active in combatant.conditions) active.condition],
    exhaustion: combatant.exhaustion,
    mode: mode,
    manualRoll: manualRoll,
  );

  final String name;
  final List<Modifier> modifiers;
  final List<Condition> conditions;
  final int exhaustion;

  /// Advantage or disadvantage the game master chose.
  final RollMode mode;

  /// The d20 rolled at the table; null to let the app roll.
  final int? manualRoll;

  /// Rules for ability checks that depend on the situation, e.g. for
  /// Verängstigt; the game master applies them.
  List<String> get hints => [
    for (final condition in conditions)
      if (condition.checkHint case final hint?) '${condition.label}: $hint',
  ];
}

/// Rolls ability checks, with or without a skill, for one or several
/// participants and writes them to the log. Changes nothing else.
///
/// Vergiftet gives disadvantage; exhaustion gives disadvantage (2014) or −2
/// per level (2024). Rules that depend on the situation (Verängstigt, Blind,
/// Taub) are only [CheckParticipant.hints]. A natural 20 or 1 has no special
/// effect (SRD 5.1 and 5.2.1).
class AbilityCheckService {
  AbilityCheckService({required this._log, this._settings, DiceRoller? roller})
    : _roller = roller ?? DiceRoller();

  final LogRepository _log;
  final AppSettings? _settings;
  final DiceRoller _roller;

  Ruleset get ruleset => _settings?.ruleset ?? Ruleset.standard;

  /// Rolls [check] for all [participants], optionally against [dc], and
  /// returns one logged event per participant, in their order.
  ///
  /// No participants, a [dc] below 1 or an impossible d20 throw an
  /// [ArgumentError] and log nothing.
  Future<List<AbilityCheckEvent>> roll({
    required CheckKind check,
    required List<CheckParticipant> participants,
    int? dc,
    String? source,
    bool applyConditions = true,
  }) async {
    if (participants.isEmpty) {
      throw ArgumentError.value(participants, 'participants', 'empty');
    }
    if (dc != null && dc < 1) {
      throw ArgumentError.value(dc, 'dc', 'must be at least 1');
    }
    for (final participant in participants) {
      final face = participant.manualRoll;
      if (face != null && (face < 1 || face > 20)) {
        throw ArgumentError.value(
          face,
          'manualRoll',
          '${participant.name}: a d20 shows 1 to 20',
        );
      }
    }
    final trimmed = source?.trim();
    final events = [
      for (final participant in participants)
        _roll(
          participant,
          check,
          dc: dc,
          source: trimmed == null || trimmed.isEmpty ? null : trimmed,
          applyConditions: applyConditions,
        ),
    ];
    for (final event in events) {
      await _log.add(event);
    }
    return events;
  }

  AbilityCheckEvent _roll(
    CheckParticipant participant,
    CheckKind check, {
    required int? dc,
    required String? source,
    required bool applyConditions,
  }) {
    final conditionDisadvantages = applyConditions
        ? [
            for (final condition in participant.conditions)
              if (condition.checkDisadvantage) condition.name,
          ]
        : const <String>[];
    final exhausted =
        applyConditions &&
        ruleset.exhaustionDisadvantageOnChecks(participant.exhaustion);
    final penalty = applyConditions
        ? ruleset.exhaustionD20Penalty(participant.exhaustion)
        : 0;
    final hasAdvantage = participant.mode == RollMode.advantage;
    final hasDisadvantage =
        participant.mode == RollMode.disadvantage ||
        conditionDisadvantages.isNotEmpty ||
        exhausted;
    final mode = hasAdvantage == hasDisadvantage
        ? RollMode.normal
        : (hasAdvantage ? RollMode.advantage : RollMode.disadvantage);
    final modifiers = [
      ...participant.modifiers,
      if (penalty != 0) Modifier('Erschöpfung', penalty),
    ];
    final manual = participant.manualRoll;
    final roll = manual != null
        ? RollRecord.manualD20(manual, mode: mode, modifiers: modifiers)
        : RollRecord.fromD20(_roller.rollD20(mode: mode, modifiers: modifiers));
    return AbilityCheckEvent(
      name: participant.name,
      ability: check.ability,
      skill: check.skill,
      dc: dc,
      source: source,
      roll: roll,
      chosenMode: participant.mode,
      conditionDisadvantages: conditionDisadvantages,
      disadvantageFromExhaustion: exhausted ? participant.exhaustion : null,
    );
  }
}
