import 'package:material_ui/material_ui.dart';

import '../characters/ability.dart';
import '../combat/buff.dart';
import '../combat/combatant.dart';
import '../combat/condition.dart';
import '../combat/cover.dart';
import '../combat/damage.dart';
import '../combat/encounter.dart';
import '../dice/dice_expression.dart';
import '../dice/dice_roller.dart';
import '../log/log_event.dart';
import '../rules/exhaustion_rules.dart';
import 'form_widgets.dart';

/// Saving throw of several combatants against a difficulty class, e.g. a
/// dexterity save against Feuerball, with optional damage and a condition
/// for those who fail. All rules live in `Encounter.savingThrow`; this page
/// only collects the input. Closes with the logged events.
class SavingThrowScreen extends StatefulWidget {
  const SavingThrowScreen({super.key, required this.encounter});

  final Encounter encounter;

  @override
  State<SavingThrowScreen> createState() => _SavingThrowScreenState();
}

class _SavingThrowScreenState extends State<SavingThrowScreen> {
  Ability _ability = Ability.dexterity;
  final _dc = TextEditingController();
  final _source = TextEditingController();
  final _damage = TextEditingController();
  final _damageType = TextEditingController();
  final _manualDamage = TextEditingController();
  final _conditionRounds = TextEditingController();
  DamageOnSave _onSuccess = DamageOnSave.half;
  Condition? _condition;
  bool _applyConditions = true;
  bool _busy = false;
  String? _errorText;

  /// Combatants who can save, with their position in the encounter (used
  /// in keys). The dead do not save.
  late final _candidates = [
    for (final (index, combatant) in widget.encounter.combatants.indexed)
      if (!combatant.isDead) (index, combatant),
  ];

  final _selected = <Combatant>{};
  final _modes = <Combatant, RollMode>{};
  final _cover = <Combatant, Cover>{};

  /// d20 rolled at the table, per combatant.
  late final _manualRolls = {
    for (final (_, combatant) in _candidates)
      combatant: TextEditingController(),
  };

  /// Bonus dice of effects on saving throws rolled at the table.
  late final _buffDice = {
    for (final (_, combatant) in _candidates)
      combatant: {
        for (final buff in combatant.buffs)
          if (buff.saveBonus?.isDice ?? false) buff: TextEditingController(),
      },
  };

