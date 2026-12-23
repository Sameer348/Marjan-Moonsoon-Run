import 'dart:math';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import '../sim/city.dart';
import '../sim/entities.dart';
import '../sim/missions.dart';
import '../sim/world.dart';
import 'city_mesh.dart';
import 'kit.dart';
import 'models.dart';

typedef _Sky = (double, int, int, int, double); // hour, zenith, horizon, sun, sun power

/// Draws a [World]. Owns the scene and the chase camera, never game rules.
class GameView {
  GameView(this.world, int quality) {
    city = CityMesh(scene, world.city);
    for (final t in CarType.values) {
      final m = models[t] = CarModel.of(t);
      _bodies[t] = Flock(scene, m.body.build(), paint(rough: .32, metal: .15));
      _trims[t] = Flock(scene, m.trim.build(), paint(rough: .4, metal: .1));
    }
    final wheel = Sculpt()..wheel(1, .62, 12, rgb(0x17181A), rgb(0xD8CBB0));
    _wheels = Flock(scene, wheel.build(), paint());
    final skin = paint(rough: .8);
    _torso = Flock(scene, _people.torso.build(), skin);
    _head = Flock(scene, _people.head.build(), skin);
    _hair = Flock(scene, _people.hair.build(), skin);
    _limb = Flock(scene, _people.limb.build(), skin);
    _shin = Flock(scene, _people.shin.build(), skin);
    _scarf = Flock(scene, _people.scarf.build(), skin);
    final cube = Sculpt()..box(0, -.5, 0, 1, 1, 1, vm.Vector4(1, 1, 1, 1), floor: true);
    _glow = Flock(scene, cube.build(), UnlitMaterial(), shadows: false);
    _solid = Flock(scene, cube.build(), paint());
    final gem = Sculpt()
      ..tube(0, 0, 0, .5, 0, .8, 4, vm.Vector4(1, 1, 1, 1))
      ..tube(0, -.8, 0, 0, .5, .8, 4, vm.Vector4(.8, .8, .8, 1));
    _gems = Flock(scene, gem.build(), UnlitMaterial(), shadows: false);

    // Soft light pools: alpha fades out along the mesh.
    final beam = Sculpt();
    final lit = vm.Vector4(1, .9, .62, .2), off = vm.Vector4(1, .9, .62, 0);
    beam.gradient(vm.Vector3(-.8, .06, 0), vm.Vector3(.8, .06, 0), vm.Vector3(3.4, .06, 13), vm.Vector3(-3.4, .06, 13), lit, off);
    final clear = UnlitMaterial()
      ..alphaMode = AlphaMode.blend
      ..doubleSided = true;
    _beams = Flock(scene, beam.build(), clear, shadows: false);
    final ring = Sculpt();
    for (var i = 0; i < 20; i++) {
      final a = i * pi / 10, b = (i + 1) * pi / 10;
      ring.gradient(vm.Vector3(sin(a), 0, cos(a)), vm.Vector3(sin(b), 0, cos(b)),
          vm.Vector3(sin(b), 1, cos(b)), vm.Vector3(sin(a), 1, cos(a)),
          vm.Vector4(1, 1, 1, .38), vm.Vector4(1, 1, 1, 0));
    }
    _rings = Flock(scene, ring.build(), clear, shadows: false);

    scene.skybox = Skybox(_sky);
    scene.skyEnvironment = SkyEnvironment(_sky,
        refresh: SkyEnvironmentRefresh.interval,
        interval: const Duration(seconds: 6), faceResolution: 32, equirectWidth: 128);
    scene.directionalLight = _sun;
    setQuality(quality);
    snap();
  }

  final World world;
  final Scene scene = Scene();
  late final CityMesh city;
  final models = <CarType, CarModel>{};
  final _people = PeopleModel();
  final _bodies = <CarType, Flock>{}, _trims = <CarType, Flock>{};
  late final Flock _wheels, _torso, _head, _hair, _limb, _shin, _scarf, _glow, _solid, _gems, _beams, _rings;
  final _sky = GradientSkySource(sunSharpness: 900);
  final _sun = DirectionalLight(
    direction: vm.Vector3(-.5, -1, .3), castsShadow: true, shadowCascadeCount: 2,
    shadowMaxDistance: 85, shadowSoftness: .06, shadowMapResolution: 1024);
  double _sunClock = -9;

