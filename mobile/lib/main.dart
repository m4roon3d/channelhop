import 'dart:async';
import 'dart:convert';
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
import 'net.dart';
import 'pictures.dart';
import 'state.dart';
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
  final (prefs, files, cache, world, bundled) = await (
    SharedPreferences.getInstance(),
    getApplicationSupportDirectory(),
    getTemporaryDirectory(),
    rootBundle.loadString('assets/world.json').then(World.parse),
    rootBundle.loadString('assets/channels.json'),
  ).wait;
  final saved = File('${files.path}/channels.json');
  final app = AppState(prefs, world, await _list(saved, bundled));

  final device = Device(), link = await device.start();
  final (zone, country) = await device.place();
  app.setHome(zone, country);
  final pictures = Pictures(Directory('${cache.path}/pictures'), device)..on = app.pictures;
  app.addListener(() => pictures.on = app.pictures);
  await pictures.open();
  final watch = Watch(app, device, pictures);
  void open(String id) {
    final c = app.by(id);
    if (c == null) return;
    app.line('start', [c, ...app.starters.where((x) => x != c)]);
    watch.play(c);
    app.go(const Spot('live'));
  }

  device.onLink = open;
  unawaited(Earth.load(app));
  runApp(ChannelhopApp(app: app, watch: watch, pictures: pictures, zone: zone));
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
  unawaited(_refresh(app, saved, watch));
  unawaited(_listings(app, File('${files.path}/guide.json')));
}

/// What's on now and next. Fetched at most every three hours; the copy here is used meanwhile.
Future<void> _listings(AppState app, File saved) async {
  try {
    if (saved.existsSync()) app.setGuide(Guide.parse(await saved.readAsString()));
  } catch (_) {}
  try {
    if (saved.existsSync() && DateTime.now().difference(saved.lastModifiedSync()).inHours < 3) return;
    final text = (await fetch(Uri.parse('${siteBase}guide.json'), max: 12000000, limit: const Duration(seconds: 40))).text;
    app.setGuide(Guide.parse(text));
    await saved.writeAsString(text);
  } catch (e) {
    debugPrint('No new listings: $e');
  }
}

/// The newest list this phone has, or the one it was installed with.
Future<Catalogue> _list(File saved, String bundled) async {
  final built = Catalogue.parse(bundled);
  try {
    if (saved.existsSync()) {
      final c = Catalogue.parse(await saved.readAsString());
      if (c.checked.compareTo(built.checked) >= 0) return c;
    }
  } catch (_) {}
  return built;
}

/// Fetches the newest tested list whenever the site has a different one, and uses it once nothing is playing.
/// Only the first few hundred bytes are read to tell.
Future<void> _refresh(AppState app, File saved, Watch watch) async {
  try {
    if (saved.existsSync()) {
      final here = await saved.openRead(0, 600).transform(const Utf8Decoder(allowMalformed: true)).join();
      final there = (await fetch(Uri.parse('${siteBase}channels.json'), max: 600, cut: true, limit: const Duration(seconds: 10))).text;
      final a = listStamp(here), b = listStamp(there);
      if (a != null && a == b) return;
    }
    final text = (await fetch(Uri.parse('${siteBase}channels.json'), max: 3000000, limit: const Duration(seconds: 30))).text;
    final c = Catalogue.parse(text);
    await saved.writeAsString(text);
    if (watch.cur == null) app.adopt(c);
  } catch (e) {
    debugPrint('Kept the list already here: $e');
  }
}
