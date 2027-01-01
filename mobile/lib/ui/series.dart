import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../idents.dart';
import '../look.dart';
import '../net.dart';
import '../series.dart';
import 'bits.dart';
import 'tube.dart';

/// A web series' drawn card, with where you got to or who made it beneath.
class SeriesCard extends StatelessWidget {
  const SeriesCard(this.s, {super.key});
  final Series s;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, at = app.seriesAt(s.id);
    final sub = at != null ? 'Carry on: episode ${at.$1 + 1}' : [s.by, ...s.langs.map(app.tongue)].join(', ');
    void open() => SeriesPage.open(context, s);
    return Semantics(
      button: true,
      label: '${s.name}, $sub',
      excludeSemantics: true,
      onTap: open,
      child: Press(
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: RepaintBoundary(child: CustomPaint(painter: IdentPainter(Ident.of(s.card)), child: const SizedBox.expand())),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, color: Hue.soft, line: 1.35)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A sideways row of web series, the ones you started first.
class SeriesRail extends StatelessWidget {
  const SeriesRail({super.key, this.top = 34, this.width = 158});
  final double top, width;

  @override
  Widget build(BuildContext context) {
    final shelf = Hop.of(context).app.seriesShelf;
    if (shelf.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Heading('Free web series', top: top),
        const SizedBox(height: 8),
        SizedBox(
          height: width * 9 / 16 + 30,
          child: ListView.separated(
            key: const PageStorageKey('rail-series'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: gutter),
            itemCount: shelf.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => SizedBox(width: width, child: SeriesCard(shelf[i])),
          ),
        ),
      ],
    );
  }
}

/// One web series: its episodes play here in YouTube's own player, through the site's tube.html, from where you left off.
class SeriesPage extends StatefulWidget {
  const SeriesPage(this.s, {super.key});
  final Series s;

  static Future<void> open(BuildContext context, Series s) async {
    final hop = Hop.of(context);
    hop.watch.stop();
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => SeriesPage(s),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
    hop.app.seriesSeen();
  }

  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> with WidgetsBindingObserver {
  WebViewController? _web;
  int _ep = 0, _count = 0;
  bool _playing = false, _lost = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _count = widget.s.episodes;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final at = Hop.of(context).app.seriesAt(widget.s.id);
      _ep = at?.$1 ?? 0;
      _start(at?.$2 ?? 0);
      setState(() {});
    });
  }

  void _start(int seconds) {
    if (!TubeView.enabled) return;
    final s = widget.s, web = _web = WebViewController();
    web
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('hop', onMessageReceived: (m) => _heard(m.message))
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            if (!r.isMainFrame || r.url.startsWith('${siteBase}tube.html')) return NavigationDecision.navigate;
            // Links inside the player go to YouTube itself
            if (Uri.tryParse(r.url)?.host.endsWith('youtube.com') ?? false) openLink(r.url);
            return NavigationDecision.prevent;
          },
          onWebResourceError: (e) {
            if (mounted && (e.isForMainFrame ?? false)) setState(() => _lost = true);
          },
        ),
      );
    if (web.platform case final AndroidWebViewController a) a.setMediaPlaybackRequiresUserGesture(false);
    web.loadRequest(Uri.parse('${siteBase}tube.html').replace(queryParameters: {'list': s.list, 'who': s.who, 'i': '$_ep', 't': '$seconds'}));
  }

  void _heard(String m) {
    if (!mounted) return;
    if (m == 'live') return setState(() => _playing = true);
    if (m == 'lost') return setState(() => _lost = true);
    final p = m.split(':');
    if (p.length != 4 || p[0] != 'at') return;
    final ep = int.tryParse(p[1]) ?? 0, sec = int.tryParse(p[2]) ?? 0, n = int.tryParse(p[3]) ?? 0;
    Hop.of(context).app.keepSeriesAt(widget.s.id, ep, sec);
    if (ep != _ep || (n > 0 && n != _count) || !_playing) {
      setState(() {
        _ep = ep;
        if (n > 0) _count = n;
        _playing = true;
      });
    }
  }

  void _play(int ep) {
    _web?.runJavaScript('window.playAt&&playAt($ep)').ignore();
    setState(() => _ep = ep);
  }

  /// YouTube's rules: nothing plays where it can't be seen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _web?.runJavaScript('window.pauseTube&&pauseTube()').ignore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _web?.loadRequest(Uri.parse('about:blank')).ignore();
    super.dispose();
  }

  Widget get _player => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Colors.black),
      if (_web != null)
        WebViewWidget(
          controller: _web!,
          gestureRecognizers: {
            Factory<OneSequenceGestureRecognizer>(TapGestureRecognizer.new),
            Factory<OneSequenceGestureRecognizer>(HorizontalDragGestureRecognizer.new),
          },
        ),
      if (!_playing || _lost)
        IgnorePointer(
          ignoring: !_lost,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: IdentPainter(Ident.of(widget.s.card), lettering: false)),
              Positioned(
                left: 16,
                bottom: 16,
                right: 16,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(color: Hue.ground, borderRadius: BorderRadius.circular(12)),
                    child: Text(
                      _lost ? 'This series won’t play here right now. It may still open on YouTube.' : 'Opening episode ${_ep + 1}',
                      style: type(15, w: 600, line: 1.35),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, s = widget.s, size = MediaQuery.sizeOf(context);
    // Turned sideways on a phone, the episode fills the screen
    if (!app.tv && size.width > size.height) return Scaffold(backgroundColor: Colors.black, body: _player);
    final n = _count > 0 ? _count : 1;
    return Scaffold(
      backgroundColor: Hue.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: size.height * (app.tv ? .62 : .45)),
              child: AspectRatio(aspectRatio: 16 / 9, child: _player),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 4, 0, 30),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        Tap(Ic.prev, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                        Text('All web series', style: type(15, w: 600, color: Hue.glow)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: gutter),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(header: true, child: Text(s.name, style: type(34, w: 830, wide: 112, line: 1.02, tight: -.02))),
                        const SizedBox(height: 8),
                        Text([s.by, ...s.langs.map(app.tongue), s.genre].where((x) => x.isNotEmpty).join(' · '), style: type(16, color: Hue.soft, line: 1.4)),
                        if (s.about.isNotEmpty) ...[const SizedBox(height: 8), Text(s.about, style: type(16, line: 1.4))],
                      ],
                    ),
                  ),
                  const Heading('Episodes', top: 22),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: gutter),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < n; i++)
                          Semantics(
                            button: true,
                            selected: i == _ep,
                            label: 'Episode ${i + 1}',
                            excludeSemantics: true,
                            onTap: () => _play(i),
                            child: Press(
                              onTap: () => _play(i),
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 50, minHeight: 44),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(color: i == _ep ? Hue.ink : Hue.panel, borderRadius: BorderRadius.circular(10)),
                                child: Text('${i + 1}', style: type(16, w: 650, color: i == _ep ? Hue.ground : Hue.ink)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 0),
                    child: Text('From ${s.by}’s own YouTube channel, with YouTube’s ads.', style: type(15, color: Hue.soft, line: 1.4)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
                    child: Align(alignment: Alignment.centerLeft, child: Pill('Open on YouTube', ic: Ic.site, onTap: () => openLink(s.youtube))),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
