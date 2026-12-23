import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:marjan/sim/city.dart';
import 'package:marjan/sim/entities.dart';
import 'package:marjan/sim/missions.dart';
import 'package:marjan/sim/profile.dart';
import 'package:marjan/sim/world.dart';

void main() {
  final city = City();

  test('every connected junction can reach every other', () {
    final live = [for (final e in city.edges.entries) if (e.value.isNotEmpty) e.key];
    expect(live.length, 80);
    for (final a in live) {
      for (final b in live) {
        expect(city.nextHop(a, b), isNonNegative, reason: '$a -> $b');
      }
    }
  });

  test('no road, doorway, lantern or mission point is inside a solid', () {
    final points = <P>[
      for (final n in city.edges.keys) if (city.edges[n]!.isNotEmpty) nodeAt(n),
      for (final p in City.places) p.pos,
      ...City.lanterns,
      ...courierStops,
      for (final m in story) ...[
        m.start,
        for (final s in m.steps) ...switch (s) {
          Go() => [s.to],
          Take() => [s.at],
          Fight() => [s.at],
          Wreck() => [s.at],
          Gather() => s.points,
          LoseHeat() => const <P>[],
        },
      ],
    ];
    for (final p in points) {
      expect(city.resolve(p.x, p.y, 1), isNull, reason: '$p');
    }
  });

  test('a car driven at a wall stops outside it and takes the hit', () {
    final s = city.solids.firstWhere((s) => s.style == Style.shop);
    final car = Car(CarType.sport, s.x, s.z - s.hd - 14, 0);
    var impact = 0.0;
    for (var i = 0; i < 240; i++) {
      car.drive(1 / 60, city, 1, 0, false);
      impact = max(impact, car.collide(city));
    }
    expect(impact, greaterThan(5));
    expect(car.z, lessThan(s.z - s.hd));
  });

  test('ramps launch cars, and they land again', () {
    final r = City.ramps[0];
    final car = Car(CarType.sport, r.x - 30, r.z, r.yaw)..speed = 25;
    var peak = 0.0;
    for (var i = 0; i < 300; i++) {
      car.drive(1 / 60, city, 1, 0, false);
      peak = max(peak, car.y);
    }
    expect(peak, greaterThan(Ramp.height));
    expect(car.y, 0);
  });

  test('respray needs a car, cash and no witnesses', () {
    final w = World(Profile()..cash = 1000, crowds: false)..addHeat(2);
    expect(w.respray(), isFalse);
    w.car = w.cars.first;
    w.wardensSee = true;
    expect(w.respray(), isFalse);
    w.wardensSee = false;
    expect(w.respray(), isTrue);
    expect(w.heat, 0);
    expect(w.profile.cash, 750);
    expect(w.spend(751), isFalse);
    expect(w.profile.cash, 750);
  });

  test('being knocked out fails the job, charges a fee and heals', () {
    final w = World(Profile()..cash = 1000, crowds: false);
    w.startMission();
    w.damagePlayer(999);
    w.update(1 / 60, Controls());
    expect(w.mode, Phase.free);
    expect(w.health, w.maxHealth);
    expect(w.profile.cash, 900);
    expect(w.profile.story, 0);
  });

  test('a courier run pays out and a late one fails', () {
    final w = World(Profile(), crowds: false)..startCourier();
    w.x = w.courierTo!.x;
    w.z = w.courierTo!.y;
    w.update(1 / 60, Controls());
    expect(w.profile.courierRuns, 1);
    expect(w.profile.cash, greaterThan(200));
    w.startCourier();
    w.timer = .001;
    w.update(1 / 60, Controls());
    expect(w.banner, 'Job failed');
  });

  test('saves round-trip and damaged saves never throw', () {
    final p = Profile()
      ..cash = 4321
      ..story = 5
      ..pulse = true
      ..lanterns = {1, 7}
      ..ventures = {6};
    final q = Profile.decode(p.encode());
    expect(q.encode(), p.encode());
    for (final bad in [null, '', '{', '[]', '{"cash":"x","lanterns":[1,"a",99],"story":-4}']) {
      final r = Profile.decode(bad);
      expect(r.story, 0);
      expect(r.cash, 200);
      expect(r.lanterns.every((i) => i < 20), isTrue);
    }
  });

  test('ten busy minutes stay finite, bounded and fast enough', () {
    final w = World(Profile(), seed: 3);
    final r = Random(1);
    final c = Controls();
    final sw = Stopwatch()..start();
    for (var i = 0; i < 60 * 600; i++) {
      if (i % 50 == 0) {
        c
          ..moveX = r.nextDouble() * 2 - 1
          ..moveY = r.nextDouble() * 2 - 1
          ..throttle = r.nextDouble() * 2 - .6
          ..steer = r.nextDouble() * 2 - 1
          ..attack = r.nextInt(4) == 0;
        if (r.nextInt(12) == 0) w.toggleCar();
      }
      w.update(1 / 60, c);
      w.cues.clear();
      expect(w.px.isFinite && w.pz.isFinite && w.heat <= 5, isTrue);
    }
    expect(w.cars.length, lessThan(60));
    expect(w.px.abs(), lessThanOrEqualTo(shore + 3));
    // ignore: avoid_print
    print('sim cost ${(sw.elapsedMicroseconds / 36000).toStringAsFixed(1)} us/frame');
  });
}
