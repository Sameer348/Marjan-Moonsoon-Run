import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show Scene, SceneView;
import 'package:marjan/render/game_view.dart';
import 'package:marjan/sim/entities.dart';
import 'package:marjan/sim/profile.dart';
import 'package:marjan/sim/world.dart';
import 'package:marjan/ui/game_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stages real gameplay and saves store screenshots. iOS simulator only:
/// flutter run -t tool/shots.dart --dart-define=OUT=/absolute/folder
/// Add --dart-define=BARE=true for the same scenes without the HUD.
const out = String.fromEnvironment('OUT');
const bare = bool.fromEnvironment('BARE');

class Shot {
  const Shot(this.name, this.hour, this.type, this.x, this.z, this.yaw, this.speed,
      {this.rain = 0, this.heat = 0, this.tint = 0, this.look = 0, this.pitch = .2, this.gas = .8, this.extra});
  final String name;
  final double hour, x, z, yaw, speed, rain, heat, look, pitch, gas;
  final int tint;
  final CarType? type; // null on foot
  final void Function(World)? extra;
}

void _chase(World w) {
  for (final (dx, dz) in const [(-3.0, -7.5), (2.6, -9.5), (6.0, -15.0)]) {
    w.cars.add(Car(CarType.warden, w.px + dx, w.pz + dz, 0, role: Role.warden)..speed = 31);
  }
}

void _brawl(World w) {
  w.weapon = Weapon.pulse;
  for (final (dx, dz, armed) in const [(-3.0, 9.0, false), (1.5, 11.0, true), (4.0, 8.0, false)]) {
    w.fighters.add(Fighter(w.px + dx, w.pz + dz, Side.ledger, armed: armed)..yaw = pi);
  }
}

// In clock order, because the sky's reflections follow the time with a delay;
// the last scene repeats so they settle.
final shots = [
  const Shot('hills', 8, CarType.bike, 125, 120, 0, 22, tint: 3, look: -.4, pitch: .3),
  const Shot('stunt', 9, CarType.bike, -78, -278, pi / 2, 34, look: -.75, pitch: .02),
  const Shot('bazaar', 10, CarType.rickshaw, -67, -40, 0, 15, tint: 1, look: .35),
  const Shot('brawl', 15, null, -66, -52, 0, 0, extra: _brawl, look: .1, pitch: .18),
  const Shot('harbour', 16, CarType.truck, -195, -200, 0, 16, tint: 0, look: .55, pitch: .18),
  const Shot('sunset', 17.7, CarType.sport, 61, -240, 0, 34, tint: 1, look: -.25, pitch: .14),
  const Shot('chase', 18.4, CarType.hatch, -3, -230, 0, 17, heat: 4, gas: .15, look: 2.8, pitch: .2, extra: _chase),
  const Shot('monsoon', 20.6, CarType.sedan, 125, -30, 0, 22, rain: .9, look: .3, pitch: .16),
  const Shot('monsoon', 20.6, CarType.sedan, 125, -30, 0, 22, rain: .9, look: .3, pitch: .16),
];

final _key = GlobalKey();

Future<void> _grab(String name) async {
  final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final im = await b.toImage(pixelRatio: 3);
  final bytes = await im.toByteData(format: ui.ImageByteFormat.png);
  await File('$out/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  debugPrint('shot $name');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft]);
  await Scene.initializeStaticResources();
  final p = Profile()
    ..story = 5 ..cash = 12480 ..pulse = true ..ammo = 90 ..seenHelp = true;
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({'marjan.save': p.encode()});
  var n = -1, t = 99.0, part = 0;
  Car? ride;
  void stage(World w, Controls c, GameView v, double dt) {
    if (n < 0 && (t -= dt) > 95) return; // let the scene warm up
    if (n < 0 || t > 3.6) {
      if (n + 1 == shots.length) {
          File('$out/done').createSync();
          return;
        }
      final s = shots[++n];
      t = 0;
      part = 0;
      w.cars.removeWhere((k) => k == ride || k.role == Role.warden ||
          (k.x - s.x).abs() < 14 && (k.z - s.z).abs() < 60 || (k.z - s.z).abs() < 14 && (k.x - s.x).abs() < 60);
      w.fighters.clear();
      w.car = ride = null;
      w
        ..x = s.x ..z = s.z ..yaw = s.yaw ..clock = s.hour ..health = w.maxHealth
        ..weapon = Weapon.baton;
      if (s.type case final type?) {
        ride = Car(type, s.x, s.z, s.yaw, role: Role.player, tint: s.tint)..speed = s.speed;
        w.cars.add(ride!);
        w.car = ride;
      }
      s.extra?.call(w);
      v.snap();
    }
    final s = shots[n];
    t += dt;
    w
      ..rain = s.rain ..heat = s.heat ..arrest = 0;
    if (s.heat > 0) w.wardensSee = true;
    ride?.health = ride!.spec.health;
    c
      ..throttle = s.type == null ? 0 : s.gas ..steer = 0 ..attack = s.type == null && t > .6;
    v.orbit(0, 0); // hold the framing
    v
      ..camYaw = (ride?.yaw ?? s.yaw) + s.look ..camPitch = s.pitch;
    if (part < 3 && t > 1.2 + part * .8) {
      final name = '${s.name}$part';
      part++;
      WidgetsBinding.instance.addPostFrameCallback((_) => _grab(name));
    }
  }

  final world = World(p), controls = Controls(), view = GameView(world, 2);
  runApp(MaterialApp(debugShowCheckedModeBanner: false, home: RepaintBoundary(key: _key,
    child: bare
        ? SceneView(view.scene, cameraBuilder: (_) => view.camera, onTick: (_, dt) {
            stage(world, controls, view, dt);
            world.update(dt, controls);
            view.frame(dt);
          })
        : GameScreen(prefs: await SharedPreferences.getInstance(), pilot: stage))));
}
