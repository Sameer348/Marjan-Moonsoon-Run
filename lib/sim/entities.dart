import 'dart:math';
import 'city.dart';

class CarSpec {
  const CarSpec(this.name, this.top, this.accel, this.grip, this.turn,
      this.health, this.halfLen, this.halfWidth);
  final String name;
  final double top, accel, grip, turn, health, halfLen, halfWidth;
}

enum CarType { rickshaw, hatch, sedan, truck, sport, bike, warden }

const carSpecs = {
  CarType.rickshaw: CarSpec('Phut-Phut', 19, 7, 6, 2.5, 70, 1.4, .75),
  CarType.hatch: CarSpec('Mithu', 26, 9, 6.5, 2.2, 100, 1.9, .9),
  CarType.sedan: CarSpec('Nawab', 31, 10, 6, 2.0, 130, 2.3, 1),
  CarType.truck: CarSpec('Jhilmil', 21, 6, 5, 1.6, 260, 3.4, 1.25),
  CarType.sport: CarSpec('Cheel', 42, 16, 7.5, 2.2, 110, 2.2, 1),
  CarType.bike: CarSpec('Phurti', 36, 15, 7, 2.6, 50, 1.1, .4),
  CarType.warden: CarSpec('Warden Jeep', 34, 13, 7, 2.2, 170, 2.2, 1),
};

enum Role { parked, traffic, warden, runner, player }

class Car {
  Car(this.type, this.x, this.z, this.yaw, {this.role = Role.parked, this.tint = 0})
    : health = carSpecs[type]!.health;
  final CarType type;
  final int tint;
  Role role;
  double x, z, yaw, y = 0, vy = 0;
  double speed = 0; // along the nose
  double slip = 0; // sideways
  double steer = 0;
  double health, wheel = 0, stuck = 0, horn = 0, fire = 0;
  bool braking = false, wrecked = false, mission = false;
  int from = 0, to = 0; // junctions, traffic only
  P? aim;
  bool crossing = false;

  CarSpec get spec => carSpecs[type]!;
  double get fx => sin(yaw);
  double get fz => cos(yaw);
  bool get airborne => y > .25 && vy != 0;

  void drive(double dt, City city, double throttle, double steerInput,
      bool handbrake, {double boost = 1}) {
    final s = spec;
    steer += (steerInput.clamp(-1, 1) - steer) * min(1, dt * 9);
    final grounded = y <= city.rampHeight(x, z) + .05;
    if (wrecked) throttle = 0;
    braking = throttle < 0 && speed > .5;
    if (grounded) {
      if (throttle > 0) {
        final room = 1 - max(0, speed) / (s.top * boost);
        speed += throttle * s.accel * boost * (speed < 0 ? 2.5 : max(0, room) * 1.4) * dt;
      } else if (throttle < 0) {
        speed += throttle * (speed > 0 ? 24 : speed > -8 ? 7 : 0) * dt;
      } else {
        speed -= speed * .45 * dt;
        if (speed.abs() < .15) speed = 0;
      }
      if (handbrake) speed -= speed * 1.1 * dt;
      final rate = s.turn * (speed / 9).clamp(-1, 1) / (1 + speed.abs() / 38);
      final turn = steer * rate * (handbrake ? 1.45 : 1) * dt;
      yaw += turn;
      // Turning the nose leaves momentum behind as sideways slip.
      slip -= speed * sin(turn) * (handbrake ? .95 : .55);
      slip *= exp(-(handbrake ? 1.6 : s.grip) * dt);
    }
    final ox = x, oz = z;
    x += (fx * speed + cos(yaw) * slip) * dt;
    z += (fz * speed - sin(yaw) * slip) * dt;
    wheel += speed * dt / .36;

    final g = city.rampHeight(x, z);
    if (g - y > .8) {
      x = ox;
      z = oz;
      speed *= -.3;
    } else if (y > g + .01) {
      vy -= 20 * dt;
      y = max(g, y + vy * dt);
      if (y == g) vy = 0;
    } else {
      vy = ((g - y) / dt).clamp(0, 12);
      y = g;
    }
  }

  /// Collides front and rear with the city. Returns impact speed.
  double collide(City city) {
    var impact = 0.0;
    final r = spec.halfWidth + .1, off = spec.halfLen - spec.halfWidth;
    for (final o in [off, -off]) {
      final px = x + fx * o, pz = z + fz * o;
      final fix = city.resolve(px, pz, r);
      if (fix == null) continue;
      final dx = fix.x - px, dz = fix.y - pz;
      final d = sqrt(dx * dx + dz * dz);
      if (d < 1e-6) continue;
      x += dx;
      z += dz;
      final into = -(fx * dx + fz * dz) / d * speed; // closing speed
      if (into > 0) {
        impact = max(impact, into);
        speed -= speed * min(1, into.abs() / (speed.abs() + .01)) * 1.15;
        // Glancing hits turn the car along the wall instead of stopping it.
        final side = (cos(yaw) * dx - sin(yaw) * dz) / d;
        yaw += side * o.sign * min(.05, into * .01);
      }
      slip *= .5;
    }
    return impact;
  }
}

class Walker {
  Walker(this.x, this.z, this.look);
  double x, z, yaw = 0, phase = 0, speed = 0;
  final int look;
  double down = 0; // seconds knocked out
  double panic = 0;
  int block = 0, corner = 0, dir = 1;
}

enum Side { ledger, warden }

class Fighter {
  Fighter(this.x, this.z, this.side, {this.health = 60, this.armed = false, this.boss = false});
  double x, z, yaw = 0, phase = 0, speed = 0, health, cool = 1, down = 0, swing = 0;
  final Side side;
  final bool armed, boss;
  bool mission = false;
}

class Bolt {
  Bolt(this.x, this.z, this.dx, this.dz, this.damage, this.mine);
  double x, z, dx, dz, damage, life = .9;
  final bool mine;
}

enum FxKind { spark, smoke, fire, dust, pickup, splash }

class Fx {
  Fx(this.kind, this.x, this.y, this.z, this.vx, this.vy, this.vz, this.life)
    : max = life;
  final FxKind kind;
  double x, y, z, vx, vy, vz, life;
  final double max;
}

enum Weapon { baton, pulse, scatter }

extension WeaponInfo on Weapon {
  String get label => const ['Baton', 'Pulse', 'Scatter'][index];
  double get cooldown => const [.45, .28, .85][index];
  double get range => const [2.4, 38.0, 17.0][index];
}

class Pickup {
  Pickup(this.x, this.z, this.kind, this.amount);
  final double x, z;
  final int kind; // 0 cash, 1 health, 2 ammo
  final int amount;
  double age = 0;
}
