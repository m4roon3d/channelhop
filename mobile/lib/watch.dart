import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'data.dart';
import 'device.dart';
import 'idents.dart';
import 'net.dart';
import 'pictures.dart';
import 'state.dart';
import 'tv.dart';

enum Phase { idle, tuning, on, lost }

/// Opens video. The real one is the phone's own player; tests use a stand-in.
typedef Opener = VideoPlayerController Function(Feed f);

VideoPlayerController openVideo(Feed f) => VideoPlayerController.networkUrl(
  Uri.parse(f.url),
  formatHint: RegExp(r'\.mpd(\?|$)').hasMatch(f.url)
      ? VideoFormat.dash
      : RegExp(r'\.(mp4|webm)(\?|$)').hasMatch(f.url)
      ? VideoFormat.other
      : VideoFormat.hls,
  videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
);

/// Whether a stream's pieces are fragmented MP4 rather than MPEG-TS. Google's player on the TV needs telling.
Future<bool> isFmp4(String url) async {
  try {
    final p = await Playlist.open(url, (u, {max = 600000, cut = false}) => fetch(u, max: max, cut: cut));
    return p.map != null || p.pieces.any((x) => RegExp(r'\.(m4s|mp4|cmf[va])$').hasMatch(x.path));
  } catch (_) {
    return false;
  }
}

/// What is on, and everything the remote control does to it.
class Watch extends ChangeNotifier with WidgetsBindingObserver {
  Watch(
    this.app,
    this.device,
    this.pictures, {
    this.open = openVideo,
    this.patience = const Duration(seconds: 15),
    this.connect = TvLink.open,
    this.fmp4 = isFmp4,
  }) {
    device.onWindow = _window;
    WidgetsBinding.instance.addObserver(this);
  }

  final AppState app;
  final Device device;
  final Pictures pictures;
  final Opener open;
  final Duration patience;
  final Future<TvLink> Function(Tv) connect;
  final Future<bool> Function(String url) fmp4;
  Remote? remote;

  /// The TV the channel has been sent to, if it has.
  TvLink? tv;
  StreamSubscription<TvState>? _tvHeard;
  bool get casting => tv != null;

  Channel? cur;
  Phase phase = Phase.idle;
  VideoPlayerController? video;

  /// The feed being tried, its place in the list, and the whole list, best first.
  List<Feed> feeds = [];
  int at = 0;
  Feed? get feed => at < feeds.length ? feeds[at] : null;
  bool get tube => phase != Phase.lost && (feed?.tube ?? false);

  /// Why nothing is showing, and where else to watch it.
  String message = '';
  String link = '';

  bool muted = false, paused = false, small = false, full = false;
  int sleep = 0;
  DateTime? _sleepAt;

