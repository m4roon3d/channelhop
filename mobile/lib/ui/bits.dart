import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../idents.dart';
import '../look.dart';
import '../pictures.dart';
import '../state.dart';
import '../watch.dart';

/// Hands the app's state to every screen.
class Hop extends InheritedNotifier<Listenable> {
  Hop({super.key, required this.app, required this.watch, required this.pictures, this.refresh, required super.child}) : super(notifier: Listenable.merge([app, watch]));
  final AppState app;
  final Watch watch;
  final Pictures pictures;

  /// Fetches the newest channel list and listings, and says what changed.
  final Future<String> Function()? refresh;

  static Hop of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Hop>()!;

  /// Starts a channel, with the row it was picked from as the lineup to hop through.
  void play(Channel c, String key, List<Channel> from) {
    app.line(key, from);
    watch.play(c);
    app.go(const Spot('live'));
  }
}

/// A clock time on this phone, the way it shows times.
String hm(BuildContext context, DateTime t) =>
    MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(t.toLocal()), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));

void openLink(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).ignore();

/// A station card, or a live picture from the channel when there is one.
class Pic extends StatefulWidget {
  const Pic(this.c, {super.key, this.live = true, this.radius = 9});
  final Channel c;
  final bool live;
  final double radius;

  @override
  State<Pic> createState() => _PicState();
}

class _PicState extends State<Pic> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.live) Hop.of(context).pictures.want(widget.c);
  }

  @override
  Widget build(BuildContext context) {
    final card = RepaintBoundary(child: CustomPaint(painter: IdentPainter(Ident.of(widget.c)), child: const SizedBox.expand()));
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: !widget.live
            ? card
            : ValueListenableBuilder<File?>(
                valueListenable: Hop.of(context).pictures.of(widget.c.id),
                builder: (context, file, _) => file == null || !Hop.of(context).app.pictures
                    ? card
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          card,
                          Image.file(file, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox()),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(10, 26, 10, 7),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00050A1E), Color(0xE0050A1E)]),
                              ),
                              child: Text(widget.c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(15, w: 700, line: 1.1)),
                            ),
                          ),
                        ],
                      ),
              ),
      ),
    );
  }
}

/// A card with its country and language beneath.
class ChannelCard extends StatelessWidget {
  const ChannelCard(this.c, {super.key, required this.onTap, this.caption = true});
  final Channel c;
  final VoidCallback onTap;
  final bool caption;

  @override
  Widget build(BuildContext context) {
    final sub = Hop.of(context).app.sub(c);
    return Semantics(
      button: true,
      label: '${c.name}, $sub',
      excludeSemantics: true,
      onTap: onTap,
      child: Press(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Pic(c),
            if (caption)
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

/// Gives a little under the finger. With a remote it takes focus, grows a little and is ringed.
class Press extends StatefulWidget {
  const Press({super.key, required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false, _lit = false;
  void _set(bool v) => setState(() => _down = v);
  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onTap();
          return null;
        },
      ),
    },
    onShowFocusHighlight: (v) => setState(() => _lit = v),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedScale(
        scale: _down ? .97 : (_lit ? 1.06 : 1),
        duration: const Duration(milliseconds: 140),
        child: Container(
          foregroundDecoration: _lit ? BoxDecoration(border: Border.all(color: Hue.glow, width: 3), borderRadius: BorderRadius.circular(11)) : null,
          child: widget.child,
        ),
      ),
    ),
  );
}

/// A row in the guide: number, card, name, and the time where it broadcasts from.
class ChannelLine extends StatelessWidget {
  const ChannelLine(this.c, {super.key, required this.onTap, this.compact = false, this.on = false});
  final Channel c;
  final VoidCallback onTap;
  final bool compact, on;

  static const height = 64.0;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, sub = app.sub(c), n = app.number(c), hot = on ? Hue.glow : Hue.soft, show = app.onNow(c)?.$1;
    return Semantics(
      button: true,
      selected: on,
      label: '${c.name}, ${show == null ? '' : 'now ${show.title}, '}$sub',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: on ? Hue.panel : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: height,
            padding: EdgeInsets.symmetric(horizontal: compact ? 0 : gutter),
            child: Row(
              children: [
                if (!compact)
                  SizedBox(
                    width: 48,
                    child: Text(n > 0 ? '$n' : '', style: type(17, w: 600, wide: 85, color: hot)),
                  ),
                SizedBox(width: compact ? 104 : 88, child: Pic(c, live: false, radius: 6)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(16, w: 680, line: 1.2)),
                      Text.rich(
                        TextSpan(children: [if (show != null) TextSpan(text: '${show.title} · ', style: const TextStyle(color: Hue.ink)), TextSpan(text: sub)]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(14, color: Hue.soft, line: 1.35),
                      ),
                    ],
                  ),
                ),
                if (!compact && !c.own) ...[const SizedBox(width: 12), Text(app.clock(c.zone), style: type(14, color: hot))],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.more, this.onMore, this.top = 34});
  final String text;
  final String? more;
  final VoidCallback? onMore;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(gutter, top, gutter, 0),
    child: SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(23, w: 750, wide: 108, line: 1.1)),
            ),
          ),
          if (onMore != null)
            TextButton(
              onPressed: onMore,
              style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 12), minimumSize: const Size(44, 44), alignment: Alignment.centerRight),
              child: Text(more ?? 'See all', style: type(15, w: 600, color: Hue.glow)),
            ),
        ],
      ),
    ),
  );
}

