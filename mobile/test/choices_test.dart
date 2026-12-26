import 'dart:convert';
import 'dart:io';

import 'package:channelhop/data.dart';
import 'package:channelhop/net.dart';
import 'package:channelhop/state.dart';
import 'package:channelhop/update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

Future<AppState> makeTimedApp(DateTime Function() clock) async {
  final base = await makeApp();
  SharedPreferences.setMockInitialValues({});
  return AppState(await SharedPreferences.getInstance(), base.world, base.cat, clock: clock)..setHome('Asia/Kolkata', 'IN');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('picking languages and countries narrows every list, but keeps presets', () async {
    final app = await makeApp();
    final before = app.all.where(app.alive).length;
    final outside = app.all.firstWhere((c) => app.alive(c) && !c.langs.contains('tam') && !c.own);
    app.toggleSaved(outside);
    app.setOnly(langs: {'tam'});
    expect(app.narrowed, isTrue);
    final shown = app.all.where(app.alive).toList();
    expect(shown.length, lessThan(before));
    expect(shown.where((c) => c != outside).every((c) => c.langs.contains('tam')), isTrue);
    expect(app.alive(outside), isTrue, reason: 'presets always show');
    expect(app.find('news').every((c) => c.langs.contains('tam') || c == outside), isTrue);
    expect(app.count((c) => c.langs)['tam'], shown.where((c) => c.langs.contains('tam')).length);
    expect(app.count((c) => c.langs)['fra'] ?? 0, shown.where((c) => c.langs.contains('fra')).length);
    // The picker still counts every language that plays here
    expect(app.playable((c) => c.langs).length, greaterThan(20));

    app.setOnly(lands: {'IN'});
    expect(app.all.where(app.alive).every((c) => c == outside || (c.country == 'IN' && c.langs.contains('tam'))), isTrue);

    // Kept for next time
    final again = await makeApp(kept: {'onlyLangs': ['tam'], 'onlyLands': ['IN']});
    expect(again.onlyLangs, {'tam'});
    expect(again.onlyLands, {'IN'});

    app.setOnly(langs: {}, lands: {});
    expect(app.narrowed, isFalse);
    expect(app.all.where(app.alive).length, before);
  });

  test('a channel that keeps failing here stays out for a week', () async {
    var t = DateTime.utc(2026, 12, 20, 20);
    final moving = await makeTimedApp(() => t);
    final c = moving.all.firstWhere(moving.alive);
    moving.missed(c);
    expect(moving.alive(c), isFalse);
    expect(moving.missing, 1);
    // Back the next day, it fails again, and again a day later
    t = t.add(const Duration(hours: 25));
    expect(moving.alive(c), isTrue);
    moving.missed(c);
    // A second failure an hour later is the same try
    t = t.add(const Duration(hours: 1));
    moving.missed(c);
    t = t.add(const Duration(hours: 25));
    expect(moving.alive(c), isTrue);
    moving.missed(c);
    t = t.add(const Duration(days: 3));
    expect(moving.alive(c), isFalse, reason: 'three separate failures: a week out');
    t = t.add(const Duration(days: 5));
    expect(moving.alive(c), isTrue);
    // Playing clears the slate
    moving.missed(c);
    moving.answered(c);
    expect(moving.alive(c), isTrue);
    moving.missed(c);
    moving.forgive();
    expect(moving.missing, 0);
  });

  test('the sleep timer says how long is left', () async {
    final app = await makeApp(), w = makeWatch(app);
    w.setSleep(70);
    expect(w.sleepLeft, '1 h 10');
    w.setSleep(24);
    expect(w.sleepLeft, '24 min');
    w.setSleep(0);
    expect(w.sleep, 0);
  });

  test('watched lately is a list to hop through', () async {
    final app = await makeApp(), a = app.all[3], b = app.all[9];
    app.watched(a);
    app.watched(b);
    expect(app.listOf('lately'), [b, a]);
    expect(app.guideLists.map((l) => l.$1), contains('lately'));
  });

  test('pulling down fetches a newer list, or says it is the newest', () async {
    final dir = Directory.systemTemp.createTempSync('lists');
    final app = await makeApp(), w = makeWatch(app), text = asset('channels.json');
    final list = File('${dir.path}/channels.json')..writeAsStringSync(text);
    var site = text;
    Future<Got> get(Uri u, {int max = 0, bool cut = false, Duration limit = Duration.zero}) async {
      if (u.path.endsWith('guide.json')) return Got(u, utf8.encode('{"at":29971440,"ch":{}}'));
      final b = utf8.encode(site);
      return Got(u, cut && b.length > max ? b.sublist(0, max) : b);
    }

    final up = Updater(app, w, list, File('${dir.path}/guide.json'), get: get);
    expect(await up.pull(), startsWith('You have the newest channel list'));
    expect(app.guide, isNotNull);

    // The site has a list tested later
    final head = listStamp(text)!;
    site = text.replaceFirst(head, '"2099-01-01T00:00Z"');
    final said = await up.pull();
    expect(said, startsWith('New channel list, tested 1 Jan'));
    expect(app.cat.checked, '2099-01-01T00:00Z');
    expect(list.readAsStringSync(), site);

    // While something plays, it waits until it stops
    site = text.replaceFirst(head, '"2099-02-01T00:00Z"');
    w.play(app.all.firstWhere(app.alive));
    expect(await up.pull(), contains('when you stop watching'));
    expect(app.cat.checked, '2099-01-01T00:00Z');
    w.stop();
    expect(app.cat.checked, '2099-02-01T00:00Z');

    // No connection
    Future<Got> down(Uri u, {int max = 0, bool cut = false, Duration limit = Duration.zero}) => throw const SocketException('down');
    expect(await Updater(app, w, list, File('${dir.path}/g2.json'), get: down).pull(), startsWith('Couldn’t reach'));
  });

  test('a saved list newer than the one in the app is used', () async {
    final dir = Directory.systemTemp.createTempSync('kept'), text = asset('channels.json');
    final head = listStamp(text)!;
    final f = File('${dir.path}/c.json')..writeAsStringSync(text.replaceFirst(head, '"2099-01-01T00:00Z"'));
    expect((await Updater.kept(f, text)).checked, '2099-01-01T00:00Z');
    expect((await Updater.kept(File('${dir.path}/none.json'), text)).checked, Catalogue.parse(text).checked);
  });
}
