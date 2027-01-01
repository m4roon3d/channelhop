import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'data.dart';
import 'device.dart';
import 'idents.dart';
import 'listings.dart';
import 'scan.dart';
import 'series.dart';
import 'sun.dart';

/// A place in the app: home, live, browse, mine, or a set of channels under one or more filters.
class Spot {
  const Spot(this.view, [this.filters = const {}]);
  final String view;

  /// genre, country, lang or time, to its value. The first is the page's subject.
  final Map<String, String> filters;
  String get key => '$view$filters';
}

/// A part of the day, and how its picture is painted.
class PartOfDay {
  const PartOfDay(this.key, this.name, this.from, this.to, this.sky, this.earth, this.orb, this.ink, this.under, this.top);
  final String key, name;
  final int from, to, sky, earth, orb, ink, under;
  final double top;
}

const partsOfDay = [
  PartOfDay('morning', 'Breakfast', 5, 11, 0xFFFFC3A0, 0xFFE88D7A, 0xFFFFF2DC, 0xFF3A1020, 0xFF3A1020, 56),
  PartOfDay('midday', 'Daytime', 11, 17, 0xFF8FD0FF, 0xFF2F7FD0, 0xFFFFFBE2, 0xFF0C1840, 0xFFFFFFFF, 32),
  PartOfDay('evening', 'Evening', 17, 22, 0xFFF0708A, 0xFF6A2A6E, 0xFFFFD0A8, 0xFFFFFFFF, 0xFFFFFFFF, 60),
  PartOfDay('late', 'Late night', 22, 29, 0xFF16245C, 0xFF0A1236, 0xFFE9EDFF, 0xFFFFFFFF, 0xFFC9D4FF, 32),
];

/// A numbered run of channels to hop through.
class Lineup {
  const Lineup(this.key, this.channels);
  final String key;
  final List<Channel> channels;
}

String fold(String s) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿšžčćđğışţłńśźżąęėīūāēōțș', to = 'aaaaaaceeeeiiiinoooooouuuuyyszccdgistlnszzaeeiuaeots';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r), i = from.indexOf(c);
    if (r >= 0x300 && r <= 0x36F) continue;
    b.write(i < 0 ? c : to[i]);
  }
  return b.toString();
}

/// Everything the app knows: the channels, what plays here, your presets, and where you are in the app.
class AppState extends ChangeNotifier {
  AppState(this.prefs, this.world, Catalogue c, {DateTime Function()? clock}) : now = clock ?? DateTime.now, cat = c {
    saved = prefs.getStringList('saved') ?? [];
    recent = prefs.getStringList('recent') ?? [];
    pictures = prefs.getBool('pictures') ?? true;
    leaving = Leaving.values[(prefs.getInt('leaving') ?? 0).clamp(0, 2)];
    later = DateTime.fromMillisecondsSinceEpoch(prefs.getInt('later') ?? 0);
    onlyLangs = {...?prefs.getStringList('onlyLangs')};
    onlyLands = {...?prefs.getStringList('onlyLands')};
    kids = prefs.getBool('kids') ?? false;
    audioOnly = prefs.getBool('audioOnly') ?? false;
    try {
      _own = [for (final j in jsonDecode(prefs.getString('own') ?? '[]') as List) Channel(j as Map<String, dynamic>)];
      _miss = (jsonDecode(prefs.getString('miss') ?? '{}') as Map<String, dynamic>).cast();
      _strikes = (jsonDecode(prefs.getString('strikes') ?? '{}') as Map<String, dynamic>).cast();
      reminders = [for (final r in jsonDecode(prefs.getString('reminders') ?? '[]') as List) Reminder.fromJson(r as List)]..removeWhere((r) => r.end.isBefore(now()));
      final s = prefs.getString('scan');
      if (s != null) scan = ScanResult.fromJson(jsonDecode(s) as Map<String, dynamic>);
      if (scan?.fresh == false) scan = null;
    } catch (_) {}
    adopt(c);
  }

