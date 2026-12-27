import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'look.dart';

// Every channel gets its own station card, drawn from its name and genre, exactly as on the web.
// The pattern belongs to the genre, the colours and lettering to the channel.

/// A card's ground, its two shape colours, and its lettering.
class Tint {
  const Tint(this.ground, this.a, this.b, this.letters);
  final Color ground, a, b, letters;
}

const tints = [
  Tint(Color(0xFFE23B3B), Color(0xFFC42A35), Color(0xFFFF7A5C), Color(0xFFFFFFFF)),
  Tint(Color(0xFF2454E6), Color(0xFF1A3FC0), Color(0xFF6FA0FF), Color(0xFFFFFFFF)),
  Tint(Color(0xFFFFC23D), Color(0xFFF7A51C), Color(0xFFFFF0BD), Color(0xFF0C1840)),
  Tint(Color(0xFF0E8F62), Color(0xFF0A744F), Color(0xFF6FD6A4), Color(0xFFFFFFFF)),
  Tint(Color(0xFFD42F7A), Color(0xFFB01F62), Color(0xFFFF8FB9), Color(0xFFFFFFFF)),
  Tint(Color(0xFF0D8A99), Color(0xFF0A6F80), Color(0xFF7FDFE0), Color(0xFFFFFFFF)),
  Tint(Color(0xFFF26A2E), Color(0xFFD8511A), Color(0xFFFFB98A), Color(0xFFFFFFFF)),
  Tint(Color(0xFF8FD0FF), Color(0xFF69B8F5), Color(0xFFE3F4FF), Color(0xFF0C1840)),
  Tint(Color(0xFF27336B), Color(0xFF1C2653), Color(0xFFFF8F7A), Color(0xFFFFFFFF)),
  Tint(Color(0xFFF2ECDF), Color(0xFFDDD3BF), Color(0xFFE23B3B), Color(0xFF0C1840)),
  Tint(Color(0xFFC9E265), Color(0xFFA9C93F), Color(0xFFF3FBD0), Color(0xFF0C1840)),
  Tint(Color(0xFFFFB3C4), Color(0xFFFF8FA8), Color(0xFFFFF0F3), Color(0xFF0C1840)),
  Tint(Color(0xFF7A3FC2), Color(0xFF622FA3), Color(0xFFC9A4FF), Color(0xFFFFFFFF)),
  Tint(Color(0xFF7C2D24), Color(0xFF64211A), Color(0xFFFFA98A), Color(0xFFFFFFFF)),
];

const picks = {
  'News': [0, 1, 8, 9, 5, 7],
  'Business': [3, 8, 9, 5],
  'Music': [4, 12, 6, 2, 11],
  'Faith': [2, 7, 5, 13, 9],
  'Entertainment': [6, 4, 12, 2, 1],
  'Learning': [5, 10, 1, 2, 7],
  'Parliament': [13, 8, 3, 9],
  'Film and series': [13, 0, 8, 12, 2],
  'Kids': [2, 11, 10, 7, 6],
  'Sport': [3, 1, 0, 10],
  'Culture': [6, 13, 5, 11, 9],
  'Lifestyle': [11, 10, 3, 2],
  'Shopping': [4, 2, 0, 11],
  'General': [1, 5, 9, 6, 3, 7, 11, 2],
};

int _mul(int a, int b) => (a * b) & 0xFFFFFFFF;

int seed(String s) {
  var h = 2166136261;
  for (final u in s.codeUnits) {
    h = _mul(h ^ u, 16777619);
  }
  return h;
}

/// The same run of numbers the web version draws with, so a channel's card matches in both.
double Function() dice(int from) {
  var s = from & 0xFFFFFFFF;
  return () {
    s = _mul(s ^ (s >> 15), 2246822519);
    s = _mul(s ^ (s >> 13), 3266489917);
    s ^= s >> 16;
    return s / 4294967296;
  };
}

