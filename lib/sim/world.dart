import 'dart:math';
import 'city.dart';
import 'entities.dart';
import 'missions.dart';
import 'profile.dart';

class Controls {
  double moveX = 0, moveY = 0; // stick, camera relative on foot
  double camYaw = 0;
  double throttle = 0, steer = 0;
  bool handbrake = false, attack = false, sprint = false;
}

/// Things the presentation layer reacts to (sound, haptics, banners).
enum Cue { hit, crash, boom, pulse, scatter, swing, pickup, cash, win, fail, enter, horn, heat, splash, step }

enum Phase { free, mission, courier }

double _angle(double a) => atan2(sin(a), cos(a));
double _dist(double ax, double az, double bx, double bz) =>
    sqrt((ax - bx) * (ax - bx) + (az - bz) * (az - bz));

class World {
  World(this.profile, {int seed = 5, this.crowds = true}) : _r = Random(seed) {
    health = maxHealth;
    x = -36;
    z = -70;
    for (final (t, px, pz, yaw) in const [
      (CarType.hatch, -30.0, -72.5, pi / 2),
      (CarType.bike, 55.5, -80.0, 0.0),
      (CarType.sedan, 98.0, -72.5, pi / 2),
      (CarType.rickshaw, -72.5, 20.0, 0.0),
      (CarType.sport, 200.5, 150.0, 0.0),
      (CarType.truck, -200.5, 20.0, 0.0),
      (CarType.bike, -20.0, 55.5, pi / 2),
      (CarType.rickshaw, 45.0, 119.5, pi / 2),
      (CarType.hatch, 27.0, 183.5, pi / 2),
      (CarType.sport, -30.0, -247.5, pi / 2),
    ]) {
      cars.add(Car(t, px, pz, yaw, tint: cars.length));
    }
    if (profile.pulse) weapon = Weapon.pulse;
  }

  final Profile profile;
  final bool crowds;
  final city = City();
  final Random _r;
  final cars = <Car>[], walkers = <Walker>[], fighters = <Fighter>[];
  final bolts = <Bolt>[], fx = <Fx>[], pickups = <Pickup>[];
  final cues = <Cue>[];

  // Player
  double x = 0, z = 0, yaw = 0, phase = 0, speed = 0, health = 100, swing = 0;
  double cool = 0, hurt = 0;
  Car? car;
  Weapon weapon = Weapon.baton;
  double get maxHealth => 100 + profile.armour * 35;

  // City state
  double time = 0, clock = 16.2; // hours
  double rain = 0, _rainGoal = 0, _rainTimer = 60;
  double heat = 0, _cooldown = 0, arrest = 0, _spawn = 0, _income = 0;
  bool wardensSee = false;
  double _seenX = 0, _seenZ = 0; // where wardens last saw the player
  String? banner, bannerSub;
  double bannerTime = 0;
  (String, String)? line;
  double lineTime = 0;

  // Mission state
  Phase mode = Phase.free;
  Mission? mission;
  int step = 0;
  double? timer;
  Car? missionCar;
  final gathered = <int>{};
  P? courierFrom, courierTo;
  int courierPay = 0;
  bool dirty = false; // profile needs saving
  bool finished = false; // story just completed

  Mission? get nextMission =>
      profile.story < story.length ? story[profile.story] : null;
  int get heatLevel => heat.ceil().clamp(0, 5);
  double get px => car?.x ?? x;
  double get pz => car?.z ?? z;
  bool get night => clock < 6 || clock > 18.6;

  /// 0..16 s loop; first half lets north-south traffic through.
  bool greenFor(bool northSouth) {
    final t = time % 16;
    return northSouth ? t < 6.5 : t > 8 && t < 14.5;
  }

  // ---------------------------------------------------------------- frame

  void update(double dt, Controls c) {
    dt = min(dt, .05);
    time += dt;
    clock = (clock + dt / 40) % 24; // a day lasts 16 minutes
    _weather(dt);
    if (bannerTime > 0 && (bannerTime -= dt) <= 0) banner = null;
    if (lineTime > 0 && (lineTime -= dt) <= 0) line = null;
    hurt = max(0, hurt - dt);
    cool = max(0, cool - dt);
    swing = max(0, swing - dt * 3);

    _player(dt, c);
    _traffic(dt);
    _walkers(dt);
    _fighters(dt);
    _bolts(dt);
    _carContacts();
    _heat(dt);
    _pickups(dt);
    _population(dt);
    _mission(dt);
    _incomeTick(dt);
    for (final f in fx) {
      f.life -= dt;
      f.x += f.vx * dt;
      f.y = max(.05, f.y + f.vy * dt);
      f.z += f.vz * dt;
      if (f.kind == FxKind.spark) f.vy -= 9 * dt;
    }
    fx.removeWhere((f) => f.life <= 0);
    if (health <= 0) _knockedOut();
  }

  void _weather(double dt) {
    if ((_rainTimer -= dt) <= 0) {
      _rainGoal = _rainGoal > 0 ? 0 : .5 + _r.nextDouble() * .5;
      _rainTimer = 70 + _r.nextDouble() * 90;
    }
    rain += (_rainGoal - rain).clamp(-dt / 8, dt / 8);
  }

  void _incomeTick(double dt) {
    if ((_income += dt) < 60) return;
    _income = 0;
    final sum = profile.ventures.fold(
        0, (int a, i) => i < City.places.length ? a + City.places[i].income : a);
    if (sum > 0) earn(sum, 'Shop takings');
  }

  void earn(int amount, String why) {
    profile.cash += amount;
    dirty = true;
    say('+₹$amount', why);
    cues.add(Cue.cash);
  }

  void say(String title, [String? sub]) {
    banner = title;
    bannerSub = sub;
    bannerTime = 3.2;
  }

  void _speak((String, String)? l) {
    if (l == null) return;
    line = l;
    lineTime = 5.5;
  }

  // --------------------------------------------------------------- player

