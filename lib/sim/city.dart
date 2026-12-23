import 'dart:math';

/// Marjan's street plan: a 9x9 grid of junctions with a few streets removed,
/// 64 m apart. World is metres on X/Z, +Y up; yaw 0 faces +Z, positive turns to +X.
const nodes = 9;
const pitch = 64.0;
const roadHalf = 7.0;
const slabHalf = 25.0; // block incl. pavement
const lotHalf = 21.5;
const shore = 292.0; // walkable limit

typedef P = Point<double>;

double nodeX(int n) => (n % nodes - 4) * pitch;
double nodeZ(int n) => (n ~/ nodes - 4) * pitch;
P nodeAt(int n) => P(nodeX(n), nodeZ(n));

enum District { harbour, bazaar, glasswater, teaHills, saltFlats, park }

extension DistrictName on District {
  String get label => const {
    District.harbour: 'Old Harbour',
    District.bazaar: 'Lantern Bazaar',
    District.glasswater: 'Glasswater',
    District.teaHills: 'Tea Hills',
    District.saltFlats: 'Salt Flats',
    District.park: 'Clocktower Park',
  }[this]!;
}

District districtOf(int bx, int bz) {
  if ((bx == 3 || bx == 4) && (bz == 3 || bz == 4)) return District.park;
  if (bx <= 1) return District.harbour;
  if (bz >= 6) return District.teaHills;
  if (bx >= 5 && bz >= 3) return District.glasswater;
  if (bz <= 1) return District.saltFlats;
  return District.bazaar;
}

int blockIndex(double v) => ((v + 256) / pitch).floor().clamp(0, 7);
District districtAt(double x, double z) =>
    districtOf(blockIndex(x), blockIndex(z));

enum Style { shop, house, warehouse, tower, container, stall, landmark, tree }

/// Axis-aligned solid. Rendered by style, collided with as a box.
class Solid {
  const Solid(this.x, this.z, this.hw, this.hd, this.h, this.style, this.tint);
  final double x, z, hw, hd, h;
  final Style style;
  final int tint;
}

class Ramp {
  const Ramp(this.x, this.z, this.yaw);
  final double x, z, yaw;
  static const halfLen = 5.0, halfWidth = 3.0, height = 2.2;

  /// Surface height at a point, or 0 when off the ramp.
  double heightAt(double px, double pz) {
    final dx = px - x, dz = pz - z;
    final along = dx * sin(yaw) + dz * cos(yaw);
    final side = dx * cos(yaw) - dz * sin(yaw);
    if (along.abs() > halfLen || side.abs() > halfWidth) return 0;
    return (along + halfLen) / (2 * halfLen) * height;
  }
}

enum PlaceKind { garage, clinic, post, respray, armoury, venture }

class Place {
  const Place(this.kind, this.name, this.pos, {this.price = 0, this.income = 0});
  final PlaceKind kind;
  final String name;
  final P pos;
  final int price, income;
}

class City {
  City() {
    _build();
    _buildRoutes();
  }

  final solids = <Solid>[];
  final _buckets = List.generate(100, (_) => <Solid>[]);
  final edges = <int, List<int>>{};
  late final List<int> _next; // [from * n + to] -> next junction
  late final List<int> _dist;

  static const ramps = [
    Ramp(-32, -278, pi / 2),
    Ramp(150, -278, -pi / 2),
    Ramp(278, 40, 0),
    Ramp(-278, 120, pi),
    Ramp(60, 278, pi / 2),
  ];

  /// Doorways sit on the pavement, so cars and people can both reach them.
  static const places = [
    Place(PlaceKind.garage, 'Khan & Daughter Garage', P(-40, -72)),
    Place(PlaceKind.clinic, 'Marjan Clinic', P(88, -56)),
    Place(PlaceKind.post, 'Warden Post', P(88, 72)),
    Place(PlaceKind.respray, 'Rang Respray', P(-72, 40)),
    Place(PlaceKind.respray, 'Hilltop Respray', P(72, 168)),
    Place(PlaceKind.armoury, 'Pulse & Spark', P(32, -72)),
    Place(PlaceKind.venture, 'Dockside Chai Stall', P(-168, -56),
        price: 2500, income: 120),
    Place(PlaceKind.venture, 'Bazaar Kite Shop', P(-32, 72),
        price: 6000, income: 260),
    Place(PlaceKind.venture, 'Glasswater Juice Bar', P(168, 56),
        price: 12000, income: 480),
  ];

  static final lanterns = [
    const P(-278, -278), const P(278, 278), const P(-278, 278),
    const P(278, -278), const P(0, 22), const P(-22, 0), const P(22, 6),
    const P(-246, -30), const P(-246, 98), const P(-138, 224),
    const P(-24, 246), const P(118, 246), const P(246, 96), const P(246, -84),
    const P(118, -246), const P(-10, -246), const P(-138, -246),
    const P(182, 160), const P(74, -160), const P(-74, 160),
  ];