/// Shapes on a 160 by 90 card.
class Pattern {
  final shapes = <(Path, Color, double)>[];
  void path(Path p, Color c, [double stroke = 0]) => shapes.add((p, c, stroke));
  void d(String d, Color c) => path(svgPath(d), c);
  void circle(num x, num y, num r, Color c, [double stroke = 0]) =>
      path(Path()..addOval(Rect.fromCircle(center: Offset(x.toDouble(), y.toDouble()), radius: r.toDouble())), c, stroke);
  void rect(num x, num y, num w, num h, Color c, [double r = 0]) =>
      path(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()), Radius.circular(r))), c);
}

typedef Motif = void Function(Pattern o, double Function() r, Color a, Color b);

final Map<String, Motif> motifs = {
  'News': (o, r, a, b) {
    final q = (r() * 4).toInt(), x = 136 + r() * 14, y = 14 + r() * 12;
    if (q == 0) {
      o.circle(x, y, 62, a);
      o.circle(x, y, 17, b);
    } else if (q == 1) {
      for (final (i, q) in const [74, 52, 30].indexed) {
        o.circle(160, 0, q, i == 2 ? b : a, 11);
      }
    } else if (q == 2) {
      o.d('M160 0H86L160 74z', a);
      o.d('M160 0H124L160 36z', b);
    } else {
      for (final (i, x) in const [104, 84, 118, 96, 128].indexed) {
        o.rect(x, i * 13 - 3, 80, 7.5, i == 1 ? b : a);
      }
    }
  },
  'Business': (o, r, a, b) {
    for (var i = 0; i < 7; i++) {
      final h = 12 + i * 9 + r() * 16;
      o.rect(62 + i * 15, 90 - h, 13, h, i == 5 ? b : a);
    }
  },
  'Music': (o, r, a, b) {
    final p = r() * 6;
    for (var i = 0; i < 10; i++) {
      final h = 12 + 30 * math.sin(p + i * .62).abs() + r() * 10;
      o.rect(70 + i * 9, -4, 5.8, h * 1.35 + 8, i == 8 || i == 6 ? b : a, 2.9);
    }
  },
  'Faith': (o, r, a, b) {
    final x = 112 + r() * 24;
    for (var i = 0; i < 9; i += 2) {
      final t = -1.5 + i * .375;
      o.path(
        Path()
          ..moveTo(x, 90)
          ..lineTo(x + 150 * math.sin(t - .17), 90 - 150 * math.cos(t - .17))
          ..lineTo(x + 150 * math.sin(t + .17), 90 - 150 * math.cos(t + .17))
          ..close(),
        a,
      );
    }
    o.circle(x, 90, 13 + r() * 5, b);
  },
  'Entertainment': (o, r, a, b) {
    final x = 130 + r() * 12, y = 22 + r() * 12, n = 9 + (r() * 4).toInt(), star = Path();
    for (var i = 0; i < n * 2; i++) {
      final t = i * math.pi / n, q = i.isOdd ? 27 : 58, px = x + q * math.cos(t), py = y + q * math.sin(t);
      i == 0 ? star.moveTo(px, py) : star.lineTo(px, py);
    }
    o.path(star..close(), a);
    o.circle(x, y, 13, b);
  },
  'Learning': (o, r, a, b) {
    for (var i = 0; i < 12; i++) {
      final x = 88 + (i % 4) * 24 - 12, y = (i ~/ 4) * 30, q = (r() * 4).toInt(), f = i < 4 && i > 1 && r() < .6 ? b : a;
      final (p, e) = const [(0, 0), (24, 0), (24, 30), (0, 30)][q];
      if (r() < .2) continue;
      o.d('M${x + p} ${y + e}L${x + (p > 0 ? 0 : 24)} ${y + e}A24 30 0 0 ${q % 2} ${x + p} ${y + (e > 0 ? 0 : 30)}Z', f);
    }
  },
  'Parliament': (o, r, a, b) {
    for (var k = 0; k < 5; k++) {
      final n = 6 + k * 3, q = 22 + k * 12;
      for (var i = 0; i <= n; i++) {
        final t = math.pi * (i / n);
        o.circle(118 - q * math.cos(t), 84 - q * math.sin(t), 3.9, (i + k * 2) % 7 == 3 ? b : a);
      }
    }
  },
  'Film and series': (o, r, a, b) {
    final y = 24 + r() * 30;
    o.d('M52 ${y}L170 ${y - 52}V${y + 62}Z', a);
    o.circle(145, 15, 10, b);
  },
  'Kids': (o, r, a, b) {
    for (var i = 0; i < 6; i++) {
      if (i < 4) {
        o.circle(92 + r() * 66, 8 + r() * 66, 12 + r() * 17, a);
      } else {
        o.circle(126 + r() * 30, 6 + r() * 26, 7 + r() * 8, b);
      }
    }
  },
  'Sport': (o, r, a, b) {
    final k = r() * 8;
    for (var i = 0; i < 6; i++) {
      final w = 6 + (i * 5) % 11;
      o.d('M${64 + i * 22 + k} -4h${w}l-44 98h-${w}z', i == 4 ? b : a);
    }
  },
  'Culture': (o, r, a, b) {
    for (var i = 0; i < 24; i++) {
      final x = 70 + (i % 4) * 26 + ((i ~/ 4) % 2) * 13, y = (i ~/ 4) * 15 + 15;
      o.d('M${x - 13} ${y}a13 13 0 0 1 26 0z', (i * 7 + (r() * 2).toInt()) % 9 == 2 ? b : a);
    }
  },
  'Lifestyle': (o, r, a, b) {
    final x = 130 + r() * 10, n = 7 + (r() * 3).toInt();
    const y = 30.0;
    for (var i = 0; i < n; i++) {
      final turn = (360 * i / n + r() * 6) * math.pi / 180;
      final m = Matrix4.translationValues(x, y, 0)..rotateZ(turn);
      o.path((Path()..addOval(Rect.fromCenter(center: const Offset(0, -28), width: 22, height: 50))).transform(m.storage), a);
    }
    o.circle(x, y, 10, b);
  },
  'Shopping': (o, r, a, b) {
    for (var i = 0; i < 8; i++) {
      o.d('M${40 + i * 16} 0h16v26a8 8 0 0 1 -16 0z', i.isOdd ? a : b);
    }
  },
  'General': (o, r, a, b) {
    var hit = false, x = 70 + r() * 10;
    for (var i = 0; i < 7; i++) {
      final w = 7 + r() * 15, first = x > 132 && !hit, at = x;
      if (first) hit = true;
      x += w + 3 + r() * 7;
      if (x <= 200) o.rect(at, 0, w, 90, first ? b : a);
    }
  },
};