  // Camera
  double camYaw = 0, camPitch = .28, _lookHold = 0, _dist = 6, _shake = 0;
  final _eye = vm.Vector3.zero(), _look = vm.Vector3.zero();
  final camera = PerspectiveCamera(fovRadiansY: 58 * pi / 180, fovNear: .2, fovFar: 1400);

  void setQuality(int q) {
    scene.renderScale = const [.62, .8, 1.0][q];
    scene.renderQuality
      ..tier = RenderQualityTier.values[q]
      ..adaptive = true
      ..targetFrameRate = 60
      ..minRenderScale = .7;
    _sun.castsShadow = q > 0;
    _sun.shadowMapResolution = q == 2 ? 1536 : 1024;
    _post(0);
  }

  void _post(double night) {
    scene.environmentSettings = EnvironmentSettings(
      skybox: scene.skybox,
      skyEnvironment: scene.skyEnvironment,
      toneMapping: ToneMappingMode.aces,
      environmentIntensity: 1.0 + night * 2.2, // skylight, so cars and people stay readable
      exposure: 1.0 + night * .7,
      colorGradingEnabled: true,
      saturation: 1.16 - world.rain * .22,
      contrast: 1.05,
      bloomEnabled: true,
      bloomThreshold: 1.0,
      bloomIntensity: .12 + night * .16,
      vignetteEnabled: true,
      vignetteIntensity: .22,
      fogEnabled: true,
      fogColor: _sky.horizonColor,
      fogDensity: .0014 + world.rain * .005,
      fogMaxOpacity: .92,
    );
  }

  void snap() {
    camYaw = world.car?.yaw ?? world.yaw;
    _look.setValues(world.px, 1.5, world.pz);
    _eye.setFrom(_look);
  }

  void orbit(double dx, double dy) {
    camYaw += dx;
    camPitch = (camPitch + dy).clamp(-.15, .95);
    _lookHold = 1.6;
  }

  void shake(double k) => _shake = max(_shake, k);

  // ----------------------------------------------------------------- frame

  void frame(double dt) {
    _light();
    _cars();
    _peoplePass();
    _extras();
    _moveCamera(dt);
  }

  void _moveCamera(double dt) {
    final v = world.car;
    _lookHold = max(0, _lookHold - dt);
    _shake = max(0, _shake - dt * 2.5);
    if (v != null && _lookHold == 0 && v.speed.abs() > 2) {
      final want = v.speed < -3 ? v.yaw + pi : v.yaw;
      camYaw += atan2(sin(want - camYaw), cos(want - camYaw)) * min(1, dt * 3.2);
      camPitch += (.24 - camPitch) * min(1, dt * 1.5);
    }
    final want = v == null ? 5.0 : 6.2 + v.spec.halfLen * 1.1 + v.speed.abs() * .06;
    final tx = world.px, tz = world.pz, ty = (v?.y ?? 0) + (v == null ? 1.65 : 1.5);
    final dx = -sin(camYaw) * cos(camPitch), dz = -cos(camYaw) * cos(camPitch);
    // Pull in when a building is between the camera and the player.
    final room = world.city.cast(tx, tz, dx, dz, want + 1, y: ty + want * sin(max(0, camPitch))) - 1;
    final d = max(1.4, min(want, room));
    _dist += (d - _dist) * (d < _dist ? min(1, dt * 18) : min(1, dt * 3));
    _look.setValues(tx, ty, tz);
    _eye.setValues(tx + dx * _dist, max(.5, ty + sin(camPitch) * _dist), tz + dz * _dist);
    final s = _shake * _shake * .22, t = world.time * 47;
    camera.position = _eye + vm.Vector3(sin(t) * s, cos(t * 1.3) * s, sin(t * .7) * s);
    camera.target = _look.clone();
    camera.fovRadiansY = (58 + (v == null ? 0 : min(14, v.speed.abs() * .34))) * pi / 180;
  }

  /// Slow orbit of the clocktower behind the title screen.
  void cinematic(double t) {
    final a = t * .045 + 2.4;
    camera
      ..position = vm.Vector3(sin(a) * 74, 25 + sin(t * .1) * 5, cos(a) * 74)
      ..target = vm.Vector3(sin(a + pi / 2) * -16, 13, cos(a + pi / 2) * -16)
      ..fovRadiansY = 52 * pi / 180;
  }

