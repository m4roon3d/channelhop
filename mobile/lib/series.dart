import 'dart:convert';

import 'data.dart';

/// A web series, a whole season in its maker's own YouTube playlist (the site's series.json),
/// or a short film, one video on its maker's own channel (shorts.json).
class Series {
  Series._(Map<String, dynamic> j, this.index)
    : id = j['id'] as String,
      name = j['n'] as String,
      by = j['by'] as String? ?? '',
      who = j['who'] as String? ?? '',
      list = j['list'] as String? ?? '',
      video = j['v'] as String? ?? '',
      langs = [...?(j['l'] as List?)?.cast<String>()],
      genre = j['g'] as String? ?? '',
      about = j['a'] as String? ?? '',
      episodes = (j['e'] as num?)?.toInt() ?? 0;

  final String id, name, by, list, video, genre, about;

  bool get film => video.isNotEmpty;

  /// Where progress and failures are kept.
  String get key => film ? 'f:$id' : id;

  /// The channel names its episodes may come from, joined by |. An episode from anyone else is skipped.
  final String who;
  final List<String> langs;

  /// How many episodes the playlist had when it was listed. The player counts them afresh.
  final int episodes;

  /// Its place in the list, which picks its card's colours.
  final int index;

  /// Drawn like a station card, in the film and series colours.
  late final Channel card = Channel({'id': film ? 'short:$id' : 'series:$id', 'n': name, 'g': const ['Film and series'], 's': const []})..tint = index;

  String get youtube => film ? 'https://www.youtube.com/watch?v=$video' : 'https://www.youtube.com/playlist?list=$list';

  /// The languages shows are listed in.
  static const languages = ['hin', 'tam', 'tel', 'mal', 'kan'];

  /// Reads series.json, or shorts.json with [films], keeping only entries with a playlist or a video, in one of [languages].
  static List<Series> parse(String text, {bool films = false}) {
    try {
      final out = <Series>[];
      for (final j in jsonDecode(text) as List) {
        if (j is! Map<String, dynamic> || j['id'] is! String || j['n'] is! String) continue;
        if (!((j['l'] as List?)?.any(languages.contains) ?? false)) continue;
        if (films ? !RegExp(r'^[\w-]{11}$').hasMatch('${j['v']}') : !RegExp(r'^PL[\w-]{16,40}$').hasMatch('${j['list']}')) continue;
        out.add(Series._(films ? ({...j}..remove('list')) : ({...j}..remove('v')), out.length));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}
