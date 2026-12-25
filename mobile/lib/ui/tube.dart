import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../data.dart';
import '../net.dart';
import '../watch.dart';
import 'bits.dart';

/// A broadcaster's official YouTube live stream, in YouTube's own player, on a page of ours that YouTube accepts.
class TubeView extends StatefulWidget {
  const TubeView({super.key, required this.watch, required this.feed});
  final Watch watch;
  final Feed feed;

  /// There is only ever one, so moving between the large and the mini player doesn't restart it.
  static final one = GlobalKey();

  /// Off in tests, where there is no web view.
  static bool enabled = true;

  @override
  State<TubeView> createState() => _TubeViewState();
}

class _TubeViewState extends State<TubeView> {
  WebViewController? _web;

  @override
  void initState() {
    super.initState();
    if (!TubeView.enabled) return;
    final web = _web = WebViewController();
    web
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'hop',
        onMessageReceived: (m) {
          if (!mounted) return;
          if (m.message == 'live') widget.watch.tubeOn();
          if (m.message == 'lost') widget.watch.tubeLost();
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            if (!r.isMainFrame || r.url.startsWith('${siteBase}tube.html')) return NavigationDecision.navigate;
            // Links inside the player go to YouTube itself
            if (Uri.tryParse(r.url)?.host.endsWith('youtube.com') ?? false) openLink(r.url);
            return NavigationDecision.prevent;
          },
          onWebResourceError: (e) {
            if (mounted && (e.isForMainFrame ?? false)) widget.watch.tubeLost();
          },
        ),
      );
    if (web.platform case final AndroidWebViewController a) a.setMediaPlaybackRequiresUserGesture(false);
    widget.watch.pauseTube = () => web.runJavaScript('window.pauseTube&&pauseTube()').ignore();
    _load();
  }

  void _load() {
    final p = widget.feed.tubeParts;
    _web?.loadRequest(Uri.parse('${siteBase}tube.html').replace(queryParameters: {'id': p[0], 'who': p.length > 1 ? p[1] : '', 'first': p.length > 2 ? p[2] : 'list'}));
  }

  @override
  void didUpdateWidget(TubeView old) {
    super.didUpdateWidget(old);
    if (old.feed.url != widget.feed.url) _load();
  }

  @override
  void dispose() {
    widget.watch.pauseTube = null;
    _web?.loadRequest(Uri.parse('about:blank')).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _web == null
      ? const ColoredBox(color: Colors.black)
      // Taps and sideways drags are YouTube's. Swipes up and down are left to the app, with nothing laid over the player.
      : WebViewWidget(
          controller: _web!,
          gestureRecognizers: {
            Factory<OneSequenceGestureRecognizer>(TapGestureRecognizer.new),
            Factory<OneSequenceGestureRecognizer>(HorizontalDragGestureRecognizer.new),
          },
        );
}
