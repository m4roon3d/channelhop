import 'package:material_ui/material_ui.dart';

import '../device.dart';
import '../look.dart';
import '../state.dart';
import 'bits.dart';
import 'only.dart';

/// Presets, what you watched lately, and the app's settings.
class MineView extends StatefulWidget {
  const MineView({super.key, required this.onScan, required this.zone});
  final VoidCallback onScan;
  final String zone;
  @override
  State<MineView> createState() => _MineViewState();
}

class _MineViewState extends State<MineView> {
  static bool _editing = false;
  final _text = TextEditingController();
  String _said = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _kidsSaid = '';

  Future<void> _kids(AppState app) async {
    if (!app.kids) {
      final a = await askPin(context, 'Choose a PIN', 'Four digits. You’ll need them to turn kids mode off.');
      if (a == null || !mounted) return;
      final b = await askPin(context, 'Type it again', 'The same four digits.');
      if (b == null || !mounted) return;
      if (a != b) {
        setState(() => _kidsSaid = 'The two PINs didn’t match, so kids mode is still off.');
        return;
      }
      Hop.of(context).watch.stop();
      app.startKids(a);
      setState(() => _kidsSaid = '');
    } else {
      final a = await askPin(context, 'Turn off kids mode', 'Type the PIN.');
      if (a == null || !mounted) return;
      setState(() => _kidsSaid = app.stopKids(a) ? '' : 'That PIN didn’t match, so kids mode stays on.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), app = hop.app, dial = app.dial, scan = app.scan;
    if (dial.isEmpty) _editing = false;
    final tubes = app.all.where((c) => c.feeds.any((f) => f.tube)).length;
    final soft = type(16, color: Hue.soft, line: 1.45);
    Widget block(String title, List<Widget> body) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(gutter, 40, gutter, 0),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(title, style: type(23, w: 750, wide: 108, line: 1.05)), const SizedBox(height: 8), ...body],
        ),
      ),
    );
    return CustomScrollView(
      key: const PageStorageKey('mine'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, MediaQuery.paddingOf(context).top + 18, gutter, 16),
            child: Row(
              children: [
                Expanded(child: Text('My dial', style: type(40, w: 820, wide: 112, line: 1.1, tight: -.02))),
                if (dial.isNotEmpty) Pill(_editing ? 'Done' : 'Edit', onTap: () => setState(() => _editing = !_editing)),
              ],
            ),
          ),
        ),
        if (dial.isEmpty)
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: gutter),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: Hue.panel, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No presets yet', style: type(23, w: 750, wide: 108)),
                  const SizedBox(height: 8),
                  Text('Save a channel while you watch it and it takes the next number here.', style: soft),
                  const SizedBox(height: 16),
                  Pill('Fill with ${app.starters.length} to start', hot: true, onTap: app.fillDial),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: gutter),
            sliver: SliverGrid.builder(
              gridDelegate: CardGrid.delegate(MediaQuery.sizeOf(context).width, extra: _editing ? 50 : 30),
              itemCount: dial.length,
              itemBuilder: (context, i) {
                final c = dial[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      children: [
                        ChannelCard(c, key: ValueKey(c.id), caption: !_editing, onTap: () => hop.play(c, 'dial', dial)),
                        Positioned(
                          right: 8,
                          top: 7,
                          child: IgnorePointer(
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 28),
                              height: 28,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: Hue.ground, borderRadius: BorderRadius.circular(8)),
                              child: Text('${i + 1}', style: type(15, w: 800, line: 1)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_editing)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Tap(Ic.prev, label: 'Move ${c.name} earlier', color: Hue.glow, onTap: () => app.moveSaved(c.id, -1)),
                          Tap(Ic.close, label: 'Remove ${c.name}', color: Hue.glow, onTap: () => app.moveSaved(c.id, 0)),
                          Tap(Ic.next, label: 'Move ${c.name} later', color: Hue.glow, onTap: () => app.moveSaved(c.id, 1)),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        SliverToBoxAdapter(child: Rail('Watched lately', app.lately, list: 'lately')),
        block('Only show', [const OnlyShow()]),
        block('Channel scan', [
          Text('Checks every channel from this phone and hides the ones that don’t play here. Wi-Fi is best.', style: soft),
          const SizedBox(height: 8),
          Text(
            scan == null ? 'Not scanned on this phone yet.' : 'Last scanned ${_date(scan.at)}. ${scan.ok.length} answered from here.',
            style: soft,
          ),
          const SizedBox(height: 14),
          Pill('Scan channels', hot: true, onTap: widget.onScan),
          if (app.missing > 0) ...[
            const SizedBox(height: 22),
            Text('${manyChannels(app.missing)} didn’t play when you tried them, so they’re left out for a day, or a week after three tries on different days.', style: soft),
            const SizedBox(height: 12),
            Pill('Try them again', onTap: app.forgive),
          ],
        ]),
        block('When I leave the app', [
          for (final (l, name, note) in const [
            (Leaving.window, 'Keep watching in a small window', 'With the screen off, the sound carries on.'),
            (Leaving.sound, 'Keep the sound on', 'Control it from the lock screen or your headphones.'),
            (Leaving.stop, 'Pause', ''),
          ])
            _Choice(
              name,
              note,
              on: app.leaving == l,
              onTap: () {
                app.setLeaving(l);
                hop.watch.arm();
              },
            ),
          const SizedBox(height: 6),
          Text('YouTube channels always pause, because YouTube’s player isn’t allowed to run in the background.', style: soft),
        ]),
        block('Live pictures', [
          Text('Cards show a real frame from the channel instead of its station card. Each takes up to about 1 MB, with 24 at most per visit and none on mobile data.', style: soft),
          const SizedBox(height: 8),
          MergeSemantics(
            child: InkWell(
              onTap: () => app.setPictures(!app.pictures),
              child: Row(
                children: [
                  Switch(
                    value: app.pictures,
                    onChanged: app.setPictures,
                    activeTrackColor: Hue.glow,
                    activeThumbColor: Hue.ground,
                    inactiveTrackColor: Hue.lift,
                    inactiveThumbColor: Hue.ink,
                    trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Show live pictures', style: type(16, w: 620))),
                ],
              ),
            ),
          ),
        ]),
        block('Kids mode', [
          Text(
            app.kids
                ? 'On. Only kids’ channels show anywhere in channelhop until it’s turned off with the PIN.'
                : 'Shows only kids’ channels everywhere in channelhop, until it’s turned off with a 4-digit PIN.',
            style: soft,
          ),
          if (_kidsSaid.isNotEmpty) ...[const SizedBox(height: 8), Text(_kidsSaid, style: type(16, w: 600, color: Hue.glow, line: 1.4))],
          const SizedBox(height: 14),
          Pill(app.kids ? 'Turn off kids mode' : 'Turn on kids mode', hot: !app.kids, ic: Ic.lock, onTap: () => _kids(app)),
        ]),
        block('Show reminders', [
          Text(
            app.reminders.isEmpty
                ? 'Open a show in the TV guide and choose Remind me. A notification comes a few minutes before it starts.'
                : '${app.reminders.length} set. A notification comes a few minutes before each show starts, and tapping it opens the channel.',
            style: soft,
          ),
          for (final r in app.reminders.toList()..sort((a, b) => a.start.compareTo(b.start)))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('${r.title} · ${r.channel} · ${hm(context, r.start)}', style: type(16, w: 600, line: 1.35)),
            ),
        ]),
        block('Add your own channels', [
          Text('Paste an M3U playlist, or a name and a link on two lines. It stays on this phone.', style: soft),
          const SizedBox(height: 14),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            autocorrect: false,
            keyboardType: TextInputType.multiline,
            cursorColor: Hue.glow,
            style: type(16),
            decoration: InputDecoration(
              hintText: 'My channel\nhttps://example.com/live.m3u8',
              hintStyle: type(16, color: Hue.soft),
              filled: true,
              fillColor: Hue.panel,
              contentPadding: const EdgeInsets.all(16),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Pill(
                'Add to my dial',
                hot: true,
                onTap: () {
                  final n = app.addPlaylist(_text.text, widget.zone);
                  if (n > 0) _text.clear();
                  setState(() => _said = n > 0 ? 'Added $n.' : 'No links found in that text.');
                },
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(_said, style: soft)),
            ],
          ),
        ]),
        block('Where channels come from', [
          Text(
            'iptv-org, an open community list, had ${app.cat.seen} links. channelhop keeps the channels whose stream comes from the broadcaster’s own servers, ${app.cat.channels.length} in all. $tubes of them can play through the broadcaster’s official YouTube live stream.${app.cat.checked.isEmpty ? '' : ' Last tested ${app.cat.checked}.'}',
            style: soft,
          ),
          const SizedBox(height: 8),
          Text('YouTube channels play in YouTube’s own player, under YouTube’s terms and Google’s privacy policy.', style: soft),
          Wrap(
            spacing: 20,
            children: [
              _Link('YouTube’s terms', 'https://www.youtube.com/t/terms'),
              _Link('Google’s privacy policy', 'https://policies.google.com/privacy'),
              _Link('channelhop on the web', 'https://m4roon3d.github.io/channelhop/'),
            ],
          ),
        ]),
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ],
    );
  }

  static String _date(DateTime d) => '${d.day} ${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][d.month - 1]}';
}