/// Breaks a name into up to three lines that set as large as possible.
List<String> breakName(String name) {
  final w = name.replaceAllMapped(RegExp('[-–]'), (_) => '-\u200b').trim().split(RegExp(r'\s+'));
  if (w.length == 1) return w;
  if (w.length > 7) return [w.take(3).join(' '), w.skip(3).take(2).join(' '), w.skip(5).join(' ')];
  var best = <String>[], score = -1.0;
  void cut(int i, List<String> l) {
    if (i == w.length) {
      final m = l.map((s) => s.length).reduce(math.max), s = math.min(78 / m, 37 / l.length);
      if (s > score) {
        score = s;
        best = l;
      }
      return;
    }
    cut(i + 1, [...l.take(l.length - 1), '${l.last} ${w[i]}']);
    if (l.length < 3) cut(i + 1, [...l, w[i]]);
  }

  cut(1, [w[0]]);
  return best;
}

String _group(Channel c) => c.genres.isNotEmpty && motifs.containsKey(c.genres[0]) ? c.genres[0] : 'General';

Tint tintOf(Channel c) {
  final p = picks[_group(c)]!;
  return tints[p[(c.tint ?? seed(c.id)) % p.length]];
}

/// A finished station card, ready to paint at any size.
class Ident {
  Ident._(this.tint, this.shapes, this.words);

  static final _made = <String, Ident>{};
  static void forget() => _made.clear();

