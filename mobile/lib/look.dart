import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Blue hour: the ground is the sky just after sunset, the one warm colour is the afterglow.
/// All other colour comes from the channels' own cards.
abstract final class Hue {
  static const ground = Color(0xFF0C1840);
  static const deep = Color(0xFF070F2C);
  static const panel = Color(0xFF18275F);
  static const lift = Color(0xFF22347A);
  static const ink = Color(0xFFF5F7FF);
  static const soft = Color(0xFFB3BFE8);
  static const glow = Color(0xFFFFB199);
}

/// Distance from the screen edge.
const double gutter = 20;

/// Archivo, one variable typeface: [w] is weight (100 to 900), [wide] is width (62 to 125).
TextStyle type(double size, {double w = 450, double wide = 100, Color color = Hue.ink, double? line, double tight = 0, bool lean = false}) => TextStyle(
  fontFamily: 'Archivo',
  fontFamilyFallback: const ['ArchivoExt'],
  fontSize: size,
  fontStyle: lean ? FontStyle.italic : FontStyle.normal,
  fontVariations: [FontVariation('wght', w), FontVariation('wdth', wide)],
  color: color,
  height: line,
  letterSpacing: tight * size,
  leadingDistribution: TextLeadingDistribution.even,
  decoration: TextDecoration.none,
);

/// Reads the small part of SVG path syntax the icons and station cards use.
Path svgPath(String d) {
  final out = Path();
  final tokens = RegExp(r'[MmLlHhVvCcAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?').allMatches(d).map((m) => m[0]!).toList();
  var i = 0, op = 'M', x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Za-z]').hasMatch(tokens[i][0])) {
      op = tokens[i++];
      if (op == 'Z' || op == 'z') {
        out.close();
        x = sx;
        y = sy;
        continue;
      }
    }
    final rel = op == op.toLowerCase(), ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (op.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        out.moveTo(x, y);
        sx = x;
        sy = y;
        op = rel ? 'l' : 'L';
      case 'L':
        x = ox + n();
        y = oy + n();
        out.lineTo(x, y);
      case 'H':
        x = ox + n();
        out.lineTo(x, y);
      case 'V':
        y = oy + n();
        out.lineTo(x, y);
      case 'C':
        final a = ox + n(), b = oy + n(), c = ox + n(), e = oy + n();
        x = ox + n();
        y = oy + n();
        out.cubicTo(a, b, c, e, x, y);
      case 'A':
        final rx = n(), ry = n(), turn = n(), large = n() != 0, sweep = n() != 0;
        x = ox + n();
        y = oy + n();
        out.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: turn, largeArc: large, clockwise: sweep);
      default:
        return out;
    }
  }
  return out;
}