class _Link extends StatelessWidget {
  const _Link(this.text, this.url);
  final String text, url;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => openLink(url),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Text(text, style: type(16, w: 600, color: Hue.glow)),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice(this.name, this.note, {required this.on, required this.onTap});
  final String name, note;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: on,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: on ? Hue.glow : Hue.soft, width: on ? 7 : 2),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: type(16, w: 620, line: 1.3)),
                  if (note.isNotEmpty) Text(note, style: type(14, color: Hue.soft, line: 1.35)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Asks for a 4-digit PIN. Null if the question is closed.
Future<String?> askPin(BuildContext context, String title, String say) {
  final t = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Hue.panel,
      title: Text(title, style: type(23, w: 750, wide: 108)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(say, style: type(16, color: Hue.soft, line: 1.4)),
          const SizedBox(height: 14),
          TextField(
            controller: t,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            cursorColor: Hue.glow,
            style: type(28, w: 700).copyWith(letterSpacing: 12),
            decoration: const InputDecoration(counterText: '', filled: true, fillColor: Hue.lift, border: OutlineInputBorder(borderSide: BorderSide.none)),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: type(16, w: 650))),
        TextButton(
          onPressed: () => Navigator.pop(context, t.text),
          child: Text('OK', style: type(16, w: 650, color: Hue.glow)),
        ),
      ],
    ),
  ).then((v) => v != null && RegExp(r'^\d{4}$').hasMatch(v) ? v : null);
}
