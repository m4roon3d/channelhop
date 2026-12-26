import 'dart:io';

import 'package:channelhop/data.dart';
import 'package:channelhop/device.dart';
import 'package:channelhop/pictures.dart';
import 'package:channelhop/state.dart';
import 'package:channelhop/tv.dart';
import 'package:channelhop/watch.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as zones;
import 'package:video_player/video_player.dart';

/// A video that opens, or doesn't, on demand.
class FakeVideo extends VideoPlayerController {
  FakeVideo(this.works) : super.networkUrl(Uri.parse('https://example.com/x.m3u8'));
  final bool works;
  bool closed = false;

  @override
  Future<void> initialize() async {
    if (!works) throw PlatformException(code: 'VideoError');
    value = const VideoPlayerValue(duration: Duration.zero, isInitialized: true, size: Size(1280, 720));
  }

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true, position: const Duration(seconds: 1));
  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);
  @override
  Future<void> setVolume(double volume) async => value = value.copyWith(volume: volume);
  @override
  // ignore: must_call_super
  Future<void> dispose() async {
    closed = true;
  }
}

String asset(String name) => File('assets/$name').readAsStringSync();

Future<AppState> makeApp({Map<String, Object> kept = const {}, String home = 'IN', DateTime? at, Catalogue? list}) async {
  zones.initializeTimeZones();
  SharedPreferences.setMockInitialValues(kept);
  final app = AppState(await SharedPreferences.getInstance(), World.parse(asset('world.json')), list ?? Catalogue.parse(asset('channels.json')), clock: () => at ?? DateTime.utc(2026, 12, 25, 12, 50));
  app.setHome('Asia/Kolkata', home);
  return app;
}

Watch makeWatch(AppState app, {bool Function(Feed f)? works, List<String>? opened, Future<TvLink> Function(Tv)? connect}) {
  final device = Device();
  return Watch(
    app,
    device,
    Pictures(Directory.systemTemp.createTempSync('pics'), device)..on = false,
    open: (f) {
      opened?.add(f.url);
      return FakeVideo(works?.call(f) ?? true);
    },
    connect: connect ?? (t) => throw const SocketException('No TV'),
    fmp4: (_) async => false,
  );
}
