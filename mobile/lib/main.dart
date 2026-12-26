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
import 'pictures.dart';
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
  final (prefs, files, cache, world, bundled) = await (
    SharedPreferences.getInstance(),
    getApplicationSupportDirectory(),
    getTemporaryDirectory(),
    rootBundle.loadString('assets/world.json').then(World.parse),
    rootBundle.loadString('assets/channels.json'),
  ).wait;
  final saved = File('${files.path}/channels.json');
  final app = AppState(prefs, world, await Updater.kept(saved, bundled));

  final device = Device(), link = await device.start();
  final (zone, country) = await device.place();
  app.setHome(zone, country);
  app.tv = await device.isTv();
  final pictures = Pictures(Directory('${cache.path}/pictures'), device)..on = app.pictures;
  app.addListener(() => pictures.on = app.pictures);
  await pictures.open();
  final watch = Watch(app, device, pictures);
  final updater = Updater(app, watch, saved, File('${files.path}/guide.json'));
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
}
