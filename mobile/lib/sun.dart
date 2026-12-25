import 'dart:math' as math;

const _rad = math.pi / 180;

/// Where the sun is overhead, good to about half a degree.
class Sun {
  Sun(DateTime at) {
    final n = at.millisecondsSinceEpoch / 864e5 - 10957.5;
    final l0 = (280.46 + .9856474 * n) * _rad, g = (357.528 + .9856003 * n) * _rad;
    final l = l0 + (1.915 * math.sin(g) + .02 * math.sin(2 * g)) * _rad;
    const e = 23.439 * _rad;
    dec = math.asin(math.sin(e) * math.sin(l));
    final ra = math.atan2(math.cos(e) * math.sin(l), math.cos(l));
    lon = ra - (18.697374558 + 24.06570982441908 * n) * 15 * _rad;
  }

  late final double dec, lon;
  double get x => math.cos(dec) * math.sin(lon);
  double get y => math.sin(dec);
  double get z => math.cos(dec) * math.cos(lon);
}

/// Hours until the sun sets at a place, and hours since it last did.
class Dusk {
  const Dusk(this.to, this.since, this.night);
  final double to, since;
  final bool night;

  /// Null during polar day or polar night.
  static Dusk? at(double la, double lo, DateTime when) {
    final s = Sun(when);
    final x = (math.sin(-.833 * _rad) - math.sin(la * _rad) * math.sin(s.dec)) / (math.cos(la * _rad) * math.cos(s.dec));
    if (x.abs() > 1) return null;
    final set = math.acos(x) / _rad, h = (lo - s.lon / _rad + 180) % 360 - 180, to = (set - h) / 15;
    return Dusk(to % 24, -to % 24, h > set || h < -set);
  }
}

String _hours(double h) {
  final m = (h * 60).round();
  if (m < 60) return '$m min';
  return '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${m % 60} min'}';
}

/// One line about the light in a city.
String skyline(double la, double lo, DateTime when) {
  final d = Dusk.at(la, lo, when);
  if (d == null) return '';
  if (d.to < .4 || d.since < .5) return 'The sun is setting now';
  return d.night ? 'The sun set ${_hours(d.since)} ago' : 'Sunset in ${_hours(d.to)}';
}
