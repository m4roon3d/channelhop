import 'dart:convert';

/// One way to receive a channel. A YouTube one reads `yt:channel|name|first`.
class Feed {
  Feed(List<dynamic> j) : url = j[0] as String, height = (j[1] as num?)?.toInt() ?? 0, inCountry = j.length > 2 && j[2] == 1, mark = j.length > 3 ? (j[3] as num?)?.toInt() : null;

  final String url;
  final int height;

  /// Usually plays only inside the station's own country.
  final bool inCountry;

  /// Last night's test: 1 plays, 0 no answer, 2 plays but not inside websites, 3 refused, 4 can't be watched.
  final int? mark;

  bool get tube => url.startsWith('yt:');
  List<String> get tubeParts => url.substring(3).split('|');
  String get tubeLive => 'https://www.youtube.com/channel/${tubeParts[0]}/live';
  String get label => tube ? 'YouTube' : height > 0 ? '${height}p' : 'Automatic';

  List<Object> toJson() => [url, height, inCountry ? 1 : 0];
}

class Channel {
  Channel(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['n'] as String,
      country = j['c'] as String? ?? '',
      langs = [...?(j['l'] as List?)?.cast<String>()],
      genres = [...?(j['g'] as List?)?.cast<String>()],
      topics = [...?(j['t'] as List?)?.cast<String>()],
      zone = j['z'] as String? ?? '',
      site = j['w'] as String? ?? '',
      feeds = [for (final f in j['s'] as List) Feed(f as List)],
      own = j['own'] == 1;

  final String id, name, country, zone, site;
  final List<String> langs, genres;

  /// Finer than genres, like Food or Travel: see [topicParents].
  final List<String> topics;
  List<Feed> feeds;
  final bool own;

  /// Channel number, and which of its genre's colours its card uses.
  int no = 0;
  int? tint;

  /// Every feed is for viewers inside the country.
  bool get local => feeds.isNotEmpty && feeds.every((f) => f.inCountry);
  bool get hasSite => site.startsWith('http://') || site.startsWith('https://');

  Map<String, Object> toJson() => {'id': id, 'n': name, 'c': country, 'l': langs, 'g': genres, 'z': zone, 'w': site, 's': [for (final f in feeds) f.toJson()], if (own) 'own': 1};

  @override
  bool operator ==(Object other) => other is Channel && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// The channel list, as the nightly test left it.
class Catalogue {
  Catalogue(this.channels, this.countries, this.languages, this.seen, this.checked);

  factory Catalogue.parse(String text) {
    final rows = (jsonDecode(text) as List).cast<Map<String, dynamic>>(), head = rows.first;
    if (head['meta'] != 1 || rows.length < 100) throw const FormatException('Not a channel list');
    return Catalogue(
      [for (final r in rows.skip(1)) Channel(r)],
      {for (final e in (head['countries'] as Map<String, dynamic>).entries) e.key: ((e.value as List)[0] as String, (e.value as List)[1] as String)},
      (head['langs'] as Map<String, dynamic>).cast<String, String>(),
      (head['seen'] as num?)?.toInt() ?? 0,
      head['checked'] as String? ?? '',
    );
  }

  final List<Channel> channels;

  /// Country code to name and region.
  final Map<String, (String, String)> countries;
  final Map<String, String> languages;
  final int seen;
  final String checked;
}

/// Land outlines, where each time zone's city is, and languages in their own words.
class World {
  World(this.land, this.zones, this.native);

  factory World.parse(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    return World(
      [for (final r in j['land'] as List) (r as List).cast<int>()],
      {for (final e in (j['zones'] as Map<String, dynamic>).entries) e.key: ((e.value[0] as num).toDouble(), (e.value[1] as num).toDouble())},
      {for (final e in (j['native'] as Map<String, dynamic>).entries) e.key: (e.value[0] as String, e.value[1] as String)},
    );
  }

  final List<List<int>> land;
  final Map<String, (double, double)> zones;
  final Map<String, (String, String)> native;
}

/// A stop on the globe's tour: the channel, its city, and where that is.
class Stop {
  const Stop(this.id, this.city, this.la, this.lo);
  final String id, city;
  final double la, lo;
}

const tour = [
  Stop('ArirangTV.kr~eng-kor', 'Seoul', 37.6, 127),
  Stop('NHKWorldJapan.jp', 'Tokyo', 35.7, 139.7),
  Stop('ABCNews.au', 'Sydney', -33.9, 151.2),
  Stop('MCOTHD.th', 'Bangkok', 13.8, 100.5),
  Stop('TVRI.id~ind', 'Jakarta', -6.2, 106.8),
  Stop('AsianetSuvarnaNews.in', 'Bengaluru', 13, 77.6),
  Stop('NDTV24x7.in', 'New Delhi', 28.6, 77.2),
  Stop('DunyaNews.pk', 'Lahore', 31.5, 74.3),
  Stop('SkyNewsArabia.ae', 'Abu Dhabi', 24.5, 54.4),
  Stop('AlJazeera.qa~eng', 'Doha', 25.3, 51.5),
  Stop('KamemeTV.ke', 'Nairobi', -1.3, 36.8),
  Stop('TRTWorld.tr', 'Istanbul', 41, 29),
  Stop('YleTV1.fi', 'Helsinki', 60.2, 24.9),
  Stop('DW.de~eng', 'Berlin', 52.5, 13.4),
  Stop('RaiNews24.it', 'Rome', 41.9, 12.5),
  Stop('France24.fr~eng', 'Paris', 48.9, 2.3),
  Stop('24Horas.es', 'Madrid', 40.4, -3.7),
  Stop('TVCultura.br', 'São Paulo', -23.5, -46.6),
  Stop('BloombergTV.us', 'New York', 40.7, -74),
  Stop('CityNewsToronto.ca', 'Toronto', 43.7, -79.4),
  Stop('Capital21.mx', 'Mexico City', 19.4, -99.1),
];

const starting = [
  'France24.fr~eng',
  'AlJazeera.qa~eng',
  'NHKWorldJapan.jp',
  'DW.de~eng',
  'AsianetSuvarnaNews.in',
  'NDTV24x7.in',
  'RedBullTV.at',
  'ArirangTV.kr~eng-kor',
  'RadioItaliaTV.it',
  'ABCNews.au',
  'TRTWorld.tr',
  'YleTV1.fi',
];

/// Finer topics, each under one of the genres (tools/topics.py names them).
const topicParents = {
  'Food': 'Lifestyle',
  'Travel': 'Lifestyle',
  'Home and garden': 'Lifestyle',
  'Health and fitness': 'Lifestyle',
  'Fashion': 'Lifestyle',
  'Relax': 'Lifestyle',
  'Comedy': 'Entertainment',
  'Gaming': 'Entertainment',
  'Films': 'Film and series',
  'Series': 'Film and series',
  'Classics': 'Film and series',
  'Documentary': 'Learning',
  'Science and tech': 'Learning',
  'Nature': 'Learning',
  'History': 'Learning',
  'Weather': 'News',
  'Football': 'Sport',
  'Cricket': 'Sport',
  'Motoring': 'Sport',
  'Outdoors': 'Sport',
  'Cartoons': 'Kids',
  'Family': 'Kids',
};

const genreNames = ['News', 'Entertainment', 'Film and series', 'Music', 'Sport', 'Kids', 'Learning', 'Culture', 'Lifestyle', 'Business', 'Parliament', 'Faith', 'Shopping', 'General'];

/// Reads an M3U playlist, or plain lines of a name followed by a link.
List<(String, String)> readPlaylist(String text) {
  final out = <(String, String)>[];
  var name = '';
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final l = raw.trim();
    if (l.isEmpty) continue;
    if (l.startsWith('#EXTINF')) {
      name = l.substring(l.lastIndexOf(',') + 1).trim();
    } else if (l.startsWith('#')) {
      continue;
    } else if (RegExp(r'^https?://', caseSensitive: false).hasMatch(l)) {
      final host = Uri.tryParse(l)?.host ?? '';
      if (host.isNotEmpty) out.add((name.isEmpty ? host : name, l));
      name = '';
    } else {
      name = l;
    }
  }
  return out;
}

/// One programme: when it starts and ends, and its title.
class Show {
  const Show(this.start, this.end, this.title);
  final DateTime start, end;
  final String title;
}

/// What's on now and next, for the channels whose schedules are published openly.
class Guide {
  Guide(this.shows);

  factory Guide.parse(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>, at = (j['at'] as num).toInt();
    DateTime t(num m) => DateTime.fromMillisecondsSinceEpoch((at + m.toInt()) * 60000, isUtc: true);
    return Guide({
      for (final e in (j['ch'] as Map<String, dynamic>).entries)
        e.key: [
          for (final p in e.value as List)
            if (p case [final num s, final num d, final String title]) Show(t(s), t(s + d), title),
        ],
    });
  }

  final Map<String, List<Show>> shows;

  /// The programme on at [t], and the one straight after it.
  (Show, Show?)? at(String id, DateTime t) {
    final l = shows[id];
    if (l == null) return null;
    for (var i = 0; i < l.length; i++) {
      final p = l[i];
      if (!p.start.isAfter(t) && p.end.isAfter(t)) {
        final n = i + 1 < l.length && l[i + 1].start.difference(p.end).inMinutes < 6 ? l[i + 1] : null;
        return (p, n);
      }
    }
    return null;
  }
}

/// When a channel list was tested, read from its first few hundred bytes.
String? listStamp(String head) => RegExp(r'"checked":\s*("[^"]*"|null)').firstMatch(head)?.group(1);
