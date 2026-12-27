import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../listings.dart';
import '../look.dart';
import 'bits.dart';

/// The full guide: channels down, time across, a day at a time, and a search for shows.
class GuideView extends StatefulWidget {
  const GuideView({super.key});
  @override
  State<GuideView> createState() => _GuideViewState();
}

class _GuideViewState extends State<GuideView> {
  static const px = 3.4, rowH = 64.0, rulerH = 36.0;
  static String _who = '';
  static int _day = 0;
  static final _q = TextEditingController();

  final _h = ScrollController(), _ruler = ScrollController(), _v = ScrollController(), _labels = ScrollController();
  GuideIndex? _idx;
  bool _loading = true, _none = false;
  List<Channel> _rows = [];
  Map<String, List<Listing>> _data = {};
  List<(Channel, Listing)> _found = [];
  int _without = 0, _turn = 0;
  Timer? _typing;
  DateTime _from = DateTime.now();

  @override
  void initState() {
    super.initState();
    _h.addListener(() {
      if (_ruler.hasClients) _ruler.jumpTo(_h.offset.clamp(0, _ruler.position.maxScrollExtent));
    });
    _v.addListener(() {
      if (_labels.hasClients) _labels.jumpTo(_v.offset.clamp(0, _labels.position.maxScrollExtent));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [_h, _ruler, _v, _labels]) {
      c.dispose();
    }
    _typing?.cancel();
    super.dispose();
  }

  List<(String, String)> _choices() {
    final app = Hop.of(context).app, idx = _idx;
    if (idx == null) return [];
    return [
      if (app.dial.any((c) => idx.cover.containsKey(c.country))) ('dial', 'My dial'),
      if (idx.cover.containsKey(app.home)) (app.home, app.countryName(app.home)),
      for (final cc in idx.cover.keys.where((c) => c != app.home && app.cat.countries.containsKey(c)).toList()..sort((a, b) => app.countryName(a).compareTo(app.countryName(b)))) (cc, app.countryName(cc)),
    ];
  }

  List<DateTime> get _days {
    final t = DateTime.now(), last = _idx?.last ?? t, out = <DateTime>[];
    for (var d = DateTime(t.year, t.month, t.day); d.isBefore(last) && out.length < 8; d = DateTime(d.year, d.month, d.day + 1)) {
      out.add(d);
    }
    return out;
  }

  Future<void> _load() async {
    final app = Hop.of(context).app, me = ++_turn;
    setState(() => _loading = true);
    _idx = await app.listings?.load();
    if (!mounted || me != _turn) return;
    final ch = _choices();
    if (_idx == null || ch.isEmpty) {
      return setState(() {
        _loading = false;
        _none = true;
      });
    }
    if (!ch.any((x) => x.$1 == _who)) _who = ch.first.$1;
    final days = _days;
    _day = _day.clamp(0, days.length - 1);
    _from = days[_day];
    if (_q.text.trim().length >= 2) return _find();
    final cs = (_who == 'dial' ? app.dial : app.all.where((c) => c.country == _who)).where(app.alive).toList();
    final data = await app.listings!.shows(cs, _from, _from.add(const Duration(days: 1)));
    if (!mounted || me != _turn) return;
    final rows = [for (final c in cs) if (data[c.id]?.isNotEmpty ?? false) c];
    if (_who != 'dial') rows.sort((a, b) => a.local == b.local ? app.number(a) - app.number(b) : (a.local ? 1 : -1));
    setState(() {
      _data = data;
      _rows = rows;
      _without = cs.length - rows.length;
      _loading = _none = false;
      _found = [];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_h.hasClients) return;
      final now = DateTime.now(), at = now.isAfter(_from) && now.isBefore(_from.add(const Duration(days: 1))) ? now : _from.add(const Duration(hours: 19));
      _h.jumpTo(((at.difference(_from).inMinutes - 30) * px).clamp(0, _h.position.maxScrollExtent));
      if (_v.hasClients) _v.jumpTo(0);
    });
  }