  final SharedPreferences prefs;
  final World world;
  final DateTime Function() now;
  Catalogue cat;

  /// Now and next, for the channels that publish a schedule.
  Guide? guide;
  void setGuide(Guide g) {
    guide = g;
    notifyListeners();
  }

  (Show, Show?)? onNow(Channel c) => guide?.at(c.id, now());

  /// Several days of shows, read from the site a day and a country at a time.
  Listings? listings;

  // ---- show reminders ----

  List<Reminder> reminders = [];

  /// Sets or clears the alarm on the phone for a reminder. Set by main.
  void Function(Reminder r, bool on)? alarm;

  bool reminded(String id, DateTime start) => reminders.any((r) => r.id == id && r.start == start);

  void toggleReminder(Channel c, Listing s) {
    final old = reminders.where((r) => r.id == c.id && r.start == s.start).firstOrNull;
    if (old != null) {
      reminders.remove(old);
      alarm?.call(old, false);
    } else {
      final r = Reminder(c.id, c.name, s.title, s.start, s.end);
      reminders.add(r);
      alarm?.call(r, true);
    }
    _keep('reminders', [for (final r in reminders) r.toJson()]);
    notifyListeners();
  }

  /// Sets every reminder's alarm again, as an update or a restart can clear them.
  void rearm() {
    reminders.removeWhere((r) => r.end.isBefore(now()));
    for (final r in reminders) {
      alarm?.call(r, true);
    }
  }

  // ---- kids mode and audio only ----

  /// Only kids' channels are listed and played, until the PIN turns it off.
  bool kids = false;
  bool get kidsPinSet => prefs.getString('kidsPin') != null;
  static String pinHash(String pin) {
    var h = 0xcbf29ce484222325;
    for (final b in utf8.encode('channelhop:$pin')) {
      h = ((h ^ b) * 0x100000001b3) & 0x7FFFFFFFFFFFFFFF;
    }
    return h.toRadixString(16);
  }

  void startKids(String pin) {
    kids = true;
    prefs.setString('kidsPin', pinHash(pin));
    prefs.setBool('kids', true);
    notifyListeners();
  }

  /// False when the PIN is wrong.
  bool stopKids(String pin) {
    if (pinHash(pin) != prefs.getString('kidsPin')) return false;
    kids = false;
    prefs.setBool('kids', false);
    notifyListeners();
    return true;
  }

  bool audioOnly = false;
  void setAudioOnly(bool on) {
    audioOnly = on;
    prefs.setBool('audioOnly', on);
    notifyListeners();
  }

  /// The channels in multi-view, at most four.
  List<String> multi = [];

  List<Channel> all = [];
  Map<String, Channel> _by = {};
  late List<String> saved, recent;
  List<Channel> _own = [];
  Map<String, int> _miss = {};

  /// How many separate times a channel has failed here in a row.
  Map<String, int> _strikes = {};

  /// Only channels in these languages and countries are listed. Empty means any.
  Set<String> onlyLangs = {}, onlyLands = {};
  ScanResult? scan;
  late bool pictures;
  late Leaving leaving;
  late DateTime later;

  /// The country this phone is in, as the list spells it. Empty when unknown.
  String home = '';

  /// Running on a TV, driven by a remote's arrow keys.
  bool tv = false;

  void _keep(String k, Object v) => prefs.setString(k, jsonEncode(v));

  // ---- the list ----