  static const _keys = <_Sky>[
    (0, 0x0A1430, 0x1D2F55, 0x9DB6FF, 1.3),
    (4.8, 0x101D40, 0x33406A, 0x9DB6FF, 1.2),
    (6.2, 0x35609A, 0xF0A172, 0xFFB070, 1.6),
    (8.5, 0x2F86C9, 0xBFE0E2, 0xFFE7C4, 3.2),
    (15.5, 0x2A7FC4, 0xC6E2DC, 0xFFEBCB, 3.4),
    (17.6, 0x4A74AC, 0xF3C08A, 0xFFC98A, 2.6),
    (18.8, 0x38507E, 0xDB9C7C, 0xFFC09A, 1.2),
    (20.2, 0x0E1838, 0x2A3A66, 0x9DB6FF, 1.2),
    (24, 0x0A1430, 0x1D2F55, 0x9DB6FF, 1.3),
  ];

  double night = 0;

  void _light() {
    final h = world.clock, rain = world.rain;
    night = h < 5.5 || h > 19.5 ? 1 : h < 7 ? (7 - h) / 1.5 : h > 18 ? (h - 18) / 1.5 : 0;
    city.light(night, rain, world.greenFor(true), world.greenFor(false));
    if ((h - _sunClock).abs() < .1) return; // small steps keep static shadows cached
    _sunClock = h;
    var i = 0;
    while (_keys[i + 1].$1 < h) {
      i++;
    }
    final a = _keys[i], b = _keys[i + 1], t = (h - a.$1) / (b.$1 - a.$1);
    vm.Vector3 mix(int x, int y) => (rgb(x) * (1 - t) + rgb(y) * t).xyz;
    final grey = vm.Vector3(.36, .42, .45) * (1 - night * .85);
    _sky.zenithColor = mix(a.$2, b.$2) * (1 - rain * .7) + grey * rain * .5;
    _sky.horizonColor = mix(a.$3, b.$3) * (1 - rain * .65) + grey * rain * .65;
    _sky.groundColor = _sky.horizonColor * .45;
    // By night the same light stands in for the moon.
    final day = (h - 6) / 13, up = h > 6 && h < 19;
    final arc = (up ? day : ((h + 5) % 24) / 11).clamp(.08, .92) * pi;
    final dir = vm.Vector3(cos(arc), sin(arc) * .9 + .12, -.42)..normalize();
    final power = (a.$5 * (1 - t) + b.$5 * t) * (1 - rain * .72);
    _sky.sunDirection = dir;
    _sky.sunColor = mix(a.$4, b.$4) * power * (up ? 2.0 : .8);
    _sun
      ..direction = -dir
      ..color = mix(a.$4, b.$4)
      ..intensity = power;
    _post(night);
  }

  static vm.Matrix4 _at(double x, double y, double z, [double yaw = 0]) =>
      vm.Matrix4.translationValues(x, y, z)..rotateY(yaw);

  bool _far(double x, double z, double d) =>
      (x - world.px).abs() > d || (z - world.pz).abs() > d;

