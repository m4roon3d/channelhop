import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:channelhop/data.dart';
import 'package:channelhop/listings.dart';
import 'package:channelhop/net.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Two days of a made-up guide, as tools/build_guide.py writes it
  final t0 = DateTime.utc(2026, 12, 27, 18).millisecondsSinceEpoch ~/ 60000;
  final site = <String, Object>{
    'index.json': {
      'at': t0,
      'days': ['2026-12-27', '2026-12-28'],
      'cover': {
        'IN': [2, 685],
      },
      'more': 8,
    },
    '2026-12-27/IN.json': {
      'ch': {
        'NDTV24x7.in': [
          [t0, 60, 'Left, Right and Centre', 'S2 E5', 'News'],
          [t0 + 60, 30, 'Prime Time'],
          [t0 + 330, 60, 'Late News'],
        ],
      },
    },
    '2026-12-28/IN.json': {
      'ch': {
        'NDTV24x7.in': [
          [t0 + 330, 60, 'Late News'],
          [t0 + 390, 60, 'World Cricket Tonight'],
        ],
      },
    },
    '2026-12-27/IN.more.${Listings.bucket('NDTV24x7.in', 8)}.json': {
      'ch': {
        'NDTV24x7.in': ['The day’s argument, from both sides.', '', 'The night’s headlines.'],
      },
    },
  };
  final asked = <String>[];
  Future<Got> get(Uri u, {int max = 0, bool cut = false, Duration limit = Duration.zero}) async {
    final path = u.path.split('/guide/').last;
    asked.add(path);
    final body = site[path];
    if (body == null) throw Refused(404);
    return Got(u, Uint8List.fromList(utf8.encode(jsonEncode(body))));
  }

  Listings fresh() => Listings(Directory.systemTemp.createTempSync('guide'), get: get);

  test('the full guide reads a day file per country, joins days and finds descriptions', () async {
    final l = fresh(), app = await makeApp(), ndtv = app.by('NDTV24x7.in')!;
    final idx = await l.load();
    expect(idx!.days, ['2026-12-27', '2026-12-28']);
    final from = DateTime.utc(2026, 12, 27, 17), shows = await l.shows([ndtv], from, from.add(const Duration(days: 1)));
    final list = shows['NDTV24x7.in']!;
    // The show running over midnight UTC is in both files, and listed once
    expect([for (final s in list) s.title], ['Left, Right and Centre', 'Prime Time', 'Late News', 'World Cricket Tonight']);
    expect(list.first.episode, 'S2 E5');
    expect(list.first.kind, 'News');
    expect(list.first.end.difference(list.first.start).inMinutes, 60);
    expect(await l.about(ndtv, list.first), 'The day’s argument, from both sides.');
    expect(await l.about(ndtv, list[1]), '');
    // Files are read once
    final before = asked.length;
    await l.shows([ndtv], from, from.add(const Duration(days: 1)));
    expect(asked.length, before);
  });

  test('shows are found by every word of their title, from now on', () async {
    final l = fresh();
    final r = await l.find('cricket tonight', ['IN', 'FR'], DateTime.utc(2026, 12, 27, 12));
    expect([for (final (id, s) in r) '$id ${s.title}'], ['NDTV24x7.in World Cricket Tonight']);
    expect(await l.find('left right', ['IN'], DateTime.utc(2026, 12, 28, 12)), isEmpty);
  });

  test('topics, kids mode and reminders', () async {
    final app = await makeApp();
    expect(topicParents.values.toSet().difference(genreNames.toSet()), isEmpty);
    // CI may bring in last night's list, made before topics existed
    if (!app.all.any((c) => c.topics.contains('Food') && app.alive(c))) {
      for (final c in app.all.where(app.alive).take(8)) {
        c.topics.addAll(['Food', 'Films']);
      }
    }
    final food = app.matching({'topic': 'Food'});
    expect(food, isNotEmpty);
    expect(food.every((c) => c.topics.contains('Food')), isTrue);
    expect(app.guideLists.map((x) => x.$1), contains('Films'));

    final kids = app.all.firstWhere((c) => c.genres.contains('Kids') && app.alive(c)), news = app.by('NDTV24x7.in')!;
    app.startKids('2468');
    expect(app.alive(news), isFalse);
    expect(app.alive(kids), isTrue);
    expect(app.stopKids('1111'), isFalse);
    expect(app.kids, isTrue);
    expect(app.stopKids('2468'), isTrue);
    expect(app.alive(news), isTrue);

    final set = <int, bool>{};
    app.alarm = (r, on) => set[r.key] = on;
    final s = Listing(DateTime.utc(2026, 12, 25, 15), DateTime.utc(2026, 12, 25, 16), 'Prime Time');
    app.toggleReminder(news, s);
    expect(app.reminded(news.id, s.start), isTrue);
    expect(set.values.single, isTrue);
    app.toggleReminder(news, s);
    expect(app.reminded(news.id, s.start), isFalse);
    expect(set.values.single, isFalse);
  });

  test('audio only picks a sound-only version, or the smallest picture', () {
    const master =
        '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=2000000,CODECS="avc1.64001f,mp4a.40.2"\nhi.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=64000,CODECS="mp4a.40.2"\naudio.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=600000,CODECS="avc1.42c01e,mp4a.40.2"\nlo.m3u8\n';
    expect(Playlist.parse(master, Uri.parse('https://x.example/live/master.m3u8')).earOnly.toString(), 'https://x.example/live/audio.m3u8');
    const plain = '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=2000000\nhi.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=600000\nlo.m3u8\n';
    expect(Playlist.parse(plain, Uri.parse('https://x.example/m.m3u8')).earOnly.toString(), 'https://x.example/lo.m3u8');
  });
}
