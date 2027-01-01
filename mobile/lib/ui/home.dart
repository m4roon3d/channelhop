import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../globe.dart';
import '../look.dart';
import '../state.dart';
import '../sun.dart';
import 'bits.dart';
import 'series.dart';

/// The globe's painted map and shader, made once at the start.
class Earth {
  static ui.FragmentShader? shader;
  static ui.Image? image;
  static final ready = ValueNotifier(false);

  static Future<void> load(AppState app, {int width = 4096}) async {
    try {
      shader ??= (await ui.FragmentProgram.fromAsset('shaders/globe.frag')).fragmentShader();
      image ??= await paintEarth(app.world, app.count((c) => [c.zone]), width: width);
      ready.value = true;
    } catch (e) {
      debugPrint('No globe: $e');
    }
  }
}

class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.onScan, required this.onSearch});
  final VoidCallback onScan, onSearch;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app;
    List<Channel> some(String g, int n) => app.spread(app.all.where((c) => c.genres.contains(g))).take(n).toList();
    void set(String kind, String v) => app.go(Spot('set', {kind: v}));
    final near = app.home.isEmpty ? const <Channel>[] : app.fromCountry(app.home);
    final langs = app.count((c) => c.langs).entries.where((e) => app.world.native.containsKey(e.key)).toList()..sort((a, b) => b.value - a.value);
    final news = some('News', 18);
    final sections = <Widget Function()>[
      () => GlobeHero(onSearch: onSearch),
      if (app.askToScan) () => ScanPrompt(onScan: onScan),
      if (app.narrowed) () => const _Narrowed(),
      if (app.kids)
        () => Container(
          margin: const EdgeInsets.fromLTRB(gutter, 22, gutter, 0),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: Hue.glow, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              const IcView(Ic.lock, color: Hue.ground),
              const SizedBox(width: 10),
              Expanded(child: Text('Kids mode is on, so only kids’ channels show. It turns off in My dial, with the PIN.', style: type(15, w: 600, color: Hue.ground, line: 1.35))),
            ],
          ),
        ),
      () => Rail('My dial', app.dial, list: 'dial', onMore: () => app.go(const Spot('mine'))),
      if (app.recent.length > 1) () => Rail('Watched lately', app.lately, list: 'lately'),
      () => Rail('Start here', app.starters, list: 'start', width: math.min(300, MediaQuery.sizeOf(context).width * .68)),
      if (app.seriesShelf.isNotEmpty) () => const SeriesRail(),
      if (near.isNotEmpty) () => Rail(app.from(app.home), near.take(20).toList(), list: 'home', onMore: () => set('country', app.home)),
      () => const _DayParts(),
      () => _NewsRows(news, onMore: () => set('genre', 'News')),
      () => Rail('Music', some('Music', 14), list: 'Music', onMore: () => set('genre', 'Music')),
      () => Rail('Film and series', some('Film and series', 14), list: 'Film and series', onMore: () => set('genre', 'Film and series')),
      () => Column(
        children: [
          Heading('In your language', more: 'All languages', onMore: () => app.go(const Spot('browse'))),
          Pairs([for (final e in langs.take(12)) LanguageRow(e.key, e.value)]),
        ],
      ),
      () => Rail('Food and travel', app.spread(app.all.where((c) => c.topics.contains('Food') || c.topics.contains('Travel'))).take(14).toList(), list: 'Food', onMore: () => set('topic', 'Food')),
      () => Rail('Documentaries', app.spread(app.all.where((c) => c.topics.contains('Documentary'))).take(14).toList(), list: 'Documentary', onMore: () => set('topic', 'Documentary')),
      for (final g in const ['Kids', 'Learning', 'Sport']) () => Rail(g, some(g, 14), list: g, onMore: () => set('genre', g)),
    ];
    return ListView.builder(
      key: const PageStorageKey('home'),
      padding: const EdgeInsets.only(bottom: 30),
      itemCount: sections.length,
      itemBuilder: (context, i) => sections[i](),
    );
  }
}

/// Says the lists are narrowed to some languages or countries, with a way to change it.
class _Narrowed extends StatelessWidget {
  const _Narrowed();

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app;
    final what = [for (final l in app.onlyLangs) app.tongue(l), for (final c in app.onlyLands) app.countryName(c)]..sort();
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing ${what.length > 3 ? '${what.take(3).join(', ')} and ${what.length - 3} more' : what.join(', ')} only',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type(15, w: 600, color: Hue.soft, line: 1.35),
            ),
          ),
          const SizedBox(width: 12),
          Pill('Change', onTap: () => app.go(const Spot('mine'))),
        ],
      ),
    );
  }
}

