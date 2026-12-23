import 'dart:math';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import '../sim/city.dart';
import 'kit.dart';
import 'models.dart';

/// Turns the street plan into static meshes, one set per 2x2 group of blocks
/// so off-screen parts of the island are culled.
class CityMesh {
  CityMesh(this.scene, this.city) {
    _ground();
    _districts();
    _signals();
    _horizon();
  }

  final Scene scene;
  final City city;
  final windowsLit = paint(rough: .25), lamps = paint(rough: .4);
  final water = paint(rough: .12, metal: .1)..baseColorFactor = rgb(0x1C6F78);
  final road = paint(rough: .95);
  final pools = UnlitMaterial()
    ..alphaMode = AlphaMode.blend
    ..depthLayer = 2;
  final _poolNodes = <Node>[];
  final signalNS = paint(), signalEW = paint();

  static final _asphalt = rgb(0x4A4A4E), _pave = rgb(0xB9A88C), _kerb = rgb(0xD8CBB0);
  static final _line = rgb(0xEDE6D2), _grass = rgb(0x5E8C3A), _sand = rgb(0xE0C48E);
  static final _trunk = rgb(0x7A5638), _leaf = rgb(0x3F8A45), _leaf2 = rgb(0x5FA544);
  static final _teal = rgb(0x0E8C86), _gold = rgb(0xF2A71B), _red = rgb(0xD9412B), _cream = rgb(0xF6EBD3);
  static const _walls = [0xE9C893, 0xD98B5F, 0x8FBFB0, 0xF0DFC0, 0xC9727A, 0x9DB4CF, 0xE3B04B, 0xB9A7C9];

  Node _add(Sculpt s, Material m, {bool shadow = true}) {
    final n = Node(mesh: Mesh(s.build(), m))
      ..shadowStatic = true
      ..shadowCastingMode = shadow ? ShadowCastingMode.on : ShadowCastingMode.off;
    scene.add(n);
    return n;
  }

  void _ground() {
    final g = Sculpt();
    const e = 256 + roadHalf;
    g.flat(0, 0, e * 2, e * 2, 0, _asphalt);
    // Promenade ring, then sand running down into the sea.
    const p = 284.0, b = 304.0;
    for (final k in const [-1.0, 1.0]) {
      g.flat(0, k * (e + p) / 2, p * 2, p - e, .12, _pave);
      g.flat(k * (e + p) / 2, 0, p - e, e * 2, .12, _pave);
      g.box(0, 0, k * (e + .15), e * 2, .16, .3, _kerb);
      g.box(k * (e + .15), 0, 0, .3, .16, e * 2, _kerb);
    }
    vm.Vector3 v(double x, double y, double z) => vm.Vector3(x, y, z);
    g.quad(v(-b, -2, b), v(b, -2, b), v(p, .1, p), v(-p, .1, p), _sand);
    g.quad(v(b, -2, -b), v(-b, -2, -b), v(-p, .1, -p), v(p, .1, -p), _sand);
    g.quad(v(b, -2, b), v(b, -2, -b), v(p, .1, -p), v(p, .1, p), _sand);
    g.quad(v(-b, -2, -b), v(-b, -2, b), v(-p, .1, p), v(-p, .1, -p), _sand);
    _add(g, road, shadow: false);

    final sea = Sculpt()..flat(0, 0, 2400, 2400, -1.15, vm.Vector4(1, 1, 1, 1));
    _add(sea, water, shadow: false);

    final m = Sculpt();
    for (final a in city.edges.keys) {
      for (final n in city.edges[a]!) {
        if (n < a) continue;
        final ns = nodeX(a) == nodeX(n);
        final cx = (nodeX(a) + nodeX(n)) / 2, cz = (nodeZ(a) + nodeZ(n)) / 2;
        for (var t = -20.0; t <= 20; t += 8) {
          ns ? m.flat(cx, cz + t, .18, 3.6, .015, _line) : m.flat(cx + t, cz, 3.6, .18, .015, _line);
        }
        // Zebra crossings at both ends.
        for (final k in const [-1, 1]) {
          for (var i = -5; i <= 5; i++) {
            final off = i * 1.15, far = k * 23.4;
            ns ? m.flat(cx + off, cz + far, .55, 2, .015, _line) : m.flat(cx + far, cz + off, 2, .55, .015, _line);
          }
        }
      }
    }
    _add(m, paint(rough: .8)..depthLayer = 1, shadow: false);
  }

