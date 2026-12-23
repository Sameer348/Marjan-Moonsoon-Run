import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// sRGB hex to the linear colour the renderer expects.
vm.Vector4 rgb(int hex, [double a = 1]) {
  double c(int shift) => pow(((hex >> shift) & 255) / 255, 2.2).toDouble();
  return vm.Vector4(c(16), c(8), c(0), a);
}

vm.Vector4 shade(vm.Vector4 c, double k) => vm.Vector4(c.x * k, c.y * k, c.z * k, c.w);

PhysicallyBasedMaterial paint({double rough = .85, double metal = 0}) =>
    PhysicallyBasedMaterial()
      ..roughnessFactor = rough
      ..metallicFactor = metal;

/// Collects flat-shaded, vertex-coloured geometry into one mesh.
class Sculpt {
  final _p = <double>[], _n = <double>[], _c = <double>[];
  final _i = <int>[];
  bool get isEmpty => _i.isEmpty;

  /// Corners counter-clockwise seen from the front.
  void quad(vm.Vector3 a, vm.Vector3 b, vm.Vector3 c, vm.Vector3 d, vm.Vector4 col) {
    final base = _p.length ~/ 3;
    // Diagonals, so quads collapsed to a triangle still get a normal.
    final n = (c - a).cross(d - b)..normalize();
    for (final v in [a, b, c, d]) {
      _p.addAll([v.x, v.y, v.z]);
      _n.addAll([n.x, n.y, n.z]);
      _c.addAll([col.x, col.y, col.z, col.w]);
    }
    _i.addAll([base, base + 1, base + 2, base, base + 2, base + 3]);
  }

  /// Quad fading from [near] (corners a, b) to [far] (corners c, d).
  void gradient(vm.Vector3 a, vm.Vector3 b, vm.Vector3 c, vm.Vector3 d, vm.Vector4 near, vm.Vector4 far) {
    quad(a, b, c, d, near);
    _c.setRange(_c.length - 8, _c.length, [...far.storage, ...far.storage]);
  }

  /// Box from base centre; [tx]/[tz] scale the top for tapers, [sx]/[sz] shift it.
  void box(double x, double y, double z, double w, double h, double d, vm.Vector4 col,
      {double tx = 1, double tz = 1, double sx = 0, double sz = 0, vm.Vector4? top, bool floor = false}) {
    vm.Vector3 v(double ax, double az, bool up) => vm.Vector3(
        x + ax * w / 2 * (up ? tx : 1) + (up ? sx : 0), y + (up ? h : 0),
        z + az * d / 2 * (up ? tz : 1) + (up ? sz : 0));
    final a = v(-1, -1, false), b = v(1, -1, false), c = v(1, 1, false), e = v(-1, 1, false);
    final f = v(-1, -1, true), g = v(1, -1, true), i = v(1, 1, true), j = v(-1, 1, true);
    quad(e, c, i, j, col); // +z
    quad(b, a, f, g, col); // -z
    quad(c, b, g, i, col); // +x
    quad(a, e, j, f, col); // -x
    if (tx * tz > .001) quad(j, i, g, f, top ?? col);
    if (floor) quad(a, b, c, e, col);
  }

  void flat(double x, double z, double w, double d, double y, vm.Vector4 col) => quad(
      vm.Vector3(x - w / 2, y, z + d / 2), vm.Vector3(x + w / 2, y, z + d / 2),
      vm.Vector3(x + w / 2, y, z - d / 2), vm.Vector3(x - w / 2, y, z - d / 2), col);

  /// Upright n-sided prism or cone.
  void tube(double x, double y, double z, double r0, double r1, double h, int n, vm.Vector4 col, {vm.Vector4? top}) {
    for (var k = 0; k < n; k++) {
      final a = k * 2 * pi / n, b = (k + 1) * 2 * pi / n;
      vm.Vector3 v(double t, double r, double yy) => vm.Vector3(x + sin(t) * r, yy, z + cos(t) * r);
      quad(v(a, r0, y), v(b, r0, y), v(b, r1, y + h), v(a, r1, y + h), col);
      if (r1 > .01) {
        quad(v(a, r1, y + h), v(b, r1, y + h), vm.Vector3(x, y + h, z), vm.Vector3(x, y + h, z), top ?? col);
      }
    }
  }

  /// Wheel-like disc pair along X.
  void wheel(double r, double w, int n, vm.Vector4 tyre, vm.Vector4 hub) {
    for (var k = 0; k < n; k++) {
      final a = k * 2 * pi / n, b = (k + 1) * 2 * pi / n;
      vm.Vector3 v(double t, double rr, double x) => vm.Vector3(x, cos(t) * rr, sin(t) * rr);
      quad(v(a, r, w / 2), v(b, r, w / 2), v(b, r, -w / 2), v(a, r, -w / 2), tyre);
      for (final s in const [1.0, -1.0]) {
        final x = s * w / 2, c = vm.Vector3(x, 0, 0);
        final p = v(a, r, x), q = v(b, r, x), hp = v(a, r * .6, x), hq = v(b, r * .6, x);
        if (s > 0) {
          quad(q, p, hp, hq, tyre);
          quad(hq, hp, c, c, k.isEven ? hub : shade(hub, .6));
        } else {
          quad(p, q, hq, hp, tyre);
          quad(hp, hq, c, c, k.isEven ? hub : shade(hub, .6));
        }
      }
    }
  }

  MeshGeometry build() => MeshGeometry.fromArrays(
    positions: Float32List.fromList(_p),
    normals: Float32List.fromList(_n),
    colors: Float32List.fromList(_c),
    indices: _i,
    retainCpuData: false,
  );
}

/// A pool of identical meshes refilled every frame.
class Flock {
  Flock(Scene scene, Geometry g, Material m, {bool shadows = true})
    : mesh = InstancedMesh(geometry: g, material: m) {
    node = Node()
      ..frustumCulled = false
      ..shadowCastingMode = shadows ? ShadowCastingMode.on : ShadowCastingMode.off
      ..addComponent(InstancedMeshComponent(mesh));
    scene.add(node);
  }
  final InstancedMesh mesh;
  late final Node node;
  int _used = 0;
  static final _hidden = vm.Matrix4.diagonal3Values(1e-5, 1e-5, 1e-5)..setTranslationRaw(0, -80, 0);

  void begin() => _used = 0;
  void put(vm.Matrix4 m, [vm.Vector4? color]) {
    if (_used < mesh.instanceCount) {
      mesh.setInstanceTransform(_used, m);
      if (color != null) mesh.setInstanceColor(_used, color);
    } else {
      mesh.addInstance(m, color: color);
    }
    _used++;
  }

  void end() {
    for (var i = _used; i < mesh.instanceCount; i++) {
      mesh.setInstanceTransform(i, _hidden);
    }
    node.visible = _used > 0;
  }
}
