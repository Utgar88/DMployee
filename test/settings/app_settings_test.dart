import 'package:dmployee/rules/ruleset.dart';
import 'package:dmployee/settings/app_settings.dart';
import 'package:dmployee/settings/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Einstellungen der App', () {
    test('Ohne gespeicherte Wahl gelten die Regeln von 2014', () async {
      final settings = await AppSettings.load(InMemorySettingsRepository());

      expect(settings.ruleset, Ruleset.dnd2014);
    });

    test('Ohne Speicher angelegte Einstellungen nutzen ebenfalls die '
        'Regeln von 2014', () {
      expect(AppSettings().ruleset, Ruleset.dnd2014);
    });

    test('Das gewählte Regelwerk gilt sofort und wird gespeichert', () async {
      final repository = InMemorySettingsRepository();
      final settings = await AppSettings.load(repository);

      await settings.setRuleset(Ruleset.dnd2024);

      expect(settings.ruleset, Ruleset.dnd2024);
      expect(await repository.read('ruleset'), '5e-2024');
    });

    test('Beim nächsten Start ist das gewählte Regelwerk wieder '
        'eingestellt', () async {
      final repository = InMemorySettingsRepository();
      await (await AppSettings.load(repository)).setRuleset(Ruleset.dnd2024);

      final reloaded = await AppSettings.load(repository);

      expect(reloaded.ruleset, Ruleset.dnd2024);
    });

    test('Ein unbekanntes gespeichertes Regelwerk ergibt die Regeln von '
        '2014', () async {
      final repository = InMemorySettingsRepository();
      await repository.write('ruleset', 'unbekannt');

      final settings = await AppSettings.load(repository);

      expect(settings.ruleset, Ruleset.dnd2014);
    });

    test('Wer auf die Einstellungen hört, erfährt vom Wechsel des '
        'Regelwerks', () async {
      final settings = await AppSettings.load(InMemorySettingsRepository());
      var notified = 0;
      settings.addListener(() => notified++);

      await settings.setRuleset(Ruleset.dnd2024);
      await settings.setRuleset(Ruleset.dnd2024);

      expect(notified, 1);
    });
  });

  group('Einstellungen: neue Session je Spieltag', () {
    test('Ohne gespeicherte Wahl beginnt jeder Spieltag eine neue '
        'Session', () async {
      expect(
        (await AppSettings.load(InMemorySettingsRepository())).dailySessions,
        isTrue,
      );
      expect(AppSettings().dailySessions, isTrue);
    });

    test('Ausschalten gilt sofort, wird gespeichert und ist beim nächsten '
        'Start wieder so eingestellt', () async {
      final repository = InMemorySettingsRepository();
      final settings = await AppSettings.load(repository);
      var notified = 0;
      settings.addListener(() => notified++);

      await settings.setDailySessions(false);
      await settings.setDailySessions(false);

      expect(settings.dailySessions, isFalse);
      expect(notified, 1);
      expect(await repository.read('daily_sessions'), 'false');
      expect((await AppSettings.load(repository)).dailySessions, isFalse);
    });

    test(
      'Ein unbekannter gespeicherter Wert ergibt die Voreinstellung',
      () async {
        final repository = InMemorySettingsRepository();
        await repository.write('daily_sessions', 'vielleicht');

        expect((await AppSettings.load(repository)).dailySessions, isTrue);
      },
    );
  });
}
