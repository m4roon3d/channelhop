import 'dart:convert';
import 'dart:typed_data';

import 'package:channelhop/data.dart';
import 'package:channelhop/idents.dart';
import 'package:channelhop/net.dart';
import 'package:channelhop/scan.dart';
import 'package:channelhop/series.dart';
import 'package:channelhop/state.dart';
import 'package:channelhop/sun.dart';
import 'package:channelhop/watch.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const day = Duration.millisecondsPerDay;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('station cards are drawn from the same numbers as on the web', () {
    // Values printed by idents.js
    expect(seed('AlJazeera.qa~eng'), 4214229928);
    expect(seed('PublicTV.in'), 377432815);
    final r = dice(seed('AlJazeera.qa~eng'));
    expect([r(), r(), r(), r()], [0.5817409479059279, 0.36635799752548337, 0.28896417398937047, 0.5302982877474278]);
    expect(breakName('Asianet Suvarna News'), ['Asianet', 'Suvarna', 'News']);
    expect(breakName('The Weather Channel of the Whole Wide World'), ['The Weather Channel', 'of the', 'Whole Wide World']);
    expect(breakName('Public TV'), ['Public', 'TV']);
  });

  test('the sun sets where it should', () {
    // Equinox noon at Greenwich: overhead near 0, 0
    final s = Sun(DateTime.utc(2026, 3, 20, 12, 7));
    expect(s.dec.abs(), lessThan(.01));
    expect((s.lon / 6.283185307 * 360 + 180) % 360 - 180, closeTo(0, 1.5));
    // Bengaluru on Christmas Day: sunset is about 17:59 local, 12:29 UTC
    final d = Dusk.at(13, 77.6, DateTime.utc(2026, 12, 25, 11, 29))!;
    expect(d.to, closeTo(1, .12));
    expect(d.night, isFalse);
    expect(Dusk.at(80, 20, DateTime.utc(2026, 12, 25)), isNull);
  });

  test('every channel has a number, a card and a clock', () async {
    final app = await makeApp();
    expect(app.all.length, greaterThan(800));
    expect(app.all.map((c) => c.no).toSet().length, app.all.length);
    for (final c in app.all) {
      Ident.of(c);
      expect(app.clock(c.zone), matches(r'^\d\d:\d\d$'), reason: '${c.id} ${c.zone}');
    }
    expect(app.count((c) => c.langs)['kan'], greaterThanOrEqualTo(9));
    expect(app.stops, isNotEmpty);
    expect(app.find('kannada'), isNotEmpty);
    expect(app.find('ಕನ್ನಡ').length, app.count((c) => c.langs)['kan']);
  });

  test('a channel shows only if it can play here', () async {
    Channel c(String id, String country, List<List<Object?>> s) => Channel({'id': id, 'n': id, 'c': country, 'l': ['eng'], 'g': ['News'], 'z': 'Asia/Kolkata', 's': s});
    final base = Catalogue.parse(asset('channels.json'));
    final list = Catalogue([
      c('plays', 'US', [['https://a/1.m3u8', 0, 0, 1]]),
      c('notInWebsites', 'US', [['http://a/2.m3u8', 0, 0, 2]]),
      c('refused', 'US', [['https://a/3.m3u8', 0, 0, 3]]),
      c('refusedAtHome', 'IN', [['https://a/4.m3u8', 0, 1, 3]]),
      c('silent', 'IN', [['https://a/5.m3u8', 0, 0, 0]]),
      c('tube', 'IN', [['yt:UC1|x|one', 0, 0]]),
    ], base.countries, base.languages, 0, '');
    final app = await makeApp(list: list);
    expect([for (final c in app.all) if (app.alive(c)) c.id], ['plays', 'notInWebsites', 'refusedAtHome', 'tube']);
    expect(app.locked(app.by('refused')!), isTrue);
    app.finishScan(ScanResult(DateTime.now(), {'silent': 'https://a/5.m3u8'}, {'plays', 'tube'}));
    expect([for (final c in app.all) if (app.alive(c)) c.id], ['notInWebsites', 'refusedAtHome', 'silent', 'tube']);
    app.missed(app.by('silent')!);
    expect(app.alive(app.by('silent')!), isFalse);
    app.answered(app.by('silent')!);
    expect(app.alive(app.by('silent')!), isTrue);
  });

  test('presets are kept, moved and removed', () async {
    final app = await makeApp();
    app.fillDial();
    final a = [...app.saved];
    app.moveSaved(a[1], -1);
    expect(app.saved.take(2), [a[1], a[0]]);
    app.moveSaved(a[1], 0);
    expect(app.saved.contains(a[1]), isFalse);
    expect(app.number(app.by(a[0])!), 1);
    expect(app.addPlaylist('#EXTM3U\n#EXTINF:-1 group="x",Lake cam\nhttps://cams.example/lake.m3u8\nBarn\nhttp://cams.example/barn.m3u8\nnonsense', 'Asia/Kolkata'), 2);
    expect(app.dial.last.name, 'Barn');
    expect(app.alive(app.dial.last), isTrue);
  });

  test('the scan follows a stream to its video', () async {
    final files = {
      'https://a/m.m3u8': '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000,CODECS="avc1.4d,mp4a"\nbig.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=300000\nsmall/s.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=64000,CODECS="mp4a.40.2"\nsound.m3u8',
      'https://a/small/s.m3u8': '#EXTM3U\n#EXTINF:6,\n1.ts\n#EXTINF:6,\n2.ts?x=1',
      'https://a/small/2.ts?x=1': 'video',
      'https://b/page': '<html>',
    };
    final asked = <String>[];
    Future<Got> get(Uri u, {int max = 0, bool cut = false}) async {
      asked.add('$u');
      final t = files['$u'];
      if (t == null) throw Refused(404);
      return Got(u, Uint8List.fromList(utf8.encode(t)));
    }

    Channel c(String id, String url) => Channel({'id': id, 'n': id, 's': [[url, 0, 0]]});
    final r = await Scan(get: get, workers: 1).run([c('good', 'https://a/m.m3u8'), c('page', 'https://b/page'), c('gone', 'https://c/x.m3u8'), c('tube', 'yt:UC|a|one')], (_, _, _, _) {});
    expect(r!.ok, {'good': 'https://a/m.m3u8'});
    expect(r.no, {'page', 'gone'});
    expect(asked, contains('https://a/small/2.ts?x=1'));
    expect(ScanResult.fromJson(jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>).ok, r.ok);
  });

  testWidgets('hopping skips past a dead channel by itself', (tester) async {
    final app = await tester.runAsync(makeApp) as AppState, opened = <String>[];
    final row = app.starters.where((c) => !c.feeds.any((f) => f.tube)).take(3).toList(), dead = row[1].feeds.map((f) => f.url).toSet();
    app.line('list', row);
    final w = makeWatch(app, works: (f) => !dead.contains(f.url), opened: opened);
    w.play(row[0]);
    await tester.pump(const Duration(milliseconds: 100));
    expect(w.phase, Phase.on);
    w.hop(1);
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(opened.any(dead.contains), isTrue);
    expect(w.cur, row[2]);
    expect(w.phase, Phase.on);
    w.playPause();
    expect(w.paused, isTrue);
    w.playPause();
    expect(w.paused, isFalse);
    w.stop();
    expect(w.cur, isNull);
    w.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  test('shows: only playlists or videos in the five languages, hidden in kids mode, by language, the ones you started first', () async {
    final app = await makeApp(), all = Series.parse(asset('series.json')), films = Series.parse(asset('shorts.json'), films: true);
    expect(all.length, greaterThan(10));
    expect(films.length, greaterThan(5));
    expect(all.every((s) => !s.film && s.list.startsWith('PL') && s.who.isNotEmpty && s.by.isNotEmpty), isTrue);
    expect(films.every((s) => s.film && s.video.length == 11 && s.who.isNotEmpty), isTrue);
    expect(Series.parse('[{"id":"x","n":"X","l":["hin"],"list":"https://example.com"}]'), isEmpty);
    expect(Series.parse('[{"id":"x","n":"X","l":["eng"],"list":"PL4x7Of-X4Xhhdfqf9FkR9r1sPnfy8Bd_n"}]'), isEmpty);
    expect(Series.parse('not json'), isEmpty);
    app.setSeries(all);
    app.setSeries(films, films: true);
    expect(app.showShelf().first.id, all.first.id);
    final last = all.last;
    app.keepSeriesAt(last, 2, 95);
    expect(app.showShelf().first.id, last.id);
    expect(app.seriesAt(last), (2, 95));
    expect(app.showShelf(lang: 'tam').every((s) => s.langs.contains('tam')), isTrue);
    expect(app.showShelf(films: true).every((s) => s.film), isTrue);
    app.showFailed(films.first);
    expect(app.showShelf(films: true).contains(films.first), isFalse);
    app.startKids('1234');
    expect(app.showShelf(), isEmpty);
  });
}
