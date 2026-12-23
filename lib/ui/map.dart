import 'dart:math';
import 'dart:ui' show Picture, PictureRecorder;
import 'package:flutter/material.dart';
import '../sim/city.dart';
import '../sim/entities.dart';
import '../sim/missions.dart';
import '../sim/world.dart';
import 'theme.dart';

const placeColors = {PlaceKind.garage: gold, PlaceKind.clinic: cream, PlaceKind.post: teal,
  PlaceKind.respray: Color(0xFFE05AA0), PlaceKind.armoury: red, PlaceKind.venture: leaf};
const placeIcons = {PlaceKind.garage: Icons.build, PlaceKind.clinic: Icons.local_hospital, PlaceKind.post: Icons.shield,
  PlaceKind.respray: Icons.format_paint, PlaceKind.armoury: Icons.bolt, PlaceKind.venture: Icons.storefront};

/// The island from above. As a minimap it turns with the camera and clips to a
/// circle; as the big map it is north-up and fits its box.
class MapPainter extends CustomPainter {
  MapPainter(this.w, {this.heading, super.repaint});
  final World w;
  final double Function()? heading; // null draws the full map

  static const _tone = {District.harbour: Color(0xFF6C6A63), District.bazaar: Color(0xFFB07C4C), District.glasswater: Color(0xFF7D9698),
    District.teaHills: Color(0xFF5C8A45), District.saltFlats: Color(0xFFB9AD92), District.park: Color(0xFF4F8A3E)};

  static Picture? _base;
  // World +Z is up on the page, so Y is flipped throughout.
  static Picture _island(City city) {
    if (_base != null) return _base!;
    final rec = PictureRecorder(), c = Canvas(rec);
    final p = Paint();
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-292, -292, 292, 292), const Radius.circular(12)), p..color = const Color(0xFFD9C08E));
    c.drawRect(const Rect.fromLTRB(-263, -263, 263, 263), p..color = const Color(0xFF2B3334));
    for (var bz = 0; bz < 8; bz++) {
      for (var bx = 0; bx < 8; bx++) {
        c.drawRect(Rect.fromCenter(center: Offset(-224 + bx * pitch, 224 - bz * pitch), width: 50, height: 50), p..color = _tone[districtOf(bx, bz)]!);
      }
    }
    for (var n = 0; n < nodes * nodes; n++) {
      for (final m in [if (n % nodes < nodes - 1) n + 1, if (n < nodes * (nodes - 1)) n + nodes]) {
        if (!City.isRoadRemoved(n, m)) continue;
        final ns = nodeX(n) == nodeX(m);
        c.drawRect(Rect.fromCenter(center: Offset((nodeX(n) + nodeX(m)) / 2, -(nodeZ(n) + nodeZ(m)) / 2), width: ns ? 14 : 50, height: ns ? 50 : 14), p..color = _tone[District.park]!);
      }
    }
    for (final s in city.solids) {
      if (s.style == Style.tree) continue;
      c.drawRect(Rect.fromCenter(center: Offset(s.x, -s.z), width: s.hw * 2, height: s.hd * 2), p..color = const Color(0x44000000));
    }
    return _base = rec.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final mini = heading != null, r = size.shortestSide / 2;
    final scale = mini ? r / 95 : size.shortestSide / 600;
    canvas.save();
    final frame = mini ? (Path()..addOval(Offset.zero & size)) : (Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12))));
    canvas.clipPath(frame);
    canvas.drawPaint(Paint()..color = const Color(0xFF1C6F78));
    canvas.translate(size.width / 2, size.height / 2);
    final turn = mini ? -heading!() : 0.0;
    canvas.scale(scale);
    canvas.rotate(turn);
    if (mini) canvas.translate(-w.px, w.pz);
    canvas.drawPicture(_island(w.city));

    final goal = w.missionTarget;
    if (goal != null) {
      final path = Path()..moveTo(w.px, -w.pz);
      for (final n in w.city.route(w.px, w.pz, goal.x, goal.y)) {
        path.lineTo(nodeX(n), -nodeZ(n));
      }
      path.lineTo(goal.x, -goal.y);
      canvas.drawPath(path, Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = mini ? 5 : 6
        ..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    }
    final p = Paint(), rim = Paint()..color = ink;
    void dot(double x, double z, Color c, double s, {bool pin = false}) {
      var o = Offset(x, -z);
      if (mini && pin) {
        final d = o - Offset(w.px, -w.pz), lim = 86.0;
        if (d.distance > lim) o = Offset(w.px, -w.pz) + d / d.distance * lim;
      }
      canvas.drawCircle(o, (s + 1.4) / scale, rim);
      canvas.drawCircle(o, s / scale, p..color = c);
    }
    for (final e in City.places) {
      dot(e.pos.x, e.pos.y, placeColors[e.kind]!, mini ? 4 : 7);
    }
    for (final v in w.cars) {
      if (v.role == Role.warden) dot(v.x, v.z, (w.time * 4).floor().isEven ? red : cream, 4, pin: true);
    }
    for (final f in w.fighters) {
      if (f.down <= 0) dot(f.x, f.z, red, 3);
    }
    if (goal != null) {
      final s = w.currentStep;
      if (s is Gather && !s.ordered) {
        for (var i = 0; i < s.points.length; i++) {
          if (!w.gathered.contains(i)) dot(s.points[i].x, s.points[i].y, gold, 4, pin: true);
        }
      }
      dot(goal.x, goal.y, gold, mini ? 6 : 9, pin: true);
    }
    canvas.save();
    canvas.translate(w.px, -w.pz);
    canvas.rotate(w.car?.yaw ?? w.yaw);
    canvas.scale((mini ? 1 : 1.3) / scale);
    final arrow = Path()..moveTo(0, -9)..lineTo(6.5, 7)..lineTo(0, 3.5)..lineTo(-6.5, 7)..close();
    canvas.drawPath(arrow, Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 4..strokeJoin = StrokeJoin.round);
    canvas.drawPath(arrow, p..color = cream);
    canvas.restore();
    canvas.restore();
    if (mini) {
      canvas.drawCircle(Offset(r, r), r - 2, Paint()..color = cream..style = PaintingStyle.stroke..strokeWidth = 3);
      final a = turn - pi / 2, o = Offset(r, r) + Offset(cos(a), sin(a)) * (r - 11);
      canvas.drawCircle(o, 8, Paint()..color = red);
      final t = TextPainter(text: TextSpan(text: 'N', style: type(11, w: FontWeight.w900)), textDirection: TextDirection.ltr)..layout();
      t.paint(canvas, o - Offset(t.width / 2, t.height / 2));
    }
  }

  @override
  bool shouldRepaint(MapPainter old) => true;
}
