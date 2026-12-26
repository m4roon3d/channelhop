import 'package:channelhop/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the guide finds what is on now and next', () {
    // Built at 12:00 UTC on Dec 26, 2026, which is 29,971,440 minutes after 1970
    final g = Guide.parse('{"at":29971440,"from":{},"ch":{"NHKWorldJapan.jp":[[-15,30,"News Line"],[15,25,"Japanology"],[90,30,"Late"]],"X.in":[[0,60,"Film"]]}}');
    final at = DateTime.utc(2026, 12, 26, 12, 5);
    final (now, next) = g.at('NHKWorldJapan.jp', at)!;
    expect(now.title, 'News Line');
    expect(now.end, DateTime.utc(2026, 12, 26, 12, 15));
    expect(next!.title, 'Japanology');
    // A gap of over five minutes means the next one isn't straight after
    expect(g.at('NHKWorldJapan.jp', DateTime.utc(2026, 12, 26, 12, 30))!.$2, isNull);
    expect(g.at('NHKWorldJapan.jp', DateTime.utc(2026, 12, 26, 12, 45)), isNull);
    expect(g.at('Nobody.xx', at), isNull);
  });

  test('a channel with listings shows what is on', () async {
    final app = await makeApp(at: DateTime.utc(2026, 12, 26, 12, 5)), c = app.all.first;
    expect(app.onNow(c), isNull);
    app.setGuide(Guide.parse('{"at":29971440,"ch":{"${c.id}":[[0,30,"Morning show"]]}}'));
    expect(app.onNow(c)!.$1.title, 'Morning show');
  });

  test('a list is told apart by when it was tested', () {
    expect(listStamp('[\n{"meta":1,"seen":12769,"kept":6255,"checked":"2026-12-26T17:20Z","borrowed":5358,"langs":{'), '"2026-12-26T17:20Z"');
    expect(listStamp('[\n{"meta":1,"seen":1,"kept":1,"checked":null,"langs":{'), 'null');
    expect(listStamp('[\n{"meta":1,"seen":1'), isNull);
  });
}