  void _player(double dt, Controls c) {
    final v = car;
    if (v != null) {
      if (v.wrecked) {
        leaveCar();
        return;
      }
      final boost = 1 + profile.engine * .08;
      v.drive(dt, city, c.throttle, c.steer, c.handbrake, boost: boost);
      final hit = v.collide(city);
      if (hit > 5) _crash(v, hit);
      if ((c.handbrake || v.slip.abs() > 4) && v.speed.abs() > 7 && _r.nextDouble() < .5) {
        puff(FxKind.dust, v.x - v.fx * v.spec.halfLen, .2, v.z - v.fz * v.spec.halfLen, 1);
      }
      x = v.x;
      z = v.z;
      yaw = v.yaw;
      if (c.attack && weapon != Weapon.baton) _attack(c);
      return;
    }
    final m = min(1.0, sqrt(c.moveX * c.moveX + c.moveY * c.moveY));
    final goal = m < .12 ? 0.0 : m * (c.sprint ? 7.2 + profile.stamina * .5 : 4.6);
    speed += (goal - speed) * min(1, dt * 12);
    if (m >= .12) {
      final want = c.camYaw + atan2(c.moveX, c.moveY);
      yaw += _angle(want - yaw) * min(1, dt * 12);
    }
    x += sin(yaw) * speed * dt;
    z += cos(yaw) * speed * dt;
    final before = phase;
    phase += speed * dt * 1.9;
    if (speed > 1 && (before / pi).floor() != (phase / pi).floor()) cues.add(Cue.step);
    final fix = city.resolve(x, z, .4);
    if (fix != null) {
      x = fix.x;
      z = fix.y;
    }
    for (final o in cars) {
      if ((o.x - x).abs() > 5 || (o.z - z).abs() > 5) continue;
      _pushOut(o, .4, (nx, nz) {
        x = nx;
        z = nz;
      }, x, z);
    }
    if (c.attack) _attack(c);
  }

  /// Keeps a circle outside a car's oriented box.
  bool _pushOut(Car o, double r, void Function(double, double) move, double ax, double az) {
    if (o.y > 1.6) return false;
    final dx = ax - o.x, dz = az - o.z;
    final along = dx * o.fx + dz * o.fz, side = dx * o.fz - dz * o.fx;
    final gapA = o.spec.halfLen + r - along.abs();
    final gapS = o.spec.halfWidth + r - side.abs();
    if (gapA <= 0 || gapS <= 0) return false;
    if (gapS < gapA) {
      final s = side < 0 ? -gapS : gapS;
      move(ax + o.fz * s, az - o.fx * s);
    } else {
      final s = along < 0 ? -gapA : gapA;
      move(ax + o.fx * s, az + o.fz * s);
    }
    return true;
  }

  Car? get nearestCar {
    Car? best;
    var d = 4.2;
    for (final v in cars) {
      final e = _dist(v.x, v.z, x, z) - v.spec.halfLen * .5 - (v == missionCar ? 2 : 0);
      if (!v.wrecked && e < d) {
        d = e;
        best = v;
      }
    }
    return best;
  }

  void toggleCar() => car == null ? enterCar() : leaveCar();

  void enterCar() {
    final v = nearestCar;
    if (v == null || car != null) return;
    if (v.role == Role.traffic || v.role == Role.warden) {
      addHeat(v.role == Role.warden ? 1.2 : .5);
      final w = Walker(v.x + v.fz * 1.8, v.z - v.fx * 1.8, _r.nextInt(64))..panic = 8;
      walkers.add(w);
    }
    v.role = Role.player;
    v.speed *= .3;
    car = v;
    speed = 0;
    cues.add(Cue.enter);
  }

  void leaveCar() {
    final v = car;
    if (v == null) return;
    car = null;
    v.role = Role.parked;
    v.speed *= .4;
    final reach = v.spec.halfWidth + .7;
    // Driver's side first, then the other one if a wall is in the way.
    for (final s in [-reach, reach]) {
      x = v.x + v.fz * s;
      z = v.z - v.fx * s;
      if (city.resolve(x, z, .4) == null) break;
    }
    final fix = city.resolve(x, z, .4);
    if (fix != null) {
      x = fix.x;
      z = fix.y;
    }
    cues.add(Cue.enter);
  }

  void honk() {
    cues.add(Cue.horn);
    for (final w in walkers) {
      if (_dist(w.x, w.z, px, pz) < 14) w.panic = max(w.panic, 1.5);
    }
  }

  bool owns(Weapon w) => switch (w) {
    Weapon.baton => true,
    Weapon.pulse => profile.pulse,
    Weapon.scatter => profile.scatter,
  };

  void cycleWeapon() {
    do {
      weapon = Weapon.values[(weapon.index + 1) % 3];
    } while (!owns(weapon));
  }

  int get ammo => switch (weapon) {
    Weapon.baton => -1,
    Weapon.pulse => profile.ammo,
    Weapon.scatter => profile.shells,
  };

  /// Nearest opponent in front of the camera; walls block it.
  (double, double)? _lockOn(double camYaw, double range) {
    (double, double)? best;
    var score = double.infinity;
    void consider(double tx, double tz) {
      final d = _dist(px, pz, tx, tz);
      if (d > range) return;
      final off = _angle(atan2(tx - px, tz - pz) - camYaw).abs();
      final s = d * (1 + off * 1.5);
      if ((off < 1.1 || d < 6) && s < score && city.clear(px, pz, tx, tz)) {
        score = s;
        best = (tx, tz);
      }
    }
    for (final f in fighters) {
      if (f.down <= 0) consider(f.x, f.z);
    }
    for (final v in cars) {
      if (!v.wrecked && (v.role == Role.warden || v.role == Role.runner)) consider(v.x, v.z);
    }
    return best;
  }

  void _attack(Controls c) {
    if (cool > 0) return;
    if (weapon != Weapon.baton && ammo <= 0) {
      weapon = Weapon.baton;
      if (car != null) return;
    }
    cool = weapon.cooldown;
    final target = _lockOn(c.camYaw, weapon.range + (weapon == Weapon.baton ? 2 : 0));
    final aim = target == null
        ? (car == null ? yaw : c.camYaw)
        : atan2(target.$1 - px, target.$2 - pz);
    if (car == null) yaw = aim;
    if (weapon == Weapon.baton) {
      swing = 1;
      cues.add(Cue.swing);
      if (target != null) {
        // A short lunge keeps melee readable on a touch screen.
        final fix = city.resolve(x + sin(aim) * .6, z + cos(aim) * .6, .4);
        x = fix?.x ?? x + sin(aim) * .6;
        z = fix?.y ?? z + cos(aim) * .6;
      }
      _strike(x + sin(aim) * 1.3, z + cos(aim) * 1.3, 1.9, 26);
      return;
    }
    swing = .4;
    if (weapon == Weapon.pulse) {
      profile.ammo--;
      cues.add(Cue.pulse);
      bolts.add(Bolt(px + sin(aim) * 1.2, pz + cos(aim) * 1.2, sin(aim), cos(aim), 22, true));
    } else {
      profile.shells--;
      cues.add(Cue.scatter);
      for (var i = -2; i <= 2; i++) {
        final a = aim + i * .085;
        bolts.add(Bolt(px + sin(a), pz + cos(a), sin(a), cos(a), 20, true)..life = .4);
      }
    }
    _alarm(px, pz, 24);
  }

