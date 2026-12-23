import 'dart:convert';

/// Everything that is saved, on this device only.
class Profile {
  int cash = 200, story = 0, ammo = 0, shells = 0, courierRuns = 0;
  int engine = 0, armour = 0, stamina = 0; // garage upgrades, 0..3
  bool pulse = false, scatter = false;
  Set<int> lanterns = {}, ventures = {};
  bool music = true, sfx = true, haptics = true;
  int quality = 1; // 0 low, 1 balanced, 2 high
  bool seenHelp = false;

  int upgradePrice(int level) => const [1500, 4000, 9000][level.clamp(0, 2)];

  String encode() => jsonEncode({
    'v': 1, 'cash': cash, 'story': story, 'ammo': ammo, 'shells': shells,
    'runs': courierRuns, 'engine': engine, 'armour': armour, 'stamina': stamina,
    'pulse': pulse, 'scatter': scatter, 'lanterns': lanterns.toList(),
    'ventures': ventures.toList(), 'music': music, 'sfx': sfx,
    'haptics': haptics, 'quality': quality, 'help': seenHelp,
  });

  /// A damaged or missing save falls back field by field, never throws.
  static Profile decode(String? raw) {
    final p = Profile();
    if (raw == null) return p;
    Object? m;
    try {
      m = jsonDecode(raw);
    } on FormatException {
      return p;
    }
    if (m is! Map) return p;
    final data = m;
    int i(String k, int d, int hi) {
      final v = data[k];
      return v is int ? v.clamp(0, hi) : d;
    }
    bool b(String k, bool d) => data[k] is bool ? data[k] as bool : d;
    Set<int> s(String k, int hi) {
      final v = data[k];
      return v is List ? v.whereType<int>().where((e) => e >= 0 && e < hi).toSet() : {};
    }
    return p
      ..cash = i('cash', 200, 99999999)
      ..story = i('story', 0, 99)
      ..ammo = i('ammo', 0, 999)
      ..shells = i('shells', 0, 999)
      ..courierRuns = i('runs', 0, 999999)
      ..engine = i('engine', 0, 3)
      ..armour = i('armour', 0, 3)
      ..stamina = i('stamina', 0, 3)
      ..pulse = b('pulse', false)
      ..scatter = b('scatter', false)
      ..lanterns = s('lanterns', 20)
      ..ventures = s('ventures', 9)
      ..music = b('music', true)
      ..sfx = b('sfx', true)
      ..haptics = b('haptics', true)
      ..quality = i('quality', 1, 2)
      ..seenHelp = b('help', false);
  }
}
