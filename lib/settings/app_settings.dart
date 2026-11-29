import 'package:flutter/foundation.dart';

import '../rules/ruleset.dart';
import 'settings_repository.dart';

/// The settings that apply to the whole app. Changes take effect at once,
/// are stored and are announced to listeners.
class AppSettings extends ChangeNotifier {
  /// Settings with default values, kept in memory only.
  AppSettings({SettingsRepository? repository})
    : this._(
        repository ?? InMemorySettingsRepository(),
        Ruleset.standard,
        dailySessions: true,
      );

  AppSettings._(
    this._repository,
    this._ruleset, {
    required this._dailySessions,
  });

  static const _rulesetKey = 'ruleset';
  static const _dailySessionsKey = 'daily_sessions';

  /// The settings stored in [repository]; missing or unknown values get
  /// their default.
  static Future<AppSettings> load(SettingsRepository repository) async {
    final ruleset = Ruleset.byId(await repository.read(_rulesetKey));
    final dailySessions = await repository.read(_dailySessionsKey);
    return AppSettings._(
      repository,
      ruleset ?? Ruleset.standard,
      dailySessions: dailySessions != 'false',
    );
  }

  final SettingsRepository _repository;

  Ruleset _ruleset;

  /// The rule book the app follows where the rules differ.
  Ruleset get ruleset => _ruleset;

  Future<void> setRuleset(Ruleset ruleset) async {
    if (ruleset == _ruleset) return;
    _ruleset = ruleset;
    notifyListeners();
    await _repository.write(_rulesetKey, ruleset.id);
  }

  bool _dailySessions;

  /// Whether every play day gets its own session automatically. Off, new
  /// sessions are only started by hand in the log.
  bool get dailySessions => _dailySessions;

  Future<void> setDailySessions(bool value) async {
    if (value == _dailySessions) return;
    _dailySessions = value;
    notifyListeners();
    await _repository.write(_dailySessionsKey, '$value');
  }
}