  void _strike(double ax, double az, double r, double damage) {
    for (final f in fighters) {
      if (f.down <= 0 && _dist(ax, az, f.x, f.z) < r) _hurtFighter(f, damage);
    }
    for (final w in walkers) {
      if (w.down <= 0 && _dist(ax, az, w.x, w.z) < r * .7) _floor(w);
    }
    for (final v in cars) {
      if (v != car && !v.wrecked && _dist(ax, az, v.x, v.z) < r) _damageCar(v, damage * .4);
    }
  }

  void _hurtFighter(Fighter f, double damage) {
    f.health -= damage;
    cues.add(Cue.hit);
    puff(FxKind.spark, f.x, 1.2, f.z, 5);
    if (f.side == Side.warden) addHeat(.35);
    if (f.health > 0) return;
    f.down = 6;
    pickups.add(Pickup(f.x, f.z, f.armed && profile.pulse ? 2 : 0, f.armed ? 12 : 30 + _r.nextInt(60)));
  }

  void _floor(Walker w) {
    w.down = 7;
    cues.add(Cue.hit);
    addHeat(.55);
    _alarm(w.x, w.z, 16);
  }

  void _alarm(double ax, double az, double r) {
    for (final w in walkers) {
      if (_dist(w.x, w.z, ax, az) < r) w.panic = 5;
    }
  }

  void damagePlayer(double d) {
    health -= d;
    hurt = .5;
    cues.add(Cue.hit);
  }

  void _knockedOut() {
    _respawn(PlaceKind.clinic, 'Knocked out', 'The clinic patched you up');
  }

  void _respawn(PlaceKind kind, String title, String sub) {
    if (car != null) leaveCar();
    final p = City.places.firstWhere((p) => p.kind == kind).pos;
    final fee = min(500, profile.cash ~/ 10);
    profile.cash -= fee;
    dirty = true;
    x = p.x;
    z = p.y;
    health = maxHealth;
    arrest = heat = 0;
    fighters.removeWhere((f) => f.side == Side.warden);
    cars.removeWhere((v) => v.role == Role.warden);
    say(title, '$sub  −₹$fee');
    if (mode != Phase.free) failMission(null);
    cues.add(Cue.fail);
  }

  // ----------------------------------------------------------------- cars

  void puff(FxKind k, double ax, double ay, double az, int n) {
    if (fx.length > 90) return;
    for (var i = 0; i < n; i++) {
      final a = _r.nextDouble() * 2 * pi, s = _r.nextDouble();
      final (v, up, life) = switch (k) {
        FxKind.spark => (4.0, 4.0, .4),
        FxKind.fire => (4.5, 4.0, .8),
        FxKind.smoke => (.6, 2.0, 1.6),
        FxKind.dust => (.8, .8, .7),
        FxKind.pickup => (2.0, 3.0, .6),
        FxKind.splash => (2.0, 3.0, .5),
      };
      fx.add(Fx(k, ax, ay, az, cos(a) * v * s, up * (.4 + s), sin(a) * v * s, life * (.6 + s * .4)));
    }
  }

  void _crash(Car v, double hit) {
    cues.add(Cue.crash);
    puff(FxKind.spark, v.x + v.fx * v.spec.halfLen, .7, v.z + v.fz * v.spec.halfLen, min(8, hit ~/ 2));
    _damageCar(v, (hit - 5) * 1.6);
  }

  void _damageCar(Car v, double d) {
    if (v.wrecked) return;
    v.health -= d;
    if (v.health > 0) return;
    v.wrecked = true;
    v.health = 0;
    v.fire = 6;
    cues.add(Cue.boom);
    puff(FxKind.fire, v.x, 1, v.z, 22);
    puff(FxKind.smoke, v.x, 1.5, v.z, 10);
    if (v == car) {
      leaveCar();
      damagePlayer(35);
    } else if (_dist(v.x, v.z, px, pz) < 5) {
      damagePlayer(25);
    }
    if (v.role != Role.runner) v.role = Role.parked;
    for (final f in fighters) {
      if (f.down <= 0 && _dist(v.x, v.z, f.x, f.z) < 5) _hurtFighter(f, 50);
    }
    _alarm(v.x, v.z, 30);
  }

  void _carContacts() {
    final v = car;
    for (var i = 0; i < cars.length; i++) {
      final a = cars[i];
      for (var j = i + 1; j < cars.length; j++) {
        final b = cars[j];
        if ((a.x - b.x).abs() > 7 || (a.z - b.z).abs() > 7) continue;
        if ((a.y - b.y).abs() > 1.4) continue;
        _bump(a, b);
      }
      if (a.speed.abs() < 3.5) continue;
      for (final w in walkers) {
        if (w.down > 0) continue;
        if (_pushOut(a, .2, (nx, nz) {}, w.x, w.z)) {
          w.down = 7;
          w.x += a.fx * 1.5;
          w.z += a.fz * 1.5;
          a.speed *= .85;
          cues.add(Cue.hit);
          if (a == v) {
            addHeat(.7);
            _alarm(w.x, w.z, 18);
          }
        }
      }
      for (final f in fighters) {
        if (f.down <= 0 && a == v && _pushOut(a, .2, (nx, nz) {}, f.x, f.z)) {
          _hurtFighter(f, a.speed.abs() * 5);
          f.x += a.fx * 2;
          f.z += a.fz * 2;
          a.speed *= .8;
        }
      }
      if (v == null && a.speed.abs() > 5 && hurt <= 0 &&
          _pushOut(a, .1, (nx, nz) {}, x, z)) {
        damagePlayer(a.speed.abs() * 1.4);
      }
    }
  }