  static bool isRoadRemoved(int a, int b) {
    final lo = min(a, b), hi = max(a, b);
    const centre = 4 * nodes + 4; // the park swallows the middle junction
    if (lo == centre || hi == centre) return true;
    return (lo == 3 * nodes && hi == 3 * nodes + 1) || // long dock
        (lo == 7 * nodes + 6 && hi == 8 * nodes + 6); // tea terraces
  }

  void _build() {
    for (var n = 0; n < nodes * nodes; n++) {
      edges[n] = [
        if (n % nodes > 0) n - 1,
        if (n % nodes < nodes - 1) n + 1,
        if (n >= nodes) n - nodes,
        if (n < nodes * (nodes - 1)) n + nodes,
      ].where((m) => !isRoadRemoved(n, m)).toList();
    }
    final r = Random(11);
    for (var bz = 0; bz < 8; bz++) {
      for (var bx = 0; bx < 8; bx++) {
        _fillBlock(bx, bz, r);
      }
    }
    // Clocktower in the middle of the park, lighthouse on the harbour corner.
    solids.add(const Solid(0, 0, 4, 4, 34, Style.landmark, 0));
    solids.add(const Solid(-280, -200, 4, 4, 30, Style.landmark, 1));
    for (var i = -8; i <= 8; i++) {
      final v = i * 32.0 + 9;
      for (final s in const [-1.0, 1.0]) {
        _tree(v, 270 * s);
        _tree(270 * s, v);
      }
    }
    for (final s in solids) {
      for (var gx = _cell(s.x - s.hw - 3); gx <= _cell(s.x + s.hw + 3); gx++) {
        for (var gz = _cell(s.z - s.hd - 3); gz <= _cell(s.z + s.hd + 3); gz++) {
          _buckets[gz * 10 + gx].add(s);
        }
      }
    }
  }

  void _tree(double x, double z) =>
      solids.add(Solid(x, z, .35, .35, 7, Style.tree, 0));

  void _fillBlock(int bx, int bz, Random r) {
    final cx = -224 + bx * pitch, cz = -224 + bz * pitch;
    final d = districtOf(bx, bz);
    void add(double x, double z, double hw, double hd, double h, Style s) =>
        solids.add(Solid(cx + x, cz + z, hw, hd, h, s, r.nextInt(8)));

    switch (d) {
      case District.park:
        for (var i = 0; i < 9; i++) {
          final x = cx - 18 + r.nextDouble() * 36, z = cz - 18 + r.nextDouble() * 36;
          if (x.abs() > 12 && z.abs() > 12) _tree(x, z);
        }
      case District.harbour:
        if ((bx + bz).isEven) {
          add(-10, 0, 10, 19, 9 + r.nextDouble() * 4, Style.warehouse);
          add(12, -10, 7, 8, 7, Style.warehouse);
          add(12, 11, 6, 7, 8, Style.warehouse);
        } else {
          for (var i = -1; i <= 1; i++) {
            for (var j = -1; j <= 1; j++) {
              if (r.nextDouble() < .78) {
                add(i * 13.0, j * 13.0, 2.6, 5.2,
                    2.7 * (1 + r.nextInt(3)), Style.container);
              }
            }
          }
        }
      case District.glasswater:
        if (r.nextDouble() < .45) {
          add(0, 0, 14, 14, 48 + r.nextDouble() * 42, Style.tower);
        } else {
          add(-11, -10, 8, 9, 26 + r.nextDouble() * 30, Style.tower);
          add(11, 10, 8, 9, 22 + r.nextDouble() * 34, Style.tower);
          _tree(cx + 12, cz - 12);
          _tree(cx - 12, cz + 12);
        }
      case District.bazaar:
        // Shopfronts around the edge, a courtyard in the middle.
        for (var i = -1; i <= 1; i++) {
          final h1 = 6 + r.nextInt(3) * 3.2, h2 = 6 + r.nextInt(3) * 3.2;
          add(i * 14.0, -15, 6.6, 6, h1, Style.shop);
          add(i * 14.0, 15, 6.6, 6, h2, Style.shop);
        }
        add(-15, 0, 5.5, 5, 6 + r.nextInt(2) * 3.2, Style.shop);
        add(15, 0, 5.5, 5, 6 + r.nextInt(2) * 3.2, Style.shop);
        add(21.9, -3, .8, 1.3, 2.4, Style.stall);
      case District.teaHills:
      case District.saltFlats:
        for (final sx in const [-1, 1]) {
          for (final sz in const [-1, 1]) {
            if (r.nextDouble() < .85) {
              add(sx * 11.5, sz * 11.5, 5 + r.nextDouble() * 1.5,
                  5 + r.nextDouble() * 1.5, 4 + r.nextInt(2) * 3.2, Style.house);
            }
            _tree(cx + sx * 20, cz + sz * 3.0);
          }
        }
    }
  }

  static int _cell(double v) => ((v + 320) / 64).floor().clamp(0, 9);
  List<Solid> near(double x, double z) => _buckets[_cell(z) * 10 + _cell(x)];

