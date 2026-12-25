import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'sun.dart';

const _rad = math.pi / 180;

/// The map the globe is painted from: red is land, green is shallow water, blue is city light.
Future<ui.Image> paintEarth(World world, Map<String, int> channelsPerZone, {int width = 4096}) async {
  final rec = ui.PictureRecorder(), canvas = Canvas(rec), k = width / 360, land = Path()..fillType = PathFillType.evenOdd;
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), width / 2), Paint()..color = const Color(0xFF000000));
  // Outlines that cross the date line are unrolled and drawn on both sides; Antarctica is closed at the pole
  for (final r in world.land) {
    final q = <Offset>[];
    var a = 0, b = 0;
    for (var i = 0; i < r.length; i += 2) {
      a += i == 0 ? r[0] : (r[i] + 3600) % 7200 - 3600;
      b += r[i + 1];
      q.add(Offset(a / 20 + 180, 90 - b / 20));
    }
    if ((q.last.dx - q.first.dx).abs() > 300) {
      final edge = b < 0 ? 180.0 : 0.0;
      q
        ..add(Offset(q.last.dx, edge))
        ..add(Offset(q.first.dx, edge));
    }
    final lo = q.map((p) => p.dx).reduce(math.min), hi = q.map((p) => p.dx).reduce(math.max);
    for (final o in const [-360.0, 0.0, 360.0]) {
      if (hi + o <= 0 || lo + o >= 360) continue;
      land.addPolygon([for (final p in q) Offset((p.dx + o) * k, p.dy * k)], true);
    }
  }
  for (final (w, a) in const [(34, .10), (22, .14), (12, .2), (6, .24)]) {
    canvas.drawPath(
      land,
      Paint()
        ..color = Color.fromRGBO(0, 255, 0, a)
        ..blendMode = BlendMode.plus
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = w * width / 4096,
    );
  }
  canvas.drawPath(
    land,
    Paint()
      ..color = const Color(0xFFFF0000)
      ..blendMode = BlendMode.plus,
  );
  for (final (la, lo, n) in [
    for (final z in world.zones.entries) (z.value.$1, z.value.$2, channelsPerZone[z.key] ?? 1),
    for (final s in tour) (s.la, s.lo, 6),
  ]) {
    final at = Offset((lo + 180) * k, (90 - la) * k), r = (5 + 3.4 * math.sqrt(math.min(n, 40))) * width / 4096 * 2.6;
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(at, r, const [Color(0xFF0000FF), Color(0xBF0000FF), Color(0x380000FF), Color(0x000000FF)], const [0, .22, .4, 1]),
    );
  }
  final picture = rec.endRecording(), image = await picture.toImage(width, width ~/ 2);
  picture.dispose();
  return image;
}

/// Where the globe is turned, and where places on it land on the screen.
class GlobeView extends ChangeNotifier {
  double la = 0, lo = 0, radius = 200;
  Offset centre = Offset.zero;
  Ticker? _ticker;

  /// The front of the globe only: null when a place is round the back.
  Offset? at(double la2, double lo2) {
    final a = la2 * _rad, b = (lo2 - lo) * _rad, t = la * _rad;
    final x = math.cos(a) * math.sin(b), y0 = math.sin(a), z0 = math.cos(a) * math.cos(b);
    final y = y0 * math.cos(t) - z0 * math.sin(t), z = z0 * math.cos(t) + y0 * math.sin(t);
    return z < .05 ? null : centre + Offset(x * radius, -y * radius);
  }

  void place(Offset c, double r) {
    centre = c;
    radius = r;
  }

  void turn(double dLon, double dLat) {
    halt();
    lo -= dLon;
    la = (la + dLat).clamp(-65, 65);
    notifyListeners();
  }

  void halt() {
    _ticker?.dispose();
    _ticker = null;
  }

  void fly(TickerProvider by, double toLa, double toLo, Duration time) {
    halt();
    final a = la, b = lo, turn = (toLo - lo + 180) % 360 - 180;
    if (time == Duration.zero) {
      la = toLa;
      lo = toLo;
      return notifyListeners();
    }
    _ticker = by.createTicker((t) {
      final k = math.min(1.0, t.inMicroseconds / time.inMicroseconds), e = Curves.easeInOutCubic.transform(k);
      la = a + (toLa - a) * e;
      lo = b + turn * e;
      notifyListeners();
      if (k >= 1) halt();
    })..start();
  }

  @override
  void dispose() {
    halt();
    super.dispose();
  }
}

class GlobePainter extends CustomPainter {
  GlobePainter(this.view, this.shader, this.earth, this.when) : super(repaint: view);
  final GlobeView view;
  final ui.FragmentShader shader;
  final ui.Image earth;
  final DateTime when;

  @override
  void paint(Canvas canvas, Size size) {
    final sun = Sun(when);
    for (final (i, v) in [view.centre.dx, view.centre.dy, view.radius, view.lo * _rad, view.la * _rad, sun.x, sun.y, sun.z, size.height].indexed) {
      shader.setFloat(i, v);
    }
    shader.setImageSampler(0, earth, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(GlobePainter old) => old.when != when || old.earth != earth || old.view != view;
}
