import 'dart:math' as math;

import 'data.dart';
import 'net.dart';

/// Asks every station for its picture from this phone, the way a new TV tunes itself.
class Scan {
  Scan({this.get = fetch, this.workers = 20});
  final Fetch get;
  final int workers;
  bool stopped = false;
  void stop() => stopped = true;

  /// True when the stream opens here. Streams the nightly test already followed to
  /// the video only need their playlists checked.
  Future<bool> plays(Feed f) async {
    if (RegExp(r'\.(mpd|mp4|webm)(\?|$)').hasMatch(f.url)) return (await get(Uri.parse(f.url), max: 2000, cut: true)).bytes.isNotEmpty;
    final p = await Playlist.open(f.url, get);
    if (p.pieces.isEmpty) return false;
    if (f.mark == 1 || f.mark == 2) return true;
    return (await get(p.pieces.last, max: 1500, cut: true)).bytes.isNotEmpty;
  }

  /// Channel id to the feed that answered, and the channels where none did. Null when stopped.
  Future<ScanResult?> run(List<Channel> channels, void Function(int done, int all, Channel? hit, int found) step) async {
    final todo = [
      for (final c in channels)
        if (!c.own)
          (c, [for (final f in c.feeds) if (!f.tube && f.mark != 4) f]..sort((a, b) => _rank(a) - _rank(b))),
    ].where((x) => x.$2.isNotEmpty).toList()
      // Mix strong and weak candidates so progress feels even
      ..shuffle(math.Random(7));
    final ok = <String, String>{}, no = <String>[];
    var i = 0, n = 0;
    Future<void> work() async {
      while (i < todo.length && !stopped) {
        final (c, feeds) = todo[i++];
        String? hit;
        for (final f in feeds) {
          if (stopped) return;
          try {
            if (await plays(f)) {
              hit = f.url;
              break;
            }
          } catch (_) {}
        }
        if (stopped) return;
        hit == null ? no.add(c.id) : ok[c.id] = hit;
        step(++n, todo.length, hit == null ? null : c, ok.length);
      }
    }

    await Future.wait([for (var k = 0; k < workers; k++) work()]);
    return stopped ? null : ScanResult(DateTime.now(), ok, no.toSet());
  }

  static int _rank(Feed f) => f.mark == 1 ? 0 : f.mark == 2 ? 1 : 2;
}

class ScanResult {
  ScanResult(this.at, this.ok, this.no);
  factory ScanResult.fromJson(Map<String, dynamic> j) =>
      ScanResult(DateTime.fromMillisecondsSinceEpoch(j['at'] as int), (j['ok'] as Map<String, dynamic>).cast(), (j['no'] as List).cast<String>().toSet());

  final DateTime at;
  final Map<String, String> ok;
  final Set<String> no;
  bool get fresh => DateTime.now().difference(at).inDays < 14;
  Map<String, Object> toJson() => {'at': at.millisecondsSinceEpoch, 'ok': ok, 'no': no.toList()};
}
