import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../tv.dart';
import '../watch.dart';
import 'bits.dart';

/// Lists the TVs on this Wi-Fi and sends the channel to the one picked.
Future<void> castSheet(BuildContext context, Watch w) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: Hue.panel,
  isScrollControlled: true,
  constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * .76),
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
  builder: (context) => _CastSheet(w),
);

class _CastSheet extends StatefulWidget {
  const _CastSheet(this.w);
  final Watch w;
  @override
  State<_CastSheet> createState() => _CastSheetState();
}

class _CastSheetState extends State<_CastSheet> {
  final _tvs = <Tv>[];
  StreamSubscription<Tv>? _find;
  bool _looking = true, _failed = false;
  Tv? _joining;

  @override
  void initState() {
    super.initState();
    _look();
  }

  void _look() {
    _find?.cancel();
    widget.w.device.hearAll(true).ignore();
    setState(() {
      _looking = true;
      _failed = false;
    });
    _find = findTvs().listen(
      (t) => setState(() => _tvs.add(t)),
      onDone: () {
        widget.w.device.hearAll(false).ignore();
        if (mounted) setState(() => _looking = false);
      },
    );
  }

  @override
  void dispose() {
    _find?.cancel();
    widget.w.device.hearAll(false).ignore();
    super.dispose();
  }

  Future<void> _pick(Tv t) async {
    setState(() {
      _joining = t;
      _failed = false;
    });
    final ok = await widget.w.castTo(t);
    if (!mounted) return;
    if (ok) return Navigator.pop(context);
    setState(() {
      _joining = null;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w, on = w.tv?.tv, c = w.cur, onlyTube = c != null && c.feeds.isNotEmpty && c.feeds.every((f) => f.tube);
    Widget row(String name, String note, {VoidCallback? onTap, bool lit = false, Widget? end}) => InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 8),
        child: Row(
          children: [
            IcView(Ic.cast, color: lit ? Hue.glow : Hue.ink),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: type(17, w: 650, color: lit ? Hue.glow : Hue.ink)),
                  if (note.isNotEmpty) Text(note, style: type(14, color: Hue.soft, line: 1.35)),
                ],
              ),
            ),
            ?end,
          ],
        ),
      ),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 10, 10, 4),
            child: Row(
              children: [
                Expanded(child: Text(on == null ? 'Watch on a TV' : 'Playing on ${on.name}', style: type(23, w: 750, wide: 108))),
                Tap(Ic.close, label: 'Close', onTap: () => Navigator.pop(context)),
              ],
            ),
          ),
          if (onlyTube)
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${c.name} plays in YouTube’s own player, which can’t be sent from here. The YouTube app can cast it.', style: type(15, color: Hue.soft, line: 1.4)),
                  InkWell(
                    onTap: () => openLink(c.feeds.first.tubeLive),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text('Open in YouTube', style: type(15, w: 650, color: Hue.glow)),
                    ),
                  ),
                ],
              ),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 14),
              children: [
                if (on != null)
                  row(
                    'Stop casting',
                    'Watch here on the phone again',
                    onTap: () {
                      Navigator.pop(context);
                      w.endCast().ignore();
                    },
                  ),
                for (final t in _tvs)
                  if (t != on)
                    row(
                      t.name,
                      _joining == t ? 'Connecting' : [t.kind, if (t.model.isNotEmpty && !t.name.contains(t.model)) t.model].join(', '),
                      lit: _joining == t,
                      onTap: _joining == null ? () => _pick(t) : null,
                    ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
                  child: _looking
                      ? Row(
                          children: [
                            const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Hue.glow)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text('Looking for TVs on this Wi-Fi', style: type(15, color: Hue.soft)),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _failed
                                  ? 'That TV didn’t answer. Check it’s switched on, then try again.'
                                  : _tvs.isEmpty
                                  ? 'No TVs found. The phone and the TV need to be on the same Wi-Fi, and the TV switched on.'
                                  : 'Works with Chromecast, TVs with Google Cast built in, and many smart TVs. Some smart TVs can’t play live channels.',
                              style: type(15, color: Hue.soft, line: 1.4),
                            ),
                            InkWell(
                              onTap: _look,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Text('Look again', style: type(15, w: 650, color: Hue.glow)),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
