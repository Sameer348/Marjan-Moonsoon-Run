import 'dart:math';
import 'package:marjan/sim/city.dart';
import 'package:marjan/sim/entities.dart';
import 'package:marjan/sim/missions.dart';
import 'package:marjan/sim/world.dart';

/// Plays through the same Controls a person uses. No teleporting, no cheats.
class Bot {
  Bot(this.w);
  final World w;
  final c = Controls();
  double _stuck = 0, _reverse = 0, _mark = 0, _around = 0;
  P _at = const P(0, 0);

  double _off(double a) => atan2(sin(a), cos(a));

  void tick(double dt) {
    c
      ..attack = false
      ..handbrake = false
      ..sprint = true
      ..throttle = 0
      ..steer = 0
      ..moveX = 0
      ..moveY = 0;
    final step = w.currentStep;
    if (w.mode == Phase.free) {
      if (w.canStart) return w.startMission();
      return _go(w.missionTarget!, dt);
    }
    final foe = w.fighters.where((f) => f.down <= 0 && f.health > 0 &&
        sqrt(pow(f.x - w.px, 2) + pow(f.z - w.pz, 2)) < 26).toList();
    if (step is Fight && foe.isNotEmpty) {
      if (w.car != null) {
        if (w.car!.speed.abs() > 3) {
          c.throttle = -w.car!.speed.sign;
        } else {
          w.leaveCar();
        }
        return;
      }
      foe.sort((a, b) => (pow(a.x - w.x, 2) + pow(a.z - w.z, 2))
          .compareTo(pow(b.x - w.x, 2) + pow(b.z - w.z, 2)));
      final f = foe.first, d = sqrt(pow(f.x - w.x, 2) + pow(f.z - w.z, 2));
      c.camYaw = atan2(f.x - w.x, f.z - w.z);
      c.attack = d < (w.weapon == Weapon.baton ? 3 : 22);
      c.moveY = d > 2 && w.weapon == Weapon.baton || d > 20 ? 1 : 0;
      return;
    }
    if (step is Take) {
      final m = w.missionCar!;
      if (w.car != null && w.car != m && _d(P(m.x, m.z)) < 14) {
        if (w.car!.speed.abs() > 3) {
          c.throttle = -w.car!.speed.sign;
        } else {
          w.leaveCar();
        }
        return;
      }
      if (w.car == null && w.nearestCar == m) return w.enterCar();
    }
    if (step is LoseHeat) {
      // Head for whichever corner of the island is farthest from the wardens.
      final hunters = w.cars.where((v) => v.role == Role.warden);
      P best = nodeAt(0);
      var score = -1.0;
      for (final n in const [0, 8, 72, 80, 4, 36, 44, 76]) {
        final p = nodeAt(n);
        final s = hunters.fold(999.0, (double a, v) =>
            min(a, sqrt(pow(v.x - p.x, 2) + pow(v.z - p.y, 2)))) - _d(p) * .2;
        if (s > score && _d(p) > 30) {
          score = s;
          best = p;
        }
      }
      return _go(best, dt);
    }
    if (step is Wreck && w.car != null && w.weapon != Weapon.baton) {
      final m = w.missionCar!;
      c.camYaw = atan2(m.x - w.px, m.z - w.pz);
      c.attack = _d(P(m.x, m.z)) < 34;
    }
    final t = w.missionTarget;
    if (t != null) _go(t, dt);
  }

  double _d(P p) => sqrt(pow(p.x - w.px, 2) + pow(p.y - w.pz, 2));

  void _go(P t, double dt) {
    final v = w.car;
    if (v == null) {
      final far = _d(t) > 45;
      final near = w.nearestCar;
      if (far && near != null) return w.enterCar();
      var aim = t;
      if (far) {
        final rides = w.cars.where((c) => !c.wrecked && (c.role == Role.parked)).toList()
          ..sort((a, b) => _d(P(a.x, a.z)).compareTo(_d(P(b.x, b.z))));
        if (rides.isNotEmpty) aim = P(rides.first.x, rides.first.z);
      }
      final p = w.towards(w.x, w.z, aim.x, aim.y);
      c.camYaw = atan2(p.x - w.x, p.y - w.z);
      // Not getting anywhere: walk around whatever is in the way.
      if ((_mark += dt) > 1) {
        _around = _d(_at) < 2.5 ? (_around > 0 ? -2.0 : 2.0) : 0;
        _at = P(w.x, w.z);
        _mark = 0;
      }
      c.moveY = _around == 0 ? 1 : .3;
      c.moveX = _around;
      return;
    }
    final p = w.towards(v.x, v.z, t.x, t.y);
    final off = _off(atan2(p.x - v.x, p.y - v.z) - v.yaw);
    final d = sqrt(pow(p.x - v.x, 2) + pow(p.y - v.z, 2));
    final direct = p.x == t.x && p.y == t.y;
    if (_reverse > 0) {
      _reverse -= dt;
      c.throttle = -1;
      c.steer = -off.sign;
      return;
    }
    _stuck = v.speed.abs() < 1.2 ? _stuck + dt : 0;
    if (_stuck > 1.2) {
      _stuck = 0;
      _reverse = 1.3;
    }
    final want = min(v.spec.top, (direct ? 5 : 7) + d * .45) * (1 - min(.75, off.abs() * .8));
    c.throttle = ((want - v.speed) * .5).clamp(-1, 1);
    c.steer = (off * 2.2).clamp(-1, 1);
  }
}