  /// Time left on the sleep timer, like "24 min" or "1 h 10".
  String get sleepLeft {
    final at = _sleepAt;
    if (at == null) return '';
    final m = (at.difference(DateTime.now()).inSeconds / 60).ceil().clamp(1, 999);
    return m < 60 ? '$m min' : '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${m % 60}'}';
  }
  int _turn = 0, _hop = 0, _hops = 0;
  bool _refused = false;
  Timer? _wait, _sleep, _next;

  bool get playing => phase == Phase.on && !paused;

  // ---- the TV across the room ----

  /// Sends what's on, and every channel after it, to [t]. False if the TV can't be reached.
  Future<bool> castTo(Tv t) async {
    final TvLink link;
    try {
      link = await connect(t);
    } catch (_) {
      return false;
    }
    await _hangUp();
    tv = link;
    _tvHeard = link.states.listen(_tvSays);
    if (full) setFull(false);
    if (cur != null) {
      _hops = 0;
      unawaited(_tune(0));
    } else {
      _tell();
    }
    return true;
  }

  /// Takes the picture back from the TV and plays it here again.
  Future<void> endCast() async {
    await _hangUp();
    final c = cur;
    if (c != null) {
      play(c);
    } else {
      _tell();
    }
  }

  Future<void> _hangUp() async {
    final link = tv;
    tv = null;
    final heard = _tvHeard;
    _tvHeard = null;
    await heard?.cancel();
    if (link != null) unawaited(link.stop().catchError((_) {}));
  }

  void _tvSays(TvState s) {
    if (!casting) return;
    switch (s) {
      case TvState.playing:
        if (phase == Phase.tuning) _on();
      case TvState.failed:
        if (phase == Phase.tuning || phase == Phase.on) unawaited(_failed(at));
      case TvState.gone:
        // Switched off, or taken over from the TV's own remote
        final name = tv?.tv.name ?? 'The TV';
        unawaited(_hangUp());
        _turn++;
        _wait?.cancel();
        phase = Phase.lost;
        message = '$name stopped playing. Press play to watch here.';
        link = '';
        _tell();
      case TvState.starting:
        break;
    }
  }

  // ---- tuning ----

  void play(Channel c, {int hop = 0}) {
    // Kids mode plays only kids' channels, however a channel is asked for
    if (app.kids && !c.genres.contains('Kids')) return;
    _hop = hop;
    _next?.cancel();
    cur = c;
    feeds = app.ranked(c);
    app.watched(c);
    pictures.paused = true;
    paused = false;
    _refused = false;
    device.allowNotifications();
    unawaited(_tune(0));
  }

  void pick(int i) => unawaited(_tune(i));

  /// Sound only, from the smallest stream there is, and it keeps playing when the app is left.
  /// YouTube's player always shows its picture.
  bool get earOnly => app.audioOnly && !tube && !casting;
  void setAudioOnly(bool on) {
    app.setAudioOnly(on);
    if (cur != null && !casting && !(feed?.tube ?? true) && phase != Phase.lost) unawaited(_tune(at));
    _tell();
  }

  /// The address to play for sound alone, found in the stream's own list of versions.
  Future<Feed> _ear(Feed f) async {
    if (!RegExp(r'\.m3u8?(\?|$)').hasMatch(f.url)) return f;
    try {
      final a = await fetch(Uri.parse(f.url), max: 400000);
      final u = Playlist.parse(a.text, a.url).earOnly;
      return u == null ? f : Feed([u.toString(), 0, f.inCountry ? 1 : 0]);
    } catch (_) {
      return f;
    }
  }

  Future<void> _drop() async {
    _wait?.cancel();
    final v = video;
    video = null;
    v?.removeListener(_look);
    await v?.dispose();
  }

  Future<void> _tune(int i) async {
    final me = ++_turn, c = cur!;
    unawaited(_drop());
    at = i;
    message = link = '';
    _seen = Duration.zero;
    if (i >= feeds.length) return _lost(c, me);
    phase = Phase.tuning;
    _tell();
    void fail() {
      if (me == _turn) unawaited(_failed(i));
    }

    if (casting) {
      // YouTube's player can't be sent to the TV from here, so its feeds are passed over
      if (feeds[i].tube) return _tune(i + 1);
      final f = feeds[i], link = tv!;
      _wait = Timer(patience * 2, fail);
      final fm = await fmp4(f.url);
      if (me != _turn) return;
      try {
        await link.play(f.url, title: c.name, sub: app.sub(c), fmp4: fm);
      } catch (_) {
        fail();
      }
      return;
    }
    if (feeds[i].tube) {
      // The page in the player reports back through tubeOn and tubeLost, unless it never loads
      _wait = Timer(const Duration(seconds: 40), fail);
      return;
    }
    final use = app.audioOnly ? await _ear(feeds[i]) : feeds[i];
    if (me != _turn) return;
    final v = open(use);

    _wait = Timer(patience, fail);
    try {
      await v.initialize();
      if (me != _turn) return unawaited(v.dispose());
      video = v..addListener(_look);
      await v.setVolume(muted ? 0 : 1);
      await v.play();
      _tell();
    } catch (_) {
      unawaited(v.dispose());
      fail();
    }
  }

  Duration _seen = Duration.zero;
  DateTime _again = DateTime(2000);
  void _look() {
    final v = video;
    if (v == null) return;
    final s = v.value;
    if (s.hasError) {
      // A picture that was fine gets one fresh start before the next feed is tried
      final now = DateTime.now();
      if (phase == Phase.on && now.difference(_again).inSeconds > 60) {
        _again = now;
        return unawaited(_tune(at));
      }
      return unawaited(_failed(at));
    }
    if (phase == Phase.tuning && s.isPlaying && s.position > Duration.zero && !s.isBuffering && s.position != _seen) _on();
    _seen = s.position;
    final stopped = phase == Phase.on && !s.isPlaying && !s.isBuffering;
    if (stopped != paused && phase == Phase.on) {
      paused = stopped;
      _tell();
    }
  }

  void _on() {
    _wait?.cancel();
    phase = Phase.on;
    _hops = 0;
    app.answered(cur!);
    _tell();
  }

  void tubeOn() {
    if (tube && phase == Phase.tuning) _on();
  }

  void tubeLost() {
    if (tube) unawaited(_failed(at));
  }

  Future<void> _failed(int i) async {
    if (i >= feeds.length) return;
    final me = _turn, f = feeds[i];
    // Ask the station itself whether the door is shut, or nobody is home
    if (!f.tube && !casting) {
      try {
        await fetch(Uri.parse(f.url), max: 200, cut: true, limit: const Duration(seconds: 3));
      } on Refused catch (e) {
        if (const [401, 403, 451].contains(e.status)) _refused = true;
      } catch (_) {}
    }
    if (me == _turn) unawaited(_tune(i + 1));
  }

  void _lost(Channel c, int me) {
    phase = Phase.lost;
    final tube = c.feeds.where((f) => f.tube).firstOrNull, here = app.home.isEmpty ? 'your country' : app.countryName(app.home);
    message = casting && tube != null && c.feeds.every((f) => f.tube)
        ? 'This channel plays only in YouTube’s own player, which can’t be sent to a TV from here. Open it in the YouTube app and cast it from there.'
        : casting
        ? '${tv!.tv.name} couldn’t play this channel.'
        : tube != null
        ? 'This broadcaster keeps its live stream on YouTube, and it isn’t playing here right now.'
        : _refused || c.local && c.country != app.home
        ? 'This station doesn’t open to viewers in $here.'
        : 'This station isn’t answering right now.';
    link = tube?.tubeLive ?? c.site;
    final again = _hop != 0 && _hops < 6;
    if (again) {
      message += ' Hopping to the next one.';
      _hops++;
      _next = Timer(const Duration(milliseconds: 1600), () {
        if (me == _turn) hop(_hop, auto: true);
      });
    }
    // Leave it out of the lists for a day, unless it's really our own connection that is down
    if (!c.own) {
      fetch(Uri.parse('${siteBase}youtube.json'), max: 50, cut: true).then((_) => app.missed(c)).ignore();
    }
    _tell();
  }

  // ---- the remote ----

  void hop(int step, {bool auto = false}) {
    final c = cur;
    if (c == null) return;
    if (!auto) _hops = 0;
    HapticFeedback.selectionClick().ignore();
    final n = app.neighbour(c, step);
    if (n != null) play(n, hop: step);
  }

  void playPause() {
    if (casting && phase != Phase.lost) return;
    final v = video;
    if (v != null) {
      v.value.isPlaying ? v.pause() : v.play();
    } else if (phase == Phase.lost && cur != null) {
      play(cur!);
    }
  }

  void pause() => video?.pause();
  void resume() {
    if (video != null) {
      video!.play();
    } else if (cur != null) {
      play(cur!);
    }
  }

  void toggleMute() {
    if (casting) return;
    muted = !muted;
    video?.setVolume(muted ? 0 : 1);
    notifyListeners();
  }

  void stop() {
    _turn++;
    _next?.cancel();
    _sleep?.cancel();
    sleep = 0;
    unawaited(_drop());
    unawaited(_hangUp());
    cur = null;
    feeds = [];
    phase = Phase.idle;
    if (full) setFull(false);
    pictures.resume();
    _tell();
  }

  void setSleep(int minutes) {
    _sleep?.cancel();
    sleep = minutes;
    _sleepAt = minutes > 0 ? DateTime.now().add(Duration(minutes: minutes)) : null;
    if (minutes > 0) _sleep = Timer(Duration(minutes: minutes), stop);
    notifyListeners();
  }

  void setFull(bool on) {
    full = on;
    if (on) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      Timer(const Duration(seconds: 2), () {
        if (!full) SystemChrome.setPreferredOrientations([]);
      });
    }
    notifyListeners();
  }

  // ---- leaving the app ----

  void _window(bool on, bool closed) {
    small = on;
    if (closed) stop();
    notifyListeners();
  }

  /// YouTube's player may not run in the background, so it is told to pause.
  void Function()? pauseTube;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused) return;
    if (tube) pauseTube?.call();
    if (app.leaving == Leaving.stop && !small && !earOnly) pause();
  }

  void arm() => device.armWindow(
    app.leaving == Leaving.window && phase == Phase.on && !paused && video != null && !earOnly,
    w: video?.value.size.width.round().clamp(1, 9999) ?? 16,
    h: video?.value.size.height.round().clamp(1, 9999) ?? 9,
  );

  void _tell() {
    device.awake(!casting && (phase == Phase.tuning || playing));
    arm();
    remote?.show(this);
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_hangUp());
    WidgetsBinding.instance.removeObserver(this);
    _wait?.cancel();
    _sleep?.cancel();
    _next?.cancel();
    super.dispose();
  }
}

