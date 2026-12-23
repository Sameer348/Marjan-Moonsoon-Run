import 'package:vector_math/vector_math.dart' as vm;
import '../sim/entities.dart';
import 'kit.dart';

/// Truck-art palette used across the game.
const palette = [0x0E8C86, 0xF2A71B, 0xD9412B, 0xF6EBD3, 0x2B4C8C, 0x7FB03A, 0xB8327A, 0x3A3F47];
vm.Vector4 tint(int i) => rgb(palette[i % palette.length]);

final _white = vm.Vector4(1, 1, 1, 1);
final _glass = rgb(0x16242C), _dark = rgb(0x1B1D21), _chrome = rgb(0xC9CDD1);
final _gold = rgb(0xF2A71B), _red = rgb(0xD9412B), _teal = rgb(0x0E8C86), _cream = rgb(0xF6EBD3);
final _lampF = rgb(0xFFF3CF), _lampR = rgb(0xE0241B);

/// Every vehicle is two meshes: a white body that takes the instance tint and
/// fixed-colour trim. Origin on the ground, nose towards +Z.
class CarModel {
  CarModel(this.wheels, this.wheelRadius);
  final body = Sculpt(), trim = Sculpt();
  final List<(double, double)> wheels;
  final double wheelRadius;

  void _lamps(double w, double y, double front, double rear, [double s = .3]) {
    for (final k in const [-1.0, 1.0]) {
      trim.box(k * w, y, front, s, .16, .06, _lampF);
      trim.box(k * w, y, -rear, s, .16, .06, _lampR);
    }
  }

  static CarModel of(CarType t) {
    switch (t) {
      case CarType.hatch:
        final m = CarModel(const [(.78, 1.2), (.78, -1.2)], .34);
        m.body.box(0, .3, 0, 1.72, .55, 3.8, _white, tx: .96, tz: .97);
        m.body.box(0, 1.38, -.35, 1.3, .1, 1.7, _white, tx: .9, tz: .9);
        m.trim.box(0, .85, -.3, 1.6, .54, 2.4, _glass, tx: .82, tz: .72);
        m.trim.box(0, .28, 0, 1.76, .14, 3.86, _dark);
        m.trim.box(0, .62, 0, 1.75, .07, 3.1, _cream);
        return m.._lamps(.6, .6, 1.87, 1.87);
      case CarType.sedan:
        final m = CarModel(const [(.88, 1.45), (.88, -1.4)], .37);
        m.body.box(0, .32, 0, 1.92, .55, 4.6, _white, tx: .95, tz: .98);
        m.body.box(0, 1.42, -.25, 1.4, .08, 1.7, _white, tx: .92, tz: .9);
        m.trim.box(0, .87, -.2, 1.74, .56, 2.7, _glass, tx: .8, tz: .62);
        m.trim.box(0, .3, 0, 1.96, .13, 4.66, _chrome);
        m.trim.box(0, .5, 2.28, .9, .26, .08, _chrome);
        return m.._lamps(.72, .62, 2.27, 2.27);
      case CarType.sport:
        final m = CarModel(const [(.9, 1.35), (.9, -1.3)], .36);
        m.body.box(0, .24, 0, 1.96, .42, 4.4, _white, tx: .92, tz: .96);
        m.body.box(0, .66, 1.3, 1.6, .12, 1.5, _white, tx: .8, tz: .7, sz: -.2);
        m.body.box(0, 1.08, -.4, 1.2, .07, 1.1, _white);
        m.trim.box(0, .66, -.35, 1.66, .45, 2.4, _glass, tx: .74, tz: .5);
        m.trim.box(0, .22, 0, 2, .1, 4.44, _dark);
        for (final k in const [-.7, .7]) {
          m.trim.box(k, .66, -1.95, .08, .32, .2, _dark);
        }
        m.body.box(0, .96, -1.98, 1.85, .06, .42, _white);
        m.trim.box(0, .665, .9, .3, .125, 2.2, _gold, sz: -.1);
        return m.._lamps(.68, .46, 2.13, 2.13, .42);
      case CarType.rickshaw:
        // Three wheels, bulging canopy, brass trim.
        final m = CarModel(const [(.62, -.75), (0, 1.05)], .27);
        m.body.box(0, .28, -.25, 1.4, .62, 1.9, _white, tx: .96);
        m.body.box(0, .28, 1.0, .85, .62, .8, _white, tx: .7, tz: .6, sz: -.1);
        m.body.box(0, 1.55, -.2, 1.42, .3, 2.1, _white, tx: .8, tz: .84);
        for (final k in const [-.62, .62]) {
          m.trim.box(k, .9, .62, .07, .68, .07, _gold);
          m.trim.box(k, .9, -1.05, .07, .68, .07, _gold);
          m.trim.box(k * 1.13, .6, -.25, .05, .16, 1.7, _gold);
          m.trim.box(k * 1.14, .42, -.25, .05, .12, 1.7, _red);
        }
        m.trim.box(0, .9, .72, 1.1, .5, .06, _glass, tx: .95, sz: -.12);
        m.trim.box(0, .8, -.75, 1.15, .5, .28, _red);
        m.trim.box(0, 1.52, -.2, 1.48, .07, 2.16, _gold);
        m.trim.box(0, .62, 1.36, .26, .22, .1, _lampF);
        for (final k in const [-.5, .5]) {
          m.trim.box(k, .5, -1.2, .18, .14, .05, _lampR);
        }
        return m;
      case CarType.truck:
        // Painted panels, a crowned prow over the cab and hanging chains.
        final m = CarModel(const [(1.08, 2.25), (1.08, -1.3), (1.08, -2.4)], .48);
        m.body.box(0, .55, 2.35, 2.3, 1.75, 1.9, _white, tx: .94, tz: .9);
        m.body.box(0, .75, -1.1, 2.44, 1.7, 4.5, _white);
        m.trim.box(0, .5, 0, 2.2, .25, 6.7, _dark);
        m.trim.box(0, 1.35, 3.25, 1.9, .72, .08, _glass, sz: -.06);
        m.trim.box(0, 2.3, 2.3, 2.5, .95, 1.5, _gold, tx: .8, tz: .7, top: _red);
        m.trim.box(0, 2.5, 3.0, 1.1, .5, .1, _teal, tx: .5, sz: -.12);
        const cols = [0x0E8C86, 0xF2A71B, 0xD9412B, 0x2B4C8C, 0xB8327A];
        for (var i = 0; i < 5; i++) {
          for (final k in const [-1.235, 1.235]) {
            m.trim.box(k, 1.05, -2.9 + i * .9, .05, 1.05, .74, rgb(cols[i]), tz: .9);
            m.trim.box(k * 1.02, 1.35, -2.9 + i * .9, .05, .42, .32, _cream, tz: .3);
          }
        }
        m.trim.box(0, 2.45, -1.1, 2.56, .16, 4.6, _gold);
        for (var i = -5; i <= 5; i++) {
          m.trim.box(i * .2, .32, 3.34, .05, .24, .04, _chrome);
        }
        m.trim.box(0, .55, 3.34, 2.36, .28, .1, _red);
        m.trim.box(0, 1.0, -3.37, 1.6, 1.1, .06, _teal, tx: .6);
        return m.._lamps(.9, .9, 3.33, 3.4);
      case CarType.bike:
        final m = CarModel(const [(0, .72), (0, -.7)], .34);
        m.body.box(0, .62, .12, .3, .26, .7, _white, tx: .7, tz: .8);
        m.body.box(0, .66, -.6, .24, .16, .5, _white, tz: .7);
        m.trim.box(0, .34, 0, .24, .34, .7, _dark);
        m.trim.box(0, .84, -.32, .26, .08, .72, _dark);
        m.trim.box(0, .96, .55, .72, .05, .06, _chrome);
        m.trim.box(0, .5, .66, .08, .5, .08, _chrome, sz: -.12);
        m.trim.box(0, .78, .74, .2, .18, .1, _lampF);
        m.trim.box(0, .7, -.88, .16, .1, .05, _lampR);
        return m;
      case CarType.warden:
        // Boxy teal-and-cream patrol jeep with an amber lantern bar.
        final m = CarModel(const [(.9, 1.35), (.9, -1.35)], .42);
        m.body.box(0, .42, 0, 1.96, .72, 4.3, _white, tx: .98, tz: .98);
        m.body.box(0, 1.72, -.5, 1.8, .1, 2.6, _white);
        m.trim.box(0, 1.14, -.5, 1.76, .58, 2.6, _glass, tx: .94, tz: .9);
        m.trim.box(0, .72, 0, 2, .24, 4.1, _cream);
        m.trim.box(0, .4, 2.2, 1.8, .3, .16, _dark);
        m.trim.box(0, .8, -2.22, .7, .7, .2, _dark);
        m.trim.box(0, 1.82, -.2, 1.3, .06, .3, _dark);
        return m.._lamps(.74, .8, 2.14, 2.14);
    }
  }
}