  void _districts() {
    for (var gz = 0; gz < 4; gz++) {
      for (var gx = 0; gx < 4; gx++) {
        final s = Sculpt(), lit = Sculpt(), glass = Sculpt(), bulbs = Sculpt(), pool = Sculpt();
        for (var bz = gz * 2; bz < gz * 2 + 2; bz++) {
          for (var bx = gx * 2; bx < gx * 2 + 2; bx++) {
            _slab(s, bulbs, pool, bx, bz);
          }
        }
        final x0 = -256 + gx * 128.0, z0 = -256 + gz * 128.0;
        for (final b in city.solids) {
          // Shoreline solids belong to the nearest edge group.
          final x = b.x.clamp(-255.0, 255.0), z = b.z.clamp(-255.0, 255.0);
          if (x >= x0 && x < x0 + 128 && z >= z0 && z < z0 + 128) _solid(s, lit, glass, bulbs, b);
        }
        for (final r in City.ramps) {
          final x = r.x.clamp(-255.0, 255.0), z = r.z.clamp(-255.0, 255.0);
          if (x >= x0 && x < x0 + 128 && z >= z0 && z < z0 + 128) _ramp(s, r);
        }
        _add(s, paint());
        if (!glass.isEmpty) _add(glass, _glassMat, shadow: false);
        if (!lit.isEmpty) _add(lit, windowsLit, shadow: false);
        _poolNodes.add(_add(pool, pools, shadow: false));
        if (!bulbs.isEmpty) _add(bulbs, lamps, shadow: false);
      }
    }
    // Streets removed from the grid become lawns joining their two blocks.
    final lawn = Sculpt();
    for (var n = 0; n < nodes * nodes; n++) {
      for (final m in [if (n % nodes < nodes - 1) n + 1, if (n < nodes * (nodes - 1)) n + nodes]) {
        if (!City.isRoadRemoved(n, m)) continue;
        final ns = nodeX(n) == nodeX(m), park = districtAt((nodeX(n) + nodeX(m)) / 2, (nodeZ(n) + nodeZ(m)) / 2) == District.park;
        final cx = (nodeX(n) + nodeX(m)) / 2, cz = (nodeZ(n) + nodeZ(m)) / 2;
        final c = park || cz > 100 ? _grass : _pave;
        lawn.box(cx, 0, cz, ns ? 14 : 50, .15, ns ? 50 : 14, c);
      }
    }
    lawn.box(0, 0, 0, 14, .15, 14, _pave);
    _add(lawn, paint(), shadow: false);
  }

  void _slab(Sculpt s, Sculpt bulbs, Sculpt pool, int bx, int bz) {
    final x = -224 + bx * pitch, z = -224 + bz * pitch;
    final d = districtOf(bx, bz);
    s.box(x, 0, z, slabHalf * 2, .15, slabHalf * 2, _kerb, top: _pave);
    final yard = switch (d) {
      District.park || District.teaHills => _grass,
      District.saltFlats => rgb(0xD9CDB4),
      District.harbour => rgb(0x8B857B),
      District.glasswater => rgb(0xA9B0B2),
      District.bazaar => rgb(0xC08C5C),
    };
    s.flat(x, z, lotHalf * 2, lotHalf * 2, .17, yard);
    // Street lamps: brass posts with a hanging lantern.
    for (final (lx, lz) in const [(-23.9, -12.0), (23.9, 12.0), (-12.0, 23.9), (12.0, -23.9)]) {
      s.tube(x + lx, .15, z + lz, .09, .06, 5.2, 5, rgb(0x3A3F47));
      final ix = lx.abs() > 20 ? lx.sign * .9 : 0.0, iz = lz.abs() > 20 ? lz.sign * .9 : 0.0;
      s.box(x + lx + ix / 2, 5.25, z + lz + iz / 2, ix.abs() + .1, .08, iz.abs() + .1, rgb(0x3A3F47));
      bulbs.tube(x + lx + ix, 4.65, z + lz + iz, .1, .24, .5, 6, _cream);
      s.tube(x + lx + ix, 5.15, z + lz + iz, .27, 0, .18, 6, _teal);
      // Lamplight on the ground, brightest under the lantern.
      final c = vm.Vector3(x + lx + ix, .19, z + lz + iz);
      for (var k = 0; k < 14; k++) {
        vm.Vector3 rim(int i) => c + vm.Vector3(sin(i * pi / 7) * 7.5, 0, cos(i * pi / 7) * 7.5);
        pool.gradient(c, c, rim(k), rim(k + 1), vm.Vector4(1, .68, .3, .42), vm.Vector4(1, .68, .3, 0));
      }
    }
    if (d == District.bazaar) {
      // Bunting strung over the pavement in truck-art colours.
      for (var i = 0; i < 11; i++) {
        final t = i / 10, sag = sin(t * pi) * 1.1;
        final px = x - 22 + t * 44;
        for (final k in const [-1.0, 1.0]) {
          s.quad(vm.Vector3(px - .22, 5.4 - sag, z + k * 23), vm.Vector3(px, 4.8 - sag, z + k * 23),
              vm.Vector3(px + .22, 5.4 - sag, z + k * 23), vm.Vector3(px, 5.42 - sag, z + k * 23), tint(i));
          s.quad(vm.Vector3(px + .22, 5.4 - sag, z + k * 23), vm.Vector3(px, 4.8 - sag, z + k * 23),
              vm.Vector3(px - .22, 5.4 - sag, z + k * 23), vm.Vector3(px, 5.42 - sag, z + k * 23), tint(i));
        }
      }
    }
  }

