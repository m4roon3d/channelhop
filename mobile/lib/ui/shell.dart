import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../idents.dart';
import '../look.dart';
import '../pictures.dart';
import '../scan.dart';
import '../state.dart';
import '../watch.dart';
import 'bits.dart';
import 'browse.dart';
import 'guide.dart';
import 'home.dart';
import 'live.dart';
import 'mine.dart';
import 'multi.dart';
import 'series.dart';

class ChannelhopApp extends StatelessWidget {
  const ChannelhopApp({super.key, required this.app, required this.watch, required this.pictures, this.zone = '', this.scanner = Scan.new, this.refresh});
  final AppState app;
  final Future<String> Function()? refresh;
  final Watch watch;
  final Pictures pictures;
  final String zone;
  final Scan Function() scanner;

  @override
  Widget build(BuildContext context) => Hop(
    app: app,
    watch: watch,
    pictures: pictures,
    refresh: refresh,
    child: MaterialApp(
      title: 'channelhop',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'Archivo',
        fontFamilyFallback: const ['ArchivoExt'],
        scaffoldBackgroundColor: Hue.ground,
        // What a remote has picked shows clearly from across the room
        focusColor: const Color(0x66FFFFFF),
        colorScheme: const ColorScheme.dark(primary: Hue.glow, onPrimary: Hue.ground, surface: Hue.ground, onSurface: Hue.ink),
        splashFactory: InkSparkle.splashFactory,
      ),
      builder: (context, child) {
        // Large text is honoured up to the size the guide's rows can hold
        final m = MediaQuery.of(context);
        return MediaQuery(
          data: m.copyWith(textScaler: m.textScaler.clamp(minScaleFactor: .9, maxScaleFactor: 1.2)),
          child: child!,
        );
      },
      home: Shell(zone: zone, scanner: scanner),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.zone, required this.scanner});
  final String zone;
  final Scan Function() scanner;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _find = FocusNode();
  Timer? _minute;
  bool _bare = false;

  /// On a TV, Live is the picture alone until the remote's centre button opens the channel's page and guide.
  bool _panel = false;

  /// Hides the phone's own bars while the picture fills the screen.
  void _bars(bool bare) {
    if (bare == _bare) return;
    _bare = bare;
    WidgetsBinding.instance.addPostFrameCallback((_) => SystemChrome.setEnabledSystemUIMode(bare ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge));
  }

  @override
  void initState() {
    super.initState();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => Hop.of(context).app.tick());
  }

  @override
  void dispose() {
    _minute?.cancel();
    _find.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    Hop.of(context).watch.stop();
    await Navigator.of(context).push(PageRouteBuilder<void>(opaque: true, transitionDuration: const Duration(milliseconds: 220), pageBuilder: (_, _, _) => ScanPage(widget.scanner()), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)));
  }

  /// Live starts with what was on last.
  void _openLive() {
    final hop = Hop.of(context), app = hop.app, w = hop.watch;
    if (w.cur == null) {
      final c = app.lately.firstOrNull ?? app.starters.firstOrNull;
      if (c != null) {
        if (app.lineup.channels.isEmpty) app.line(app.shelf, app.listOf(app.shelf));
        w.play(c);
      }
    }
    app.go(const Spot('live'));
  }

  /// Pulling a page down past its top fetches the newest channel list and listings.
  Widget _pullable(Widget view, String name) {
    final refresh = Hop.of(context).refresh;
    if (refresh == null || name == 'live' || name == 'tv' || name == 'multi') return view;
    return RefreshIndicator(
      color: Hue.ground,
      backgroundColor: Hue.glow,
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: () async {
        final said = await refresh();
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(said, style: type(15, w: 600, color: Hue.ground)), backgroundColor: Hue.glow, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))));
      },
      child: view,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), app = hop.app, w = hop.watch, page = app.page, size = MediaQuery.sizeOf(context);
    if (w.small) return const Material(color: Colors.black, child: Stage());
    // Turning a phone on its side fills the screen with the picture
    final sideways = !app.tv && page.view == 'live' && w.cur != null && size.width > size.height && size.shortestSide < 600;
    if (page.view != 'live') _panel = false;
    final picture = app.tv && page.view == 'live' && w.cur != null && !_panel;
    _bars(w.full || sideways || picture);
    if (w.full || sideways || picture) {
      const stage = Material(color: Colors.black, child: Stage(full: true));
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) {
          if (w.full) return w.setFull(false);
          if (picture && !app.back()) app.go(const Spot('home'));
        },
        child: app.tv ? TvRemote(watch: w, onPanel: () => setState(() => _panel = true), child: stage) : stage,
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Hue.deep,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: PopScope(
        canPop: app.pages.length < 2 && !_panel,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          if (_panel && page.view == 'live') return setState(() => _panel = false);
          app.back();
        },
        child: Scaffold(
          backgroundColor: Hue.ground,
          body: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _pullable(switch (page.view) {
                      'live' => const LiveView(),
                      'tv' => const GuideView(),
                      'multi' => const MultiView(),
                      'shows' => const ShowsView(),
                      'browse' => BrowseView(focus: _find),
                      'set' => SetView(page.filters),
                      'mine' => MineView(onScan: _scan, zone: widget.zone),
                      _ => HomeView(
                        onScan: _scan,
                        onSearch: () {
                          app.go(const Spot('browse'));
                          WidgetsBinding.instance.addPostFrameCallback((_) => _find.requestFocus());
                        },
                      ),
                    }, page.view),
                    // Keeps the clock and battery readable over whatever scrolls beneath them
                    if (page.view == 'home' || page.view == 'mine')
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: MediaQuery.paddingOf(context).top * 1.3,
                        child: const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF2070F2C), Color(0xCC070F2C), Color(0x00070F2C)], stops: [0, .6, 1]),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Out of the way while typing in the search box, unless it's YouTube's, which would restart
              if (w.cur != null && page.view != 'live' && page.view != 'multi' && (w.tube || MediaQuery.viewInsetsOf(context).bottom == 0)) const MiniPlayer(),
            ],
          ),
          bottomNavigationBar: _Tabs(view: page.view == 'set' ? 'browse' : page.view == 'multi' ? 'live' : page.view, onLive: _openLive),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.view, required this.onLive});
  final String view;
  final VoidCallback onLive;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app;
    return Material(
      color: Hue.deep,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (final (key, name, ic) in const [('home', 'Home', Ic.home), ('live', 'Live', Ic.live), ('tv', 'Guide', Ic.guide), ('shows', 'Shows', Ic.play), ('browse', 'Browse', Ic.browse), ('mine', 'My dial', Ic.dial)])
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: view == key,
                    label: name,
                    excludeSemantics: true,
                    child: InkResponse(
                      onTap: () => key == 'live' ? onLive() : app.go(Spot(key)),
                      radius: 44,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IcView(ic, color: view == key ? Hue.glow : Hue.soft, fill: view == key && ic != Ic.home && ic != Ic.guide ? const Color(0x33FFB199) : null),
                          const SizedBox(height: 3),
                          Text(name, style: type(13, w: 600, color: view == key ? Hue.glow : Hue.soft, line: 1.2)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The scan, as it happens.
class ScanPage extends StatefulWidget {
  const ScanPage(this.scan, {super.key});
  final Scan scan;
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  int _count = 0;
  double _part = 0;
  String _say = 'Listening for stations';
  final _found = <Channel>[];
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (!mounted) return;
    final hop = Hop.of(context), app = hop.app;
    unawaited(hop.watch.device.awake(true));
    final r = await widget.scan.run(app.all, (n, all, c, k) {
      if (!mounted) return;
      setState(() {
        _count = k;
        _part = n / all;
        _say = '${all - n} left to check';
        if (c != null && n.isEven) {
          _found.insert(0, c);
          if (_found.length > 9) _found.removeLast();
        }
      });
    });
    unawaited(hop.watch.device.awake(false));
    if (!mounted || r == null) return;
    if (r.ok.length < 20) {
      return setState(() {
        _say = 'Almost nothing answered, so the connection is probably the problem. Nothing was changed.';
        _done = true;
      });
    }
    final before = app.playing;
    app.finishScan(r);
    final now = app.playing;
    setState(() {
      _count = now;
      _say = 'channels play where you are.${before > now ? ' ${before - now} that don’t are now hidden.' : ''}';
      _done = true;
    });
  }

  @override
  void dispose() {
    widget.scan.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Material(
      color: Hue.deep,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 30, gutter, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                child: Text('$_count', style: type((w * .32).clamp(96, 180), w: 830, wide: 118, line: .95, tight: -.03).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 78,
                child: Text(_say, style: type(18, w: 550, color: const Color(0xFFDFE5FF), line: 1.4)),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 10,
                  width: double.infinity,
                  child: ColoredBox(
                    color: Hue.panel,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: _part.clamp(0, 1),
                        heightFactor: 1,
                        child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF5FB4FF), Hue.glow]))),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: GridView.count(
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 16 / 9,
                  children: [
                    for (final c in _found)
                      ClipRRect(
                        key: ValueKey(c.id),
                        borderRadius: BorderRadius.circular(7),
                        child: CustomPaint(painter: IdentPainter(Ident.of(c))),
                      ),
                  ],
                ),
              ),
              Pill(_done ? 'Start watching' : 'Stop', hot: true, onTap: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ),
    );
  }
}