  void _bump(Car a, Car b) {
    // Three circles along each body are close enough to an oriented box.
    for (final i in const [-1, 0, 1]) {
      final ax = a.x + a.fx * i * (a.spec.halfLen - a.spec.halfWidth);
      final az = a.z + a.fz * i * (a.spec.halfLen - a.spec.halfWidth);
      for (final j in const [-1, 0, 1]) {
        final bx = b.x + b.fx * j * (b.spec.halfLen - b.spec.halfWidth);
        final bz = b.z + b.fz * j * (b.spec.halfLen - b.spec.halfWidth);
        final d = _dist(ax, az, bx, bz), r = a.spec.halfWidth + b.spec.halfWidth;
        if (d >= r || d < 1e-6) continue;
        final nx = (bx - ax) / d, nz = (bz - az) / d;
        final ma = a.spec.health, mb = b.spec.health; // heavier cars shove more
        final push = r - d;
        a.x -= nx * push * mb / (ma + mb);
        a.z -= nz * push * mb / (ma + mb);
        b.x += nx * push * ma / (ma + mb);
        b.z += nz * push * ma / (ma + mb);
        final va = a.fx * a.speed + a.fz * a.slip, wa = a.fz * a.speed - a.fx * a.slip;
        final vb = b.fx * b.speed + b.fz * b.slip, wb = b.fz * b.speed - b.fx * b.slip;
        final closing = (va - vb) * nx + (wa - wb) * nz;
        if (closing <= 0) return;
        void kick(Car c, double k) {
          c.speed += (c.fx * nx + c.fz * nz) * k;
          c.slip += (c.fz * nx - c.fx * nz) * k;
        }
        kick(a, -closing * 1.2 * mb / (ma + mb));
        kick(b, closing * 1.2 * ma / (ma + mb));
        if (closing > 4) {
          final mine = a == car || b == car;
          // Being rammed is not the player's crime.
          final pushy = a == car ? va * nx + wa * nz > 5 : vb * nx + wb * nz < -5;
          if (mine) {
            cues.add(Cue.crash);
            puff(FxKind.spark, (ax + bx) / 2, .7, (az + bz) / 2, 4);
            final other = a == car ? b : a;
            _damageCar(other, (closing - 3) * 2.6);
            if (car != null) _damageCar(car!, (closing - 4) * .9);
            if (other.role == Role.warden && pushy) addHeat(.25);
            if (other.role == Role.traffic && closing > 9 && pushy) addHeat(.15);
          } else {
            _damageCar(a, closing * .4);
            _damageCar(b, closing * .4);
          }
        }
        return;
      }
    }
  }

  /// Steers an AI car at a point; returns remaining distance.
  double _steerTo(Car v, double tx, double tz, double top, double dt) {
    final d = _dist(v.x, v.z, tx, tz);
    final off = _angle(atan2(tx - v.x, tz - v.z) - v.yaw);
    final want = top * (1 - min(.72, off.abs() * .75));
    var throttle = ((want - v.speed) * .6).clamp(-1.0, 1.0);
    var steer = (off * 2.4).clamp(-1.0, 1.0);
    if (v.stuck > 1.2) {
      // Back out of whatever we are leaning on.
      throttle = -1;
      steer = -steer;
      if ((v.stuck += dt) > 2.6) v.stuck = 0;
    } else if (top > 3 && v.speed.abs() < 1) {
      v.stuck += dt;
    } else {
      v.stuck = max(0, v.stuck - dt * 2);
    }
    v.drive(dt, city, throttle, steer, false);
    v.collide(city);
    return d;
  }

  void _traffic(double dt) {
    for (final v in cars) {
      if (v.wrecked) {
        if (v.fire > 0) {
          v.fire -= dt;
          if (_r.nextDouble() < dt * 9) puff(FxKind.smoke, v.x, 1.4, v.z, 1);
          if (_r.nextDouble() < dt * 9) puff(FxKind.fire, v.x, 1, v.z, 1);
        }
        if (v.speed != 0 || v.slip.abs() > .1) {
          v.drive(dt, city, 0, 0, true);
          v.collide(city);
        }
        continue;
      }
      if (v.health < v.spec.health * .35 && _r.nextDouble() < dt * 5) {
        puff(FxKind.smoke, v.x + v.fx * v.spec.halfLen * .7, 1, v.z + v.fz * v.spec.halfLen * .7, 1);
      }
      switch (v.role) {
        case Role.traffic:
          _cruise(v, dt);
        case Role.warden:
          _chase(v, dt);
        case Role.runner:
          _flee(v, dt);
        case Role.parked:
          if (v.speed != 0 || v.slip.abs() > .05 || v.y > 0) {
            v.drive(dt, city, 0, 0, true);
            v.collide(city);
          }
        case Role.player:
      }
    }
  }

  static const _lane = 3.4; // Marjan drives on the left

  P _lanePoint(int node, int from, int to, double before) {
    final dx = (nodeX(to) - nodeX(from)) / pitch, dz = (nodeZ(to) - nodeZ(from)) / pitch;
    return P(nodeX(node) + dx * before - dz * _lane, nodeZ(node) + dz * before + dx * _lane);
  }

  void _cruise(Car v, double dt) {
    final ns = nodeX(v.from) == nodeX(v.to);
    final aim = v.aim ??= _lanePoint(v.to, v.from, v.to, -11);
    final d = _dist(v.x, v.z, aim.x, aim.y);
    var top = v.type == CarType.truck ? 8.0 : 10.5;
    if (!v.crossing && !greenFor(ns) && d < 16) top = d < 3.5 ? 0 : min(top, d * .7);
    // Leave room for whatever is ahead in the lane.
    void yieldTo(double ox, double oz, double room) {
      final dx = ox - v.x, dz = oz - v.z;
      final along = dx * v.fx + dz * v.fz, side = (dx * v.fz - dz * v.fx).abs();
      if (along > 0 && along < room + 9 && side < 1.7) {
        top = min(top, max(0, (along - room) * 1.2));
      }
    }
    for (final o in cars) {
      if (o != v && (o.x - v.x).abs() < 17 && (o.z - v.z).abs() < 17) {
        yieldTo(o.x, o.z, v.spec.halfLen + o.spec.halfLen + 1.5);
      }
    }
    if (car == null) yieldTo(x, z, v.spec.halfLen + 2);
    for (final w in walkers) {
      if (w.down <= 0) yieldTo(w.x, w.z, v.spec.halfLen + 1.5);
    }
    if (top < 1) v.stuck = 0;
    _steerTo(v, aim.x, aim.y, top, dt);
    if (d > 3.5) return;
    if (v.crossing) {
      v.crossing = false;
      v.aim = _lanePoint(v.to, v.from, v.to, -11);
    } else if (greenFor(ns)) {
      final options = city.edges[v.to]!.where((n) => n != v.from).toList();
      final next = options.isEmpty ? v.from : options[_r.nextInt(options.length)];
      v.aim = _lanePoint(v.to, v.to, next, 11);
      v.from = v.to;
      v.to = next;
      v.crossing = true;
    }
  }