/// The lock screen, the notification, headset and Bluetooth buttons.
class Remote extends BaseAudioHandler {
  Watch? _watch;
  final _art = <String, Uri>{};

  void show(Watch w) {
    _watch = w;
    final c = w.cur;
    // YouTube's own player can't be driven from here
    if (c == null || w.tube) {
      playbackState.add(PlaybackState());
      mediaItem.add(null);
      return;
    }
    if (mediaItem.value?.id != c.id) unawaited(_card(c, w.app));
    playbackState.add(
      PlaybackState(
        controls: [MediaControl.skipToPrevious, w.paused ? MediaControl.play : MediaControl.pause, MediaControl.skipToNext, MediaControl.stop],
        androidCompactActionIndices: const [0, 1, 2],
        processingState: w.phase == Phase.on ? AudioProcessingState.ready : AudioProcessingState.buffering,
        playing: w.phase != Phase.lost && !w.paused,
      ),
    );
  }

  Future<void> _card(Channel c, AppState app) async {
    MediaItem item(Uri? art) => MediaItem(id: c.id, title: c.name, artist: app.sub(c), album: 'channelhop', isLive: true, artUri: art);
    mediaItem.add(item(_art[c.id]));
    if (_art.containsKey(c.id)) return;
    try {
      final rec = ui.PictureRecorder(), canvas = Canvas(rec);
      Ident.of(c).paint(canvas, const Size(640, 360));
      final image = await rec.endRecording().toImage(640, 360), png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory(), f = File('${dir.path}/now${seed(c.id)}.png');
      await f.writeAsBytes(png!.buffer.asUint8List());
      _art[c.id] = f.uri;
      if (mediaItem.value?.id == c.id) mediaItem.add(item(f.uri));
    } catch (_) {
      // The notification does without a picture
    }
  }

  @override
  Future<void> play() async => _watch?.resume();
  @override
  Future<void> pause() async => _watch?.pause();
  @override
  Future<void> stop() async {
    _watch?.stop();
    await super.stop();
  }

  @override
  Future<void> skipToNext() async => _watch?.hop(1);
  @override
  Future<void> skipToPrevious() async => _watch?.hop(-1);
  @override
  Future<void> onTaskRemoved() async => stop();
}
