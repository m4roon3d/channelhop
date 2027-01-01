@Tags(['screens'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:channelhop/listings.dart';
import 'package:channelhop/look.dart';
import 'package:channelhop/net.dart';
import 'package:channelhop/series.dart';
import 'package:channelhop/state.dart';
import 'package:channelhop/ui/home.dart';
import 'package:channelhop/ui/series.dart';
import 'package:channelhop/ui/shell.dart';
import 'package:channelhop/ui/tube.dart';
import 'package:channelhop/watch.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// Pictures of the main screens, for looking at. Made in CI with --update-goldens.
void main() {
  setUpAll(() async {
    TubeView.enabled = false;
    for (final (family, file) in const [('Archivo', 'Archivo'), ('ArchivoExt', 'ArchivoExt')]) {
      await (FontLoader(family)
            ..addFont(rootBundle.load('assets/fonts/$file.ttf'))
            ..addFont(rootBundle.load('assets/fonts/$file-Italic.ttf')))
          .load();
    }
  });

  Future<(AppState, Watch)> boot(WidgetTester tester, {Size size = const Size(390, 844), Map<String, Object> kept = const {}, double text = 1}) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 72, bottom: 36);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = await tester.runAsync(() => makeApp(kept: kept)) as AppState, w = makeWatch(app);
    await tester.runAsync(() => Earth.load(app, width: 2048));
    await tester.pumpWidget(ChannelhopApp(app: app, watch: w, pictures: w.pictures));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (app, w);
  }

  Future<void> shot(WidgetTester tester, String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  Future<void> rest(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester, Watch w) async {
    w.stop();
    await tester.pumpWidget(const SizedBox());
    w.dispose();
    await tester.pump(const Duration(seconds: 12));
  }

  testWidgets('home', (tester) async {
    final (app, w) = await boot(tester);
    await shot(tester, '1-home');
    final page = find.byType(Scrollable).first;
    for (final (i, n) in const ['2-home', '3-home', '4-home'].indexed) {
      await tester.drag(page, Offset(0, i == 0 ? -640 : -700));
      await rest(tester);
      await shot(tester, n);
    }
    expect(app.playing, greaterThan(400));
    await close(tester, w);
  });

  testWidgets('live, mini player and lost', (tester) async {
    final (app, w) = await boot(tester);
    final row = app.starters.where((c) => !c.feeds.any((f) => f.tube)).toList();
    app.line('start', app.starters);
    w.play(row[0]);
    app.go(const Spot('live'));
    await rest(tester);
    await shot(tester, '5-live');
    await tester.pump(const Duration(seconds: 4));
    app.go(const Spot('browse'));
    await rest(tester);
    await shot(tester, '6-browse-mini');
    app.go(const Spot('live'));
    w
      ..phase = Phase.lost
      ..message = 'This station isn’t answering right now. Hopping to the next one.'
      ..link = 'https://www.example.org/live';
    app.setShelf('home');
    await rest(tester);
    await shot(tester, '7-lost');
    final tube = app.fromCountry('IN').firstWhere((c) => c.feeds.any((f) => f.tube));
    w.play(tube);
    w.tubeOn();
    await rest(tester);
    await shot(tester, '8-youtube');
    app.go(const Spot('browse'));
    await rest(tester);
    await shot(tester, '8-youtube-mini');
    await close(tester, w);
  });

  testWidgets('browse and sets', (tester) async {
    final (app, w) = await boot(tester);
    app.go(const Spot('browse'));
    await rest(tester);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await rest(tester);
    await shot(tester, '9-languages');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -2300));
    await rest(tester);
    await shot(tester, '10-countries');
    for (final (n, f) in const [('11-kannada', {'lang': 'kan'}), ('12-evening', {'time': 'evening'}), ('13-music', {'genre': 'Music'}), ('14-india', {'country': 'IN'})]) {
      app.go(Spot('set', f));
      await rest(tester);
      await shot(tester, n);
    }
    app.back();
    expect(app.page.filters, {'genre': 'Music'});
    await close(tester, w);
  });

  testWidgets('guide, a show, show search, topics, multi-view and kids mode', (tester) async {
    final (app, w) = await boot(tester);
    // Two days of made-up shows for 16 Indian channels, from midnight UTC today
    final now = DateTime.now().toUtc(), day0 = DateTime.utc(now.year, now.month, now.day), m0 = day0.millisecondsSinceEpoch ~/ 60000;
    final days = [for (var d = 0; d < 3; d++) day0.add(Duration(days: d)).toIso8601String().substring(0, 10)];
    final chans = app.fromCountry('IN').take(16).toList();
    const names = ['Morning Headlines', 'Prime Time', 'Cricket Tonight', 'Kitchen Stories', 'The Big Debate', 'Film: Monsoon', 'Music Hour', 'Weather'];
    final files = <String, Object>{
      'index.json': {'at': m0, 'days': days, 'cover': {'IN': [16, 685]}, 'more': 8},
    };
    for (final (d, name) in days.indexed) {
      files['$name/IN.json'] = {
        'ch': {
          for (final (k, c) in chans.indexed)
            c.id: [
              for (var t = d * 1440 - (k * 7) % 45; t < (d + 1) * 1440; t += 45 + (k * 13) % 50) [m0 + t, 45 + (k * 13) % 50, names[(t ~/ 45 + k) % names.length], if (k.isEven) 'S1 E${t ~/ 90 % 12 + 1}'],
            ],
        },
      };
    }
    Future<Got> get(Uri u, {int max = 0, bool cut = false, Duration limit = Duration.zero}) async {
      final body = files[u.path.split('/guide/').last];
      if (body == null) throw Refused(404);
      return Got(u, Uint8List.fromList(utf8.encode(jsonEncode(body))));
    }

    app.listings = Listings(Directory.systemTemp, get: get, keep: false);
    app.go(const Spot('tv'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot(tester, '17-guide');
    await tester.tap(find.text('Cricket Tonight').hitTestable().first);
    await rest(tester);
    await shot(tester, '18-show');
    await tester.tapAt(const Offset(195, 60));
    await rest(tester);
    await tester.enterText(find.byType(TextField), 'kitchen');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot(tester, '19-find-show');
    await tester.enterText(find.byType(TextField), '');
    await rest(tester);
    for (final c in app.all.where(app.alive).take(10)) {
      if (c.topics.isEmpty) c.topics.addAll(['Food', 'Travel']);
    }
    app.go(const Spot('browse'));
    await rest(tester);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -560));
    await rest(tester);
    await shot(tester, '20-topics');
    app.go(const Spot('set', {'topic': 'Food'}));
    await rest(tester);
    await shot(tester, '21-food');
    app.multi = [for (final c in chans.where((c) => c.feeds.any((f) => !f.tube)).take(3)) c.id];
    app.go(const Spot('multi'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot(tester, '22-multi');
    app.startKids('1234');
    app.go(const Spot('home'));
    await rest(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -640));
    await rest(tester);
    await shot(tester, '23-kids-home');
    app.go(const Spot('mine'));
    await rest(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -1700));
    await rest(tester);
    await shot(tester, '24-kids-mode');
    await close(tester, w);
  });

  testWidgets('my dial', (tester) async {
    final (app, w) = await boot(tester);
    app.fillDial();
    app.go(const Spot('mine'));
    await rest(tester);
    await shot(tester, '15-dial');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -1100));
    await rest(tester);
    await shot(tester, '16-settings');
    await close(tester, w);
  });

  testWidgets('only show, recents and pulling down', (tester) async {
    final (app, w) = await boot(tester, kept: {'onlyLangs': ['tam', 'kan']});
    for (final c in app.all.where(app.alive).take(4)) {
      app.watched(c);
    }
    app.go(const Spot('mine'));
    await rest(tester);
    await tester.scrollUntilVisible(find.text('Only show'), 300, scrollable: find.byType(Scrollable).first);
    await rest(tester);
    await shot(tester, '17-only-show');
    await tester.tap(find.text('Languages'));
    await rest(tester);
    await shot(tester, '18-pick-languages');
    await tester.tap(find.text('Show 2 only'));
    await rest(tester);
    app.go(const Spot('home'));
    await rest(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -380));
    await rest(tester);
    await shot(tester, '19-home-narrowed');
    await close(tester, w);
  });

  testWidgets('on a TV', (tester) async {
    tester.view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 2
      ..padding = FakeViewPadding.zero;
    addTearDown(tester.view.reset);
    final app = await tester.runAsync(() => makeApp()) as AppState, w = makeWatch(app);
    app.tv = true;
    await tester.runAsync(() => Earth.load(app, width: 2048));
    await tester.pumpWidget(ChannelhopApp(app: app, watch: w, pictures: w.pictures));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot(tester, 'tv-1-home');
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await rest(tester);
    }
    await shot(tester, 'tv-2-home-focus');
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await rest(tester);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await rest(tester);
    await shot(tester, 'tv-2b-home-rail');
    // The centre button opens what is ringed, and back returns
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await rest(tester);
    expect(app.page.view, isNot('home'));
    await tester.binding.handlePopRoute();
    await rest(tester);
    expect(app.page.view, 'home');
    final row = app.starters.where((c) => !c.feeds.any((f) => f.tube)).toList();
    app.line('start', app.starters);
    w.play(row[0]);
    app.go(const Spot('live'));
    await rest(tester);
    await shot(tester, 'tv-3-live');
    final first = w.cur;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await rest(tester);
    expect(w.cur, isNot(first), reason: 'down changes channel');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await rest(tester);
    await shot(tester, 'tv-4-live-select');
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await rest(tester);
    }
    await shot(tester, 'tv-4b-live-panel-focus');
    // Back closes the page and leaves the picture
    await tester.binding.handlePopRoute();
    await rest(tester);
    await shot(tester, 'tv-4c-back-to-picture');
    await tester.binding.handlePopRoute();
    await rest(tester);
    expect(app.page.view, 'home');
    app.go(const Spot('browse'));
    await rest(tester);
    await shot(tester, 'tv-5-browse');
    app.go(const Spot('mine'));
    await rest(tester);
    await shot(tester, 'tv-6-mine');
    await close(tester, w);
  });

  testWidgets('pull to refresh', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844) * 2
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 72, bottom: 36);
    addTearDown(tester.view.reset);
    final app = await tester.runAsync(() => makeApp()) as AppState, w = makeWatch(app);
    var pulled = 0;
    await tester.pumpWidget(ChannelhopApp(app: app, watch: w, pictures: w.pictures, refresh: () async {
      pulled++;
      return 'New channel list, tested 27 Dec: 5,312 channels play here, 40 more than before.';
    }));
    app.go(const Spot('browse'));
    await rest(tester);
    await tester.fling(find.byType(Scrollable).at(1), const Offset(0, 400), 1200);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(pulled, 1);
    await shot(tester, '20-pulled');
    await close(tester, w);
  });

  testWidgets('small phone with large text, and a phone on its side', (tester) async {
    final (app, w) = await boot(tester, size: const Size(360, 640), text: 1.6);
    await shot(tester, '17-small');
    w.play(app.starters.firstWhere((c) => !c.feeds.any((f) => f.tube)));
    app.go(const Spot('live'));
    await rest(tester);
    await shot(tester, '18-small-live');
    tester.view.physicalSize = const Size(844, 390) * 2;
    await rest(tester);
    await shot(tester, '19-side');
    expect(Hue.ground.a, 1);
    await close(tester, w);
  });

  testWidgets('shows', (tester) async {
    final (app, w) = await boot(tester);
    app.setSeries(Series.parse(asset('series.json')));
    app.setSeries(Series.parse(asset('shorts.json'), films: true), films: true);
    await tester.tap(find.text('Shows').last);
    await rest(tester);
    await shot(tester, '20-shows');
    await tester.tap(find.text('Tamil'));
    await rest(tester);
    await tester.tap(find.text('Short films'));
    await rest(tester);
    await shot(tester, '21-shorts');
    await tester.tap(find.text('All'));
    await rest(tester);
    await tester.tap(find.text('Web series'));
    await rest(tester);
    await tester.tap(find.byType(SeriesCard).first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Episodes'), findsOneWidget);
    await shot(tester, '22-series');
    await close(tester, w);
  });
}
