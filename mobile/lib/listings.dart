import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'data.dart';
import 'net.dart';

/// One programme in the full guide, and where its description is kept.
class Listing {
  const Listing(this.start, this.end, this.title, {this.episode = '', this.kind = '', this.day = '', this.index = 0});
  final DateTime start, end;
  final String title, episode, kind;

  /// The UTC day file it came from, and its place there, for fetching its description.
  final String day;
  final int index;

  bool onAt(DateTime t) => !start.isAfter(t) && end.isAfter(t);
}

/// Which days and countries the site has listings for.
class GuideIndex {
  GuideIndex(this.days, this.cover, this.at, {this.more = 8});

  factory GuideIndex.parse(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    return GuideIndex(
      [...(j['days'] as List).cast<String>()],
      {for (final e in (j['cover'] as Map<String, dynamic>).entries) e.key: ((e.value as List)[0] as num).toInt()},
      DateTime.fromMillisecondsSinceEpoch(((j['at'] as num?)?.toInt() ?? 0) * 60000, isUtc: true),
      more: (j['more'] as num?)?.toInt() ?? 8,
    );
  }

  /// UTC days, like 2026-12-27.
  final List<String> days;

  /// Country code to how many of its channels have listings.
  final Map<String, int> cover;
  final DateTime at;

  /// How many files a country's descriptions for a day are split into.
  final int more;

  /// Where the listings run out.
  DateTime get last => days.isEmpty ? DateTime.now() : DateTime.parse('${days.last}T00:00:00Z').add(const Duration(days: 1));
}

/// The full guide: a file for each day and country on the site, read when needed and kept for a few hours.
class Listings {
  Listings(this.dir, {this.get = fetch, this.keep = true});
  final Directory dir;

  /// Keeps copies on the phone, to use offline and for a few hours. Tests turn it off.
  final bool keep;
  final Future<Got> Function(Uri url, {int max, bool cut, Duration limit}) get;

  GuideIndex? index;
  Future<GuideIndex?>? _index;
  final _files = <String, Future<Map<String, List<dynamic>>>>{};

  Future<String?> _text(String path, Duration fresh) async {
    final f = File('${dir.path}/${path.replaceAll('/', '_')}');
    if (!keep) {
      try {
        return (await get(Uri.parse('${siteBase}guide/$path'), max: 8000000, cut: false, limit: const Duration(seconds: 30))).text;
      } catch (_) {
        return null;
      }
    }
    try {
      if (f.existsSync() && DateTime.now().difference(f.lastModifiedSync()) < fresh) return await f.readAsString();
    } catch (_) {}
    try {
      final text = (await get(Uri.parse('${siteBase}guide/$path'), max: 8000000, cut: false, limit: const Duration(seconds: 30))).text;
      try {
        await dir.create(recursive: true);
        await f.writeAsString(text);
      } catch (_) {}
      return text;
    } catch (_) {
      // Offline: an older copy is better than none
      try {
        if (f.existsSync()) return await f.readAsString();
      } catch (_) {}
      return null;
    }
  }

  Future<GuideIndex?> load({bool force = false}) {
    if (force) {
      _index = null;
      _files.clear();
    }
    return _index ??= () async {
      final t = await _text('index.json', force ? Duration.zero : const Duration(hours: 3));
      try {
        return index = t == null ? null : GuideIndex.parse(t);
      } catch (_) {
        return null;
      }
    }();
  }

  /// Which description file holds a channel: the sum of its id's character codes, as build_guide.py does it.
  static int bucket(String id, int of) => id.codeUnits.fold(0, (a, b) => a + b) % of;

  Future<Map<String, List<dynamic>>> _file(String day, String cc, {int? more}) => _files['$day/$cc/$more'] ??= () async {
    final t = await _text('$day/$cc${more == null ? '' : '.more.$more'}.json', const Duration(hours: 6));
    try {
      return t == null ? <String, List<dynamic>>{} : ((jsonDecode(t) as Map<String, dynamic>)['ch'] as Map<String, dynamic>).cast<String, List<dynamic>>();
    } catch (_) {
      return <String, List<dynamic>>{};
    }
  }();

  static List<String> utcDays(DateTime from, DateTime to) {
    final out = <String>[];
    for (var t = DateTime.utc(from.toUtc().year, from.toUtc().month, from.toUtc().day); t.isBefore(to); t = t.add(const Duration(days: 1))) {
      out.add(t.toIso8601String().substring(0, 10));
    }
    return out;
  }

  static Listing _make(List<dynamic> p, String day, int i) {
    final s = DateTime.fromMillisecondsSinceEpoch((p[0] as num).toInt() * 60000, isUtc: true);
    return Listing(
      s,
      s.add(Duration(minutes: (p[1] as num).toInt())),
      p[2] as String,
      episode: p.length > 3 ? p[3] as String : '',
      kind: p.length > 4 ? p[4] as String : '',
      day: day,
      index: i,
    );
  }

  /// The shows on these channels between [from] and [to], earliest first.
  Future<Map<String, List<Listing>>> shows(List<Channel> channels, DateTime from, DateTime to) async {
    final idx = await load();
    if (idx == null) return {};
    final days = utcDays(from, to).where(idx.days.contains).toList(), lands = {for (final c in channels) c.country};
    final files = await Future.wait([for (final d in days) for (final cc in lands) _file(d, cc).then((f) => (d, f))]);
    final out = <String, List<Listing>>{};
    for (final c in channels) {
      final seen = <DateTime, Listing>{};
      for (final (d, f) in files) {
        final l = f[c.id];
        if (l == null) continue;
        for (final (i, p) in l.indexed) {
          final x = _make(p as List, d, i);
          if (x.end.isAfter(from) && x.start.isBefore(to)) seen.putIfAbsent(x.start, () => x);
        }
      }
      if (seen.isNotEmpty) out[c.id] = seen.values.toList()..sort((a, b) => a.start.compareTo(b.start));
    }
    return out;
  }

  /// What the broadcaster says about a show, or empty.
  Future<String> about(Channel c, Listing s) async {
    if (s.day.isEmpty) return '';
    final l = (await _file(s.day, c.country, more: bucket(c.id, index?.more ?? 8)))[c.id];
    return l != null && s.index < l.length ? l[s.index] as String? ?? '' : '';
  }

  /// Shows from now on whose title or episode has every word of [q], in these countries.
  Future<List<(String, Listing)>> find(String q, Iterable<String> countries, DateTime now, {int limit = 60}) async {
    final idx = await load();
    if (idx == null) return [];
    final words = _fold(q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return [];
    final files = await Future.wait([for (final d in idx.days) for (final cc in countries) if (idx.cover.containsKey(cc)) _file(d, cc).then((f) => (d, f))]);
    final out = <(String, Listing)>[], seen = <String>{};
    for (final (d, f) in files) {
      for (final e in f.entries) {
        for (final (i, p) in e.value.indexed) {
          final x = _make(p as List, d, i);
          if (!x.end.isAfter(now) || !seen.add('${e.key}${x.start}')) continue;
          final t = _fold('${x.title} ${x.episode}');
          if (words.every(t.contains)) out.add((e.key, x));
        }
      }
    }
    out.sort((a, b) => a.$2.start.compareTo(b.$2.start));
    return out.take(limit).toList();
  }

  static String _fold(String s) => s.toLowerCase();
}