/// Body parts are modelled white, pivot at the joint, and tinted per person.
class PeopleModel {
  final torso = Sculpt(), head = Sculpt(), hair = Sculpt(), limb = Sculpt(), shin = Sculpt(), scarf = Sculpt();
  PeopleModel() {
    torso.box(0, 0, 0, .36, .3, .23, _white, tx: 1.06);
    torso.box(0, .3, 0, .38, .3, .24, _white, tx: 1.16, tz: .92);
    head.tube(0, 0, 0, .07, .07, .08, 6, _white);
    head.box(0, .07, .01, .2, .12, .21, _white, tx: 1.12, tz: 1.08, floor: true);
    head.box(0, .19, .01, .224, .12, .226, _white, tx: .86, tz: .86);
    head.box(0, .16, .125, .045, .05, .04, _white);
    final eye = rgb(0x14100E);
    for (final k in const [-.05, .05]) {
      head.box(k, .2, .118, .028, .03, .012, eye);
    }
    hair.box(0, .21, -.02, .25, .13, .23, _white, tx: .84, tz: .84);
    hair.box(0, .07, -.095, .24, .16, .07, _white);
    limb.box(0, -.4, 0, .105, .42, .12, _white, tx: 1.25, tz: 1.2, floor: true);
    shin.box(0, -.4, 0, .1, .42, .12, _white, tx: 1.15, tz: 1.1, floor: true);
    shin.box(0, -.45, .045, .12, .08, .25, _dark, floor: true);
    // Zari's trailing scarf; also worn by some passers-by.
    scarf.box(0, .56, 0, .3, .1, .3, _white, tx: .8, tz: .8);
    scarf.box(.07, .1, -.17, .13, .5, .03, _white, floor: true);
  }
}