  void _windows(Sculpt lit, Sculpt glass, Solid b, double from, double floor, double w, double h, double gap, Random r) {
    for (var y = from; y + h < b.h - .4; y += floor) {
      for (final (nx, nz, half, out) in [
        (0.0, 1.0, b.hw, b.hd), (0.0, -1.0, b.hw, b.hd), (1.0, 0.0, b.hd, b.hw), (-1.0, 0.0, b.hd, b.hw),
      ]) {
        final n = max(1, (half * 2 - .8) ~/ gap);
        for (var i = 0; i < n; i++) {
          final u = (i - (n - 1) / 2) * gap;
          // Along the wall so corners stay counter-clockwise from outside.
          final ax = nz, az = -nx;
          final cx = b.x + nx * (out + .04) + ax * u, cz = b.z + nz * (out + .04) + az * u;
          vm.Vector3 v(double k, double yy) => vm.Vector3(cx + ax * k * w / 2, yy, cz + az * k * w / 2);
          final on = r.nextDouble() < .42;
          (on ? lit : glass).quad(v(-1, y), v(1, y), v(1, y + h), v(-1, y + h),
              on ? rgb(const [0xFFD58A, 0xFFE9BF, 0xFFC26B, 0xBFE6E0][r.nextInt(4)]) : rgb(0x243B44));
        }
      }
    }
  }