  /// Takes a channel list: numbers the channels and gives neighbours different colours.
  void adopt(Catalogue c) {
    cat = c;
    all = [...c.channels, ..._own];
    _by = {for (final x in all) x.id: x};
    _clock.clear();
    int order(Channel a, Channel b) => a.local == b.local ? a.name.compareTo(b.name) : (a.local ? 1 : -1);
    final groups = <String, List<Channel>>{};
    for (final x in all) {
      (groups[x.genres.firstOrNull ?? 'General'] ??= []).add(x);
    }
    for (final (i, id) in starting.indexed) {
      _by[id]?.tint = i;
    }
    // 1 to 99 are your presets, then each genre starts at the next free hundred
    var from = 100;
    for (final g in genreNames) {
      final l = groups[g] ?? [];
      l.sort(order);
      for (final (n, x) in l.indexed) {
        x.no = from + n + 1;
      }
      from += 100 * (l.length ~/ 100 + 1);
      final places = <String>[...{for (final x in spread(l)) x.country}], seen = <String, int>{};
      for (final x in l) {
        if (x.tint != null) continue;
        final n = seen[x.country] = (seen[x.country] ?? -1) + 1;
        x.tint = n + math.max(0, places.indexOf(x.country));
      }
    }
    Ident.forget();
    notifyListeners();
  }

  Channel? by(String id) => _by[id];

  void setHome(String zone, String network) {
    final z = zone.replaceAll('Calcutta', 'Kolkata'), n = network == 'GB' ? 'UK' : network;
    home = cat.countries.containsKey(n) ? n : all.where((c) => c.zone == z && !c.own).firstOrNull?.country ?? '';
    notifyListeners();
  }

  // ---- what plays here ----

  bool _good(Channel c, Feed f) {
    if (f.tube || f.mark == 1 || f.mark == 2 || (f.mark == null && !f.inCountry)) return true;
    return c.country == home && (f.mark == 3 || f.mark == null);
  }

  /// A channel that failed here on three separate tries stays out of the lists for a week, otherwise for a day.
  static const _day = Duration.millisecondsPerDay, strikesOut = 3;
  int _away(String id) => (_strikes[id] ?? 0) >= strikesOut ? 7 * _day : _day;

  /// Listed: plays here, and passes the language and country choice. Presets always are.
  bool alive(Channel c) => (!kids || c.genres.contains('Kids')) && plays(c) && wanted(c);

  bool get narrowed => onlyLangs.isNotEmpty || onlyLands.isNotEmpty;
  bool wanted(Channel c) {
    if (c.own || !narrowed || saved.contains(c.id)) return true;
    return (onlyLangs.isEmpty || c.langs.any(onlyLangs.contains)) && (onlyLands.isEmpty || onlyLands.contains(c.country));
  }

  bool plays(Channel c) {
    if (c.own) return true;
    if (now().millisecondsSinceEpoch - (_miss[c.id] ?? 0) < _away(c.id)) return false;
    if (scan?.ok.containsKey(c.id) ?? false) return true;
    if (scan?.no.contains(c.id) ?? false) return c.feeds.any((f) => f.tube);
    return c.feeds.any((f) => _good(c, f));
  }

  /// On air, but only for viewers in its own country.
  bool locked(Channel c) => !plays(c) && c.country != home && c.feeds.any((f) => f.inCountry || f.mark == 3);

  /// Best feed first: the one the scan found, then those that passed last night.
  List<Feed> ranked(Channel c) {
    int s(Feed f) => (scan?.ok[c.id] == f.url ? 8 : 0) + (f.mark == 1 ? 4 : f.mark == 2 ? 3 : 0) + (f.tube ? 1 : 0);
    final l = [for (final (i, f) in c.feeds.indexed) (i, f)]..sort((a, b) => s(b.$2) != s(a.$2) ? s(b.$2) - s(a.$2) : a.$1 - b.$1);
    return [for (final x in l) x.$2];
  }