  /// Next point on the road network towards a target, or the target itself
  /// when it is in plain view.
  P towards(double ax, double az, double tx, double tz) {
    final d = _dist(ax, az, tx, tz);
    if (d < 6 || d < 70 && city.clearWide(ax, az, tx, tz)) return P(tx, tz);
    double line(double v) => (v / pitch).round().clamp(-4, 4) * pitch;
    final rx = line(ax), rz = line(az);
    final offX = (ax - rx).abs(), offZ = (az - rz).abs();
    // Same street as the target: follow it, then turn in at the end.
    final sameX = offX < 13 && (tx - rx).abs() < 13, sameZ = offZ < 13 && (tz - rz).abs() < 13;
    if (sameX && city.clearWide(rx, az, rx, tz)) {
      return (tz - az).abs() < 9 ? P(tx, tz) : P(rx, tz);
    }
    if (sameZ && city.clearWide(ax, rz, tx, rz)) {
      return (tx - ax).abs() < 9 ? P(tx, tz) : P(tx, rz);
    }
    final goal = city.route(ax, az, tx, tz).map(nodeAt)
        .firstWhere((n) => _dist(ax, az, n.x, n.y) > 10, orElse: () => P(tx, tz));
    if (min(offX, offZ) > 5.5 && !city.clearWide(ax, az, goal.x, goal.y)) {
      // Off the road: get back onto it before heading for a junction.
      return offX < offZ
          ? P(rx, az + (goal.y - az).clamp(-9, 9))
          : P(ax + (goal.x - ax).clamp(-9, 9), rz);
    }
    return goal;
  }

  void _chase(Car v, double dt) {
    final d = _dist(v.x, v.z, px, pz);
    if (car == null && d < 13) {
      // Step out and make the arrest on foot.
      v.role = Role.parked;
      fighters.add(Fighter(v.x + v.fz * 1.9, v.z - v.fx * 1.9, Side.warden,
          health: 70, armed: heatLevel >= 3));
      return;
    }
    if (!wardensSee && _dist(v.x, v.z, _seenX, _seenZ) < 16) {
      // Lost them: search the surrounding streets.
      final n = _r.nextInt(nodes * nodes);
      if (city.edges[n]!.isNotEmpty && _dist(nodeX(n), nodeZ(n), _seenX, _seenZ) < 150) {
        _seenX = nodeX(n);
        _seenZ = nodeZ(n);
      }
    }
    final t = towards(v.x, v.z, _seenX, _seenZ);
    final lead = car == null ? 0.0 : min(.6, d / 40);
    final close = wardensSee && t.x == px && t.y == pz;
    final tx = close && car != null ? t.x + car!.fx * car!.speed * lead : t.x;
    final tz = close && car != null ? t.y + car!.fz * car!.speed * lead : t.y;
    final top = 17.0 + heatLevel * 2.6;
    _steerTo(v, tx, tz, close ? top : min(top, 12 + _dist(v.x, v.z, t.x, t.y) * .35), dt);
    if (heatLevel >= 4 && d < 26 && _r.nextDouble() < dt * .7 && city.clear(v.x, v.z, px, pz)) {
      _shootAt(v.x, v.z, 6);
    }
  }

  void _flee(Car v, double dt) {
    final aim = v.aim ??= nodeAt(v.to);
    // Fast enough to be a chase, slow enough to be caught.
    final near = _dist(v.x, v.z, px, pz) < 60;
    final d = _dist(v.x, v.z, aim.x, aim.y);
    if (_steerTo(v, aim.x, aim.y, min(near ? 18 : 12, 9 + d * .3), dt) < 8) {
      final options = city.edges[v.to]!.where((n) => n != v.from).toList()
        ..sort((a, b) => _dist(nodeX(b), nodeZ(b), px, pz).compareTo(_dist(nodeX(a), nodeZ(a), px, pz)));
      v.from = v.to;
      v.to = options[_r.nextDouble() < .7 ? 0 : _r.nextInt(options.length)];
      v.aim = nodeAt(v.to);
    }
  }

  void _shootAt(double ax, double az, double damage) {
    final a = atan2(px - ax, pz - az) + (_r.nextDouble() - .5) * .16;
    bolts.add(Bolt(ax + sin(a) * 2, az + cos(a) * 2, sin(a), cos(a), damage, false));
    if (_dist(ax, az, px, pz) < 45) cues.add(Cue.pulse);
  }

  // --------------------------------------------------------------- people

  P _corner(int block, int corner) {
    final cx = -224 + (block % 8) * pitch, cz = -224 + (block ~/ 8) * pitch;
    const o = 23.6;
    return switch (corner % 4) {
      0 => P(cx - o, cz - o),
      1 => P(cx + o, cz - o),
      2 => P(cx + o, cz + o),
      _ => P(cx - o, cz + o),
    };
  }

  void _walkers(double dt) {
    for (final w in walkers) {
      if (w.down > 0) {
        w.down -= dt;
        w.speed = 0;
        continue;
      }
      double goal;
      if (w.panic > 0) {
        w.panic -= dt;
        w.yaw += _angle(atan2(w.x - px, w.z - pz) - w.yaw) * min(1, dt * 8);
        goal = 5.5;
      } else {
        final t = _corner(w.block, w.corner);
        if (_dist(w.x, w.z, t.x, t.y) < 1.2) w.corner = (w.corner + w.dir + 4) % 4;
        w.yaw += _angle(atan2(t.x - w.x, t.y - w.z) - w.yaw) * min(1, dt * 5);
        goal = 1.3 + (w.look % 5) * .12;
      }
      w.speed += (goal - w.speed) * min(1, dt * 6);
      w.x += sin(w.yaw) * w.speed * dt;
      w.z += cos(w.yaw) * w.speed * dt;
      w.phase += w.speed * dt * 2.1;
      final fix = city.resolve(w.x, w.z, .3);
      if (fix != null) {
        w.x = fix.x;
        w.z = fix.y;
      }
    }
  }