/// The globe, touring live channels along the line where the sun is setting.
class GlobeHero extends StatefulWidget {
  const GlobeHero({super.key, required this.onSearch});
  final VoidCallback onSearch;
  @override
  State<GlobeHero> createState() => _HeroState();
}

class _HeroState extends State<GlobeHero> with TickerProviderStateMixin {
  static int _stop = 0;
  static bool _held = false;
  final view = GlobeView();
  final _city = GlobalKey(), _hero = GlobalKey();
  List<Stop> stops = [];
  Timer? _tour;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      stops = Hop.of(context).app.stops;
      if (stops.isEmpty) return;
      final s = stops[_stop % stops.length];
      view
        ..la = s.la - 6
        ..lo = s.lo - 46;
      _go(_stop, const Duration(milliseconds: 2200));
    });
  }

  @override
  void dispose() {
    _tour?.cancel();
    view.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  void _go(int i, [Duration time = const Duration(milliseconds: 1500)]) {
    if (stops.isEmpty) return;
    setState(() => _stop = i % stops.length);
    final s = stops[_stop];
    view.fly(this, s.la - 16, s.lo + 4, _still ? Duration.zero : time);
    _ride();
  }

  void _ride() {
    _tour?.cancel();
    if (_held || _still) return;
    _tour = Timer(const Duration(seconds: 9), () {
      if (!mounted) return;
      // Waits while the page is scrolled away or something else is on top
      final box = context.findRenderObject() as RenderBox?;
      final top = box != null && box.attached ? box.localToGlobal(Offset.zero).dy : -999;
      (ModalRoute.of(context)?.isCurrent ?? true) && top > -300 ? _go(_stop + 1) : _ride();
    });
  }

  void _tap(Offset at) {
    final app = Hop.of(context).app;
    String? best;
    var near = 34.0;
    for (final z in app.world.zones.entries) {
      final p = view.at(z.value.$1, z.value.$2);
      if (p == null || (p - at).distance >= near) continue;
      near = (p - at).distance;
      best = z.key;
    }
    final c = app.all.where((c) => c.zone == best && app.alive(c)).firstOrNull;
    if (c != null) app.go(Spot('set', {'country': c.country}));
  }

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), app = hop.app, size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
    final w = size.width, h = (size.height * .82).clamp(560.0, 760.0);
    view.place(Offset(w * .5, math.min(h * .40, 60 + w * .58)), math.min(w * .575, h * .42));
    final s = stops.isEmpty ? null : stops[_stop % stops.length], c = s == null ? null : app.by(s.id);
    return SizedBox(
      key: _hero,
      height: h,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              label: 'Globe showing day, night and the line where the sun is setting. Drag to turn it, tap a light to see that country’s channels.',
              child: GestureDetector(
                onTapUp: (d) => _tap(d.localPosition),
                onHorizontalDragStart: (_) {
                  _tour?.cancel();
                  setState(() => _held = true);
                },
                onHorizontalDragUpdate: (d) => view.turn(d.delta.dx / view.radius * 57, d.delta.dy / view.radius * 57),
                child: ValueListenableBuilder(
                  valueListenable: Earth.ready,
                  builder: (context, ready, _) => RepaintBoundary(
                    child: CustomPaint(painter: ready ? GlobePainter(view, Earth.shader!, Earth.image!, app.now()) : _Sky(), child: const SizedBox.expand()),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            top: h * .46,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000C1840), Color(0xD10C1840), Hue.ground], stops: [0, .48, .8]),
                ),
              ),
            ),
          ),
          if (s != null)
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _Lead(view, s, _city, _hero))),
            ),
          Positioned(
            top: pad.top + 6,
            left: gutter,
            right: 10,
            child: Row(
              children: [
                const Mark(),
                const SizedBox(width: 9),
                Text('channelhop', style: type(21, w: 800, wide: 112)),
                const Spacer(),
                Tap(Ic.search, label: 'Search', onTap: widget.onSearch),
              ],
            ),
          ),
          if (s != null && c != null)
            Positioned(
              left: gutter,
              right: gutter,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    key: _city,
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(s.city, maxLines: 1, style: type((w * .145).clamp(46, 64), w: 820, wide: 118, line: 1, tight: -.02)),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(skyline(s.la, s.lo, app.now()), maxLines: 2, overflow: TextOverflow.ellipsis, style: type(18, w: 550, color: const Color(0xFFDFE5FF), line: 1.25)),
                      ),
                      Tap(Ic.prev, label: 'Previous city', size: 44, onTap: () => _go(_stop - 1 + stops.length)),
                      Tap(
                        _held ? Ic.play : Ic.pause,
                        label: _held ? 'Resume tour' : 'Pause tour',
                        size: 44,
                        onTap: () {
                          _held = !_held;
                          _held ? setState(() => _tour?.cancel()) : _go(_stop, const Duration(milliseconds: 700));
                        },
                      ),
                      Tap(Ic.next, label: 'Next city', size: 44, onTap: () => _go(_stop + 1)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 46,
                        child: ChannelCard(c, key: ValueKey(c.id), caption: false, onTap: () => hop.play(c, 'start', _lineup(app, c))),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 50,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: type(21, w: 750, wide: 108, line: 1.08)),
                            const SizedBox(height: 4),
                            Text([c.genres.first, if (c.langs.isNotEmpty) app.tongue(c.langs.first)].join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, color: Hue.soft)),
                            const SizedBox(height: 8),
                            Pill('Watch', hot: true, ic: Ic.play, onTap: () => hop.play(c, 'start', _lineup(app, c))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Channel> _lineup(AppState app, Channel c) => app.starters.contains(c) ? app.starters : [c, ...app.starters];
}