  /// Leaves a channel out of the lists for a day, or a week once it has failed here on three separate tries.
  void missed(Channel c) {
    if (c.own) return;
    final t = now().millisecondsSinceEpoch, last = _miss[c.id];
    // Failures within a few hours of each other count as one
    if (last == null || t - last > _day ~/ 4) _strikes[c.id] = (_strikes[c.id] ?? 0) + 1;
    _miss[c.id] = t;
    // Kept for a fortnight, so failures on separate days add up
    _miss.removeWhere((_, at) => t - at > 14 * _day);
    _strikes.removeWhere((id, _) => !_miss.containsKey(id));
    _keep('miss', _miss);
    _keep('strikes', _strikes);
    notifyListeners();
  }

  void answered(Channel c) {
    final a = _miss.remove(c.id), b = _strikes.remove(c.id);
    if (a == null && b == null) return;
    _keep('miss', _miss);
    _keep('strikes', _strikes);
    notifyListeners();
  }

  /// Channels left out for now because they didn't play here.
  int get missing => all.where((c) => !c.own && now().millisecondsSinceEpoch - (_miss[c.id] ?? 0) < _away(c.id)).length;

  /// Gives every channel that failed here another chance.
  void forgive() {
    _miss.clear();
    _strikes.clear();
    _keep('miss', _miss);
    _keep('strikes', _strikes);
    notifyListeners();
  }

  void finishScan(ScanResult r) {
    scan = r;
    _miss.clear();
    _strikes.clear();
    _keep('scan', r.toJson());
    _keep('miss', _miss);
    _keep('strikes', _strikes);
    notifyListeners();
  }

  int get playing => all.where((c) => !c.own && plays(c)).length;

  /// Sets the languages or countries to list. An empty set means any.
  void setOnly({Set<String>? langs, Set<String>? lands}) {
    if (langs != null) {
      onlyLangs = {...langs};
      prefs.setStringList('onlyLangs', [...onlyLangs]);
    }
    if (lands != null) {
      onlyLands = {...lands};
      prefs.setStringList('onlyLands', [...onlyLands]);
    }
    notifyListeners();
  }

  /// How many channels play here in each language, or each country, before the choice narrows them.
  Map<String, int> playable(Iterable<String> Function(Channel c) of) {
    final m = <String, int>{};
    for (final c in all) {
      if (c.own || !plays(c)) continue;
      for (final k in of(c)) {
        m[k] = (m[k] ?? 0) + 1;
      }
    }
    return m;
  }

  // ---- names and clocks ----

  String land(Channel c) => c.own ? 'Your playlist' : countryName(c.country);
  String countryName(String code) => cat.countries[code]?.$1 ?? code;
  /// "From India", "From the Netherlands".
  String from(String code) {
    final n = countryName(code);
    return RegExp('^(United|Netherlands|Philippines|Maldives|Bahamas|Gambia|Comoros|Seychelles|.* Republic|.* Islands)').hasMatch(n) ? 'From the $n' : 'From $n';
  }

  String tongue(String l) => cat.languages[l] ?? l;
  String sub(Channel c) => c.local && c.country != home && !(scan?.ok.containsKey(c.id) ?? false) ? '${land(c)} only' : [land(c), if (c.langs.isNotEmpty) tongue(c.langs[0])].where((x) => x.isNotEmpty).join(', ');

  final _clock = <String, String>{};
  void tick() {
    _clock.clear();
    notifyListeners();
  }

