import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as zones;

import 'data.dart';
import 'device.dart';
import 'listings.dart';
import 'net.dart';
import 'pictures.dart';
import 'series.dart';
import 'state.dart';
import 'update.dart';
import 'ui/home.dart';
import 'ui/shell.dart';
import 'watch.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).ignore();
  zones.initializeTimeZones();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Archivo'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final (prefs, files, cache, world, bundled, shows, films) = await (
    SharedPreferences.getInstance(),
    getApplicationSupportDirectory(),
    getTemporaryDirectory(),
    rootBundle.loadString('assets/world.json').then(World.parse),
    rootBundle.loadString('assets/channels.json'),
    rootBundle.loadString('assets/series.json').catchError((Object _) => '[]'),
    rootBundle.loadString('assets/shorts.json').catchError((Object _) => '[]'),
  ).wait;
  final saved = File('${files.path}/channels.json');
  final app = AppState(prefs, world, await Updater.kept(saved, bundled))
    ..series = Series.parse(shows)
    ..shorts = Series.parse(films, films: true);

  final device = Device(), link = await device.start();
  final (zone, country) = await device.place();
  app.setHome(zone, country);
  app.tv = await device.isTv();
  final pictures = Pictures(Directory('${cache.path}/pictures'), device)..on = app.pictures;
  app.addListener(() => pictures.on = app.pictures);
  await pictures.open();
  final watch = Watch(app, device, pictures);
  final updater = Updater(app, watch, saved, File('${files.path}/guide.json'));
  app.listings = Listings(Directory('${cache.path}/guide'));
  updater.full = app.listings;
  // Show reminders are alarms on the phone, which tap through to the channel
  app.alarm = (r, on) => on
      ? device.remind(key: r.key, id: r.id, title: r.title, text: 'On ${r.channel} at ${_clock(r.start)}', at: r.start).ignore()
      : device.forget(r.key).ignore();
  app.rearm();
  void open(String id) {
    final c = app.by(id);
    if (c == null) return;
    app.line('start', [c, ...app.starters.where((x) => x != c)]);
    watch.play(c);
    app.go(const Spot('live'));
  }

  device.onLink = open;
  unawaited(Earth.load(app));
  runApp(ChannelhopApp(app: app, watch: watch, pictures: pictures, zone: zone, refresh: updater.pull));
  if (link.isNotEmpty) open(link);

  watch.remote = await AudioService.init(
    builder: Remote.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'io.github.m4roon3d.channelhop.playing',
      androidNotificationChannelName: 'Now playing',
      androidNotificationChannelDescription: 'Play, pause and hop channels from the lock screen',
      androidNotificationIcon: 'drawable/ic_stat_channelhop',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  if (watch.cur != null) watch.remote!.show(watch);
  unawaited(updater.channels());
  unawaited(updater.guide());
  // The site's lists of web series and short films are newer than the one the app came with
  unawaited(fetch(Uri.parse('${siteBase}series.json'), max: 200000).then((g) => app.setSeries(Series.parse(g.text))).catchError((Object _) {}));
  unawaited(fetch(Uri.parse('${siteBase}shorts.json'), max: 200000).then((g) => app.setSeries(Series.parse(g.text, films: true), films: true)).catchError((Object _) {}));
}

/// A show's start as this phone shows times, for its reminder.
String _clock(DateTime t) {
  final l = t.toLocal(), m = '${l.minute}'.padLeft(2, '0');
  if (MediaQueryData.fromView(WidgetsBinding.instance.platformDispatcher.views.first).alwaysUse24HourFormat) return '${l.hour}:$m';
  return '${l.hour % 12 == 0 ? 12 : l.hour % 12}:$m ${l.hour < 12 ? 'AM' : 'PM'}';
}
