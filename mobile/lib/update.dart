import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'data.dart';
import 'listings.dart';
import 'net.dart';
import 'state.dart';
import 'watch.dart';

/// Keeps the channel list and the listings up to date: on opening, and when the page is pulled down.
class Updater {
  Updater(this.app, this.watch, this.list, this.listings, {this.get = fetch}) {
    watch.addListener(_idle);
  }

  final AppState app;
  final Watch watch;

  /// The full guide, refreshed with the channel list when the page is pulled down.
  Listings? full;
  final File list, listings;
  final Future<Got> Function(Uri url, {int max, bool cut, Duration limit}) get;

  /// A newer list that came while something was playing. It is used once nothing is.
  Catalogue? waiting;
  Future<String>? _busy;

  void _idle() {
    final c = waiting;
    if (c == null || watch.cur != null) return;
    waiting = null;
    app.adopt(c);
  }

  /// The newest list this phone has, or the one it was installed with.
  static Future<Catalogue> kept(File saved, String bundled) async {
    final built = Catalogue.parse(bundled);
    try {
      if (saved.existsSync()) {
        final c = Catalogue.parse(await saved.readAsString());
        if (c.checked.compareTo(built.checked) >= 0) return c;
      }
    } catch (_) {}
    return built;
  }

  /// Pull to refresh: fetches both now and says what changed, in a few words.
  Future<String> pull() => _busy ??= () async {
    try {
      final (said, _, _) = await (channels(), guide(force: true), full?.load(force: true) ?? Future<GuideIndex?>.value(null)).wait;
      return said;
    } finally {
      _busy = null;
    }
  }();

  /// Fetches the newest tested list whenever the site has a different one.
  /// Only the first few hundred bytes are read to tell.
  Future<String> channels() async {
    try {
      if (list.existsSync()) {
        final here = await list.openRead(0, 600).transform(const Utf8Decoder(allowMalformed: true)).join();
        final there = (await get(Uri.parse('${siteBase}channels.json'), max: 600, cut: true, limit: const Duration(seconds: 10))).text;
        final a = listStamp(here), b = listStamp(there);
        if (a != null && a == b) return 'You have the newest channel list${_tested(app.cat.checked)}.';
      }
      final text = (await get(Uri.parse('${siteBase}channels.json'), max: 3000000, cut: false, limit: const Duration(seconds: 30))).text;
      final c = Catalogue.parse(text);
      await list.writeAsString(text);
      final before = app.playing;
      if (watch.cur == null) {
        app.adopt(c);
        final after = app.playing, d = after - before;
        return 'New channel list${_tested(c.checked)}: ${_n(after)} play here${d > 0
            ? ', $d more than before'
            : d < 0
            ? ', ${-d} fewer than before'
            : ''}.';
      }
      waiting = c;
      return 'New channel list${_tested(c.checked)}. It comes in when you stop watching.';
    } catch (e) {
      debugPrint('Kept the list already here: $e');
      return 'Couldn’t reach the channel list. Your channels are as they were.';
    }
  }

  /// What's on now and next. Unless [force]d, fetched at most every three hours; the copy here is used meanwhile.
  Future<void> guide({bool force = false}) async {
    try {
      if (app.guide == null && listings.existsSync()) app.setGuide(Guide.parse(await listings.readAsString()));
    } catch (_) {}
    try {
      if (!force && listings.existsSync() && DateTime.now().difference(listings.lastModifiedSync()).inHours < 3) return;
      final text = (await get(Uri.parse('${siteBase}guide.json'), max: 12000000, cut: false, limit: const Duration(seconds: 40))).text;
      app.setGuide(Guide.parse(text));
      await listings.writeAsString(text);
    } catch (e) {
      debugPrint('No new listings: $e');
    }
  }

  static String _tested(String day) {
    final t = DateTime.tryParse(day)?.toLocal();
    if (t == null) return '';
    return ', tested ${t.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][t.month - 1]}';
  }

  static String _n(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
}