  Future<void> _find() async {
    final app = Hop.of(context).app, me = ++_turn, q = _q.text.trim();
    final lands = _who == 'dial' ? {app.home, for (final c in app.dial) c.country, for (final c in app.lately) c.country}.where((x) => x.isNotEmpty) : [_who];
    final r = await app.listings!.find(q, lands, DateTime.now());
    if (!mounted || me != _turn) return;
    setState(() {
      _found = [for (final (id, s) in r) if (app.by(id) case final c? when app.alive(c)) (c, s)];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, choices = _choices(), name = choices.where((x) => x.$1 == _who).firstOrNull?.$2 ?? '', days = _idx == null ? <DateTime>[] : _days;
    final searching = _q.text.trim().length >= 2;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 10),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(header: true, child: Text('TV guide', style: type(36, w: 820, wide: 112, tight: -.02, line: 1))),
                ),
                if (choices.length > 1)
                  Pill(
                    '$name ▾',
                    onTap: () async {
                      final k = await choose(context, 'Channels', [for (final (k, n) in choices) (n, k == 'dial' ? '' : '${_idx!.cover[k]} with listings', k == _who, k)]);
                      if (k != null) {
                        _who = k;
                        unawaited(_load());
                      }
                    },
                  ),
              ],
            ),
          ),
          if (days.isNotEmpty)
            SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 4),
                children: [
                  for (final (i, d) in days.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Material(
                        color: i == _day ? Hue.ink : Hue.panel,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            _day = i;
                            unawaited(_load());
                          },
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 84),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.centerLeft,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(dayName(d), style: type(15, w: 650, color: i == _day ? Hue.ground : Hue.ink, line: 1.2)),
                                Text(MaterialLocalizations.of(context).formatShortMonthDay(d), style: type(13, color: i == _day ? Hue.panel : Hue.soft, line: 1.2)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (!_none)
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 10),
              child: TextField(
                controller: _q,
                onChanged: (_) {
                  _typing?.cancel();
                  _typing = Timer(const Duration(milliseconds: 300), () => unawaited(_load()));
                  setState(() {});
                },
                textInputAction: TextInputAction.search,
                autocorrect: false,
                cursorColor: Hue.glow,
                style: type(16),
                decoration: InputDecoration(
                  hintText: 'Find a show',
                  hintStyle: type(16, color: Hue.soft),
                  filled: true,
                  fillColor: Hue.panel,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  prefixIcon: const Padding(padding: EdgeInsets.only(left: 14, right: 8), child: IcView(Ic.search, color: Hue.soft)),
                  prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 24),
                  suffixIcon: _q.text.isEmpty
                      ? null
                      : Tap(
                          Ic.close,
                          label: 'Clear',
                          color: Hue.soft,
                          onTap: () {
                            _q.clear();
                            unawaited(_load());
                          },
                        ),
                ),
              ),
            ),
          Expanded(
            child: _none
                ? Padding(
                    padding: const EdgeInsets.all(gutter),
                    child: Text(app.listings == null ? 'The TV guide isn’t available here.' : 'The TV guide isn’t ready yet. Pull down on Home for the newest listings, or try again later.', style: type(17, color: Hue.soft, line: 1.45)),
                  )
                : _loading && _rows.isEmpty && _found.isEmpty
                ? const Center(child: CircularProgressIndicator(color: Hue.glow))
                : searching
                ? _results()
                : _grid(),
          ),
        ],
      ),
    );
  }

  Widget _results() {
    if (_found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(gutter),
        child: Text(_loading ? '' : 'No show called “${_q.text.trim()}” in the guide over the next days.', style: type(17, color: Hue.soft, line: 1.45)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: _found.length,
      itemBuilder: (context, i) => ShowRow(_found[i].$1, _found[i].$2),
    );
  }

  Widget _grid() {
    if (_rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(gutter),
        child: Text('None of these channels publishes a schedule for this day.', style: type(17, color: Hue.soft, line: 1.45)),
      );
    }
    const width = 1440 * px, label = 112.0;
    final now = DateTime.now(), nowX = now.difference(_from).inMinutes * px;
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: label,
                child: Column(
                  children: [
                    const SizedBox(height: rulerH),
                    Expanded(
                      child: ListView.builder(
                        controller: _labels,
                        physics: const NeverScrollableScrollPhysics(),
                        itemExtent: rowH,
                        itemCount: _rows.length,
                        itemBuilder: (context, i) {
                          final c = _rows[i];
                          return Semantics(
                            button: true,
                            label: 'Watch ${c.name}',
                            excludeSemantics: true,
                            child: InkWell(
                              onTap: () => Hop.of(context).play(c, 'list', _rows),
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(gutter - 6, 6, 8, 6),
                                decoration: const BoxDecoration(
                                  color: Hue.deep,
                                  border: Border(bottom: BorderSide(color: Hue.panel), right: BorderSide(color: Hue.lift)),
                                ),
                                alignment: Alignment.centerLeft,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${Hop.of(context).app.number(c)}', style: type(12, color: Hue.soft, line: 1.15)),
                                    Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: type(14, w: 680, line: 1.15)),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: rulerH,
                      child: SingleChildScrollView(
                        controller: _ruler,
                        scrollDirection: Axis.horizontal,
                        physics: const NeverScrollableScrollPhysics(),
                        child: SizedBox(
                          width: width,
                          child: Stack(
                            children: [
                              for (var m = 0; m < 1440; m += 30)
                                Positioned(
                                  left: m * px,
                                  top: 8,
                                  child: Container(
                                    padding: const EdgeInsets.only(left: 6),
                                    decoration: const BoxDecoration(border: Border(left: BorderSide(color: Hue.lift))),
                                    child: Text(hm(context, _from.add(Duration(minutes: m))), style: type(13, w: 600, color: Hue.soft)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _h,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: width,
                          child: ListView.builder(
                            controller: _v,
                            itemExtent: rowH,
                            itemCount: _rows.length,
                            itemBuilder: (context, i) => _Row(_rows[i], _data[_rows[i].id]!, _from, px, nowX >= 0 && nowX <= width ? nowX : null, _rows),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_without > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
            child: Text('${manyChannels(_without)} more here ${_without == 1 ? 'publishes' : 'publish'} no schedule.', style: type(14, color: Hue.soft)),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.c, this.shows, this.from, this.px, this.nowX, this.rows);
  final Channel c;
  final List<Listing> shows;
  final DateTime from;
  final double px;
  final double? nowX;
  final List<Channel> rows;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, now = DateTime.now(), end = 1440 * px;
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Hue.panel))),
      child: Stack(
        children: [
          for (final s in shows)
            if (_place(s) case (final x, final w) when w > 2)
              Positioned(
                left: x,
                width: w,
                top: 3,
                height: rowHeight - 7,
                child: Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Material(
                    color: s.onAt(now) ? Hue.lift : Hue.panel,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => showListing(context, c, s, from: rows),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 6, 6, 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            left: s.onAt(now) ? const BorderSide(color: Color(0xFFFF5A76), width: 3) : BorderSide.none,
                            bottom: app.reminded(c.id, s.start) ? const BorderSide(color: Hue.glow, width: 3) : BorderSide.none,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, w: 650, line: 1.2)),
                            Text([hm(context, s.start), if (s.episode.isNotEmpty) s.episode].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(12, color: Hue.soft, line: 1.2)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          if (nowX case final x?) Positioned(left: x, top: 0, bottom: 0, width: 2, child: const IgnorePointer(child: ColoredBox(color: Color(0xFFFF5A76)))),
          // The right end of the day
          Positioned(left: end - 1, top: 0, bottom: 0, width: 1, child: const ColoredBox(color: Hue.lift)),
        ],
      ),
    );
  }

  static const rowHeight = 64.0;

  (double, double) _place(Listing s) {
    final a = s.start.difference(from).inMinutes * px, b = s.end.difference(from).inMinutes * px, x = a.clamp(0, 1440 * px).toDouble();
    return (x, b.clamp(0, 1440 * px).toDouble() - x);
  }
}

/// Today, Tomorrow, then the day's name.
String dayName(DateTime d) {
  final t = DateTime.now(), a = DateTime(t.year, t.month, t.day), b = DateTime(d.year, d.month, d.day), n = b.difference(a).inHours ~/ 24;
  return switch (n) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ => const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][b.weekday - 1],
  };
}

/// One show in a list of search results.
class ShowRow extends StatelessWidget {
  const ShowRow(this.c, this.s, {super.key});
  final Channel c;
  final Listing s;

  @override
  Widget build(BuildContext context) {
    final on = s.onAt(DateTime.now());
    return InkWell(
      onTap: () => showListing(context, c, s),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Hue.panel))),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              child: Text('${dayName(s.start.toLocal())}\n${hm(context, s.start)}', style: type(13, color: Hue.soft, line: 1.3)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(16, w: 680, line: 1.25)),
                  Text([c.name, if (s.episode.isNotEmpty) s.episode].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(14, color: Hue.soft, line: 1.3)),
                ],
              ),
            ),
            if (on) Text('On now', style: type(13, w: 700, color: const Color(0xFFFF5A76))),
          ],
        ),
      ),
    );
  }
}