  void _fighters(double dt) {
    var grabbed = false;
    for (final f in fighters) {
      f.swing = max(0, f.swing - dt * 3);
      if (f.down > 0) {
        f.down -= dt;
        f.speed = 0;
        continue;
      }
      final d = _dist(f.x, f.z, px, pz);
      final awake = f.side == Side.warden || d < 30 || f.health < 60;
      f.cool -= dt;
      final sees = d < 32 && city.clear(f.x, f.z, px, pz);
      final hold = f.armed ? 11.0 : 1.5;
      double goal = 0;
      if (awake && (d > hold || !sees)) {
        final t = d < 30 ? P(px, pz) : towards(f.x, f.z, px, pz);
        f.yaw += _angle(atan2(t.x - f.x, t.y - f.z) - f.yaw) * min(1, dt * 8);
        goal = f.boss ? 4.6 : 5.2;
      } else if (awake) {
        f.yaw = atan2(px - f.x, pz - f.z);
      }
      f.speed += (goal - f.speed) * min(1, dt * 8);
      f.x += sin(f.yaw) * f.speed * dt;
      f.z += cos(f.yaw) * f.speed * dt;
      f.phase += f.speed * dt * 1.9;
      for (final o in fighters) {
        final e = _dist(f.x, f.z, o.x, o.z);
        if (o != f && o.down <= 0 && e < 1.1 && e > 1e-6) {
          f.x += (f.x - o.x) / e * (1.1 - e) * .5;
          f.z += (f.z - o.z) / e * (1.1 - e) * .5;
        }
      }
      for (final v in cars) {
        if ((v.x - f.x).abs() < 5 && (v.z - f.z).abs() < 5) {
          _pushOut(v, .4, (nx, nz) {
            f.x = nx;
            f.z = nz;
          }, f.x, f.z);
        }
      }
      final fix = city.resolve(f.x, f.z, .4);
      if (fix != null) {
        f.x = fix.x;
        f.z = fix.y;
      }
      if (!awake) continue;
      if (f.armed && sees && d < 24 && f.cool <= 0) {
        f.cool = 1.3 + _r.nextDouble();
        f.swing = .4;
        _shootAt(f.x, f.z, f.boss ? 9 : 6);
      } else if (d < 2.1 && car == null) {
        if (f.side == Side.warden && heatLevel < 3) {
          grabbed = true;
        } else if (f.cool <= 0) {
          f.cool = 1.1;
          f.swing = 1;
          damagePlayer(f.boss ? 13 : 8);
        }
      }
    }
    arrest = max(0, arrest + (grabbed ? dt : -dt * 1.5));
    if (arrest > 2.2) {
      _respawn(PlaceKind.post, 'Detained', 'The wardens let you off with a fine');
    }
    fighters.removeWhere((f) =>
        (f.health <= 0 && f.down <= 0) ||
        (f.side == Side.warden && heat <= 0 && _dist(f.x, f.z, px, pz) > 45));
  }

  void _bolts(double dt) {
    for (final b in bolts) {
      b.life -= dt;
      // Two half steps so fast bolts do not skip through people.
      for (var i = 0; i < 2 && b.life > 0; i++) {
        b.x += b.dx * 27 * dt;
        b.z += b.dz * 27 * dt;
        if (city.near(b.x, b.z).any((s) =>
            s.style != Style.tree && (b.x - s.x).abs() < s.hw && (b.z - s.z).abs() < s.hd)) {
          b.life = 0;
          puff(FxKind.spark, b.x, 1.2, b.z, 3);
          break;
        }
        if (!b.mine) {
          if (_dist(b.x, b.z, px, pz) < (car == null ? .7 : 1.6)) {
            b.life = 0;
            car == null ? damagePlayer(b.damage) : _damageCar(car!, b.damage);
          }
          continue;
        }
        for (final f in fighters) {
          if (f.down <= 0 && _dist(b.x, b.z, f.x, f.z) < .9) {
            _hurtFighter(f, b.damage);
            b.life = 0;
            break;
          }
        }
        if (b.life <= 0) break;
        for (final w in walkers) {
          if (w.down <= 0 && _dist(b.x, b.z, w.x, w.z) < .6) {
            _floor(w);
            b.life = 0;
            break;
          }
        }
        if (b.life <= 0) break;
        for (final v in cars) {
          if (v != car && !v.wrecked && _dist(b.x, b.z, v.x, v.z) < v.spec.halfLen * .8) {
            _damageCar(v, b.damage * .8);
            if (v.role == Role.warden) addHeat(.2);
            puff(FxKind.spark, b.x, 1, b.z, 3);
            b.life = 0;
            break;
          }
        }
      }
    }
    bolts.removeWhere((b) => b.life <= 0);
  }

  // ----------------------------------------------------------------- heat

  void addHeat(double h) {
    final before = heatLevel;
    if (heat <= 0) {
      _seenX = px;
      _seenZ = pz;
    }
    heat = min(5, heat + h);
    _cooldown = 0;
    if (heatLevel > before) cues.add(Cue.heat);
  }

  void clearHeat() {
    heat = 0;
    _cooldown = 0;
    for (final v in cars) {
      if (v.role == Role.warden) {
        v.role = Role.traffic;
        _joinTraffic(v);
      }
    }
  }

  void _heat(double dt) {
    wardensSee = false;
    if (heat <= 0) return;
    for (final v in cars) {
      if (v.role == Role.warden) {
        final d = _dist(v.x, v.z, px, pz);
        if (d < 14 || (d < 46 && city.clear(v.x, v.z, px, pz))) wardensSee = true;
      }
    }
    for (final f in fighters) {
      if (f.side == Side.warden && f.down <= 0 && _dist(f.x, f.z, px, pz) < 30) wardensSee = true;
    }
    if (wardensSee) {
      _seenX = px;
      _seenZ = pz;
    }
    _cooldown = wardensSee ? 0 : _cooldown + dt;
    if (_cooldown > 4) heat = max(0, heat - dt * .22);
    if (heat <= 0) {
      clearHeat();
      say('Heat lost', 'The wardens gave up');
    }
  }

  // ----------------------------------------------------------- population

  void _joinTraffic(Car v) {
    final near = city.entryNode(v.x, v.z);
    v.from = near;
    v.to = city.edges[near]!.first;
    v.crossing = true;
    v.aim = _lanePoint(v.from, v.from, v.to, 11);
  }