/// The remote control while the picture fills a TV: up and down change channel, the centre button opens
/// the channel's page and guide, and play and pause do what they say.
class TvRemote extends StatefulWidget {
  const TvRemote({super.key, required this.watch, required this.onPanel, required this.child});
  final Watch watch;
  final VoidCallback onPanel;
  final Widget child;
  @override
  State<TvRemote> createState() => _TvRemoteState();
}

class _TvRemoteState extends State<TvRemote> {
  final _node = FocusNode(debugLabel: 'remote');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _node.requestFocus() : null);
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, w = widget.watch;
    // Up goes up the list, as in the guide; the channel buttons go by number
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelDown) {
      w.hop(-1);
    } else if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.channelUp) {
      w.hop(1);
    } else if (e is KeyRepeatEvent) {
      return KeyEventResult.handled;
    } else if (_open.contains(k)) {
      widget.onPanel();
    } else if (_play.contains(k)) {
      w.playPause();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  static final _open = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.contextMenu,
    LogicalKeyboardKey.info,
    LogicalKeyboardKey.guide,
  };
  static final _play = {LogicalKeyboardKey.mediaPlayPause, LogicalKeyboardKey.mediaPlay, LogicalKeyboardKey.mediaPause};

  @override
  Widget build(BuildContext context) => Focus(focusNode: _node, onKeyEvent: _key, child: ExcludeFocus(child: widget.child));
}