/// A show's details, with Watch, and Remind me for one still to come.
Future<void> showListing(BuildContext context, Channel c, Listing s, {List<Channel>? from}) {
  final hop = Hop.of(context), app = hop.app;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Hue.panel,
    isScrollControlled: true,
    constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * .8),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (context) => ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final now = DateTime.now(), on = s.onAt(now), soon = s.start.isAfter(now), set = app.reminded(c.id, s.start);
        void watch() {
          Navigator.pop(context);
          hop.play(c, 'list', from ?? [c]);
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(gutter, 10, 10, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(s.title, style: type(23, w: 750, wide: 106, line: 1.15)),
                      ),
                    ),
                    Tap(Ic.close, label: 'Close', onTap: () => Navigator.pop(context)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 6),
                      Text('${c.name} · ${dayName(s.start.toLocal())}, ${hm(context, s.start)} to ${hm(context, s.end)}${on ? ' · On now' : ''}', style: type(15, color: Hue.soft, line: 1.4)),
                      if (s.episode.isNotEmpty || s.kind.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text([s.episode, s.kind].where((x) => x.isNotEmpty).join(' · '), style: type(15, w: 600, line: 1.4)),
                      ],
                      const SizedBox(height: 10),
                      FutureBuilder<String>(
                        future: app.listings?.about(c, s) ?? Future.value(''),
                        builder: (context, a) => Text(
                          a.connectionState != ConnectionState.done ? '' : (a.data?.isNotEmpty ?? false) ? a.data! : 'No description from the broadcaster.',
                          style: type(15, color: const Color(0xFFDFE5FF), line: 1.5),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (soon) ...[
                            Pill(set ? 'Reminder set' : 'Remind me', hot: !set, ic: Ic.bell, onTap: () => app.toggleReminder(c, s)),
                            Pill('Watch channel', onTap: watch),
                          ] else
                            Pill(on ? 'Watch now' : 'Watch channel', hot: true, ic: Ic.play, onTap: watch),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
