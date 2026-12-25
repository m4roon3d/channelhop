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
import 'tube.dart';

/// The picture, its on-screen controls, and the station card while it tunes.
class Stage extends StatefulWidget {
  const Stage({super.key, this.full = false});
  final bool full;
  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> {
  static final _tube = GlobalKey();
  bool _show = true, _name = true;
  Timer? _hide, _fade;
  Channel? _was;
  double _dy = 0;

  void _poke() {
    _hide?.cancel();
    setState(() => _show = true);
    _hide = Timer(const Duration(milliseconds: 3200), () => mounted ? setState(() => _show = false) : null);
  }

  /// Up for the next channel, down for the one before.
  void _swiped(Watch w) {
    if (_dy.abs() > 44) w.hop(_dy < 0 ? 1 : -1);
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
      onTap: () => _show ? setState(() => _show = false) : _poke(),
      onDoubleTap: controls ? () => w.setFull(!w.full) : null,
      onVerticalDragStart: controls ? (_) => _dy = 0 : null,
      onVerticalDragUpdate: controls ? (d) => _dy += d.delta.dy : null,
      onVerticalDragEnd: controls ? (_) => _swiped(w) : null,
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              if (v != null && v.value.isInitialized) Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))),
              if (w.tube) TubeView(key: _tube, watch: w, feed: w.feed!),
              IgnorePointer(
                ignoring: w.phase != Phase.lost,
                child: AnimatedOpacity(
                  opacity: w.phase == Phase.on ? 0 : 1,
                  duration: const Duration(milliseconds: 350),
                  child: _Slate(c, w),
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
                Tap(w.paused || w.phase == Phase.lost ? Ic.play : Ic.pause, label: w.paused || w.phase == Phase.lost ? 'Play' : 'Pause', onTap: () => then(w.playPause)),
                Tap(w.muted ? Ic.mute : Ic.sound, label: w.muted ? 'Unmute' : 'Mute', onTap: () => then(w.toggleMute)),
                const Spacer(),
                Tap(Ic.window, label: 'Small window', onTap: w.phase == Phase.on ? () => w.device.openWindow() : null),
                Tap(w.full ? Ic.shrink : Ic.full, label: w.full ? 'Leave full screen' : 'Full screen', onTap: () => then(() => w.setFull(!w.full))),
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
        CustomPaint(painter: IdentPainter(Ident.of(c), lettering: !lost)),
        if (w.phase == Phase.tuning) const Align(alignment: Alignment.bottomLeft, child: _Tuning()),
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

class _LiveViewState extends State<LiveView> {
  final _scroll = ScrollController(), _tabs = ScrollController();
  final _tabKeys = <String, GlobalKey>{};
  String _shelf = '';

  @override
  void dispose() {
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
    return Column(
      children: [
        ColoredBox(color: Colors.black, child: SizedBox(height: top, width: double.infinity)),
        SizedBox(width: double.infinity, height: math.min(size.width * 9 / 16, size.height * .5), child: const Stage()),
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
          Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: type(28, w: 800, wide: 108, line: 1.05)),
          const SizedBox(height: 6),
          Text(about, style: type(15, color: const Color(0xFFC9D3F5), line: 1.4)),
          const SizedBox(height: 10),
          Row(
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
              _Act(Ic.moon, w.sleep > 0 ? '${w.sleep} min' : 'Sleep', on: w.sleep > 0, onTap: () => _sleep(context, w)),
              if (w.feeds.length > 1 && !w.tube) _Act(Ic.quality, 'Quality', onTap: () => _quality(context, w)),
              if (c.hasSite) _Act(Ic.site, 'Website', onTap: () => openLink(c.site)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _sleep(BuildContext context, Watch w) async {
    final m = await choose(context, 'Sleep timer', [for (final m in const [0, 15, 30, 60, 90]) (m == 0 ? 'Off' : 'Stop in $m minutes', '', w.sleep == m, m)]);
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
  Widget build(BuildContext context) => Expanded(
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

/// What's on, kept at the bottom of every other page.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), w = hop.watch, c = w.cur!, v = w.video;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Material(
        color: Hue.lift,
        elevation: 10,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => hop.app.go(const Spot('live')),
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
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(17, w: 750, line: 1.15)),
                      Text(w.phase == Phase.lost ? 'Not playing' : hop.app.sub(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, color: Hue.soft, line: 1.35)),
                    ],
                  ),
                ),
                if (w.phase == Phase.on) Tap(w.paused ? Ic.play : Ic.pause, label: w.paused ? 'Play' : 'Pause', onTap: w.playPause),
                Tap(Ic.close, label: 'Stop', onTap: w.stop),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