  void _population(double dt) {
    if ((_spawn -= dt) > 0) return;
    _spawn = .3;
    // A long pier: wreckage and strays disappear once nobody can see them.
    cars.removeWhere((v) {
      if (v == car || v.mission || v == missionCar) return false;
      final d = _dist(v.x, v.z, px, pz);
      return switch (v.role) {
        Role.traffic => d > 170 || (d > 60 && v.stuck > 1),
        Role.warden => d > 230,
        _ => (v.wrecked && (d > 60 || v.fire <= 0 && d > 30)) || d > 260 && cars.length > 34,
      };
    });
    walkers.removeWhere((w) => _dist(w.x, w.z, px, pz) > 95 || (w.down < 0));
    pickups.removeWhere((p) => p.age > 40);

    if (crowds) {
      final busy = cars.where((v) => v.role == Role.traffic).length;
      if (busy < 18) _spawnTraffic();
      if (walkers.length < 26) _spawnWalker();
    }
    if (heat > 0) {
      final on = cars.where((v) => v.role == Role.warden).length +
          fighters.where((f) => f.side == Side.warden && f.down <= 0).length;
      if (on < min(5, heatLevel)) _spawnWarden();
    }
  }

  (int, int)? _farEdge(double lo, double hi) {
    for (var i = 0; i < 24; i++) {
      final a = _r.nextInt(nodes * nodes);
      if (city.edges[a]!.isEmpty) continue;
      final d = _dist(nodeX(a), nodeZ(a), px, pz);
      if (d < lo || d > hi) continue;
      if (cars.any((v) => _dist(v.x, v.z, nodeX(a), nodeZ(a)) < 18)) continue;
      return (a, city.edges[a]![_r.nextInt(city.edges[a]!.length)]);
    }
    return null;
  }

  void _spawnTraffic() {
    final e = _farEdge(60, 150);
    if (e == null) return;
    final (a, b) = e;
    const mix = [
      CarType.rickshaw, CarType.rickshaw, CarType.hatch, CarType.hatch,
      CarType.sedan, CarType.truck, CarType.bike, CarType.sedan, CarType.sport,
    ];
    final p = _lanePoint(a, a, b, 11);
    cars.add(Car(mix[_r.nextInt(mix.length)], p.x, p.y,
        atan2(nodeX(b) - nodeX(a), nodeZ(b) - nodeZ(a)), role: Role.traffic, tint: _r.nextInt(8))
      ..from = a
      ..to = b
      ..speed = 7);
  }

  void _spawnWalker() {
    final bx = blockIndex(px) + _r.nextInt(3) - 1, bz = blockIndex(pz) + _r.nextInt(3) - 1;
    if (bx < 0 || bz < 0 || bx > 7 || bz > 7) return;
    final block = bz * 8 + bx, c = _r.nextInt(4), t = _r.nextDouble();
    final a = _corner(block, c), b = _corner(block, c + 1);
    final sx = a.x + (b.x - a.x) * t, sz = a.y + (b.y - a.y) * t;
    if (_dist(sx, sz, px, pz) < 22) return;
    walkers.add(Walker(sx, sz, _r.nextInt(64))
      ..block = block
      ..corner = (c + 1) % 4
      ..dir = 1);
  }

  void _spawnWarden() {
    final e = _farEdge(55, 125);
    if (e == null) return;
    cars.add(Car(CarType.warden, nodeX(e.$1), nodeZ(e.$1),
        atan2(px - nodeX(e.$1), pz - nodeZ(e.$1)), role: Role.warden)..speed = 10);
  }

  void _pickups(double dt) {
    for (final p in pickups) {
      p.age += dt;
      if (_dist(p.x, p.z, px, pz) > 1.8) continue;
      p.age = 99;
      cues.add(Cue.pickup);
      puff(FxKind.pickup, p.x, .8, p.z, 6);
      switch (p.kind) {
        case 0:
          profile.cash += p.amount;
          dirty = true;
        case 1:
          health = min(maxHealth, health + p.amount);
        default:
          profile.ammo = min(999, profile.ammo + p.amount);
      }
    }
    pickups.removeWhere((p) => p.age >= 99);
    for (var i = 0; i < City.lanterns.length; i++) {
      final l = City.lanterns[i];
      if (!profile.lanterns.contains(i) && _dist(l.x, l.y, px, pz) < 2.4) {
        profile.lanterns.add(i);
        puff(FxKind.pickup, l.x, 1.2, l.y, 14);
        final n = profile.lanterns.length;
        earn(n == City.lanterns.length ? 5000 : 150, 'Lost lantern $n of ${City.lanterns.length}');
      }
    }
  }

  // -------------------------------------------------------------- places

  /// The shop the player is standing (or idling) at.
  int? get placeHere {
    if (mode != Phase.free && missionTarget != null &&
        _dist(missionTarget!.x, missionTarget!.y, px, pz) < 8) {
      return null;
    }
    if ((car?.speed.abs() ?? 0) > 2) return null;
    for (var i = 0; i < City.places.length; i++) {
      final p = City.places[i];
      if (_dist(p.pos.x, p.pos.y, px, pz) < 5) return i;
    }
    return null;
  }

  bool spend(int price) {
    if (price < 0 || profile.cash < price) return false;
    profile.cash -= price;
    dirty = true;
    cues.add(Cue.cash);
    return true;
  }

  bool respray() {
    final v = car;
    if (v == null || wardensSee || !spend(250)) return false;
    v.health = v.spec.health;
    clearHeat();
    return true;
  }

  // ------------------------------------------------------------- missions

  Step? get currentStep => mission == null ? null : mission!.steps[step];

  /// Where the player should head now, for GPS and the world marker.
  P? get missionTarget {
    if (mode == Phase.courier) return courierTo;
    if (mission == null) return nextMission?.start;
    final s = currentStep!;
    // If the mission car was left behind, point back at it.
    if (s is Go && s.withCar && car != missionCar && missionCar != null) {
      return P(missionCar!.x, missionCar!.z);
    }
    switch (s) {
      case Go():
        return s.to;
      case Take():
        return missionCar == null ? s.at : P(missionCar!.x, missionCar!.z);
      case Fight():
        P? best;
        var d = double.infinity;
        for (final f in fighters) {
          final e = _dist(f.x, f.z, px, pz);
          if (f.mission && f.down <= 0 && e < d) {
            d = e;
            best = P(f.x, f.z);
          }
        }
        return best ?? s.at;
      case Wreck():
        return missionCar == null ? s.at : P(missionCar!.x, missionCar!.z);
      case Gather():
        P? best;
        var d = double.infinity;
        for (var i = 0; i < s.points.length; i++) {
          if (gathered.contains(i)) continue;
          if (s.ordered) return s.points[i];
          final e = _dist(s.points[i].x, s.points[i].y, px, pz);
          if (e < d) {
            d = e;
            best = s.points[i];
          }
        }
        return best;
      case LoseHeat():
        return null;
    }
  }