  String clock(String zone) => _clock[zone] ??= () {
    try {
      final t = tz.TZDateTime.from(now(), tz.getLocation(zone));
      return '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }();
  int _hour(Channel c) => int.tryParse(clock(c.zone).split(':').first) ?? 12;
  bool inPart(Channel c, String key) {
    final p = partsOfDay.firstWhere((p) => p.key == key), h = _hour(c);
    return (h >= p.from && h < p.to) || (h + 24 >= p.from && h + 24 < p.to);
  }

  // ---- lists ----

  Map<String, int> count(Iterable<String> Function(Channel c) of, [Iterable<Channel>? from]) {
    final m = <String, int>{};
    for (final c in from ?? all) {
      if (!alive(c)) continue;
      for (final k in of(c)) {
        m[k] = (m[k] ?? 0) + 1;
      }
    }
    return m;
  }

  /// One from each country in turn, so no country fills a row.
  List<Channel> spread(Iterable<Channel> from) {
    final m = <String, List<Channel>>{};
    final open = [for (final c in from) if (alive(c)) c];
    for (final c in [...open.where((c) => !c.local), ...open.where((c) => c.local)]) {
      (m[c.country] ??= []).add(c);
    }
    final rows = [...m.values.where((l) => !l[0].local), ...m.values.where((l) => l[0].local)], out = <Channel>[];
    for (var i = 0; out.length < open.length; i++) {
      for (final r in rows) {
        if (i < r.length) out.add(r[i]);
      }
    }
    return out;
  }

  List<Channel> openFirst(Iterable<Channel> l) => [...l.where((c) => !c.local), ...l.where((c) => c.local)];
  List<Channel> get dial => [for (final i in saved) ?_by[i]];
  List<Channel> get lately => [for (final i in recent) ?_by[i]];
  List<Channel> get starters => [for (final i in starting) if (_by[i] case final c? when alive(c)) c];
  List<Channel> fromCountry(String code) => openFirst(all.where((c) => c.country == code && alive(c)).sortedBy((c) => c.no));

  /// The lists down the side of the guide.
  List<(String, String)> get guideLists => [
    if (saved.isNotEmpty) ('dial', 'My dial'),
    if (recent.length > 1) ('lately', 'Watched lately'),
    ('start', 'Start here'),
    if (home.isNotEmpty) ('home', countryName(home)),
    if (lineup.key == 'list' && lineup.channels.isNotEmpty) ('list', 'Your last list'),
    for (final g in genreNames) (g, g),
    for (final t in topicParents.keys)
      if (all.where((c) => alive(c) && c.topics.contains(t)).length >= 6) (t, t),
  ];

  List<Channel> listOf(String key) => switch (key) {
    'dial' => dial,
    'lately' => lately,
    'start' => starters,
    'home' => fromCountry(home),
    'list' => lineup.key == 'list' ? lineup.channels : const [],
    _ when topicParents.containsKey(key) => openFirst((all.where((c) => alive(c) && c.topics.contains(key)).toList()..sort((a, b) => a.no - b.no))),
    _ => openFirst((all.where((c) => alive(c) && c.genres.contains(key)).toList()..sort((a, b) => a.no - b.no))),
  };

  /// What channel up and down move through.
  Lineup lineup = const Lineup('start', []);
  String shelf = 'start';
  void line(String key, List<Channel> l) {
    lineup = Lineup(key, l);
    shelf = key;
    notifyListeners();
  }

  void setShelf(String key) {
    shelf = key;
    notifyListeners();
  }

  Channel? neighbour(Channel cur, int step) {
    bool on(Channel c) => c == cur || alive(c);
    var a = [for (final c in lineup.channels.length > 1 && lineup.channels.contains(cur) ? lineup.channels : listOf(shelf)) if (on(c)) c];
    if (!a.contains(cur) || a.length < 2) a = [for (final c in all) if (on(c)) c];
    return a.length < 2 ? null : a[(a.indexOf(cur) + step) % a.length];
  }

  Channel? surprise(Channel? cur) {
    final a = [for (final c in all) if (alive(c) && !c.local && c != cur) c];
    return a.isEmpty ? null : a[math.Random().nextInt(a.length)];
  }

  int number(Channel c) {
    final i = saved.indexOf(c.id);
    return i >= 0 ? i + 1 : c.no;
  }

  // ---- filters ----

  bool _passes(Channel c, String kind, String v) => switch (kind) {
    'genre' => c.genres.contains(v),
    'topic' => c.topics.contains(v),
    'country' => c.country == v,
    'lang' => c.langs.contains(v),
    _ => inPart(c, v),
  };
  List<Channel> matching(Map<String, String> f) => all.where((c) => alive(c) && f.entries.every((e) => _passes(c, e.key, e.value))).sortedBy((c) => c.no);
  String label(String kind, String v) => switch (kind) {
    'genre' || 'topic' => v,
    'country' => countryName(v),
    'lang' => tongue(v),
    _ => partsOfDay.firstWhere((p) => p.key == v).name,
  };

  final _words = <String, String>{};
  List<Channel> find(String q) {
    final want = fold(q.trim()), w = want.split(RegExp(r'\s+'));
    final hit = [
      for (final c in all)
        if (alive(c) && w.every((_words[c.id] ??= fold([c.name, land(c), for (final l in c.langs) '${tongue(l)} ${world.native[l]?.$1 ?? ''}', ...c.genres, ...c.topics].join(' '))).contains)) c,
    ];
    int score(Channel c) => (fold(c.name).startsWith(want) ? 0 : 2) + (c.local ? 1 : 0);
    return hit..sort((a, b) => score(a) != score(b) ? score(a) - score(b) : a.no - b.no);
  }

  // ---- the tour ----

  /// Cities in the order the sun leaves them.
  List<Stop> get stops {
    final t = now();
    double due(Stop s) {
      final h = Dusk.at(s.la, s.lo, t)?.to ?? 24;
      return h > 23.2 ? h - 24 : h;
    }

    return [for (final s in tour) if (_by[s.id] case final c? when alive(c)) (due(s), s)].sortedBy((x) => x.$1).map((x) => x.$2).toList();
  }

  // ---- your things ----

  void toggleSaved(Channel c) {
    saved.contains(c.id) ? saved.remove(c.id) : saved.add(c.id);
    _keepSaved();
  }

  void moveSaved(String id, int by) {
    final i = saved.indexOf(id);
    if (i < 0) return;
    if (by == 0) {
      saved.removeAt(i);
    } else if (i + by >= 0 && i + by < saved.length) {
      saved[i] = saved[i + by];
      saved[i + by] = id;
    }
    _keepSaved();
  }

  void fillDial() {
    saved = [for (final c in starters) c.id];
    _keepSaved();
  }

  void _keepSaved() {
    prefs.setStringList('saved', saved);
    notifyListeners();
  }

  void watched(Channel c) {
    recent = [c.id, ...recent.where((i) => i != c.id)].take(14).toList();
    prefs.setStringList('recent', recent);
  }

  int addPlaylist(String text, String zone) {
    final found = readPlaylist(text);
    for (final (name, url) in found) {
      final id = 'own:$url';
      if (!_by.containsKey(id)) _own.add(Channel({'id': id, 'n': name, 'g': ['Your channels'], 'z': zone, 's': [[url, 0, 0]], 'own': 1}));
      if (!saved.contains(id)) saved.add(id);
    }
    if (found.isNotEmpty) {
      _keep('own', [for (final c in _own) c.toJson()]);
      prefs.setStringList('saved', saved);
      adopt(cat);
    }
    return found.length;
  }

  void setPictures(bool v) {
    pictures = v;
    prefs.setBool('pictures', v);
    notifyListeners();
  }

  void setLeaving(Leaving v) {
    leaving = v;
    prefs.setInt('leaving', v.index);
    notifyListeners();
  }

  bool get askToScan => scan == null && now().difference(later).inDays >= 3;
  void notNow() {
    later = now();
    prefs.setInt('later', later.millisecondsSinceEpoch);
    notifyListeners();
  }

  // ---- shows: web series and short films ----

  List<Series> series = const [], shorts = const [];

  /// A fresh list from the site replaces the one the app came with.
  void setSeries(List<Series> s, {bool films = false}) {
    if (s.isEmpty) return;
    films ? shorts = s : series = s;
    notifyListeners();
  }

  Map<String, List<int>> _intMap(String k) {
    try {
      return {for (final e in (jsonDecode(prefs.getString(k) ?? '{}') as Map<String, dynamic>).entries) e.key: [for (final x in e.value as List) (x as num).toInt()]};
    } catch (_) {
      return <String, List<int>>{};
    }
  }

  /// Where each show was left: episode, seconds into it, and when.
  late final Map<String, List<int>> _seriesAt = _intMap('seriesAt');

  /// Shows that came from the wrong channel or wouldn't play here, and when. They stay off the shelves for a week.
  late final Map<String, List<int>> _showMiss = _intMap('showMiss');

  (int, int)? seriesAt(Series x) {
    final a = _seriesAt[x.key];
    return a == null || a.length < 2 ? null : (a[0], a[1]);
  }

  void keepSeriesAt(Series x, int episode, int seconds) {
    _seriesAt[x.key] = [episode, seconds, now().millisecondsSinceEpoch];
    prefs.setString('seriesAt', jsonEncode(_seriesAt));
  }

  void showFailed(Series x) {
    _showMiss[x.key] = [now().millisecondsSinceEpoch];
    prefs.setString('showMiss', jsonEncode(_showMiss));
  }

  bool showGone(Series x) => now().millisecondsSinceEpoch - (_showMiss[x.key]?.firstOrNull ?? 0) < 7 * Duration.millisecondsPerDay;

  /// After watching, so the shelves show where you got to.
  void seriesSeen() => notifyListeners();

  /// The shows to list: none in kids mode, only [lang] when one is picked, or else your languages when you picked some, and the ones you started first.
  List<Series> showShelf({bool films = false, String lang = ''}) {
    if (kids) return const [];
    final s = [
      for (final x in films ? shorts : series)
        if (!showGone(x) && (lang.isNotEmpty ? x.langs.contains(lang) : onlyLangs.isEmpty || x.langs.any(onlyLangs.contains))) x,
    ];
    int when(Series x) => _seriesAt[x.key]?.elementAtOrNull(2) ?? 0;
    s.sort((a, b) => when(b) != when(a) ? when(b).compareTo(when(a)) : a.index.compareTo(b.index));
    return s;
  }

  // ---- pages ----

  final pages = <Spot>[const Spot('home')];
  Spot get page => pages.last;

  /// Tabs start afresh; everything else can be backed out of.
  void go(Spot p) {
    if (p.key == page.key) return;
    if (p.view == 'home') pages.clear();
    pages.removeWhere((x) => x.key == p.key);
    pages.add(p);
    if (pages.first.view != 'home') pages.insert(0, const Spot('home'));
    notifyListeners();
  }

  void refine(Map<String, String> f) {
    pages.last = Spot('set', f);
    notifyListeners();
  }

  bool back() {
    if (pages.length < 2) return false;
    pages.removeLast();
    notifyListeners();
    return true;
  }
}

/// A show to be reminded of, a few minutes before it starts.
class Reminder {
  Reminder(this.id, this.channel, this.title, this.start, this.end);
  factory Reminder.fromJson(List<dynamic> j) => Reminder(
    j[0] as String,
    j[1] as String,
    j[2] as String,
    DateTime.fromMillisecondsSinceEpoch((j[3] as num).toInt(), isUtc: true),
    DateTime.fromMillisecondsSinceEpoch((j[4] as num).toInt(), isUtc: true),
  );
  final String id, channel, title;
  final DateTime start, end;

  /// Ties the phone's alarm to this one, so it can be cleared.
  int get key => (id.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0x3FFFFFFF) ^ start.millisecondsSinceEpoch ~/ 60000) & 0x3FFFFFFF;
  List<Object> toJson() => [id, channel, title, start.millisecondsSinceEpoch, end.millisecondsSinceEpoch];
}

extension SortedBy<T> on Iterable<T> {
  List<T> sortedBy(num Function(T x) key) => toList()..sort((a, b) => key(a).compareTo(key(b)));
}