  factory Ident.of(Channel c) => _made[c.id] ??= () {
    final h = seed(c.id), g = _group(c), tint = tintOf(c), l = breakName(c.name);
    final p = Pattern();
    motifs[g]!(p, dice(h == 0 ? 1 : h), tint.a, tint.b);
    final m = l.map((s) => s.length).reduce(math.max);
    final wide = m > 11 ? 70 : m > 7 ? const [78, 92][h >> 4 & 1] : const [88, 104, 122][(h >> 4) % 3];
    final weight = const [700, 800, 900][(h >> 7) % 3], upper = (h >> 10) % 3 == 0 && m < 13, lean = g == 'Sport' || (h >> 12) % 7 == 0;
    final long = l.firstWhere((x) => x.length == m), caps = RegExp('[A-Z0-9]').allMatches(long).length / m;
    final size = [m < 4 ? 27.0 : 22.0, 84 / (m * (1 + .2 * (upper ? 1 : caps)) * (.27 + .37 * wide / 100) * (.5 + weight / 1600)), 37 / l.length].reduce(math.min);
    final text = l.join('\n').replaceAll('\u200b', '');
    final words = TextPainter(
      text: TextSpan(text: upper ? text.toUpperCase() : text, style: type(size * 1.6, w: weight.toDouble(), wide: wide.toDouble(), color: tint.letters, line: .94, tight: -.015, lean: lean)),
      textDirection: TextDirection.ltr,
    )..layout();
    return Ident._(tint, p.shapes, words);
  }();

  final Tint tint;
  final List<(Path, Color, double)> shapes;
  final TextPainter words;

  void paint(Canvas canvas, Size size, {bool lettering = true}) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = tint.ground);
    final k = math.max(size.width / 160, size.height / 90);
    canvas.save();
    canvas.translate(size.width - 160 * k, (size.height - 90 * k) / 2);
    canvas.scale(k);
    paintShapes(canvas, shapes);
    canvas.restore();
    if (lettering) {
      // Lettering keeps to the left edge and shrinks if a phone's font runs wider than expected
      final s = size.width / 160 * math.min(1, 144.8 / words.width);
      canvas.translate(size.width * .065, size.height - size.width * .055 - words.height * s);
      canvas.scale(s);
      words.paint(canvas, Offset.zero);
    }
    canvas.restore();
  }
}

void paintShapes(Canvas canvas, List<(Path, Color, double)> shapes) {
  for (final (path, color, stroke) in shapes) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = stroke > 0 ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = stroke,
    );
  }
}

/// Which of a genre's colours its own tile uses.
const _tile = {'News': 0, 'Business': 0, 'Music': 0, 'Faith': 2, 'Entertainment': 0, 'Learning': 0, 'Parliament': 0, 'Film and series': 3, 'Kids': 0, 'Sport': 0, 'Culture': 1, 'Lifestyle': 1, 'Shopping': 1, 'General': 7};

/// A genre's pattern on its own, for tiles and page headers.
class GenreArt extends CustomPainter {
  /// [key] varies the pattern, so topics under one genre each look their own.
  factory GenreArt(String genre, [int? pick, String? key]) {
    final g = motifs.containsKey(genre) ? genre : 'General', tint = tints[picks[g]![(pick ?? _tile[g]!) % picks[g]!.length]], p = Pattern();
    motifs[g]!(p, dice(seed(key ?? g) + 7), tint.a, tint.b);
    return GenreArt._(tint, p.shapes);
  }
  GenreArt._(this.tint, this.shapes);
  final Tint tint;
  final List<(Path, Color, double)> shapes;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = tint.ground);
    final k = math.max(size.width / 160, size.height / 90);
    canvas.translate(size.width - 160 * k, (size.height - 90 * k) / 2);
    canvas.scale(k);
    paintShapes(canvas, shapes);
  }

  @override
  bool shouldRepaint(GenreArt old) => old.tint != tint;
}

class IdentPainter extends CustomPainter {
  IdentPainter(this.ident, {this.lettering = true});
  final Ident ident;
  final bool lettering;
  @override
  void paint(Canvas canvas, Size size) => ident.paint(canvas, size, lettering: lettering);
  @override
  bool shouldRepaint(IdentPainter old) => old.ident != ident || old.lettering != lettering;
}
