import 'package:dmployee/characters/ability.dart';
import 'package:dmployee/combat/damage.dart';
import 'package:dmployee/dice/dice_roller.dart';
import 'package:dmployee/dice/modifier.dart';
import 'package:dmployee/log/log_event.dart';
import 'package:dmployee/log/log_formatter.dart';
import 'package:dmployee/log/roll_record.dart';
import 'package:flutter_test/flutter_test.dart';

const formatter = LogFormatter();

/// A dexterity save with +2 against DC 15.
RollRecord dexSave(List<int> rolls, {RollMode mode = RollMode.normal}) =>
    RollRecord(
      count: 1,
      sides: 20,
      rolls: rolls,
      mode: mode,
      modifiers: const [Modifier('Rettungswurf GE', 2)],
    );

/// Fireball damage: 8d6 showing 28.
final fireball = RollRecord(
  count: 8,
  sides: 6,
  rolls: const [6, 5, 4, 3, 3, 3, 2, 2],
);

List<String> detailsOf(LogEvent event, String spanText) => formatter
    .format(event)
    .spans
    .firstWhere((span) => span.text == spanText)
    .details;

void main() {
  group('Log: Rettungswurf gegen SG', () {
    test('Ein geschaffter Rettungswurf ohne Schaden nennt Attribut, Quelle '
        'und Ergebnis', () {
      final event = SavingThrowEvent(
        name: 'Aria',
        ability: Ability.wisdom,
        dc: 13,
        success: true,
        roll: dexSave([14]),
        source: 'Person festhalten',
      );

      expect(
        formatter.format(event).text,
        'Aria schafft den WE-Rettungswurf gegen Person festhalten mit 16',
      );
    });

    test('Ein gescheiterter Rettungswurf ohne Quelle', () {
      final event = SavingThrowEvent(
        name: 'Goblin',
        ability: Ability.constitution,
        dc: 12,
        success: false,
        roll: dexSave([5]),
      );

      expect(
        formatter.format(event).text,
        'Goblin scheitert am KO-Rettungswurf mit 7',
      );
    });

    test('Die Details zum Wurf nennen Würfel, Modifier und den SG', () {
      final event = SavingThrowEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        dc: 15,
        success: true,
        roll: dexSave([14]),
      );

      expect(detailsOf(event, '16'), [
        '1d20: 14',
        '+2 Rettungswurf GE',
        'Summe: 16',
        'Geschafft gegen SG 15',
      ]);
    });

    test('Die Details nennen, woher Vorteil und Nachteil kamen', () {
      final event = SavingThrowEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        dc: 15,
        success: false,
        roll: dexSave([12, 4], mode: RollMode.disadvantage),
        chosenMode: RollMode.advantage,
        conditionDisadvantages: const ['restrained'],
        disadvantageFromExhaustion: 3,
      );

      expect(detailsOf(event, '6'), [
        '1d20 mit Nachteil: 12 | 4 → 4',
        '+2 Rettungswurf GE',
        'Summe: 6',
        'Vorteil: von der Spielleitung gewählt',
        'Nachteil: Aria ist festgesetzt',
        'Nachteil: erschöpft (Stufe 3)',
        'Vorteil und Nachteil heben sich auf',
        'Gescheitert gegen SG 15',
      ]);
    });

    test('Ein automatisch gescheiterter Rettungswurf nennt den Zustand als '
        'Grund', () {
      final event = SavingThrowEvent(
        name: 'Goblin',
        ability: Ability.dexterity,
        dc: 15,
        success: false,
        autoFailCondition: 'paralyzed',
      );

      expect(
        formatter.format(event).text,
        'Goblin scheitert automatisch am GE-Rettungswurf',
      );
      expect(detailsOf(event, 'automatisch'), [
        'Goblin ist gelähmt: ST- und GE-Rettungswürfe scheitern automatisch',
      ]);
    });

    test('Gescheitert mit Schaden: voller Schaden mit Schadenswurf in den '
        'Details', () {
      final event = SavingThrowEvent(
        name: 'Goblin',
        ability: Ability.dexterity,
        dc: 15,
        success: false,
        roll: dexSave([5]),
        source: 'Feuerball',
        damageType: 'Feuer',
        damageRoll: fireball,
        onSuccess: DamageOnSave.half,
        damage: 28,
      );

      expect(
        formatter.format(event).text,
        'Goblin scheitert am GE-Rettungswurf gegen Feuerball mit 7 '
        'und erleidet 28 Schaden',
      );
      expect(detailsOf(event, '28'), [
        'Schaden (Feuer):',
        '8d6: 6 + 5 + 4 + 3 + 3 + 3 + 2 + 2 = 28',
        'Summe: 28',
      ]);
    });

    test('Geschafft mit halbem Schaden: abgerundet, danach die Resistenz, '
        'temporäre TP in den Details', () {
      final event = SavingThrowEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        dc: 15,
        success: true,
        roll: dexSave([16]),
        damageType: 'Feuer',
        damageRoll: RollRecord(count: 1, sides: 6, rolls: const [5]),
        onSuccess: DamageOnSave.half,
        damage: 1,
        damageEffect: DamageEffect.resistance,
        tempHpAbsorbed: 1,
      );

      expect(
        formatter.format(event).text,
        'Aria schafft den GE-Rettungswurf mit 18 und erleidet 1 Schaden '
        '(Resistenz)',
      );
      expect(detailsOf(event, '1'), [
        'Schaden (Feuer):',
        '1d6: 5',
        'Summe: 5',
        'Rettungswurf geschafft, halber Schaden: 5 → 2',
        'Resistenz gegen Feuer: 2 → 1',
        'Von temporären TP abgefangen: 1',
      ]);
    });

    test('Geschafft bei "kein Schaden": die Zeile sagt "keinen Schaden"', () {
      final event = SavingThrowEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        dc: 15,
        success: true,
        roll: dexSave([16]),
        damageRoll: fireball,
        onSuccess: DamageOnSave.none,
      );

      expect(
        formatter.format(event).text,
        'Aria schafft den GE-Rettungswurf mit 18 und erleidet keinen Schaden',
      );
    });

    test('Schaden ohne Schadensart: die Details sagen nur "Schaden"', () {
      final event = SavingThrowEvent(
        name: 'Goblin',
        ability: Ability.strength,
        dc: 10,
        success: false,
        roll: dexSave([3]),
        damageRoll: RollRecord(count: 1, sides: 6, rolls: const [4]),
        onSuccess: DamageOnSave.half,
        damage: 4,
      );

      expect(detailsOf(event, '4').first, 'Schaden:');
    });

    test('Rettungswurf-Einträge werden gespeichert und geladen', () {
      final event = SavingThrowEvent(
        name: 'Aria',
        ability: Ability.dexterity,
        dc: 15,
        success: true,
        roll: dexSave([16, 3], mode: RollMode.advantage),
        source: 'Feuerball',
        chosenMode: RollMode.advantage,
        conditionDisadvantages: const ['restrained'],
        disadvantageFromExhaustion: 3,
        damageType: 'Feuer',
        damageRoll: fireball,
        onSuccess: DamageOnSave.half,
        damage: 7,
        damageEffect: DamageEffect.resistance,
        tempHpAbsorbed: 2,
      );

      final restored =
          LogEvent.fromJson(event.type, event.toJson()) as SavingThrowEvent;

      expect(restored.name, 'Aria');
      expect(restored.ability, Ability.dexterity);
      expect(restored.dc, 15);
      expect(restored.success, isTrue);
      expect(restored.roll!.total, 18);
      expect(restored.source, 'Feuerball');
      expect(restored.chosenMode, RollMode.advantage);
      expect(restored.conditionDisadvantages, ['restrained']);
      expect(restored.disadvantageFromExhaustion, 3);
      expect(restored.damageType, 'Feuer');
      expect(restored.damageRoll!.total, 28);
      expect(restored.onSuccess, DamageOnSave.half);
      expect(restored.damage, 7);
      expect(restored.damageEffect, DamageEffect.resistance);
      expect(restored.tempHpAbsorbed, 2);
      expect(restored.autoFailCondition, isNull);
    });

    test('Ein automatisch gescheiterter Rettungswurf ohne Wurf wird '
        'gespeichert und geladen', () {
      final event = SavingThrowEvent(
        name: 'Goblin',
        ability: Ability.strength,
        dc: 15,
        success: false,
        autoFailCondition: 'stunned',
      );

      final restored =
          LogEvent.fromJson(event.type, event.toJson()) as SavingThrowEvent;

      expect(restored.roll, isNull);
      expect(restored.autoFailCondition, 'stunned');
      expect(restored.damageRoll, isNull);
      expect(restored.onSuccess, isNull);
    });
  });
}