/// A sideways row of cards.
class Rail extends StatelessWidget {
  const Rail(this.title, this.channels, {super.key, required this.list, this.width = 158, this.onMore});
  final String title, list;
  final List<Channel> channels;
  final double width;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => channels.isEmpty
      ? const SizedBox()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Heading(title, onMore: onMore),
            const SizedBox(height: 8),
            SizedBox(
              height: width * 9 / 16 + 30,
              child: ListView.separated(
                key: PageStorageKey('rail-$title'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: gutter),
                itemCount: channels.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => SizedBox(
                  width: width,
                  child: ChannelCard(channels[i], onTap: () => Hop.of(context).play(channels[i], list, _whole(context, channels[i]))),
                ),
              ),
            ),
          ],
        );

  /// A row shows only the first few: hopping goes on through the rest of its list.
  List<Channel> _whole(BuildContext context, Channel c) {
    if (list == 'list') return channels;
    final all = Hop.of(context).app.listOf(list);
    return all.contains(c) ? all : channels;
  }
}

/// A grid of cards that builds only what is on screen.
class CardGrid extends StatelessWidget {
  const CardGrid(this.channels, {super.key, required this.list});
  final List<Channel> channels;
  final String list;

  static SliverGridDelegate delegate(double width, {double extra = 30}) {
    final across = ((width - gutter * 2 + 12) / 170).floor().clamp(2, 8), cell = (width - gutter * 2 - 12 * (across - 1)) / across;
    return SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: across, crossAxisSpacing: 12, mainAxisSpacing: 16, mainAxisExtent: cell * 9 / 16 + extra);
  }

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: gutter),
    sliver: SliverGrid.builder(
      gridDelegate: delegate(MediaQuery.sizeOf(context).width),
      itemCount: channels.length,
      itemBuilder: (context, i) => ChannelCard(channels[i], onTap: () => Hop.of(context).play(channels[i], list, channels)),
    ),
  );
}

/// A language in its own script, with how many channels speak it.
class LanguageRow extends StatelessWidget {
  const LanguageRow(this.code, this.count, {super.key, this.size = 23});
  final String code;
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app;
    return Semantics(
      button: true,
      label: '${app.tongue(code)}, $count channels',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => app.go(Spot('set', {'lang': code})),
        child: Container(
          height: 58,
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Hue.lift))),
          child: Row(
            children: [
              Expanded(
                child: Text(app.world.native[code]?.$1 ?? app.tongue(code), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(size, w: 650, line: 1.35)),
              ),
              const SizedBox(width: 8),
              Text('$count', style: type(14, color: Hue.soft)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two columns of short rows.
class Pairs extends StatelessWidget {
  const Pairs(this.children, {super.key, this.gap = 22, this.line = 0});
  final List<Widget> children;
  final double gap, line;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: gutter),
    child: Column(
      children: [
        for (var i = 0; i < children.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : line),
            child: Row(
              children: [
                Expanded(child: children[i]),
                SizedBox(width: gap),
                Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
              ],
            ),
          ),
      ],
    ),
  );
}

/// A list of choices that slides up from the bottom.
Future<T?> choose<T>(BuildContext context, String title, List<(String, String, bool, T)> options) => showModalBottomSheet<T>(
  context: context,
  backgroundColor: Hue.panel,
  isScrollControlled: true,
  constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * .76),
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
  builder: (context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 10, 10, 4),
          child: Row(
            children: [
              Expanded(child: Text(title, style: type(23, w: 750, wide: 108))),
              Tap(Ic.close, label: 'Close', onTap: () => Navigator.pop(context)),
            ],
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 14),
            itemCount: options.length,
            itemBuilder: (context, i) {
              final (name, note, on, value) = options[i];
              final c = on ? Hue.glow : Hue.ink;
              return InkWell(
                onTap: () => Navigator.pop(context, value),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 50),
                  padding: const EdgeInsets.symmetric(horizontal: gutter),
                  child: Row(
                    children: [
                      Expanded(child: Text(name, style: type(16, w: 600, color: c))),
                      const SizedBox(width: 12),
                      Text(note, style: type(16, w: 500, color: on ? Hue.glow : Hue.soft)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  ),
);

String manyChannels(int n) => '${thousands(n)} channel${n == 1 ? '' : 's'}';

/// 6255 as "6,255".
String thousands(int n) => '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
String manyCountries(int n) => '$n ${n == 1 ? 'country' : 'countries'}';