class _Sky extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Offset.zero & size,
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), const [Hue.deep, Color(0xFF0A1436), Hue.ground], const [0, .6, 1]),
  );
  @override
  bool shouldRepaint(_Sky old) => false;
}

/// The line that ties the city's name to its place on the globe.
class _Lead extends CustomPainter {
  _Lead(this.view, this.stop, this.city, this.hero) : super(repaint: view);
  final GlobeView view;
  final Stop stop;
  final GlobalKey city, hero;

  @override
  void paint(Canvas canvas, Size size) {
    final p = view.at(stop.la, stop.lo), name = city.currentContext?.findRenderObject(), all = hero.currentContext?.findRenderObject();
    if (p == null || name is! RenderBox || !name.hasSize || all is! RenderBox) return;
    final y = name.localToGlobal(Offset.zero, ancestor: all).dy - 10;
    const x = gutter + 4;
    final line = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(p.dx, p.dy)
        ..lineTo(x + (p.dx - x).abs() * .42, y)
        ..lineTo(x, y),
      line,
    );
    canvas.drawCircle(p, 5, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(p, 11, line..color = const Color(0x80FFFFFF));
  }

  @override
  bool shouldRepaint(_Lead old) => true;
}

class ScanPrompt extends StatelessWidget {
  const ScanPrompt({super.key, required this.onScan});
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(gutter, 22, gutter, 0),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Hue.panel, borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tune in from where you are', style: type(20, w: 750, wide: 108, line: 1.05)),
        const SizedBox(height: 8),
        Text(
          'Some stations only open to viewers in their own country, and some are off air. A scan checks every channel from this phone and keeps the ones that play.',
          style: type(16, color: Hue.soft, line: 1.45),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Pill('Scan channels', hot: true, onTap: onScan),
            Pill('Not now', onTap: Hop.of(context).app.notNow),
          ],
        ),
      ],
    ),
  );
}

class _DayParts extends StatelessWidget {
  const _DayParts();
  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Heading('Where it’s now…'),
        const SizedBox(height: 8),
        Pairs(gap: 10, line: 10, [
          for (final p in partsOfDay)
            _DayTile(p, app.count((c) => [c.country], app.all.where((c) => !c.own && app.inPart(c, p.key))).length),
        ]),
      ],
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile(this.p, this.countries);
  final PartOfDay p;
  final int countries;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Press(
      onTap: () => Hop.of(context).app.go(Spot('set', {'time': p.key})),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: SizedBox(
          height: 124,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: Color(p.sky))),
              Positioned(
                right: 14,
                top: p.top,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Color(p.orb)),
                ),
              ),
              Positioned(left: 0, right: 0, bottom: 0, height: 46, child: ColoredBox(color: Color(p.earth))),
              Positioned(
                left: 14,
                top: 13,
                child: Text(p.name, style: type(20, w: 780, wide: 108, color: Color(p.ink), line: 1)),
              ),
              Positioned(
                left: 14,
                right: 10,
                bottom: 13,
                child: Text(countries == 0 ? 'Nowhere right now' : manyCountries(countries), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, w: 600, color: Color(p.under), line: 1.25)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// News in stacks of three.
class _NewsRows extends StatelessWidget {
  const _NewsRows(this.channels, {required this.onMore});
  final List<Channel> channels;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), w = math.min(340.0, MediaQuery.sizeOf(context).width * .8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Heading('News', onMore: onMore),
        const SizedBox(height: 4),
        SizedBox(
          height: ChannelLine.height * 3,
          child: ListView.separated(
            key: const PageStorageKey('rail-news'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: gutter),
            itemCount: (channels.length / 3).ceil(),
            separatorBuilder: (_, _) => const SizedBox(width: 18),
            itemBuilder: (context, i) => SizedBox(
              width: w,
              child: Column(
                children: [for (final c in channels.skip(i * 3).take(3)) ChannelLine(c, compact: true, onTap: () => hop.play(c, 'News', hop.app.listOf('News')))],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
