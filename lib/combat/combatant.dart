import '../characters/ability.dart';
import 'attack.dart';
import 'buff.dart';
import 'condition.dart';
import 'damage.dart';

/// A participant in an encounter. Characters and monsters will later supply
/// exactly these values.
class Combatant {
  Combatant({
    required this.name,
    required this.armorClass,
    required this.maxHp,
    this.initiativeBonus = 0,
    this.isPlayer = false,
    List<Attack> attacks = const [],
    Map<Ability, int> saveBonuses = const {},
  }) : hp = maxHp,
       attacks = List.of(attacks),
       saveBonuses = _withoutZeros(saveBonuses);

  /// Restores a combatant saved with [toJson].
  factory Combatant.fromJson(Map<String, Object?> json) {
    return Combatant(
        name: json['name']! as String,
        armorClass: json['armorClass']! as int,
        maxHp: json['maxHp']! as int,
        initiativeBonus: json['initiativeBonus']! as int,
        isPlayer: json['isPlayer'] as bool? ?? false,
        attacks: [
          for (final attack in json['attacks']! as List)
            Attack.fromJson((attack as Map).cast<String, Object?>()),
        ],
        // Missing in states saved before saving throw bonuses existed.
        saveBonuses: {
          for (final MapEntry(:key, :value)
              in (json['saveBonuses'] as Map? ?? const {}).entries)
            ?Ability.values.asNameMap()[key]: value as int,
        },
      )
      ..hp = json['hp']! as int
      ..tempHp = json['tempHp'] as int? ?? 0
      ..initiative = json['initiative'] as int?
      ..characterId = json['characterId'] as int?
      // Missing in states saved before death saving throws existed.
      ..deathSaveSuccesses = json['deathSaveSuccesses'] as int? ?? 0
      ..deathSaveFailures = json['deathSaveFailures'] as int? ?? 0
      ..isStable = json['isStable'] as bool? ?? false
      ..isDead = json['isDead'] as bool? ?? false
      ..exhaustion = json['exhaustion'] as int? ?? 0
      ..buffs.addAll([
        for (final buff in json['buffs'] as List? ?? const [])
          Buff.fromJson((buff as Map).cast<String, Object?>()),
      ])
      ..conditions.addAll([
        for (final condition in json['conditions'] as List? ?? const [])
          ?ActiveCondition.fromJson((condition as Map).cast<String, Object?>()),
      ])
      ..damageTraits.addAll({
        for (final MapEntry(:key, :value)
            in (json['damageTraits'] as Map? ?? const {}).entries)
          key as String: ?DamageEffect.fromName(value),
      });
  }

  String name;
  int armorClass;
  int maxHp;

  /// Current hit points, between 0 and [maxHp].
  int hp;

  /// Temporary hit points: a buffer that takes damage before [hp]. Change
  /// them through `Encounter.grantTempHp` and `removeTempHp`.
  int tempHp = 0;
  int initiativeBonus;
  final List<Attack> attacks;

  /// Saving throw bonus per ability, e.g. `{Ability.dexterity: 2}`; abilities
  /// missing here have +0. Change them through `Encounter.edit`; characters
  /// take them from their sheet.
  Map<Ability, int> saveBonuses;

  /// The saving throw bonus on [ability].
  int saveBonus(Ability ability) => saveBonuses[ability] ?? 0;

  static Map<Ability, int> _withoutZeros(Map<Ability, int> bonuses) =>
      Map.unmodifiable({
        for (final MapEntry(:key, :value) in bonuses.entries)
          if (value != 0) key: value,
      });

  /// Replaces all saving throw bonuses; see `Encounter.edit`.
  void replaceSaveBonuses(Map<Ability, int> bonuses) =>
      saveBonuses = _withoutZeros(bonuses);

  /// Initiative total of the running combat; null while no combat runs.
  int? initiative;

  /// The stored character this combatant stands for; null for monsters and
  /// combatants entered directly. Set through `Encounter.addCharacter`.
  int? characterId;

  /// Player characters make death saving throws at 0 hit points; everyone
  /// else is simply out of the fight.
  bool isPlayer;

  /// Death saving throws so far, 0 to 3 each. Reset when the combatant
  /// regains hit points or becomes stable.
  int deathSaveSuccesses = 0;
  int deathSaveFailures = 0;

  /// At 0 hit points but no longer dying; ends when damage is taken.
  bool isStable = false;
  bool isDead = false;

  /// Exhaustion level, 0 to 6. Change it through `Encounter.setExhaustion`;
  /// its effects depend on the ruleset (see `ExhaustionRules`).
  int exhaustion = 0;

  /// Resistance, vulnerability or immunity per damage type, e.g.
  /// `{'Feuer': DamageEffect.resistance}`. Change it through
  /// `Encounter.setDamageTrait`.
  final Map<String, DamageEffect> damageTraits = {};

  /// How this combatant reacts to damage of [type]; null if normally.
  ///
  /// An entry in [damageTraits] decides; without one a petrified combatant
  /// has resistance against all damage.
  DamageEffect? damageEffectFor(String? type) {
    if (type != null) {
      final wanted = normalizeDamageType(type);
      for (final MapEntry(:key, :value) in damageTraits.entries) {
        if (normalizeDamageType(key) == wanted) return value;
      }
    }
    return hasCondition(Condition.petrified) ? DamageEffect.resistance : null;
  }

  /// Conditions the combatant currently has, each at most once. Change
  /// them through `Encounter.addCondition` and `removeCondition`.
  final List<ActiveCondition> conditions = [];

  bool hasCondition(Condition condition) =>
      conditions.any((active) => active.condition == condition);

  /// Effects currently on the combatant. Change them through
  /// `Encounter.addBuff` and `removeBuff`.
  final List<Buff> buffs = [];

  /// [armorClass] plus the armor class bonuses of all [buffs]. This is
  /// what an attack has to reach.
  int get effectiveArmorClass =>
      armorClass + buffs.fold(0, (sum, buff) => sum + buff.armorClassBonus);

  /// At 0 hit points.
  bool get isDown => hp <= 0;

  /// A player character at 0 hit points who still has to make death saving
  /// throws.
  bool get isDying => isPlayer && isDown && !isStable && !isDead;

  /// Whether the combatant gets a turn: everyone standing, plus dying
  /// player characters so they can roll their death saving throw.
  bool get takesTurns => !isDown || isDying;

  Map<String, Object?> toJson() => {
    'name': name,
    'armorClass': armorClass,
    'maxHp': maxHp,
    'hp': hp,
    'tempHp': tempHp,
    'initiativeBonus': initiativeBonus,
    'isPlayer': isPlayer,
    'deathSaveSuccesses': deathSaveSuccesses,
    'deathSaveFailures': deathSaveFailures,
    'isStable': isStable,
    'isDead': isDead,
    'exhaustion': exhaustion,
    'buffs': [for (final buff in buffs) buff.toJson()],
    'conditions': [for (final condition in conditions) condition.toJson()],
    'damageTraits': {
      for (final MapEntry(:key, :value) in damageTraits.entries)
        key: value.name,
    },
    'initiative': initiative,
    'characterId': ?characterId,
    'attacks': [for (final attack in attacks) attack.toJson()],
    'saveBonuses': {
      for (final MapEntry(:key, :value) in saveBonuses.entries) key.name: value,
    },
  };
}
