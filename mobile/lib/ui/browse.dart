import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../idents.dart';
import '../listings.dart';
import '../look.dart';
import '../state.dart';
import 'bits.dart';
import 'guide.dart';
import 'series.dart';

/// Search, then every genre, language and country.
class BrowseView extends StatefulWidget {
  const BrowseView({super.key, required this.focus});
  final FocusNode focus;
  @override
  State<BrowseView> createState() => _BrowseViewState();
}

class _BrowseViewState extends State<BrowseView> {
  static final _text = TextEditingController();
  String _asked = '';
  Future<List<(String, Listing)>>? _shows;

  @override
  Widget build(BuildContext context) {
    final hop = Hop.of(context), q = _text.text.trim(), hits = q.isEmpty ? const <Channel>[] : hop.app.find(q);
    // Shows on now and over the next days, for the countries of your channels
    if (q != _asked) {
      _asked = q;
      final app = hop.app, lands = {app.home, for (final c in app.dial) c.country, for (final c in app.lately) c.country}.where((x) => x.isNotEmpty);
      _shows = q.length < 3 ? null : app.listings?.find(q, lands, DateTime.now(), limit: 12);
    }
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 8),
            child: TextField(
              controller: _text,
              focusNode: widget.focus,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              autocorrect: false,
              cursorColor: Hue.glow,
              style: type(17),
              decoration: InputDecoration(
                hintText: 'Channel, country, language',
                hintStyle: type(17, color: Hue.soft),
                filled: true,
                fillColor: Hue.panel,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 16, right: 10),
                  child: IcView(Ic.search, color: Hue.soft),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 50, minHeight: 24),
                suffixIcon: q.isEmpty
                    ? null
                    : Tap(
                        Ic.close,
                        label: 'Clear',
                        color: Hue.soft,
                        onTap: () => setState(_text.clear),
                      ),
              ),
            ),
          ),
          Expanded(
            child: q.isEmpty
                ? const _Shelves()
                : FutureBuilder<List<(String, Listing)>>(
                    future: _shows,
                    builder: (context, got) {
                      final shows = [for (final (id, s) in got.data ?? const <(String, Listing)>[]) if (hop.app.by(id) case final c? when hop.app.alive(c)) (c, s)];
                      if (hits.isEmpty && shows.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(gutter),
                          child: Text('Nothing matches “$q”. Try a country, a language, or part of a channel name.', style: type(17, color: Hue.soft, line: 1.45)),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: hits.length + (shows.isEmpty ? 0 : shows.length + 1),
                        itemBuilder: (context, i) {
                          if (i < hits.length) {
                            return SizedBox(
                              height: ChannelLine.height,
                              child: ChannelLine(
                                hits[i],
                                on: hits[i] == hop.watch.cur,
                                onTap: () {
                                  widget.focus.unfocus();
                                  hop.play(hits[i], 'list', hits);
                                },
                              ),
                            );
                          }
                          if (i == hits.length) return const Heading('On TV', top: 22);
                          final (c, s) = shows[i - hits.length - 1];
                          return ShowRow(c, s);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Shelves extends StatelessWidget {
  const _Shelves();

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, genres = app.count((c) => c.genres), lands = app.count((c) => c.own ? const [] : [c.country]), topics = app.count((c) => c.topics);
    final langs = app.count((c) => c.langs).entries.toList()..sort((a, b) => b.value - a.value);
    final regions = <String, List<String>>{};
    for (final c in lands.keys) {
      (regions[app.cat.countries[c]?.$2 ?? 'Elsewhere'] ??= []).add(c);
    }
    final order = regions.keys.toList()..sort((a, b) => regions[b]!.length - regions[a]!.length);
    final rows = <Widget Function()>[
      if (app.seriesShelf.isNotEmpty) () => const SeriesRail(top: 8),
      () => Heading('Genres', top: app.seriesShelf.isEmpty ? 8 : 34),
      () => Pairs(gap: 10, line: 10, [for (final g in genreNames) if (genres[g] != null) _GenreTile(g, genres[g]!)]),
      if (topics.isNotEmpty) ...[
        () => const Heading('Topics'),
        () => Pairs(gap: 10, line: 10, [for (final t in topicParents.keys) if (topics[t] != null) _GenreTile(t, topics[t]!, topic: true)]),
      ],
      () => const Heading('Languages'),
      for (var i = 0; i < langs.length; i += 2) () => Pairs([for (final e in langs.skip(i).take(2)) LanguageRow(e.key, e.value, size: 20)]),
      () => const Heading('Countries'),
      for (final r in order) ...[
        () => Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 4),
          child: Text(r, style: type(16, w: 650, color: Hue.soft)),
        ),
        for (final c in regions[r]!..sort((a, b) => app.countryName(a).compareTo(app.countryName(b)))) () => _CountryRow(c, lands[c]!),
      ],
    ];
    return ListView.builder(
      key: const PageStorageKey('browse'),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: rows.length,
      itemBuilder: (context, i) => rows[i](),
    );
  }
}

class _GenreTile extends StatelessWidget {
  const _GenreTile(this.genre, this.count, {this.topic = false});
  final String genre;
  final int count;

  /// A topic, like Food, drawn in its genre's pattern.
  final bool topic;

  @override
  Widget build(BuildContext context) {
    final art = topic ? GenreArt(topicParents[genre] ?? 'General', topicParents.keys.toList().indexOf(genre) + 1, genre) : GenreArt(genre);
    return Semantics(
      button: true,
      label: '$genre, $count channels',
      excludeSemantics: true,
      child: Press(
        onTap: () => Hop.of(context).app.go(Spot('set', {topic ? 'topic' : 'genre': genre})),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: CustomPaint(
            painter: art,
            child: Container(
              height: 104,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  genre.contains(' ')
                      ? Text(genre, maxLines: 2, style: type(20, w: 800, wide: 104, color: art.tint.letters, line: 1))
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(genre, style: type(20, w: 800, wide: 104, color: art.tint.letters, line: 1)),
                        ),
                  const Spacer(),
                  Text('$count', style: type(15, w: 650, color: art.tint.letters)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountryRow extends StatelessWidget {
  const _CountryRow(this.code, this.count);
  final String code;
  final int count;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, three = app.fromCountry(code).take(3).toList();
    return Semantics(
      button: true,
      label: '${app.countryName(code)}, $count channels',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => app.go(Spot('set', {'country': code})),
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: gutter),
          child: Row(
            children: [
              SizedBox(
                width: 84,
                height: 36,
                child: Stack(
                  children: [
                    for (final (i, c) in three.indexed.toList().reversed)
                      Positioned(
                        left: i * 10,
                        top: 0,
                        width: 64,
                        height: 36,
                        child: Transform.scale(
                          scale: 1 - i * .12,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Hue.ground, width: 1.5, strokeAlign: BorderSide.strokeAlignOutside),
                            ),
                            child: Pic(c, live: false, radius: 5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(app.countryName(code), maxLines: 1, overflow: TextOverflow.ellipsis, style: type(16, w: 640)),
              ),
              Text('$count', style: type(15, w: 500, color: Hue.soft)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One genre, country, language or part of the day, with filters to narrow it.
class SetView extends StatelessWidget {
  const SetView(this.filters, {super.key});
  final Map<String, String> filters;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, main = filters.keys.first, v = filters[main]!, found = app.matching(filters), list = app.spread(found);
    final genres = app.count((c) => c.genres.where((g) => g != 'General'), found).entries.toList()..sort((a, b) => b.value - a.value);
    final part = main == 'time' ? partsOfDay.firstWhere((p) => p.key == v) : null;
    final art = main == 'topic'
        ? GenreArt(topicParents[v] ?? 'General', topicParents.keys.toList().indexOf(v) + 1, v)
        : GenreArt(main == 'genre' ? v : genres.firstOrNull?.key ?? 'General', main == 'genre' ? null : 0);
    final ink = part == null ? art.tint.letters : Color(part.ink), own = main == 'lang' ? app.world.native[v]?.$1 : null, title = own ?? app.label(main, v);
    final places = {for (final c in found) c.country}.length, named = own != null && fold(own) != fold(app.tongue(v)) ? '${app.tongue(v)}, ' : '';
    final say = found.isEmpty
        ? 'No channels'
        : main == 'country'
        ? '${manyChannels(found.length)}, ${app.clock(found.first.zone)} there now'
        : '$named${manyChannels(found.length)} in ${manyCountries(places)}';
    final shut = main == 'country' && filters.length == 1 ? [for (final c in app.all) if (c.country == v && app.locked(c)) c] : const <Channel>[];
    final top = MediaQuery.paddingOf(context).top;
    return CustomScrollView(
      key: PageStorageKey('set-$main-$v'),
      slivers: [
        SliverToBoxAdapter(
          child: CustomPaint(
            painter: part == null ? art : _PartSky(part),
            child: Container(
              constraints: BoxConstraints(minHeight: 214 + top),
              padding: EdgeInsets.fromLTRB(8, top + 10, gutter, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tap(Ic.prev, label: 'Back', color: ink, onTap: app.back),
                  const SizedBox(height: 40),
                  Padding(
                    padding: const EdgeInsets.only(left: gutter - 8),
                    child: Semantics(
                      header: true,
                      child: Text(title, style: type((MediaQuery.sizeOf(context).width * .11).clamp(38, 60), w: 830, wide: 112, color: ink, line: 1.05, tight: -.02)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(left: gutter - 8),
                    child: Text(say, style: type(17, w: 620, color: part == null ? ink : Color(part.under), line: 1.3)),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 70,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(gutter, 13, gutter, 13),
              children: [
                for (final k in const ['genre', 'country', 'lang'])
                  if (k != main) _Chip(k, filters),
              ],
            ),
          ),
        ),
        if (found.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 20),
              child: Text(
                filters.length > 1 ? 'No channels match both. Remove a filter to see more.' : 'None of these play from where you are right now.',
                style: type(17, color: Hue.soft, line: 1.45),
              ),
            ),
          )
        else
          CardGrid(list, list: 'list'),
        if (shut.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 28, gutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${shut.length} more from $title only ${shut.length == 1 ? 'opens' : 'open'} to viewers there. ${shut.length == 1 ? 'Its' : 'Their'} own site may still have something to watch.',
                    style: type(16, color: Hue.soft, line: 1.45),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 18,
                    children: [
                      for (final c in shut)
                        InkWell(
                          onTap: c.hasSite ? () => openLink(c.site) : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(c.name, style: type(16, w: 600, color: c.hasSite ? Hue.glow : Hue.soft)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 30)),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.kind, this.filters);
  final String kind;
  final Map<String, String> filters;

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, v = filters[kind], any = const {'genre': 'Any genre', 'country': 'Any country', 'lang': 'Any language'}[kind]!;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: v == null ? Hue.panel : Hue.ink,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () async {
            final rest = {...filters}..remove(kind), from = app.matching(rest);
            final n = app.count((c) => switch (kind) { 'genre' => c.genres, 'country' => c.own ? const [] : [c.country], _ => c.langs }, from);
            final names = n.keys.toList()..sort((a, b) => app.label(kind, a).compareTo(app.label(kind, b)));
            final pick = await choose(context, any.replaceFirst('Any', 'Choose a'), [(any, '${from.length}', v == null, ''), for (final k in names) (app.label(kind, k), '${n[k]}', k == v, k)]);
            if (pick != null) app.refine(pick.isEmpty ? rest : {...rest, kind: pick});
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(v == null ? any : app.label(kind, v), style: type(15, w: 620, color: v == null ? Hue.ink : Hue.ground)),
          ),
        ),
      ),
    );
  }
}

class _PartSky extends CustomPainter {
  _PartSky(this.p);
  final PartOfDay p;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.clipRect(Offset.zero & s);
    canvas.drawRect(Offset.zero & s, Paint()..color = Color(p.sky));
    canvas.drawCircle(Offset(s.width - 80, s.height * .72 - 60 + p.top * .9), 40, Paint()..color = Color(p.orb));
    canvas.drawRect(Rect.fromLTWH(0, s.height * .72, s.width, s.height), Paint()..color = Color(p.earth));
  }

  @override
  bool shouldRepaint(_PartSky old) => old.p != p;
}
