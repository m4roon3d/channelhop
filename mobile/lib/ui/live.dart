import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../data.dart';
import '../idents.dart';
import '../look.dart';
import '../state.dart';
import '../watch.dart';
import 'bits.dart';
import 'cast.dart';
import 'tube.dart';

/// The picture, its on-screen controls, and the station card while it tunes.
class Stage extends StatefulWidget {
  const Stage({super.key, this.full = false, this.onPull, this.onDrop});
  final bool full;

  /// Told how far down the picture has been pulled, and then whether it was let go far enough to shrink.
  final ValueChanged<double>? onPull;
  final ValueChanged<bool>? onDrop;
  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> {
  bool _show = true, _name = true;
  Timer? _hide, _fade;
  Channel? _was;
  double _dx = 0, _dy = 0;

  void _poke() {
    _hide?.cancel();
    setState(() => _show = true);
    _hide = Timer(const Duration(milliseconds: 3200), () => mounted ? setState(() => _show = false) : null);
  }

  /// Down shrinks the picture, or leaves full screen. Up fills the screen.
  void _upOrDown(Watch w, DragEndDetails d) {
    final v = d.primaryVelocity ?? 0, down = _dy > 90 || (_dy > 24 && v > 500), up = _dy < -60 || (_dy < -24 && v < -500);
    widget.onDrop?.call(down);
    if (widget.full && down) w.setFull(false);
    if (!widget.full && up) w.setFull(true);
  }

  /// Left for the next channel, right for the one before.
  void _sideways(Watch w, DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_dx.abs() > 60 || (_dx.abs() > 24 && v.abs() > 500)) w.hop(_dx < 0 ? 1 : -1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = Hop.of(context).watch.cur;
    if (c == null || c == _was) return;
    _was = c;
    _name = true;
    _fade?.cancel();
    _fade = Timer(const Duration(milliseconds: 2600), () => mounted ? setState(() => _name = false) : null);
    _hide?.cancel();
    _show = true;
    _hide = Timer(const Duration(milliseconds: 3200), () => mounted ? setState(() => _show = false) : null);
  }

  @override
  void dispose() {
    _hide?.cancel();
    _fade?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), w = hop.watch, c = w.cur;
    if (c == null) return const ColoredBox(color: Colors.black);
    final v = w.video, controls = !w.tube && !w.small, pad = widget.full ? MediaQuery.viewPaddingOf(context) : EdgeInsets.zero;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // On YouTube's player taps are its own: only swipes up and down are read here
      onTap: w.tube ? null : () => _show ? setState(() => _show = false) : _poke(),
      onDoubleTap: controls ? () => w.setFull(!w.full) : null,
      onVerticalDragStart: w.small ? null : (_) => _dy = 0,
      onVerticalDragUpdate: w.small
          ? null
          : (d) {
              _dy += d.delta.dy;
              if (_show && _dy > 12) setState(() => _show = false);
              widget.onPull?.call(math.max(0, _dy));
            },
      onVerticalDragEnd: w.small ? null : (d) => _upOrDown(w, d),
      onVerticalDragCancel: w.small ? null : () => widget.onDrop?.call(false),
      onHorizontalDragStart: controls ? (_) => _dx = 0 : null,
      onHorizontalDragUpdate: controls ? (d) => _dx += d.delta.dx : null,
      onHorizontalDragEnd: controls ? (d) => _sideways(w, d) : null,
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              if (v != null && v.value.isInitialized && !w.earOnly) Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))),
              if (w.tube) TubeView(key: TubeView.one, watch: w, feed: w.feed!),
              IgnorePointer(
                ignoring: w.phase != Phase.lost,
                child: AnimatedOpacity(
                  opacity: w.phase == Phase.on && !w.casting && !w.earOnly ? 0 : 1,
                  duration: const Duration(milliseconds: 350),
                  child: _Slate(c, w),
                ),
              ),
              if (w.earOnly && w.phase == Phase.on)
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    margin: EdgeInsets.fromLTRB(0, 12 + pad.top, 14 + pad.right, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xB8070F2C), borderRadius: BorderRadius.circular(12)),
                    child: Text('Audio only', style: type(14, w: 650)),
                  ),
                ),
              if (controls) ...[
                IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _name ? 1 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(18 + pad.left, 14 + pad.top, 18, 0),
                        child: w.phase == Phase.on || widget.full
                            ? Text(
                                '${hop.app.number(c)}  ${c.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type((box.maxWidth * .06).clamp(24, 38), w: 820, wide: 118, line: 1).copyWith(shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 6, offset: Offset(0, 1))]),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  ignoring: !_show,
                  child: AnimatedOpacity(opacity: _show ? 1 : 0, duration: const Duration(milliseconds: 250), child: _controls(w, pad)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(Watch w, EdgeInsets pad) {
    void then(VoidCallback f) {
      f();
      _poke();
    }

    const dark = Color(0x9E070F2C);
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(8 + pad.left, 26, 8 + pad.right, 4 + pad.bottom),
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xA8000000)]),
            ),
            child: Row(
              children: [
                if (!w.casting || w.phase == Phase.lost)
                  Tap(w.paused || w.phase == Phase.lost ? Ic.play : Ic.pause, label: w.paused || w.phase == Phase.lost ? 'Play' : 'Pause', onTap: () => then(w.playPause)),
                if (!w.casting) Tap(w.muted ? Ic.mute : Ic.sound, label: w.muted ? 'Unmute' : 'Mute', onTap: () => then(w.toggleMute)),
                const Spacer(),
                Tap(Ic.cast, label: w.casting ? 'Playing on ${w.tv!.tv.name}' : 'Cast to a TV', color: w.casting ? Hue.glow : Hue.ink, onTap: () => castSheet(context, w)),
                if (!w.casting) Tap(Ic.window, label: 'Small window', onTap: w.phase == Phase.on ? () => w.device.openWindow() : null),
                if (!w.casting) Tap(w.full ? Ic.shrink : Ic.full, label: w.full ? 'Leave full screen' : 'Full screen', onTap: () => then(() => w.setFull(!w.full))),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.only(right: 8 + pad.right),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tap(Ic.up, label: 'Channel up', back: dark, onTap: () => then(() => w.hop(-1))),
                const SizedBox(height: 6),
                Tap(Ic.down, label: 'Channel down', back: dark, onTap: () => then(() => w.hop(1))),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The station card, held while a channel tunes or when it can't be reached.
class _Slate extends StatelessWidget {
  const _Slate(this.c, this.w);
  final Channel c;
  final Watch w;

  @override
  Widget build(BuildContext context) {
    final lost = w.phase == Phase.lost, web = w.link.startsWith('http');
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: IdentPainter(Ident.of(c), lettering: !lost && !w.casting)),
        if (w.phase == Phase.tuning) const Align(alignment: Alignment.bottomLeft, child: _Tuning()),
        if (w.casting && !lost)
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 64),
              padding: const EdgeInsets.fromLTRB(18, 12, 20, 12),
              decoration: BoxDecoration(color: Hue.ground.withValues(alpha: .86), borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const IcView(Ic.cast, color: Hue.glow),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text('${w.phase == Phase.on ? 'Playing on' : 'Sending to'} ${w.tv!.tv.name}', maxLines: 2, overflow: TextOverflow.ellipsis, style: type(16, w: 650)),
                  ),
                ],
              ),
            ),
          ),
        if (lost)
          Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              margin: const EdgeInsets.fromLTRB(18, 18, 74, 58),
              padding: EdgeInsets.fromLTRB(18, 14, 18, web ? 4 : 14),
              constraints: const BoxConstraints(maxWidth: 400),
              decoration: BoxDecoration(color: Hue.ground, borderRadius: BorderRadius.circular(12)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.message, style: type(15, w: 600, line: 1.35)),
                  if (web)
                    InkWell(
                      onTap: () => openLink(w.link),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text('Watch on ${Uri.parse(w.link).host.replaceFirst('www.', '')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: type(15, w: 600, color: Hue.glow)),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A bar that slides like a dial looking for a station.
class _Tuning extends StatefulWidget {
  const _Tuning();
  @override
  State<_Tuning> createState() => _TuningState();
}

class _TuningState extends State<_Tuning> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tuning',
    child: SizedBox(
      height: 4,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Align(
          alignment: Alignment(-1 + 2 * Curves.easeInOut.transform(_c.value), 0),
          child: const FractionallySizedBox(widthFactor: .34, heightFactor: 1, child: ColoredBox(color: Hue.ink)),
        ),
      ),
    ),
  );
}

