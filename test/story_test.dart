import 'package:flutter_test/flutter_test.dart';
import 'package:marjan/sim/missions.dart';
import 'package:marjan/sim/profile.dart';
import 'package:marjan/sim/world.dart';
import 'bot.dart';

/// A bot finishes every mission through ordinary controls, in full traffic.
void main() {
  for (var i = 0; i < story.length; i++) {
    test('mission ${i + 1}: ${story[i].title}', () {
      final fails = <String>[];
      for (var seed = 0; seed < 5; seed++) {
        final p = Profile()
          ..story = i
          ..pulse = i >= 3
          ..ammo = i >= 3 ? 80 : 0;
        final w = World(p, seed: seed);
        final bot = Bot(w);
        for (var t = 0; t < 60 * 420 && p.story == i; t++) {
          bot.tick(1 / 60);
          w.update(1 / 60, bot.c);
          if (w.cues.contains(Cue.fail)) fails.add('${w.banner}: ${w.bannerSub} @${w.time.round()}s step ${w.step}');
          w.cues.clear();
        }
        if (p.story > i) {
          // ignore: avoid_print
          print('#${i + 1} done seed $seed in ${w.time.round()}s, ${fails.length} failed tries');
          return;
        }
      }
      fail('never finished: ${fails.take(12).join(' | ')}');
    });
  }
}
