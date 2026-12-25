import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'data.dart';
import 'device.dart';
import 'net.dart';

/// Live pictures: one real frame from each channel you scroll past, a few at a time and never on mobile data.
class Pictures {
  Pictures(this.dir, this.device, {this.get = fetch});
  final Directory dir;
  final Device device;
  final Fetch get;

  static const perVisit = 24, keep = 60, stale = Duration(minutes: 15);

  final _of = <String, ValueNotifier<File?>>{};
  final _at = <String, DateTime>{};
  final _tried = <String>{};
  final _queue = <Channel>[];
  int _busy = 0, _used = 0;

  /// Off while something is playing, so the picture you're watching gets the whole connection.
  bool on = true, paused = false;

  ValueNotifier<File?> of(String id) => _of[id] ??= ValueNotifier(null);
  String _name(String id) => base64Url.encode(utf8.encode(id)).replaceAll('=', '');

  Future<void> open() async {
    await dir.create(recursive: true);
    final files = [for (final f in dir.listSync().whereType<File>()) if (f.path.endsWith('.jpg')) (f, f.lastModifiedSync())]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (i, (f, at)) in files.indexed) {
      final n = f.uri.pathSegments.last.split('.');
      try {
        final id = utf8.decode(base64Url.decode(base64Url.normalize(n[0])));
        if (i >= keep || _at.containsKey(id)) {
          f.deleteSync();
          continue;
        }
        _at[id] = at;
        of(id).value = f;
      } catch (_) {}
    }
  }

  /// Called when a card comes on screen.
  void want(Channel c) {
    if (!on || _tried.contains(c.id) || c.local || c.own || _used >= perVisit) return;
    if (DateTime.now().difference(_at[c.id] ?? DateTime(2000)) < stale) return;
    _tried.add(c.id);
    _queue.add(c);
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_busy >= 2 || _queue.isEmpty || paused || !on || _used >= perVisit) return;
    _busy++;
    final c = _queue.removeAt(0);
    try {
      if (!await device.metered()) {
        _used++;
        await _take(c);
      } else {
        _tried.remove(c.id);
        _queue.clear();
      }
    } catch (_) {
      // No picture today: the station card stays
    }
    _busy--;
    unawaited(_pump());
  }

  void resume() {
    paused = false;
    unawaited(_pump());
    unawaited(_pump());
  }

  Future<void> _take(Channel c) async {
    final f = c.feeds.where((f) => !f.tube && !f.inCountry && (f.mark == 1 || f.mark == 2 || f.mark == null)).firstOrNull;
    if (f == null) return;
    final p = await Playlist.open(f.url, get);
    if (p.locked || p.pieces.isEmpty) return;
    final piece = p.pieces[p.pieces.length > 1 ? p.pieces.length - 2 : 0];
    final head = p.map == null ? null : (await get(p.map!, max: 200000)).bytes;
    final body = (await get(piece, max: 1500000, cut: true)).bytes;
    final raw = File('${dir.path}/${_name(c.id)}.part');
    await raw.writeAsBytes([...?head, ...body]);
    final to = File('${dir.path}/${_name(c.id)}.${DateTime.now().millisecondsSinceEpoch}.jpg');
    final done = await device.firstPicture(raw.path, to.path);
    raw.delete().ignore();
    if (!done) return;
    final old = of(c.id).value;
    _at[c.id] = DateTime.now();
    of(c.id).value = to;
    old?.delete().ignore();
  }
}
