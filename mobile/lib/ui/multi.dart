import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../data.dart';
import '../idents.dart';
import '../look.dart';
import '../state.dart';
import '../watch.dart';
import 'bits.dart';

/// Up to four channels at once. One of them is heard: tap a picture to hear it.
class MultiView extends StatefulWidget {
  const MultiView({super.key, this.open = openVideo});
  final Opener open;
  @override
  State<MultiView> createState() => _MultiViewState();
}

class _Tile {
  _Tile(this.c);
  final Channel c;
  VideoPlayerController? video;
  bool dead = false;
  int tried = 0;
}

class _MultiViewState extends State<MultiView> {
  final _tiles = <_Tile>[];
  int _ear = 0;
  late AppState _app;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final hop = Hop.of(context);
      _app = hop.app;
      hop.watch.stop();
      for (final id in _app.multi) {
        if (_app.by(id) case final c?) _add(c);
      }
      if (_tiles.isEmpty) unawaited(_pick());
      if (mounted) setState(() => _ear = (_tiles.length - 1).clamp(0, 3));
    });
  }

  @override
  void dispose() {
    for (final t in _tiles) {
      unawaited(t.video?.dispose());
    }
    super.dispose();
  }

  void _add(Channel c) {
    final t = _Tile(c);
    _tiles.add(t);
    unawaited(_start(t));
  }

  Future<void> _start(_Tile t) async {
    final feeds = [for (final f in _app.ranked(t.c)) if (!f.tube) f];
    while (t.tried < feeds.length && _tiles.contains(t)) {
      final v = widget.open(feeds[t.tried++]);
      try {
        await v.initialize().timeout(const Duration(seconds: 15));
        if (!mounted || !_tiles.contains(t)) return unawaited(v.dispose());
        await v.setVolume(_tiles.indexOf(t) == _ear ? 1 : 0);
        await v.play();
        setState(() => t.video = v);
        return;
      } catch (_) {
        unawaited(v.dispose());
      }
    }
    if (mounted) setState(() => t.dead = true);
  }

  void _hear(int i) {
    setState(() => _ear = i);
    for (final (k, t) in _tiles.indexed) {
      t.video?.setVolume(k == i ? 1 : 0);
    }
  }

  void _remove(int i) {
    final t = _tiles.removeAt(i);
    unawaited(t.video?.dispose());
    _app.multi = [for (final t in _tiles) t.c.id];
    _hear(_ear.clamp(0, (_tiles.length - 1).clamp(0, 3)));
  }

  Future<void> _pick() async {
    final have = {for (final t in _tiles) t.c.id}, seen = <String>{}, options = <Channel>[];
    for (final c in [..._app.lately, ..._app.dial, ..._app.starters]) {
      if (!have.contains(c.id) && _app.alive(c) && c.feeds.any((f) => !f.tube) && seen.add(c.id)) options.add(c);
    }
    final id = await choose(context, 'Add a channel', [for (final c in options.take(30)) (c.name, _app.sub(c), false, c.id)]);
    if (id == null || !mounted) return;
    if (_app.by(id) case final c?) {
      _add(c);
      _app.multi = [for (final t in _tiles) t.c.id];
      _hear(_tiles.length - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), wide = MediaQuery.sizeOf(context).width > 700;
    final cells = [
      for (final (i, t) in _tiles.indexed) _cell(i, t),
      if (_tiles.length < 4)
        Semantics(
          button: true,
          label: 'Add a channel',
          excludeSemantics: true,
          child: Material(
            color: Hue.panel,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _pick,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [const IcView(Ic.plus, size: 32), const SizedBox(height: 6), Text('Add a channel', style: type(15, w: 650))],
                ),
              ),
            ),
          ),
        ),
    ];
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 24),
        children: [
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: Text('Multi-view', style: type(36, w: 820, wide: 112, tight: -.02, line: 1)))),
              Pill(
                'Done',
                onTap: () {
                  final c = _ear < _tiles.length ? _tiles[_ear].c : null;
                  if (!hop.app.back()) hop.app.go(const Spot('home'));
                  if (c != null) hop.play(c, 'list', [for (final t in _tiles) t.c]);
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: wide || cells.length > 2 ? 2 : 1,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 16 / 9,
            children: cells,
          ),
          const SizedBox(height: 18),
          Text(
            'Tap a picture to hear it. Up to four channels at once, and each uses data, so Wi-Fi is best. Channels that only stream on YouTube can’t join.',
            style: type(15, color: Hue.soft, line: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _cell(int i, _Tile t) {
    final v = t.video, heard = i == _ear;
    return Semantics(
      button: true,
      selected: heard,
      label: '${t.c.name}${heard ? ', sound on' : ', tap to hear it'}',
      child: GestureDetector(
        onTap: () => _hear(i),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: heard ? Hue.glow : Colors.transparent, width: 3),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: IdentPainter(Ident.of(t.c), lettering: false)),
              if (v != null && v.value.isInitialized) ColoredBox(color: Colors.black, child: Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))),
              Positioned(
                left: 10,
                bottom: 8,
                right: 50,
                child: Text(
                  '${t.c.name}${t.dead ? ' · not answering' : heard ? ' · sound on' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(14, w: 700).copyWith(shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 4)]),
                ),
              ),
              Positioned(right: 2, top: 2, child: Tap(Ic.close, label: 'Remove ${t.c.name}', back: const Color(0xA8070F2C), size: 40, onTap: () => _remove(i))),
            ],
          ),
        ),
      ),
    );
  }
}