  void _cars() {
    for (final f in [..._bodies.values, ..._trims.values, _wheels, _beams, _glow, _solid]) {
      f.begin();
    }
    final soot = rgb(0x26211E), warden = rgb(0x0E8C86);
    for (final v in world.cars) {
      if (_far(v.x, v.z, 210)) continue;
      final m = models[v.type]!;
      final lean = v.type == CarType.bike ? -v.steer * min(1, v.speed.abs() / 14) * .5 : v.steer * min(1, v.speed.abs() / 20) * .05;
      final climb = v.y > .02 ? (v.vy * .05).clamp(-.3, .4) : 0.0;
      final base = _at(v.x, v.y + (v.x.abs() > 263 || v.z.abs() > 263 ? .1 : 0), v.z, v.yaw)
        ..rotateX(-climb)
        ..rotateZ(lean);
      final paintCol = v.wrecked ? soot : v.type == CarType.warden ? warden
          : v.role == Role.runner || v.mission ? rgb(v.type == CarType.sport ? 0xE8722A : v.tint == 3 ? 0x7FB03A : v.type == CarType.sedan ? 0xF6EBD3 : palette[v.tint % 8])
          : v.type == CarType.sport && v.tint == 1 ? rgb(0xE8722A) : tint(v.tint);
      _bodies[v.type]!.put(base, paintCol);
      _trims[v.type]!.put(base, v.wrecked ? soot : vm.Vector4(1, 1, 1, 1));
      for (final (wx, wz) in m.wheels) {
        for (final k in wx == 0 ? const [1.0] : const [-1.0, 1.0]) {
          final w = base.clone()..translateByVector3(vm.Vector3(wx * k, m.wheelRadius, wz));
          if (wz > 0) w.rotateY(v.steer * .45);
          w
            ..rotateX(v.wheel % (2 * pi))
            ..scaleByVector3(vm.Vector3(v.type == CarType.bike ? .2 : .38, m.wheelRadius, m.wheelRadius));
          _wheels.put(w, vm.Vector4(1, 1, 1, 1));
        }
      }
      if (v.wrecked) continue;
      final active = v.role != Role.parked;
      if (night > .25 && active) _beams.put(base.clone()..translateByVector3(vm.Vector3(0, 0, v.spec.halfLen)), vm.Vector4(1, 1, 1, night));
      if (v.braking && active) {
        for (final k in const [-1.0, 1.0]) {
          _glow.put(base.clone()..translateByVector3(vm.Vector3(k * v.spec.halfWidth * .72, .68, -v.spec.halfLen - .02))
            ..scaleByVector3(vm.Vector3(.3, .14, .06)), rgb(0xFF2A1C) * 1.8);
        }
      }
      if (v.role == Role.warden || (v.type == CarType.warden && world.heat > 0 && active)) {
        final on = (world.time * 6).floor().isEven;
        for (final k in const [-1.0, 1.0]) {
          _glow.put(base.clone()..translateByVector3(vm.Vector3(k * .4, 1.96, -.2))
            ..scaleByVector3(vm.Vector3(.44, .18, .24)), (k > 0) == on ? rgb(0xFFB020) * 2.6 : rgb(0x3FE0D0) * .7);
        }
      }
      // Drivers: riders on open vehicles are fully visible.
      if (active && (v.type == CarType.bike || v.type == CarType.rickshaw)) {
        _riders.add((v, base));
      }
    }
  }

  final _riders = <(Car, vm.Matrix4)>[];
  static const _skins = [0x8D5B3C, 0xB07A52, 0x6F4630, 0xC99468];
  static const _hairs = [0x17120F, 0x2A1C14, 0x17120F, 0x6B5D52];

  void _person(vm.Matrix4 root, vm.Vector4 top, vm.Vector4 legs, vm.Vector4 skin, vm.Vector4 hair,
      {double phase = 0, double speed = 0, double swing = 0, bool aim = false, bool seated = false,
      vm.Vector4? scarf, bool cap = false, double size = 1}) {
    final k = min(1.0, speed / 5), s = sin(phase) * (.25 + k * .55) * min(1, speed);
    final bob = seated ? 0.0 : cos(phase * 2).abs() * .05 * min(1, speed);
    vm.Matrix4 part(double x, double y, double z) =>
        root.clone()..scaleByVector3(vm.Vector3.all(size))..translateByVector3(vm.Vector3(x, y + bob, z));
    final hip = seated ? .12 : .84;
    final spine = part(0, hip, 0)..rotateX(seated ? .12 : k * .16);
    _torso.put(spine, top);
    final h = spine.clone()..translateByVector3(vm.Vector3(0, .6, 0));
    _head.put(h, skin);
    _hair.put(h, cap ? rgb(0x0E8C86) : hair);
    if (scarf != null) _scarf.put(spine.clone()..rotateX(-k * .1), scarf);
    for (final q in const [-1.0, 1.0]) {
      final leg = part(q * .1, hip, 0)..rotateX(seated ? -1.35 : -s * q);
      _limb.put(leg, legs);
      final knee = seated ? 1.35 : max(0.0, -sin(phase + (q > 0 ? .9 : .9 + pi))) * (.3 + k * .8) * min(1, speed);
      _shin.put(leg.clone()..translateByVector3(vm.Vector3(0, -.38, 0))..rotateX(knee), legs);
      final arm = spine.clone()..translateByVector3(vm.Vector3(q * .245, .56, 0));
      if (seated) {
        arm.rotateX(-1.1);
      } else if (q > 0 && (aim || swing > 0)) {
        arm.rotateX(aim ? -1.5 : -2.4 + (1 - swing) * 2.2);
      } else {
        arm.rotateX(s * q * .9);
      }
      arm.rotateZ(q * .08);
      _limb.put(arm.clone()..scaleByVector3(vm.Vector3(.82, .78, .82)), top);
      final hand = arm.clone()..translateByVector3(vm.Vector3(0, -.32, 0))
        ..rotateX(seated ? -.3 : -.25 - k * .7 * (aim ? 0 : 1));
      _limb.put(hand.clone()..scaleByVector3(vm.Vector3(.7, .7, .7)), skin);
      if (q > 0 && (aim || swing > 0)) {
        _solid.put(hand.clone()..translateByVector3(vm.Vector3(0, aim ? -.36 : -.5, .03))
          ..scaleByVector3(aim ? vm.Vector3(.09, .34, .16) : vm.Vector3(.06, .7, .06)), rgb(aim ? 0xF2A71B : 0x3A2A1E));
      }
    }
  }

