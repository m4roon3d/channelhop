import 'dart:convert';

import 'data.dart';

/// A web series: a whole season in its maker's own YouTube playlist, listed by hand in the site's series.json.
class Series {
  Series._(Map<String, dynamic> j, this.index)
    : id = j['id'] as String,
      name = j['n'] as String,
      by = j['by'] as String? ?? '',
      who = j['who'] as String? ?? '',
      list = j['list'] as String,
      langs = [...?(j['l'] as List?)?.cast<String>()],
      genre = j['g'] as String? ?? '',
      about = j['a'] as String? ?? '',
      episodes = (j['e'] as num?)?.toInt() ?? 0;

  final String id, name, by, list, genre, about;

  /// The channel names its episodes may come from, joined by |. An episode from anyone else is skipped.
  final String who;
  final List<String> langs;

  /// How many episodes the playlist had when it was listed. The player counts them afresh.
  final int episodes;

  /// Its place in the list, which picks its card's colours.
  final int index;

  /// Drawn like a station card, in the film and series colours.
  late final Channel card = Channel({'id': 'series:$id', 'n': name, 'g': const ['Film and series'], 's': const []})..tint = index;

  String get youtube => 'https://www.youtube.com/playlist?list=$list';

  /// Reads series.json, keeping only entries with a YouTube playlist.
  static List<Series> parse(String text) {
    try {
      final out = <Series>[];
      for (final j in jsonDecode(text) as List) {
        if (j is Map<String, dynamic> && j['id'] is String && j['n'] is String && RegExp(r'^PL[\w-]{16,40}$').hasMatch('${j['list']}')) out.add(Series._(j, out.length));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}
