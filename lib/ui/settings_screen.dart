import 'package:material_ui/material_ui.dart';

import '../rules/ruleset.dart';
import '../settings/app_settings.dart';

/// The app settings, opened from the menu on the left.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          children: [
            _heading(theme, 'Regelwerk'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Gilt überall, wo sich die Regeln unterscheiden, zum '
                'Beispiel bei Rasten.',
              ),
            ),
            RadioGroup<Ruleset>(
              groupValue: settings.ruleset,
              onChanged: (ruleset) {
                if (ruleset != null) settings.setRuleset(ruleset);
              },
              child: Column(
                children: [
                  for (final ruleset in Ruleset.values)
                    RadioListTile<Ruleset>(
                      key: Key('ruleset-${ruleset.id}'),
                      value: ruleset,
                      title: Text(ruleset.label),
                      subtitle: Text(ruleset.description),
                    ),
                ],
              ),
            ),
            _heading(theme, 'Sessions'),
            SwitchListTile(
              key: const Key('daily-sessions'),
              value: settings.dailySessions,
              onChanged: settings.setDailySessions,
              title: const Text('Neue Session an jedem Spieltag'),
              subtitle: const Text(
                'Der erste Eintrag eines Tages beginnt eine neue Session. '
                'Ein Spieltag endet um 6 Uhr früh, damit lange Abende '
                'zusammenbleiben. Aus: Sessions legst du im Log selbst an.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: theme.textTheme.titleSmall?.copyWith(
        color: theme.colorScheme.primary,
      ),
    ),
  );
}