  void _peoplePass() {
    for (final f in [_torso, _head, _hair, _limb, _shin, _scarf]) {
      f.begin();
    }
    double ground(double x, double z) {
      final rx = (x / pitch).round() * pitch, rz = (z / pitch).round() * pitch;
      final paved = min((x - rx).abs(), (z - rz).abs()) > roadHalf || x.abs() > 263 || z.abs() > 263;
      return max(paved ? .15 : 0, world.city.rampHeight(x, z));
    }
    vm.Matrix4 stand(double x, double z, double yaw, double down, double total) {
      final m = _at(x, ground(x, z), z, yaw);
      if (down <= 0) return m;
      final f = min(1.0, (total - down) * 4); // topple backwards
      return m
        ..translateByVector3(vm.Vector3(0, .12 * f, 0))
        ..rotateX(-pi / 2 * f);
    }
    for (final w in world.walkers) {
      if (_far(w.x, w.z, 95)) continue;
      final l = w.look;
      _person(stand(w.x, w.z, w.yaw, w.down, 7), tint(l), rgb(const [0x3A3F47, 0xD8CBB0, 0x5B4636, 0x2B4C8C, 0xF6EBD3][l % 5]),
          rgb(_skins[l % 4]), rgb(_hairs[(l ~/ 4) % 4]), phase: w.phase, speed: w.speed,
          scarf: l % 3 == 0 ? tint(l + 3) : null, size: .94 + (l % 7) * .018);
    }
    for (final f in world.fighters) {
      final w = f.side == Side.warden;
      _person(stand(f.x, f.z, f.yaw, f.down, 6), rgb(w ? 0x0E8C86 : f.boss ? 0xF6EBD3 : 0x2A2320), rgb(w ? 0xD8CBB0 : 0x2A2320),
          rgb(_skins[f.armed ? 1 : 2]), rgb(0x17120F), phase: f.phase, speed: f.speed, swing: f.swing,
          aim: f.armed, cap: w, scarf: w ? null : rgb(0xD9412B), size: f.boss ? 1.12 : 1);
    }
    for (final (v, base) in _riders) {
      final me = v == world.car;
      final seat = base.clone()..translateByVector3(vm.Vector3(0, v.type == CarType.bike ? .78 : .72, v.type == CarType.bike ? -.3 : .1));
      me ? _zari(seat, seated: true)
          : _person(seat, tint(v.tint + 2), rgb(0x3A3F47), rgb(_skins[v.tint % 4]), rgb(0x17120F), seated: true);
    }
    _riders.clear();
    if (world.car == null) {
      _zari(_at(world.x, ground(world.x, world.z), world.z, world.yaw),
          phase: world.phase, speed: world.speed, swing: world.swing, aim: world.weapon != Weapon.baton);
    }
    for (final f in [_torso, _head, _hair, _limb, _shin, _scarf]) {
      f.end();
    }
  }

  /// Zari: mustard work jacket, teal trousers, vermilion scarf.
  void _zari(vm.Matrix4 m, {double phase = 0, double speed = 0, double swing = 0, bool aim = false, bool seated = false}) =>
      _person(m, rgb(0xE09A1C), rgb(0x14525A), rgb(0xA8704A), rgb(0x1B1210),
          phase: phase, speed: speed, swing: swing, aim: aim, seated: seated, scarf: rgb(0xD9412B), size: 1.02);