  void _solid(Sculpt s, Sculpt lit, Sculpt glass, Sculpt bulbs, Solid b) {
    final r = Random((b.x * 31 + b.z * 17).round());
    final wall = rgb(_walls[b.tint]);
    final w = b.hw * 2, d = b.hd * 2;
    switch (b.style) {
      case Style.shop:
        s.box(b.x, .15, b.z, w, b.h, d, wall, top: shade(wall, .8));
        s.box(b.x, b.h + .15, b.z, w + .3, .35, d + .3, _cream);
        _windows(lit, glass, b, 4, 3.2, 1.3, 1.5, 2.6, r);
        // Striped awnings and a signboard on the street side.
        final cx = -224 + blockIndex(b.x) * pitch, cz = -224 + blockIndex(b.z) * pitch;
        final front = (b.z - cz).abs() > 8;
        final sx = front ? 0.0 : (b.x - cx).sign, sz = front ? (b.z - cz).sign : 0.0;
        final half = front ? b.hw : b.hd;
        final n = (half * 2 / 1.1).floor();
        for (var i = 0; i < n; i++) {
          final u = (i - (n - 1) / 2) * 1.1, c = i.isEven ? tint(b.tint) : _cream;
          final x = b.x + (front ? u : sx * (b.hw + .55)), z = b.z + (front ? sz * (b.hd + .55) : u);
          s.box(x, 2.65, z, front ? 1.1 : 1.1, .45, front ? 1.1 : 1.1, c,
              tx: front ? 1 : .1, tz: front ? .1 : 1, sx: -sx * .5, sz: -sz * .5, floor: true);
          glass.box(b.x + (front ? u : sx * (b.hw + .02)), .3, b.z + (front ? sz * (b.hd + .02) : u),
              front ? .95 : .06, 2.2, front ? .06 : .95, rgb(0x2F4A50));
        }
        s.box(b.x + sx * (b.hw + .12), 3.2, b.z + sz * (b.hd + .12), front ? w * .7 : .16, .7, front ? .16 : d * .7, tint(b.tint + 2));
        lit.box(b.x + sx * (b.hw + .21), 3.42, b.z + sz * (b.hd + .21), front ? w * .5 : .04, .26, front ? .04 : d * .5, _cream);
        if (r.nextBool()) s.tube(b.x + 2, b.h + .5, b.z, .9, .9, 1.3, 8, rgb(0x2B4C8C)); // rooftop tank
      case Style.house:
        s.box(b.x, .15, b.z, w, b.h, d, wall);
        s.box(b.x, b.h + .15, b.z, w + 1.2, 2.2, d + 1.2, rgb(b.tint.isEven ? 0xA8482F : 0x35716B), tx: .25, tz: .25, floor: true);
        _windows(lit, glass, b, 1.3, 3.2, 1.2, 1.3, 2.8, r);
        s.box(b.x, .15, b.z + b.hd + .05, 1.1, 2.2, .14, tint(b.tint));
      case Style.warehouse:
        final c = rgb(const [0x7C8C8F, 0xA06A45, 0x5E7F86, 0x9A8F78][b.tint % 4]);
        s.box(b.x, .15, b.z, w, b.h, d, c);
        s.box(b.x, b.h + .15, b.z, w + .4, 1.8, d + .4, shade(c, .7), tx: .05);
        for (final k in const [-1.0, 1.0]) {
          s.box(b.x, .15, b.z + k * (b.hd + .04), min(5, w * .5), 4.2, .12, tint(b.tint));
          s.box(b.x, 4.9, b.z + k * (b.hd + .06), w * .6, .9, .12, _cream);
        }
        _windows(lit, glass, b, b.h - 2.3, 9, 1.8, .9, 3, r);
      case Style.container:
        for (var i = 0; i * 2.7 < b.h - .1; i++) {
          final c = tint(b.tint + i * 3);
          s.box(b.x, .15 + i * 2.7, b.z, w - (i.isOdd ? .3 : 0), 2.6, d, c, floor: true);
          for (var k = -4; k <= 4; k++) {
            s.box(b.x, .3 + i * 2.7, b.z + k * 1.1, w + .1 - (i.isOdd ? .3 : 0), 2.3, .22, shade(c, .8));
          }
        }
      case Style.tower:
        final c = rgb(const [0xC7D3D4, 0x8FB3B5, 0xE6DCC8, 0x7F98A6][b.tint % 4]);
        s.box(b.x, .15, b.z, w, b.h, d, c, top: shade(c, .6));
        s.box(b.x, .15, b.z, w + 1.2, 4, d + 1.2, shade(c, .75));
        _windows(lit, glass, b, 5, 3.6, 2.5, 2.4, 3.1, r);
        s.box(b.x, b.h + .15, b.z, w * .55, 3.4, d * .55, tint(b.tint), tx: .8, tz: .8);
        s.tube(b.x, b.h + 3.5, b.z, .14, .05, 6, 5, _cream);
        lit.box(b.x, b.h + 9.4, b.z, .4, .4, .4, _red);
        // Vertical fins catch the evening light.
        for (final k in const [-1.0, 1.0]) {
          for (final j in const [-1.0, 1.0]) {
            s.box(b.x + k * b.hw, .15, b.z + j * b.hd, .7, b.h + 1.5, .7, tint(b.tint + 1));
          }
        }
      case Style.stall:
        // Chai stall: counter, kettle, striped roof, one warm bulb.
        s.box(b.x, .15, b.z, w, 1, d, _teal, top: _cream);
        s.tube(b.x, 1.15, b.z + .4, .22, .14, .34, 7, _gold);
        for (var i = -2; i <= 2; i++) {
          s.box(b.x, 2.3, b.z + i * .62, w + 1.1, .3, .62, i.isEven ? _red : _cream, tx: .5, floor: true);
        }
        for (final k in const [-1.0, 1.0]) {
          s.box(b.x + k * .7, .15, b.z + k * 1.2, .08, 2.2, .08, _gold);
        }
        bulbs.box(b.x, 2.05, b.z, .2, .2, .2, _cream);
      case Style.tree:
        final palm = b.x.abs() > 262 || b.z.abs() > 262;
        final h = palm ? 7.5 + r.nextDouble() * 2 : 3.0, lean = (r.nextDouble() - .5) * (palm ? 1.6 : .4);
        s.box(b.x, .1, b.z, .4, h, .4, _trunk, tx: .55, tz: .55, sx: lean);
        if (palm) {
          for (var i = 0; i < 8; i++) {
            final a = i * pi / 4 + r.nextDouble() * .4, l = 2.6 + r.nextDouble();
            final top = vm.Vector3(b.x + lean, h + .1, b.z);
            vm.Vector3 at(double t, double side, double y) => top + vm.Vector3(sin(a) * t + cos(a) * side, y, cos(a) * t - sin(a) * side);
            final c = i.isEven ? _leaf : _leaf2;
            for (final k in const [1.0, -1.0]) {
              // Both faces, so fronds read from above and below.
              final p = [at(0, .12 * k, 0), at(0, -.12 * k, 0), at(l * .55, -.42 * k, .45), at(l * .55, .42 * k, .45)];
              s.quad(p[0], p[1], p[2], p[3], c);
              s.quad(at(l * .55, .42 * k, .45), at(l * .55, -.42 * k, .45), at(l, -.05 * k, -.7), at(l, .05 * k, -.7), shade(c, .85));
            }
          }
          s.box(b.x + lean, h - .25, b.z, .5, .4, .5, _gold);
        } else {
          final c = r.nextBool() ? _leaf : _leaf2;
          s.tube(b.x + lean, h - .8, b.z, 1.2, 2.3, 1.4, 7, shade(c, .8));
          s.tube(b.x + lean, h + .6, b.z, 2.3, 1.7, 1.5, 7, c);
          s.tube(b.x + lean, h + 2.1, b.z, 1.7, .4, 1.2, 7, shade(c, 1.15));
        }
      case Style.landmark:
        if (b.tint == 0) {
          // Clocktower: stepped, tiled, with a lantern crown.
          s.box(b.x, .15, b.z, 11, .8, 11, _cream);
          s.box(b.x, .9, b.z, 8, 9, 8, rgb(0xC9643F));
          s.box(b.x, 9.9, b.z, 8.8, .7, 8.8, _gold);
          s.box(b.x, 10.6, b.z, 6.6, 13, 6.6, rgb(0xD98B5F), tx: .92, tz: .92);
          s.box(b.x, 23.6, b.z, 7.4, .6, 7.4, _teal);
          s.box(b.x, 24.2, b.z, 6, 4.4, 6, _cream);
          for (final (nx, nz) in const [(0.0, 1.0), (0.0, -1.0), (1.0, 0.0), (-1.0, 0.0)]) {
            lit.box(b.x + nx * 3.02, 25.1, b.z + nz * 3.02, nx == 0 ? 2.8 : .1, 2.8, nz == 0 ? 2.8 : .1, _cream);
            s.box(b.x + nx * 3.1, 26.4, b.z + nz * 3.1, .14, 1.2, .14, _red);
            s.box(b.x + nx * 4.02, 1, b.z + nz * 4.02, nx == 0 ? 2.6 : .12, 5, nz == 0 ? 2.6 : .12, _teal);
          }
          s.tube(b.x, 28.6, b.z, 3.4, 2.6, 1.4, 8, _teal);
          s.tube(b.x, 30, b.z, 2.6, .1, 4.4, 8, _gold);
        } else {
          for (var i = 0; i < 6; i++) {
            s.tube(b.x, i * 4.0, b.z, 3.6 - i * .28, 3.6 - (i + 1) * .28, 4, 12, i.isEven ? _cream : _teal);
          }
          s.tube(b.x, 24, b.z, 2.9, 2.9, .5, 12, _gold);
          lit.tube(b.x, 24.5, b.z, 1.5, 1.5, 2.6, 8, _cream);
          s.tube(b.x, 27.1, b.z, 2.3, 0, 2.4, 12, _red);
        }
    }
  }