  @override
  void dispose() {
    for (final controller in [
      _dc,
      _source,
      _damage,
      _damageType,
      _manualDamage,
      _conditionRounds,
      ..._manualRolls.values,
      for (final fields in _buffDice.values) ...fields.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _fail(String message) => setState(() => _errorText = message);

  Future<void> _roll() async {
    final dc = int.tryParse(_dc.text);
    if (dc == null || dc < 1) return _fail('Bitte einen SG ab 1 eintragen.');
    if (_selected.isEmpty) {
      return _fail('Bitte mindestens einen Betroffenen auswählen.');
    }

    DiceExpression? damage;
    if (_damage.text.trim().isNotEmpty) {
      try {
        damage = DiceExpression.parse(_damage.text);
      } on FormatException {
        return _fail('Der Schaden ist kein Würfelausdruck (z. B. 8d6).');
      }
    }
    int? manualDamage;
    if (_manualDamage.text.isNotEmpty) {
      if (damage == null) {
        return _fail('Schaden am Tisch geht nur mit Schadenswürfeln.');
      }
      manualDamage = int.tryParse(_manualDamage.text);
    }
    int? rounds;
    if (_conditionRounds.text.isNotEmpty) {
      rounds = int.tryParse(_conditionRounds.text);
      if (rounds == null || rounds < 1) {
        return _fail('Die Dauer muss mindestens 1 Runde sein.');
      }
    }

    final targets = [
      for (final (_, combatant) in _candidates)
        if (_selected.contains(combatant)) combatant,
    ];
    final manualRolls = <Combatant, int>{};
    for (final target in targets) {
      final text = _manualRolls[target]!.text;
      if (text.isEmpty) continue;
      final face = int.tryParse(text);
      if (face == null || face < 1 || face > 20) {
        return _fail('Ein d20 zeigt 1 bis 20 (${target.name}).');
      }
      manualRolls[target] = face;
    }

    setState(() => _busy = true);
    try {
      final events = await widget.encounter.savingThrow(
        targets: targets,
        ability: _ability,
        dc: dc,
        source: _source.text,
        modes: _modes,
        cover: _cover,
        manualRolls: manualRolls,
        manualBuffRolls: {
          for (final target in targets)
            target: {
              for (final MapEntry(key: buff, value: controller)
                  in _buffDice[target]!.entries)
                buff: ?int.tryParse(controller.text),
            },
        },
        damage: damage,
        damageType: _damageType.text,
        onSuccess: _onSuccess,
        manualDamage: manualDamage,
        conditionOnFailure: _condition,
        conditionRounds: _condition == null ? null : rounds,
        applyConditions: _applyConditions,
      );
      if (mounted) Navigator.pop<List<SavingThrowEvent>>(context, events);
    } on ArgumentError {
      setState(() {
        _busy = false;
        _errorText =
            'Ein eingetragener Wert ist mit diesen Würfeln nicht möglich.';
      });
    }
  }

  /// What conditions, exhaustion and effects mean for [combatant]'s save on
  /// the chosen ability.
  List<String> _notes(Combatant combatant) {
    final ruleset = widget.encounter.ruleset;
    return [
      for (final active in combatant.conditions)
        if (active.condition.failedSaves.contains(_ability))
          '${active.condition.label}: scheitert automatisch'
        else if (active.condition.saveDisadvantage.contains(_ability))
          '${active.condition.label}: Nachteil',
      if (combatant.isDown &&
          Condition.unconscious.failedSaves.contains(_ability))
        'Am Boden (bewusstlos): scheitert automatisch',
      if (combatant.exhaustion > 0)
        if (ruleset.exhaustionDisadvantageOnAttacksAndSaves(
          combatant.exhaustion,
        ))
          'Erschöpft (Stufe ${combatant.exhaustion}): Nachteil'
        else if (ruleset.exhaustionD20Penalty(combatant.exhaustion)
            case final penalty when penalty != 0)
          'Erschöpft (Stufe ${combatant.exhaustion}): −${-penalty}',
      for (final buff in combatant.buffs)
        if (buff.saveBonus case final bonus?) '${buff.name}: $bonus',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;

    return Scaffold(
      appBar: AppBar(title: const Text('Rettungswurf')),
      body: SafeArea(
        // Not lazy: the form is short enough, and every field stays
        // reachable for focus and scrolling.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Attribut', style: theme.textTheme.titleSmall),
              Wrap(
                spacing: 8,
                children: [
                  for (final ability in Ability.values)
                    ChoiceChip(
                      key: Key('save-ability-${ability.name}'),
                      label: Text(ability.short),
                      tooltip: ability.label,
                      selected: _ability == ability,
                      onSelected: (_) => setState(() => _ability = ability),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: inputField(
                      'save-dc',
                      'SG',
                      _dc,
                      formatters: digitsInput,
                      number: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: inputField(
                      'save-source',
                      'Quelle (optional)',
                      _source,
                      helper: 'z. B. Feuerball, Falle',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Betroffene', style: theme.textTheme.titleSmall),
              Text(
                'Leere d20-Felder würfelt die App. Am Tisch gewürfelte d20 '
                'eintragen, die Boni kommen automatisch dazu.',
                style: small,
              ),
              for (final (index, combatant) in _candidates)
                _buildTarget(index, combatant),
              const SizedBox(height: 16),
              Text('Schaden (optional)', style: theme.textTheme.titleSmall),
              inputField(
                'save-damage',
                'Schadenswürfel',
                _damage,
                helper: 'z. B. 8d6; wird einmal für alle gewürfelt',
              ),
              DamageTypeField(
                fieldKey: 'save-damage-type',
                label: 'Schadensart (optional)',
                controller: _damageType,
                helper: 'z. B. Feuer; nur dann wirken Resistenzen',
              ),
              Text('Bei Erfolg', style: small),
              const SizedBox(height: 4),
              SegmentedButton<DamageOnSave>(
                segments: [
                  for (final choice in DamageOnSave.values)
                    ButtonSegment(
                      value: choice,
                      label: Text(
                        choice.label,
                        key: Key('save-on-success-${choice.name}'),
                      ),
                    ),
                ],
                showSelectedIcon: false,
                selected: {_onSuccess},
                onSelectionChanged: (selection) =>
                    setState(() => _onSuccess = selection.first),
              ),
              const SizedBox(height: 8),
              inputField(
                'save-manual-damage',
                'Schadenswürfel am Tisch (optional)',
                _manualDamage,
                helper: 'Augensumme ohne Schadensbonus',
                formatters: digitsInput,
                number: true,
              ),
              const SizedBox(height: 8),
              Text(
                'Zustand bei Misserfolg (optional)',
                style: theme.textTheme.titleSmall,
              ),
              DropdownButton<Condition?>(
                key: const Key('save-condition'),
                isExpanded: true,
                value: _condition,
                items: [
                  const DropdownMenuItem(child: Text('Kein Zustand')),
                  for (final condition in Condition.values)
                    DropdownMenuItem(
                      value: condition,
                      child: Text(condition.label),
                    ),
                ],
                onChanged: (condition) =>
                    setState(() => _condition = condition),
              ),
              if (_condition != null)
                inputField(
                  'save-condition-rounds',
                  'Dauer in Runden (optional)',
                  _conditionRounds,
                  helper: 'Leer: bis er entfernt wird',
                  formatters: digitsInput,
                  number: true,
                ),
              SwitchListTile(
                key: const Key('save-apply-conditions'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Zustände berücksichtigen'),
                subtitle: const Text(
                  'Automatisches Scheitern und Nachteil aus Zuständen und '
                  'Erschöpfung kommen von selbst dazu',
                ),
                value: _applyConditions,
                onChanged: (value) => setState(() => _applyConditions = value),
              ),
              if (_errorText != null) formError(context, _errorText!),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('save-roll'),
                onPressed: _busy ? null : _roll,
                child: const Text('Würfeln'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTarget(int index, Combatant combatant) {
    final small = Theme.of(context).textTheme.bodySmall;
    final selected = _selected.contains(combatant);
    final bonus = combatant.saveBonus(_ability);

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              key: Key('save-target-$index'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(combatant.name),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${_ability.short} ${formatModifier(bonus)}'),
                  for (final note in _notes(combatant)) Text(note),
                ],
              ),
              value: selected,
              onChanged: (value) => setState(
                () => value ?? false
                    ? _selected.add(combatant)
                    : _selected.remove(combatant),
              ),
            ),
            if (selected) ...[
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
                        key: Key('save-mode-$index-${mode.name}'),
                      ),
                    ),
                ],
                showSelectedIcon: false,
                selected: {_modes[combatant] ?? RollMode.normal},
                onSelectionChanged: (selection) =>
                    setState(() => _modes[combatant] = selection.first),
              ),
              if (_ability == Cover.ability) ...[
                const SizedBox(height: 4),
                SegmentedButton<Cover>(
                  segments: [
                    for (final (cover, label) in [
                      (Cover.none, 'Keine Deckung'),
                      (Cover.half, 'Halb +2'),
                      (Cover.threeQuarters, '¾ +5'),
                    ])
                      ButtonSegment(
                        value: cover,
                        label: Text(
                          label,
                          key: Key('save-cover-$index-${cover.name}'),
                        ),
                      ),
                  ],
                  showSelectedIcon: false,
                  selected: {_cover[combatant] ?? Cover.none},
                  onSelectionChanged: (selection) =>
                      setState(() => _cover[combatant] = selection.first),
                ),
              ],
              const SizedBox(height: 4),
              inputField(
                'save-manual-$index',
                'd20 am Tisch (optional)',
                _manualRolls[combatant]!,
                formatters: digitsInput,
                number: true,
              ),
              for (final (buffIndex, MapEntry(key: buff, value: controller))
                  in _buffDice[combatant]!.entries.indexed)
                inputField(
                  'save-buff-$index-$buffIndex',
                  '${buff.name} (${(buff.saveBonus as Bonus).dice}, optional)',
                  controller,
                  helper: 'Augensumme des Bonuswürfels',
                  formatters: digitsInput,
                  number: true,
                ),
              Text(
                'Deckung und Vorteil hängen von der Lage ab und werden hier '
                'eingestellt.',
                style: small,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}