  /// Pushes a circle out of every solid. Returns null when nothing was hit,
  /// otherwise the corrected position.
  P? resolve(double x, double z, double radius) {
    var hit = false;
    for (final s in near(x, z)) {
      final nx = x.clamp(s.x - s.hw, s.x + s.hw);
      final nz = z.clamp(s.z - s.hd, s.z + s.hd);
      final dx = x - nx, dz = z - nz;
      final d2 = dx * dx + dz * dz;
      if (d2 >= radius * radius) continue;
      hit = true;
      if (d2 > 1e-9) {
        final d = sqrt(d2);
        x = nx + dx / d * radius;
        z = nz + dz / d * radius;
      } else {
        // Centre is inside: leave through the closest face.
        final px = s.hw - (x - s.x).abs(), pz = s.hd - (z - s.z).abs();
        if (px < pz) {
          x = s.x + (x >= s.x ? 1 : -1) * (s.hw + radius);
        } else {
          z = s.z + (z >= s.z ? 1 : -1) * (s.hd + radius);
        }
      }
    }
    final lx = x.clamp(-shore, shore), lz = z.clamp(-shore, shore);
    if (lx != x || lz != z) hit = true;
    return hit ? P(lx, lz) : null;
  }

  /// First blocking distance along a ray (capped at [maxDist]).
  double cast(double x, double z, double dx, double dz, double maxDist,
      {double y = 1}) {
    for (var t = 1.0; t < maxDist; t += 1.0) {
      final px = x + dx * t, pz = z + dz * t;
      for (final s in near(px, pz)) {
        if (s.style != Style.tree && s.h > y &&
            (px - s.x).abs() < s.hw + .3 && (pz - s.z).abs() < s.hd + .3) {
          return t;
        }
      }
    }
    return maxDist;
  }

  bool clear(double x, double z, double tx, double tz) {
    final d = sqrt(pow(tx - x, 2) + pow(tz - z, 2));
    return d < 1 || cast(x, z, (tx - x) / d, (tz - z) / d, d) >= d;
  }

  /// Like [clear], but wide enough for a vehicle to follow.
  bool clearWide(double x, double z, double tx, double tz) {
    final d = sqrt(pow(tx - x, 2) + pow(tz - z, 2));
    if (d < 1) return true;
    final ox = (tz - z) / d * 1.5, oz = -(tx - x) / d * 1.5;
    return clear(x + ox, z + oz, tx + ox, tz + oz) &&
        clear(x - ox, z - oz, tx - ox, tz - oz);
  }

  double rampHeight(double x, double z) {
    for (final r in ramps) {
      final h = r.heightAt(x, z);
      if (h > 0) return h;
    }
    return 0;
  }

  void _buildRoutes() {
    const n = nodes * nodes;
    _next = List.filled(n * n, -1);
    _dist = List.filled(n * n, 9999);
    for (var to = 0; to < n; to++) {
      _dist[to * n + to] = 0;
      _next[to * n + to] = to;
      final queue = [to];
      for (var i = 0; i < queue.length; i++) {
        for (final m in edges[queue[i]]!) {
          if (_next[m * n + to] >= 0) continue;
          _next[m * n + to] = queue[i];
          _dist[m * n + to] = _dist[queue[i] * n + to] + 1;
          queue.add(m);
        }
      }
    }
  }

  int nextHop(int from, int to) => _next[from * nodes * nodes + to];

  /// Connected junction that minimises travel from (x,z), optionally on
  /// towards [goal].
  int entryNode(double x, double z, [int? goal]) {
    var best = 0;
    var cost = double.infinity;
    final fx = ((x + 256) / pitch).floor(), fz = ((z + 256) / pitch).floor();
    for (var i = max(0, fx - 1); i <= min(nodes - 1, fx + 2); i++) {
      for (var j = max(0, fz - 1); j <= min(nodes - 1, fz + 2); j++) {
        final n = j * nodes + i;
        if (edges[n]!.isEmpty) continue;
        final walk = (nodeX(n) - x).abs() + (nodeZ(n) - z).abs();
        final c = walk + (goal == null ? 0 : _dist[n * nodes * nodes + goal] * pitch);
        if (c < cost) {
          cost = c;
          best = n;
        }
      }
    }
    return best;
  }

  /// Junctions to pass through between two points, for GPS and AI.
  List<int> route(double x, double z, double tx, double tz) {
    final goal = entryNode(tx, tz);
    var n = entryNode(x, z, goal);
    final out = [n];
    while (n != goal && out.length < 40) {
      out.add(n = nextHop(n, goal));
    }
    // Do not overshoot past the target only to come back.
    if (out.length > 1) {
      final a = nodeAt(out[out.length - 2]), b = nodeAt(goal);
      final onLeg = (a.x == b.x)
          ? (tx - a.x).abs() < 14 && (tz - a.y) * (tz - b.y) < 0
          : (tz - a.y).abs() < 14 && (tx - a.x) * (tx - b.x) < 0;
      if (onLeg) out.removeLast();
    }
    return out;
  }
}