  void _ramp(Sculpt s, Ramp r) {
    vm.Vector3 v(double side, double y, double along) => vm.Vector3(
        r.x + sin(r.yaw) * along + cos(r.yaw) * side, y, r.z + cos(r.yaw) * along - sin(r.yaw) * side);
    const l = Ramp.halfLen, w = Ramp.halfWidth, h = Ramp.height;
    for (var i = 0; i < 5; i++) {
      final a = -l + i * 2 * l / 5, b = a + 2 * l / 5;
      double y(double t) => (t + l) / (2 * l) * h + .06;
      s.quad(v(-w, y(a), a), v(w, y(a), a), v(w, y(b), b), v(-w, y(b), b), i.isEven ? _gold : _red);
      s.quad(v(w, y(a), a), v(-w, y(a), a), v(-w, y(b), b), v(w, y(b), b), i.isEven ? _gold : _red);
    }
    for (final k in const [-1.0, 1.0]) {
      s.quad(v(k * w, 0, -l), v(k * w, 0, l), v(k * w, h, l), v(k * w, .06, -l), _teal);
      s.quad(v(k * w, 0, l), v(k * w, 0, -l), v(k * w, .06, -l), v(k * w, h, l), _teal);
    }
    s.quad(v(w, 0, l), v(-w, 0, l), v(-w, h, l), v(w, h, l), _teal);
    s.quad(v(-w, 0, l), v(w, 0, l), v(w, h, l), v(-w, h, l), _teal);
  }