  void _extras() {
    _gems.begin();
    _rings.begin();
    final t = world.time;
    void marker(P p, double r, vm.Vector4 c, double h) {
      // Standing in it, the glow would only cover the view.
      if (_far(p.x, p.y, r + 3)) _rings.put(_at(p.x, .18, p.y)..scaleByVector3(vm.Vector3(r, h, r)), c);
      final ex = p.x - _eye.x, ez = p.y - _eye.z;
      if (ex * ex + ez * ez < 30) return; // too close to the lens
      _gems.put(_at(p.x, h + 1.4 + sin(t * 2.4) * .18, p.y, t * 1.6)..scaleByVector3(vm.Vector3.all(.8)), c);
    }
    final gold = rgb(0xFFA51E);
    final goal = world.missionTarget;
    if (goal != null) {
      final s = world.currentStep;
      if (s is Gather) {
        for (var i = 0; i < s.points.length; i++) {
          if (!world.gathered.contains(i) && (!s.ordered || s.points[i] == goal)) marker(s.points[i], s.ordered ? 6 : 2, gold, s.ordered ? 6 : 2.4);
        }
      } else if (s is Fight || s is Wreck) {
        final y = s is Fight ? 2.7 : 3.2; // a pointer only, never hide the target
        _gems.put(_at(goal.x, y + sin(t * 3) * .12, goal.y, t * 2)..scaleByVector3(vm.Vector3.all(.5)), rgb(0xFF4A30));
      } else {
        marker(goal, 2.6, gold, 2.6);
      }
    }
    const cols = {PlaceKind.garage: 0xF2A71B, PlaceKind.clinic: 0xF6EBD3, PlaceKind.post: 0x0E8C86,
      PlaceKind.respray: 0xE05AA0, PlaceKind.armoury: 0xD9412B, PlaceKind.venture: 0x7FC04A};
    for (final p in City.places) {
      if (!_far(p.pos.x, p.pos.y, 90)) marker(p.pos, 1.4, rgb(cols[p.kind]!), 1.2);
    }
    for (var i = 0; i < City.lanterns.length; i++) {
      final l = City.lanterns[i];
      if (world.profile.lanterns.contains(i) || _far(l.x, l.y, 120)) continue;
      final y = 1.2 + sin(t * 2 + i) * .12;
      _glow.put(_at(l.x, y, l.y, t)..scaleByVector3(vm.Vector3(.42, .56, .42)), rgb(0xFF9A2E) * 2.4);
      _solid.put(_at(l.x, y + .34, l.y, t)..scaleByVector3(vm.Vector3(.56, .1, .56)), rgb(0xD9412B));
      _solid.put(_at(l.x, y - .34, l.y, t)..scaleByVector3(vm.Vector3(.5, .1, .5)), rgb(0xD9412B));
    }
    for (final p in world.pickups) {
      _glow.put(_at(p.x, .6 + sin(t * 3) * .1, p.z, t * 2)..scaleByVector3(vm.Vector3(.44, .28, .14)),
          rgb(const [0x7FC04A, 0xF6EBD3, 0xF2A71B][p.kind]) * 1.3);
    }
    for (final b in world.bolts) {
      _glow.put(_at(b.x, 1.25, b.z, atan2(b.dx, b.dz))..scaleByVector3(vm.Vector3(.09, .09, .9)),
          b.mine ? rgb(0x4FF0DC) * 3 : rgb(0xFF7A3C) * 3);
    }
    for (final f in world.fx) {
      final a = f.life / f.max;
      final (c, s) = switch (f.kind) {
        FxKind.spark => (rgb(0xFFC24A) * 3, .1 * a),
        FxKind.fire => (rgb(a > .5 ? 0xFFB52E : 0xE8501C) * (1 + a * 2), .25 + a * .7),
        FxKind.smoke => (rgb(0x57534F), .3 + (1 - a) * .9),
        FxKind.dust => (rgb(0xC9B693), .15 + (1 - a) * .4),
        FxKind.pickup => (rgb(0xFFD257) * 2, .16 * a),
        FxKind.splash => (rgb(0xBFE6E0), .12 * a),
      };
      (f.kind == FxKind.smoke || f.kind == FxKind.dust ? _solid : _glow)
          .put(_at(f.x, f.y, f.z, f.life * 5)..scaleByVector3(vm.Vector3.all(max(.02, s))), c);
    }
    for (final f in [..._bodies.values, ..._trims.values, _wheels, _beams, _glow, _solid, _gems, _rings]) {
      f.end();
    }
  }
}