/// The live page: the picture stays put, the guide runs beneath it.
class LiveView extends StatefulWidget {
  const LiveView({super.key});
  @override
  State<LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends State<LiveView> with SingleTickerProviderStateMixin {
  /// How far down the picture is pulled, 0 to 1 of the way to the bottom.
  late final _pull = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  final _scroll = ScrollController(), _tabs = ScrollController();
  final _tabKeys = <String, GlobalKey>{};
  String _shelf = '';

  void _shrink() {
    final app = Hop.of(context).app;
    if (!app.back()) app.go(const Spot('home'));
  }

  void _drop(bool far) {
    if (!far) {
      _pull.animateBack(0, curve: Curves.easeOutCubic);
      return;
    }
    _pull.animateTo(1, curve: Curves.easeOutCubic).then((_) => mounted ? _shrink() : null);
  }

  @override
  void dispose() {
    _pull.dispose();
    _scroll.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _showTab(String key) => WidgetsBinding.instance.addPostFrameCallback((_) {
    // The strip alone moves, not the page it sits in
    final tab = _tabKeys[key]?.currentContext?.findRenderObject();
    if (tab != null && _tabs.hasClients) _tabs.position.ensureVisible(tab, alignment: .5, duration: const Duration(milliseconds: 200));
  });

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), app = hop.app, w = hop.watch, size = MediaQuery.sizeOf(context), top = MediaQuery.paddingOf(context).top;
    final lists = app.guideLists, shelf = lists.any((l) => l.$1 == app.shelf) ? app.shelf : 'start', rows = app.listOf(shelf);
    if (shelf != _shelf) {
      _shelf = shelf;
      _showTab(shelf);
    }
    final c = w.cur, glow = c == null ? Hue.panel : tintOf(c).ground;
    final tall = math.min(size.width * 9 / 16, size.height * .5);
    final guide = Column(
      children: [
        SizedBox(height: top + tall),
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(child: _Now(c, glow)),
              SliverPersistentHeader(
                pinned: true,
                delegate: _Strip(
                  height: 51,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Hue.ground,
                      border: Border(bottom: BorderSide(color: Hue.lift)),
                    ),
                    child: SingleChildScrollView(
                      controller: _tabs,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: gutter - 11),
                      child: Row(
                        children: [
                          for (final (key, name) in lists)
                            Semantics(
                              button: true,
                              selected: key == shelf,
                              child: InkWell(
                                key: _tabKeys[key] ??= GlobalKey(),
                                onTap: () {
                                  app.setShelf(key);
                                  if (_scroll.hasClients && _scroll.offset > 200) _scroll.jumpTo(200);
                                },
                                child: Container(
                                  height: 50,
                                  alignment: Alignment.center,
                                  margin: const EdgeInsets.symmetric(horizontal: 11),
                                  decoration: BoxDecoration(
                                    border: Border(bottom: BorderSide(width: 3, color: key == shelf ? Hue.glow : Colors.transparent)),
                                  ),
                                  child: Text(name, style: type(16, w: 650, color: key == shelf ? Hue.ink : Hue.soft)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                sliver: SliverFixedExtentList.builder(
                  itemExtent: ChannelLine.height,
                  itemCount: rows.length,
                  itemBuilder: (context, i) => ChannelLine(rows[i], on: rows[i] == c, onTap: () => hop.play(rows[i], shelf, rows)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: _pull,
        child: Stage(onPull: (d) => _pull.value = d / (box.maxHeight * .72), onDrop: _drop),
        builder: (context, stage) {
          // Shrinks towards where the mini player will be
          final p = _pull.value, small = w.tube ? 1.0 : 117 / size.width, k = 1 - (1 - small) * p;
          final rest = w.tube ? MiniPlayer.tubeHeight + MiniPlayer.tubeBar + 8 : 74.0;
          return Stack(
            children: [
              Positioned.fill(
                child: Opacity(opacity: (1 - p * 1.4).clamp(0, 1), child: guide),
              ),
              Positioned(top: 0, left: 0, right: 0, height: top, child: Opacity(opacity: 1 - p, child: const ColoredBox(color: Colors.black))),
              Positioned(
                top: top + (box.maxHeight - rest - top) * p,
                left: w.tube ? 0 : 8 * p,
                width: size.width,
                height: tall,
                child: Transform.scale(scale: k, alignment: Alignment.topLeft, child: stage),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Strip extends SliverPersistentHeaderDelegate {
  _Strip({required this.height, required this.child});
  final double height;
  final Widget child;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;
  @override
  bool shouldRebuild(_Strip old) => true;
}

/// What's on, and what to do with it. Light from the picture spills down behind it.
class _Now extends StatelessWidget {
  const _Now(this.c, this.glow);
  final Channel? c;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), app = hop.app, w = hop.watch, c = this.c;
    if (c == null) {
      return Padding(
        padding: const EdgeInsets.all(gutter),
        child: Text('Pick a channel below.', style: type(17, color: Hue.soft)),
      );
    }
    final time = app.clock(c.zone), langs = c.langs.take(3).map(app.tongue).join(', '), at = app.saved.indexOf(c.id);
    final about = c.own ? 'From your playlist' : '${app.land(c)}${time.isEmpty ? '' : ', $time there now'}.${langs.isEmpty ? '' : ' $langs.'}${c.local && c.country != app.home && !(app.scan?.ok.containsKey(c.id) ?? false) ? ' Usually plays only inside the country.' : ''}';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.alphaBlend(glow.withValues(alpha: .42), Hue.ground), Hue.ground]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(right: 46),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: type(28, w: 800, wide: 108, line: 1.05)),
                    const SizedBox(height: 6),
                    Text(about, style: type(15, color: const Color(0xFFC9D3F5), line: 1.4)),
                    if (app.onNow(c) case (final Show now, final Show? next)) ...[
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'Now ', style: type(15, w: 650, line: 1.4)),
                            TextSpan(text: '${now.title}, until ${hm(context, now.end)}'),
                            if (next != null) ...[
                              TextSpan(text: '\nNext ', style: type(15, w: 650, line: 1.4)),
                              TextSpan(text: next.title),
                            ],
                          ],
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: type(15, color: const Color(0xFFC9D3F5), line: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: Tap(
                  Ic.down,
                  label: 'Shrink to mini player',
                  onTap: () {
                    if (!app.back()) app.go(const Spot('home'));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
            children: [
              if (w.tube) ...[
                _Act(Ic.up, 'Previous', onTap: () => w.hop(-1)),
                _Act(Ic.down, 'Next', onTap: () => w.hop(1)),
              ],
              _Act(Ic.dial, at < 0 ? 'Save' : 'Preset ${at + 1}', on: at >= 0, onTap: () => app.toggleSaved(c)),
              _Act(
                Ic.dice,
                'Surprise',
                onTap: () {
                  final n = app.surprise(c);
                  if (n != null) w.play(n, hop: 1);
                },
              ),
              _Act(Ic.moon, w.sleep > 0 ? w.sleepLeft : 'Sleep', on: w.sleep > 0, onTap: () => _sleep(context, w)),
              _Act(Ic.cast, w.casting ? 'On TV' : 'Cast', on: w.casting, onTap: () => castSheet(context, w)),
              if (w.feeds.length > 1 && !w.tube) _Act(Ic.quality, 'Quality', onTap: () => _quality(context, w)),
              if (!w.tube && !w.casting) _Act(Ic.audio, 'Audio only', on: app.audioOnly, onTap: () => w.setAudioOnly(!app.audioOnly)),
              if (c.feeds.any((f) => !f.tube))
                _Act(
                  Ic.multi,
                  'Multi-view',
                  onTap: () {
                    if (!app.multi.contains(c.id)) app.multi = [...app.multi, c.id].reversed.take(4).toList().reversed.toList();
                    app.go(const Spot('multi'));
                  },
                ),
              if (c.hasSite) _Act(Ic.site, 'Website', onTap: () => openLink(c.site)),
            ],
          ),
          ),
        ],
      ),
    );
  }

  Future<void> _sleep(BuildContext context, Watch w) async {
    final app = Hop.of(context).app, c = w.cur, now = app.now();
    // The end of the programme on now, where the channel publishes a schedule
    final show = c == null ? null : app.onNow(c)?.$1, left = show == null ? 0 : (show.end.difference(now).inSeconds / 60).ceil();
    final m = await choose(context, 'Sleep timer', [
      for (final m in const [0, 15, 30, 60, 90, 120]) (m == 0 ? 'Off' : 'Stop in ${m < 120 ? '$m minutes' : '2 hours'}', '', w.sleep == m, m),
      if (show != null && left > 1 && left <= 360) ('When ${show.title} ends', hm(context, show.end), false, left),
    ]);
    if (m != null) w.setSleep(m);
  }

  Future<void> _quality(BuildContext context, Watch w) async {
    final i = await choose(context, 'Quality', [for (final (i, f) in w.feeds.indexed) (f.label, f.inCountry ? 'In country only' : 'Stream ${i + 1}', i == w.at, i)]);
    if (i != null) w.pick(i);
  }
}

class _Act extends StatelessWidget {
  const _Act(this.ic, this.name, {required this.onTap, this.on = false});
  final Ic ic;
  final String name;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 72,
    child: Semantics(
      button: true,
      selected: on,
      label: name,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              IcView(ic, color: on ? Hue.glow : Hue.ink, fill: on && ic == Ic.dial ? Hue.glow : null),
              const SizedBox(height: 5),
              Text(name, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: type(13, w: 600, wide: 92, color: on ? Hue.glow : Hue.soft)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// What's on, kept at the bottom of every other page. Swipe up to open it, down to stop.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  /// YouTube doesn't allow its player to be smaller than 200 by 200, or covered,
  /// so its channels get a larger one with the controls above the picture.
  static const tubeHeight = 200.0, tubeBar = 52.0;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _dy = 0;

  void _let(DragEndDetails d) {
    final hop = Hop.of(context), v = d.primaryVelocity ?? 0;
    if (_dy < -30 || v < -500) {
      hop.app.go(const Spot('live'));
    } else if (_dy > 40 || v > 700) {
      hop.watch.stop();
    }
    if (mounted) setState(() => _dy = 0);
  }

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), w = hop.watch, c = w.cur!, v = w.video;
    void open() => hop.app.go(const Spot('live'));
    final name = Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(17, w: 750, line: 1.15)),
          Text(w.phase == Phase.lost ? 'Not playing' : w.casting ? 'On ${w.tv!.tv.name}' : hop.app.sub(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, color: Hue.soft, line: 1.35)),
        ],
      ),
    );
    final stop = Tap(Ic.close, label: 'Stop', onTap: w.stop);
    return GestureDetector(
      onVerticalDragUpdate: (d) => setState(() => _dy += d.delta.dy),
      onVerticalDragEnd: _let,
      onVerticalDragCancel: () => setState(() => _dy = 0),
      child: Transform.translate(
        offset: Offset(0, _dy.clamp(-24, 60)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Material(
            color: Hue.lift,
            elevation: 10,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: w.tube
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: MiniPlayer.tubeBar,
                        child: InkWell(
                          onTap: open,
                          child: Row(children: [const SizedBox(width: 14), name, Tap(Ic.up, label: 'Open player', onTap: open), stop, const SizedBox(width: 4)]),
                        ),
                      ),
                      SizedBox(
                        height: MiniPlayer.tubeHeight,
                        width: double.infinity,
                        child: TubeView(key: TubeView.one, watch: w, feed: w.feed!),
                      ),
                    ],
                  )
                : InkWell(
                    onTap: open,
                    child: SizedBox(
                      height: 66,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 117,
                            height: 66,
                            child: w.phase == Phase.on && v != null
                                ? ColoredBox(
                                    color: Colors.black,
                                    child: Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))),
                                  )
                                : CustomPaint(painter: IdentPainter(Ident.of(c))),
                          ),
                          const SizedBox(width: 12),
                          name,
                          if (w.phase == Phase.on && !w.casting) Tap(w.paused ? Ic.play : Ic.pause, label: w.paused ? 'Play' : 'Pause', onTap: w.playPause),
                          stop,
                          const SizedBox(width: 4),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