  void _signals() {
    final post = Sculpt(), ns = Sculpt(), ew = Sculpt();
    for (final n in city.edges.keys) {
      if (city.edges[n]!.length < 3) continue;
      final x = nodeX(n), z = nodeZ(n);
      for (final k in const [-1.0, 1.0]) {
        post.box(x + k * 7.6, .1, z + k * 7.6, .14, 4.4, .14, _teal);
        post.box(x + k * 7.6, 3.5, z + k * 7.6, .5, .95, .5, rgb(0x1B1D21));
        ns.box(x + k * 7.6, 3.65, z + k * 7.6, .32, .65, .56, vm.Vector4(1, 1, 1, 1));
        ew.box(x + k * 7.6, 3.65, z + k * 7.6, .56, .65, .32, vm.Vector4(1, 1, 1, 1));
      }
    }
    _add(post, paint());
    _add(ns, signalNS, shadow: false);
    _add(ew, signalEW, shadow: false);
  }

  void _horizon() {
    final s = Sculpt(), r = Random(4);
    // Neighbouring islands and moored cargo ships.
    for (var i = 0; i < 16; i++) {
      final a = i * 2 * pi / 16 + r.nextDouble() * .25, d = 620 + r.nextDouble() * 160;
      final h = 40 + r.nextDouble() * 80, w = 70 + r.nextDouble() * 90;
      s.tube(sin(a) * d, -4, cos(a) * d, w, w * .2, h, 7, rgb(i.isEven ? 0x4F8468 : 0x5C9278));
    }
    for (final (x, z) in const [(-350.0, 40.0), (-370.0, -110.0), (90.0, 390.0)]) {
      s.box(x, -2, z, 16, 7, 66, rgb(0x8C3B2A), tx: 1.12, tz: 1.05);
      s.box(x, 5, z - 24, 12, 12, 10, _cream);
      for (var i = 0; i < 4; i++) {
        s.box(x, 5, z - 10 + i * 10, 13, 3.0 + (i % 3) * 2.6, 9, tint(i + 1));
      }
    }
    // Harbour cranes on the promenade edge.
    for (final z in const [-40.0, 60.0]) {
      for (final k in const [-1.0, 1.0]) {
        s.box(-296 + k * 3, -2, z - 4, .8, 24, .8, _gold);
        s.box(-296 + k * 3, -2, z + 4, .8, 24, .8, _gold);
      }
      s.box(-306, 22, z, 44, 1.6, 2.4, _gold, floor: true);
      s.box(-292, 23.6, z, 5, 3, 4, _red);
    }
    _add(s, paint(), shadow: false);
  }

  static final _glassMat = paint(rough: .18, metal: .35);

  /// [night] 0..1 and [rain] 0..1 retune the shared materials.
  void light(double night, double rain, bool nsGreen, bool ewGreen) {
    windowsLit.emissiveFactor = vm.Vector4(1, .78, .45, 1);
    windowsLit.emissiveStrength = .05 + night * .62;
    lamps.emissiveFactor = vm.Vector4(1, .72, .35, 1);
    lamps.emissiveStrength = .1 + night * 5;
    pools.baseColorFactor = vm.Vector4(1, 1, 1, night);
    for (final n in _poolNodes) {
      n.visible = night > .05;
    }
    road.roughnessFactor = .95 - rain * .62;
    final go = rgb(0x25C46B), stop = rgb(0xE0342B);
    for (final (m, on) in [(signalNS, nsGreen), (signalEW, ewGreen)]) {
      m.baseColorFactor = on ? go : stop;
      m.emissiveFactor = on ? go : stop;
      m.emissiveStrength = 1.6;
    }
  }
}