  String? get goalText {
    if (mode == Phase.courier) return 'Deliver the parcel  ₹$courierPay';
    final s = currentStep;
    if (s == null) return null;
    if (s is Go && s.withCar && car != missionCar) return 'Get back in the ${missionCar?.spec.name}';
    if (s is Gather) return '${s.goal}  ${gathered.length}/${s.points.length}';
    if (s is Fight) return '${s.goal}  ${fighters.where((f) => f.mission && f.health > 0).length} left';
    return s.goal;
  }

  bool get _atStart {
    final m = nextMission;
    return mode == Phase.free && m != null && _dist(m.start.x, m.start.y, px, pz) < 5;
  }

  bool get canStart => _atStart && heat <= 0;
  bool get jobNeedsCalm => _atStart && heat > 0;

  void startMission() {
    final m = nextMission;
    if (m == null || mode != Phase.free) return;
    mode = Phase.mission;
    mission = m;
    step = 0;
    _beginStep();
  }

  void startCourier() {
    if (mode != Phase.free) return;
    final stops = courierStops.where((p) {
      final d = _dist(p.x, p.y, px, pz);
      return d > 110 && d < 380;
    }).toList();
    final to = stops[_r.nextInt(stops.length)];
    final d = (to.x - px).abs() + (to.y - pz).abs();
    mode = Phase.courier;
    courierTo = to;
    courierPay = (80 + d * .55 + min(20, profile.courierRuns) * 12).round();
    timer = 18 + d / 8.5;
    _speak(const ('Dispatch', 'Parcel is on your seat. The clock already started.'));
  }

  void _beginStep() {
    final s = currentStep!;
    timer = s.time;
    gathered.clear();
    _speak(s.say);
    switch (s) {
      case Take():
        missionCar = Car(s.type, s.at.x, s.at.y, s.yaw, tint: 1)..mission = true;
        cars.removeWhere((v) => v != car && _dist(v.x, v.z, s.at.x, s.at.y) < 6);
        cars.add(missionCar!);
      case Fight():
        for (var i = 0; i < s.count; i++) {
          final a = i * 2 * pi / s.count;
          final boss = s.boss && i == 0;
          fighters.add(Fighter(s.at.x + cos(a) * 3, s.at.y + sin(a) * 3, Side.ledger,
              health: boss ? 150 : 60, armed: i < s.armed, boss: boss)..mission = true);
        }
        // Meher's gift arrives after the first brawl; later fights top it up.
        if (profile.pulse) profile.ammo = max(profile.ammo, 24);
      case Wreck():
        final n = city.entryNode(s.at.x, s.at.y);
        missionCar = Car(s.type, s.at.x, s.at.y, 0, role: Role.runner, tint: 3)
          ..mission = true
          ..from = n
          ..to = city.edges[n]!.first;
        missionCar!.yaw = atan2(nodeX(missionCar!.to) - s.at.x, nodeZ(missionCar!.to) - s.at.y);
        cars.add(missionCar!);
      case LoseHeat():
        addHeat(max(0, s.heat - heat));
        cues.add(Cue.heat);
      case Go():
      case Gather():
    }
  }

  void _mission(double dt) {
    if (mode == Phase.free) return;
    if (timer != null && (timer = timer! - dt) <= 0) {
      failMission('Out of time');
      return;
    }
    if (mode == Phase.courier) {
      if (_dist(courierTo!.x, courierTo!.y, px, pz) < 7) {
        profile.courierRuns++;
        final tip = (timer! * 3).round();
        mode = Phase.free;
        timer = null;
        earn(courierPay + tip, 'Delivered, with a ₹$tip tip');
      }
      return;
    }
    final s = currentStep!;
    bool at(P p, double r) => _dist(p.x, p.y, px, pz) < r;
    final needsCar = s is Take || (s is Go && s.withCar) ||
        (s is LoseHeat && missionCar != null && mission!.steps.skip(step).any((e) => e is Go && e.withCar));
    if (needsCar && (missionCar?.wrecked ?? false)) {
      failMission('The ${missionCar!.spec.name} was destroyed');
      return;
    }
    final done = switch (s) {
      Go() => at(s.to, 7) && (!s.withCar || car == missionCar),
      Take() => car == missionCar,
      Fight() => !fighters.any((f) => f.mission && f.health > 0),
      Wreck() => missionCar!.wrecked,
      LoseHeat() => heat <= 0,
      Gather() => _gather(s),
    };
    if (!done) return;
    if (s is Take) addHeat(max(0, s.heat - heat));
    if (s is Wreck) {
      missionCar!
        ..mission = false
        ..role = Role.parked;
      missionCar = null;
    }
    cues.add(Cue.pickup);
    if (++step < mission!.steps.length) {
      _beginStep();
      return;
    }
    final m = mission!;
    _endMission();
    profile.story++;
    if (profile.story == 3 && !profile.pulse) {
      profile.pulse = true;
      profile.ammo += 40;
      weapon = Weapon.pulse;
    }
    earn(m.reward, m.title);
    say('Job done  +₹${m.reward}', m.outro);
    bannerTime = 6;
    cues.add(Cue.win);
    if (profile.story == story.length) finished = true;
  }

  bool _gather(Gather s) {
    for (var i = 0; i < s.points.length; i++) {
      if (gathered.contains(i)) continue;
      if (_dist(s.points[i].x, s.points[i].y, px, pz) < (s.ordered ? 9 : 5)) {
        gathered.add(i);
        cues.add(Cue.pickup);
        puff(FxKind.pickup, s.points[i].x, 1, s.points[i].y, 10);
      } else if (s.ordered) {
        break;
      }
    }
    return gathered.length == s.points.length;
  }

  void _endMission() {
    mode = Phase.free;
    mission = null;
    timer = null;
    missionCar?.mission = false;
    missionCar = null;
    fighters.removeWhere((f) => f.mission);
  }

  /// [why] null means the caller already showed its own banner.
  void failMission(String? why) {
    if (missionCar?.role == Role.runner) cars.remove(missionCar);
    _endMission();
    if (why != null) {
      say('Job failed', why);
      cues.add(Cue.fail);
    }
  }
}
