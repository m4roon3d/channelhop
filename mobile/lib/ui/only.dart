import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../state.dart';
import 'bits.dart';

/// "Only show": the languages and countries to list, chosen in My dial.
class OnlyShow extends StatelessWidget {
  const OnlyShow({super.key});

  @override
  Widget build(BuildContext context) {
    final app = Hop.of(context).app, soft = type(16, color: Hue.soft, line: 1.45);
    String names(Set<String> s, String Function(String) name, String none) {
      if (s.isEmpty) return none;
      final l = [for (final k in s) name(k)]..sort();
      return l.length > 4 ? '${l.take(3).join(', ')} and ${l.length - 3} more' : l.join(', ');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pick languages or countries and every list shows only those channels. Your presets always show.', style: soft),
        const SizedBox(height: 6),
        _Line('Languages', names(app.onlyLangs, app.tongue, 'Any language'), onTap: () => pickLanguages(context)),
        _Line('Countries', names(app.onlyLands, app.countryName, 'Any country'), onTap: () => pickCountries(context)),
        if (app.narrowed) ...[
          const SizedBox(height: 8),
          Text('${manyChannels(app.all.where((c) => !c.own && app.alive(c)).length)} listed out of ${thousands(app.playing)} that play here.', style: soft),
          const SizedBox(height: 12),
          Pill(
            'Show everything',
            onTap: () => app.setOnly(langs: {}, lands: {}),
          ),
        ],
      ],
    );
  }
}

Future<void> pickLanguages(BuildContext context) async {
  final app = Hop.of(context).app, n = app.playable((c) => c.langs);
  final picked = await pickMany(context, 'Languages', [for (final e in n.entries) (e.key, app.tongue(e.key), app.world.native[e.key]?.$1 ?? '', e.value)], app.onlyLangs);
  if (picked != null) app.setOnly(langs: picked);
}

Future<void> pickCountries(BuildContext context) async {
  final app = Hop.of(context).app, n = app.playable((c) => [c.country]);
  final picked = await pickMany(context, 'Countries', [for (final e in n.entries) (e.key, app.countryName(e.key), '', e.value)], app.onlyLands, home: app.home);
  if (picked != null) app.setOnly(lands: picked);
}

class _Line extends StatelessWidget {
  const _Line(this.title, this.value, {required this.onTap});
  final String title, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: type(16, w: 620, line: 1.3)),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: type(14, color: Hue.glow, line: 1.35),
                  ),
                ],
              ),
            ),
            const IcView(Ic.next, color: Hue.soft),
          ],
        ),
      ),
    ),
  );
}

/// Ticks any number of (key, name, own name, channels), most channels first, with a box to narrow them.
/// Null when closed without saving.
Future<Set<String>?> pickMany(BuildContext context, String title, List<(String, String, String, int)> items, Set<String> on, {String home = ''}) {
  items.sort((a, b) => (b.$1 == home ? 1 : 0) - (a.$1 == home ? 1 : 0) != 0 ? (b.$1 == home ? 1 : 0) - (a.$1 == home ? 1 : 0) : b.$4 - a.$4);
  return showModalBottomSheet<Set<String>>(
    context: context,
    backgroundColor: Hue.panel,
    isScrollControlled: true,
    constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height * .86),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (context) => _Picker(title, items, {...on}),
  );
}

class _Picker extends StatefulWidget {
  const _Picker(this.title, this.items, this.on);
  final String title;
  final List<(String, String, String, int)> items;
  final Set<String> on;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = fold(_q.trim());
    // Ticked ones stay at the top while narrowing
    final shown = [
      for (final i in widget.items)
        if (widget.on.contains(i.$1)) i,
      for (final i in widget.items)
        if (!widget.on.contains(i.$1) && (q.isEmpty || fold('${i.$2} ${i.$3}').contains(q))) i,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 10, 10, 4),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: type(23, w: 750, wide: 108))),
                  Tap(Ic.close, label: 'Close without changing', onTap: () => Navigator.pop(context)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 6),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                autocorrect: false,
                cursorColor: Hue.glow,
                style: type(16),
                decoration: InputDecoration(
                  hintText: 'Find a ${widget.title == 'Languages' ? 'language' : 'country'}',
                  hintStyle: type(16, color: Hue.soft),
                  filled: true,
                  fillColor: Hue.lift,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final (key, name, own, n) = shown[i];
                  final on = widget.on.contains(key);
                  return CheckboxListTile(
                    value: on,
                    onChanged: (v) => setState(() => v == true ? widget.on.add(key) : widget.on.remove(key)),
                    activeColor: Hue.glow,
                    checkColor: Hue.ground,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: const EdgeInsets.symmetric(horizontal: gutter - 8),
                    title: Text(own.isEmpty || fold(own) == fold(name) ? name : '$name  ·  $own', style: type(16, w: 600, color: on ? Hue.glow : Hue.ink)),
                    secondary: Text('$n', style: type(15, color: Hue.soft)),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 10),
              child: Row(
                children: [
                  Pill('Any', onTap: () => setState(widget.on.clear)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Pill(widget.on.isEmpty ? 'Show all' : 'Show ${widget.on.length} only', hot: true, onTap: () => Navigator.pop(context, widget.on)),
                    ),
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
