import 'package:channelhop/state.dart';
import 'package:channelhop/ui/live.dart';
import 'package:channelhop/ui/shell.dart';
import 'package:channelhop/ui/tube.dart';
import 'package:channelhop/watch.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  setUpAll(() => TubeView.enabled = false);

  Future<(AppState, Watch)> boot(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 844) * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final app = await tester.runAsync(makeApp) as AppState, w = makeWatch(app);
    await tester.pumpWidget(ChannelhopApp(app: app, watch: w, pictures: w.pictures));
    await tester.pump();
    return (app, w);
  }

  Future<void> rest(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester, Watch w) async {
    w.stop();
    await tester.pumpWidget(const SizedBox());
    w.dispose();
    await tester.pump(const Duration(seconds: 45));
  }

  testWidgets('down shrinks, sideways hops, up fills the screen', (tester) async {
    final (app, w) = await boot(tester);
    final row = app.starters.where((c) => !c.feeds.any((f) => f.tube)).take(3).toList();
    app.go(const Spot('set', {'genre': 'Music'}));
    app.line('list', row);
    w.play(row[0]);
    app.go(const Spot('live'));
    await rest(tester);

    await tester.drag(find.byType(Stage), const Offset(-150, 4));
    await rest(tester);
    expect(w.cur, row[1]);
    await tester.drag(find.byType(Stage), const Offset(150, 4));
    await rest(tester);
    expect(w.cur, row[0]);

    // A short pull springs back
    await tester.timedDrag(find.byType(Stage), const Offset(0, 50), const Duration(seconds: 1));
    await rest(tester);
    expect(app.page.view, 'live');
    expect(tester.getTopLeft(find.byType(Stage)).dy, 0);

    await tester.timedDrag(find.byType(Stage), const Offset(0, 260), const Duration(milliseconds: 500));
    await rest(tester);
    expect(app.page.filters, {'genre': 'Music'});
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(w.playing, isTrue);

    await tester.drag(find.byType(MiniPlayer), const Offset(0, -80));
    await rest(tester);
    expect(app.page.view, 'live');
    await tester.drag(find.byType(Stage), const Offset(0, -120));
    await rest(tester);
    expect(w.full, isTrue);
    await tester.drag(find.byType(Stage), const Offset(0, 150));
    await rest(tester);
    expect(w.full, isFalse);
    expect(app.page.view, 'live');

    await tester.tap(find.bySemanticsLabel('Shrink to mini player'));
    await rest(tester);
    await tester.drag(find.byType(MiniPlayer), const Offset(0, 90));
    await rest(tester);
    expect(w.cur, isNull);
    await close(tester, w);
  });

  testWidgets('a YouTube channel shrinks without starting again', (tester) async {
    final (app, w) = await boot(tester);
    final c = app.fromCountry('IN').firstWhere((c) => app.ranked(c).first.tube);
    w.play(c);
    app.go(const Spot('live'));
    w.tubeOn();
    await rest(tester);
    final before = tester.state(find.byType(TubeView));
    await tester.timedDrag(find.byType(Stage), const Offset(0, 260), const Duration(milliseconds: 500));
    await rest(tester);
    expect(app.page.view, 'home');
    expect(tester.state(find.byType(TubeView)), same(before));
    final size = tester.getSize(find.byType(TubeView));
    expect(size.height, greaterThanOrEqualTo(200));
    expect(size.width, greaterThanOrEqualTo(200));
    expect(w.phase, Phase.on);
    app.go(const Spot('browse'));
    await rest(tester);
    expect(tester.state(find.byType(TubeView)), same(before));
    await tester.tap(find.bySemanticsLabel('Open player'));
    await rest(tester);
    expect(tester.state(find.byType(TubeView)), same(before));
    await close(tester, w);
  });
}
