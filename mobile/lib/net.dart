import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const siteBase = 'https://m4roon3d.github.io/channelhop/';

class Refused implements Exception {
  Refused(this.status);
  final int status;
}

/// The first part of a file, and the address it really came from.
class Got {
  Got(this.url, this.bytes);
  final Uri url;
  final Uint8List bytes;
  String get text => utf8.decode(bytes, allowMalformed: true);
}

typedef Fetch = Future<Got> Function(Uri url, {int max, bool cut});

final _client = HttpClient()
  ..connectionTimeout = const Duration(seconds: 7)
  ..maxConnectionsPerHost = 6
  ..userAgent = 'channelhop (Android)';

/// Reads up to [max] bytes. With [cut], stops there quietly; without it, a longer file is an error.
Future<Got> fetch(Uri url, {int max = 600000, bool cut = false, Duration limit = const Duration(milliseconds: 7500)}) async {
  HttpClientRequest? q;
  Future<Got> go() async {
    q = await _client.getUrl(url);
    final r = await q!.close();
    var at = url;
    for (final hop in r.redirects) {
      at = at.resolveUri(hop.location);
    }
    if (r.statusCode != 200 && r.statusCode != 206) {
      unawaited(r.drain<void>().catchError((_) {}));
      throw Refused(r.statusCode);
    }
    final out = BytesBuilder(copy: false);
    await for (final part in r) {
      out.add(part);
      if (out.length >= max) {
        if (!cut) throw const FormatException('Too long');
        break;
      }
    }
    return Got(at, out.takeBytes());
  }

  return go().timeout(
    limit,
    onTimeout: () {
      q?.abort();
      throw TimeoutException(null);
    },
  );
}

/// One entry of a master playlist.
class Rung {
  Rung(this.bandwidth, this.url, this.codecs);
  final int bandwidth;
  final Uri url;
  final String codecs;
}

/// A playlist, read just far enough to find its smallest picture and its newest piece.
class Playlist {
  Playlist(this.rungs, this.pieces, this.map, this.locked, [this.sounds = const []]);

  factory Playlist.parse(String text, Uri base) {
    if (!text.substring(0, text.length.clamp(0, 3000)).contains('#EXTM3U')) throw const FormatException('Not a playlist');
    final l = [for (final x in text.split(RegExp(r'\r?\n'))) if (x.trim().isNotEmpty) x.trim()];
    final rungs = <Rung>[], pieces = <Uri>[], sounds = <Uri>[];
    Uri? map;
    var locked = false;
    for (var i = 0; i < l.length; i++) {
      final a = l[i];
      if (a.startsWith('#EXT-X-STREAM-INF')) {
        if (i + 1 < l.length && !l[i + 1].startsWith('#')) {
          rungs.add(
            Rung(
              int.tryParse(RegExp(r'[:,]BANDWIDTH=(\d+)').firstMatch(a)?[1] ?? '') ?? 0,
              base.resolve(l[i + 1]),
              RegExp('CODECS="([^"]+)"').firstMatch(a)?[1] ?? '',
            ),
          );
          i++;
        }
      } else if (a.startsWith('#EXT-X-MEDIA') && a.contains('TYPE=AUDIO')) {
        final u = RegExp('URI="([^"]+)"').firstMatch(a)?[1];
        if (u != null) sounds.add(base.resolve(u));
      } else if (a.startsWith('#EXT-X-MAP')) {
        final u = RegExp('URI="([^"]+)"').firstMatch(a)?[1];
        if (u != null) map = base.resolve(u);
      } else if (a.startsWith('#EXT-X-KEY') && !a.contains('METHOD=NONE')) {
        locked = true;
      } else if (!a.startsWith('#')) {
        pieces.add(base.resolve(a));
      }
    }
    rungs.sort((a, b) => a.bandwidth.compareTo(b.bandwidth));
    return Playlist(rungs, pieces, map, locked, sounds);
  }

  final List<Rung> rungs;
  final List<Uri> pieces;
  final Uri? map;
  final bool locked;

  /// Sound-only renditions the stream offers alongside its pictures.
  final List<Uri> sounds;

  /// The smallest thing to play for sound alone: a sound-only version, or the smallest picture.
  Uri? get earOnly {
    final ear = [for (final r in rungs) if (r.codecs.isNotEmpty && !RegExp('avc|hvc|hev|vp0|vp9|av01|dvh').hasMatch(r.codecs)) r];
    return ear.firstOrNull?.url ?? sounds.firstOrNull ?? rungs.firstOrNull?.url;
  }

  /// The smallest version that has a picture in it.
  Rung? get smallest {
    final seen = [for (final r in rungs) if (r.codecs.isEmpty || RegExp('avc|hvc|hev|vp|av01|dvh').hasMatch(r.codecs)) r];
    return seen.isEmpty ? rungs.firstOrNull : seen.first;
  }

  /// Follows a stream from its address to a list of pieces.
  static Future<Playlist> open(String url, Fetch get) async {
    final a = await get(Uri.parse(url));
    final top = Playlist.parse(a.text, a.url), r = top.smallest;
    if (r == null) return top;
    final b = await get(r.url);
    return Playlist.parse(b.text, b.url);
  }
}
