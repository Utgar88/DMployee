import 'package:material_ui/material_ui.dart';

import '../characters/ability.dart';
import '../characters/character.dart';
import '../characters/skill.dart';
import '../checks/ability_check.dart';
import '../combat/combatant.dart';
import '../dice/dice_roller.dart';
import '../log/log_event.dart';
import '../log/log_formatter.dart';
import 'form_widgets.dart';

/// Someone who can make a check on the [AbilityCheckScreen]: a stored
/// character (with its combatant while in combat) or a combatant without
/// sheet, e.g. a monster.
class CheckCandidate {
  const CheckCandidate({this.character, this.combatant})
    : assert(character != null || combatant != null);

  final Character? character;
  final Combatant? combatant;

  String get name => character?.name ?? combatant!.name;
}

/// The checks to choose from: the six abilities, then the skills.
final _kinds = [
  for (final ability in Ability.values) CheckKind.ability(ability),
  for (final skill in Skill.alphabetical) CheckKind.skill(skill),
];

/// `Wahrnehmung (WE)` or `Stärke`.
String checkLabel(CheckKind kind) => switch (kind.skill) {
  final skill? => '${skill.label} (${skill.ability.short})',
  null => kind.ability.label,
};

/// Ability check of one or several participants: a skill or an ability,
/// optionally against a difficulty class. The rules live in
/// [AbilityCheckService]; this page only collects the input. Closes with
/// the logged events.
class AbilityCheckScreen extends StatefulWidget {
  const AbilityCheckScreen({
    super.key,
    required this.checks,
    required this.candidates,
  });

  final AbilityCheckService checks;
  final List<CheckCandidate> candidates;

  @override
  State<AbilityCheckScreen> createState() => _AbilityCheckScreenState();
}

class _AbilityCheckScreenState extends State<AbilityCheckScreen> {
  /// Index into [_kinds]; Wahrnehmung is asked for most often.
  int _kind = _kinds.indexWhere((kind) => kind.skill == Skill.perception);
  final _dc = TextEditingController();
  final _source = TextEditingController();
  final _selected = <int>{};
  final _modes = <int, RollMode>{};
  late final _manual = [
    for (final _ in widget.candidates) TextEditingController(),
  ];

  /// Bonus fields for candidates without a character sheet.
  late final _bonus = [
    for (final _ in widget.candidates) TextEditingController(),
  ];
  bool _applyConditions = true;
  bool _busy = false;
  String? _errorText;

  CheckKind get _check => _kinds[_kind];

