// Runs the app's own channel scan from this computer: dart run tool/scan_here.dart
// Shows how many channels open without a browser's rules in the way.
import 'dart:io';

import 'package:channelhop/data.dart';
import 'package:channelhop/scan.dart';

Future<void> main() async {
  final cat = Catalogue.parse(File('assets/channels.json').readAsStringSync()), t = Stopwatch()..start();
  final r = (await Scan().run(cat.channels, (_, _, _, _) {}))!;
  final closed = [for (final c in cat.channels) if (c.feeds.any((f) => f.mark == 2) && !c.feeds.any((f) => f.mark == 1)) c];
  stdout.writeln('${r.ok.length} of ${cat.channels.length} channels answered in ${t.elapsed.inSeconds} s; list tested ${cat.checked}');
  stdout.writeln('Only shut to websites: ${closed.length}, of which ${closed.where((c) => r.ok.containsKey(c.id)).length} open here');
  stdout.writeln([for (final c in closed) '${c.id} ${r.ok.containsKey(c.id) ? 'open' : 'no'}'].join('\n'));
  exit(0);
}