/// The app's own line icons, on a 24-unit grid.
enum Ic {
  home('M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0-17 0M12 3.5c3.4 4.7 3.4 12.3 0 17M3.8 10h16.4M3.8 14h16.4'),
  live('M5.5 5h13a2.5 2.5 0 0 1 2.5 2.5v7a2.5 2.5 0 0 1-2.5 2.5h-13a2.5 2.5 0 0 1-2.5-2.5v-7a2.5 2.5 0 0 1 2.5-2.5zM8.5 20.5h7M10.5 8.6v4.800l4-2.4z'),
  browse('M5 4.5h4.500a1.5 1.5 0 0 1 1.5 1.5v3a1.5 1.5 0 0 1-1.5 1.5h-4.5a1.5 1.5 0 0 1-1.5-1.5v-3a1.5 1.5 0 0 1 1.5-1.5zM14.5 4.5h4.5a1.5 1.5 0 0 1 1.5 1.5v6a1.5 1.5 0 0 1-1.5 1.5h-4.5a1.5 1.5 0 0 1-1.5-1.5v-6a1.5 1.5 0 0 1 1.5-1.5zM5 12.5h4.5a1.5 1.5 0 0 1 1.5 1.5v4a1.5 1.5 0 0 1-1.5 1.5h-4.5a1.5 1.5 0 0 1-1.5-1.5v-4a1.5 1.5 0 0 1 1.5-1.5zM14.5 15.5h4.5a1.5 1.5 0 0 1 1.5 1.5v1a1.5 1.5 0 0 1-1.5 1.5h-4.5a1.5 1.5 0 0 1-1.5-1.5v-1a1.5 1.5 0 0 1 1.5-1.5z'),
  dial('M12 19.5C12 19.5 4 15 4 9.3A4.3 4.3 0 0 1 12 7.2a4.3 4.3 0 0 1 8 2.1C20 15 12 19.5 12 19.5z'),
  search('M4.5 11a6.5 6.5 0 1 0 13 0a6.5 6.5 0 1 0-13 0M16 16l4.5 4.5'),
  play('M8 5.5v13l10.5-6.500z', solid: true),
  pause('M8.5 6v12M15.5 6v12'),
  prev('M14.5 6l-6 6 6 6'),
  next('M9.5 6l6 6-6 6'),
  up('M6 14.5l6-6 6 6'),
  down('M6 9.5l6 6 6-6'),
  sound('M4 10v4h3.5l4.5 4V6L7.5 10zM15.5 9a4.5 4.5 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11'),
  mute('M4 10v4h3.5l4.5 4V6L7.5 10zM16 9.5l5 5M21 9.5l-5 5'),
  window('M5.5 5h13a2.5 2.5 0 0 1 2.5 2.5v9a2.5 2.5 0 0 1-2.5 2.5h-13a2.5 2.5 0 0 1-2.5-2.5v-9a2.5 2.5 0 0 1 2.5-2.5zM12.5 11.500h5.5v5h-5.5z'),
  full('M4 9V4.5h5M20 9V4.5h-5M4 15v4.5h5M20 15v4.5h-5'),
  shrink('M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5'),
  moon('M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10z'),
  close('M6 6l12 12M18 6L6 18'),
  dice('M3.5 7.5h3c5 0 6 9 11 9h3M3.5 16.5h3c1.7 0 2.9-1 3.9-2.4M13.3 9.700c1-1.3 2.3-2.2 4.2-2.2h3M18 4.8l2.7 2.7L18 10.2M18 13.8l2.7 2.7-2.7 2.7'),
  site('M10 6H5.5v12.5H18V14M13.5 4.5h6v6M19 5l-8.5 8.5'),
  cast('M3 9V7.5A2.5 2.5 0 0 1 5.5 5h13A2.5 2.5 0 0 1 21 7.5v9a2.5 2.5 0 0 1-2.5 2.5H13M3 12.5a6.5 6.5 0 0 1 6.5 6.5M3 16a3 3 0 0 1 3 3M3 19.3a.3.3 0 0 0 0-.6'),
  quality('M4 7h9M17 7h3M4 17h3M11 17h9M13 7a2 2 0 1 0 4 0a2 2 0 1 0-4 0M7 17a2 2 0 1 0 4 0a2 2 0 1 0-4 0'),
  guide('M5.5 4.5h13a2.5 2.5 0 0 1 2.5 2.5v10a2.5 2.5 0 0 1-2.5 2.5h-13a2.5 2.5 0 0 1-2.5-2.5v-10a2.5 2.5 0 0 1 2.5-2.5zM3 9.5h18M9 9.5v10M13 13h5M13 16.5h3'),
  bell('M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2h-15zM10 20.5a2 2 0 0 0 4 0'),
  audio('M4 13a8 8 0 0 1 16 0M4 13v4a2 2 0 0 0 2 2h1.5v-6H4M20 13v4a2 2 0 0 1-2 2h-1.5v-6H20'),
  multi('M4.5 4.5h5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1-1.5 1.5h-5a1.5 1.5 0 0 1-1.5-1.5v-3.5a1.5 1.5 0 0 1 1.5-1.5zM14.5 4.5h5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1-1.5 1.5h-5a1.5 1.5 0 0 1-1.5-1.5v-3.5a1.5 1.5 0 0 1 1.5-1.5zM4.5 13h5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1-1.5 1.5h-5a1.5 1.5 0 0 1-1.5-1.5v-3.5a1.5 1.5 0 0 1 1.5-1.5zM14.5 13h5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1-1.5 1.5h-5a1.5 1.5 0 0 1-1.5-1.5v-3.5a1.5 1.5 0 0 1 1.5-1.5z'),
  plus('M12 5v14M5 12h14'),
  lock('M7 10.5h10a2 2 0 0 1 2 2v5.5a2 2 0 0 1-2 2h-10a2 2 0 0 1-2-2v-5.5a2 2 0 0 1 2-2zM8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5');

  const Ic(this.d, {this.solid = false});
  final String d;
  final bool solid;
  static final _paths = <Ic, Path>{};
  Path get path => _paths[this] ??= svgPath(d);
}

class IcView extends StatelessWidget {
  const IcView(this.ic, {super.key, this.size = 24, this.color = Hue.ink, this.fill});
  final Ic ic;
  final double size;
  final Color color;
  final Color? fill;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _IcPainter(ic, color, fill));
}

class _IcPainter extends CustomPainter {
  _IcPainter(this.ic, this.color, this.fill);
  final Ic ic;
  final Color color;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    if (ic.solid || fill != null) canvas.drawPath(ic.path, Paint()..color = fill ?? color);
    canvas.drawPath(
      ic.path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_IcPainter old) => old.ic != ic || old.color != color || old.fill != fill;
}

/// A round icon button with a full-size touch target.
class Tap extends StatelessWidget {
  const Tap(this.ic, {super.key, required this.label, required this.onTap, this.color = Hue.ink, this.back, this.size = 46});
  final Ic ic;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color? back;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: back ?? Colors.transparent,
      shape: const CircleBorder(),
      child: InkResponse(
        onTap: onTap,
        radius: size / 2,
        child: SizedBox.square(
          dimension: size,
          child: Center(child: IcView(ic, color: color)),
        ),
      ),
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.onTap, this.hot = false, this.ic});
  final String text;
  final VoidCallback? onTap;
  final bool hot;
  final Ic? ic;

  @override
  Widget build(BuildContext context) {
    final fg = hot ? Hue.ground : Hue.ink;
    return Material(
      color: hot ? Hue.glow : Hue.lift,
      borderRadius: BorderRadius.circular(23),
      child: InkWell(
        borderRadius: BorderRadius.circular(23),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: EdgeInsets.only(left: ic == null ? 20 : 12, right: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (ic != null) ...[IcView(ic!, color: fg), const SizedBox(width: 4)],
                Flexible(
                  child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(16, w: 650, color: fg)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark: a planet with the dusk line across it.
class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: 18 * math.pi / 180,
    child: Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment(-1, -.18),
          end: Alignment(1, .18),
          colors: [Color(0xFF5FB4FF), Color(0xFF5FB4FF), Hue.glow, Hue.glow, Color(0xFF1B2B73), Color(0xFF1B2B73)],
          stops: [0, .38, .38, .54, .54, 1],
        ),
      ),
    ),
  );
}