  @override
  void dispose() {
    for (final controller in [_dc, _source, ..._manual, ..._bonus]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _fail(String message) => setState(() => _errorText = message);

  /// [candidate] as a participant with the choices made for [index]; null
  /// if a typed value cannot be read.
  CheckParticipant? _participant(int index, CheckCandidate candidate) {
    final manualText = _manual[index].text;
    final manual = manualText.isEmpty ? null : int.tryParse(manualText);
    final mode = _modes[index] ?? RollMode.normal;
    if (candidate.character case final character?) {
      return CheckParticipant.character(
        character,
        _check,
        combatant: candidate.combatant,
        mode: mode,
        manualRoll: manual,
      );
    }
    final bonusText = _bonus[index].text.trim();
    final bonus = bonusText.isEmpty ? 0 : int.tryParse(bonusText);
    if (bonus == null) return null;
    return CheckParticipant.combatant(
      candidate.combatant!,
      _check,
      bonus: bonus,
      mode: mode,
      manualRoll: manual,
    );
  }

  Future<void> _roll() async {
    if (_selected.isEmpty) {
      return _fail('Bitte mindestens einen Beteiligten auswählen.');
    }
    int? dc;
    if (_dc.text.isNotEmpty) {
      dc = int.tryParse(_dc.text);
      if (dc == null || dc < 1) return _fail('Der SG muss mindestens 1 sein.');
    }
    final participants = <CheckParticipant>[];
    for (final (index, candidate) in widget.candidates.indexed) {
      if (!_selected.contains(index)) continue;
      final participant = _participant(index, candidate);
      if (participant == null) {
        return _fail(
          'Der Bonus muss eine Zahl sein, z. B. +3 (${candidate.name}).',
        );
      }
      final face = participant.manualRoll;
      if (face != null && (face < 1 || face > 20)) {
        return _fail('Ein d20 zeigt 1 bis 20 (${candidate.name}).');
      }
      participants.add(participant);
    }

    setState(() => _busy = true);
    final events = await widget.checks.roll(
      check: _check,
      participants: participants,
      dc: dc,
      source: _source.text,
      applyConditions: _applyConditions,
    );
    if (mounted) Navigator.pop<List<AbilityCheckEvent>>(context, events);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Probe')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Probe auf', style: theme.textTheme.titleSmall),
              DropdownButton<int>(
                key: const Key('check-kind'),
                isExpanded: true,
                value: _kind,
                items: [
                  for (final (index, kind) in _kinds.indexed)
                    DropdownMenuItem(
                      value: index,
                      child: Text(checkLabel(kind)),
                    ),
                ],
                onChanged: (index) => setState(() => _kind = index!),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: inputField(
                      'check-dc',
                      'SG (optional)',
                      _dc,
                      formatters: digitsInput,
                      number: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: inputField(
                      'check-source',
                      'Wofür? (optional)',
                      _source,
                      helper: 'z. B. Schloss knacken, Wache',
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Beteiligte',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  TextButton(
                    key: const Key('check-select-all'),
                    onPressed: () => setState(
                      () => _selected.addAll([
                        for (var i = 0; i < widget.candidates.length; i++) i,
                      ]),
                    ),
                    child: const Text('Alle auswählen'),
                  ),
                ],
              ),
              Text(
                'Leere d20-Felder würfelt die App. Am Tisch gewürfelte d20 '
                'eintragen, die Boni kommen automatisch dazu.',
                style: theme.textTheme.bodySmall,
              ),
              for (final (index, candidate) in widget.candidates.indexed)
                _buildCandidate(index, candidate),
              SwitchListTile(
                key: const Key('check-apply-conditions'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Zustände berücksichtigen'),
                subtitle: const Text(
                  'Nachteil aus Zuständen und Erschöpfung kommt von selbst '
                  'dazu',
                ),
                value: _applyConditions,
                onChanged: (value) => setState(() => _applyConditions = value),
              ),
              if (_errorText != null) formError(context, _errorText!),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('check-roll'),
                onPressed: _busy ? null : _roll,
                child: const Text('Würfeln'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCandidate(int index, CheckCandidate candidate) {
    final selected = _selected.contains(index);
    final character = candidate.character;
    final participant = CheckParticipant(
      name: candidate.name,
      conditions: [
        for (final active in candidate.combatant?.conditions ?? const [])
          active.condition,
      ],
    );
    final notes = [
      if (character != null)
        '${_check.label} ${formatModifier(_bonusOf(character))}',
      for (final condition in participant.conditions)
        if (condition.checkDisadvantage) '${condition.label}: Nachteil',
      ...participant.hints,
      if ((candidate.combatant?.exhaustion ?? character?.exhaustion ?? 0)
          case final level when level > 0)
        'Erschöpft (Stufe $level)',
    ];

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              key: Key('check-target-$index'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(candidate.name),
              subtitle: notes.isEmpty
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [for (final note in notes) Text(note)],
                    ),
              value: selected,
              onChanged: (value) => setState(
                () => value ?? false
                    ? _selected.add(index)
                    : _selected.remove(index),
              ),
            ),
            if (selected) ...[
              if (character == null)
                inputField(
                  'check-bonus-$index',
                  'Bonus aus dem Werteblock',
                  _bonus[index],
                  helper: 'z. B. +6; leer = +0',
                  formatters: signedDigitsInput,
                  number: true,
                ),
              SegmentedButton<RollMode>(
                segments: [
                  for (final (mode, label) in [
                    (RollMode.normal, 'Normal'),
                    (RollMode.advantage, 'Vorteil'),
                    (RollMode.disadvantage, 'Nachteil'),
                  ])
                    ButtonSegment(
                      value: mode,
                      label: Text(
                        label,
                        key: Key('check-mode-$index-${mode.name}'),
                      ),
                    ),
                ],
                showSelectedIcon: false,
                selected: {_modes[index] ?? RollMode.normal},
                onSelectionChanged: (selection) =>
                    setState(() => _modes[index] = selection.first),
              ),
              const SizedBox(height: 4),
              inputField(
                'check-manual-$index',
                'd20 am Tisch (optional)',
                _manual[index],
                formatters: digitsInput,
                number: true,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  int _bonusOf(Character character) => switch (_check.skill) {
    final skill? => character.skillBonus(skill),
    null => character.abilityCheckBonus(_check.ability),
  };
}

/// Shows the result lines of [events] in a dialog.
Future<void> showCheckResults(
  BuildContext context,
  List<AbilityCheckEvent> events, {
  LogFormatter formatter = const LogFormatter(),
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Ergebnis'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final event in events)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(formatter.format(event).text),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          key: const Key('check-results-close'),
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
