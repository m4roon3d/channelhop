import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:channelhop/data.dart';
import 'package:channelhop/tv.dart';
import 'package:channelhop/watch.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// A multicast DNS answer the way a Chromecast sends one, names shortened with pointers.
Uint8List chromecastAnswer() {
  final b = BytesBuilder();
  void name(List<String> parts, {int? then}) {
    for (final p in parts) {
      b
        ..addByte(p.length)
        ..add(utf8.encode(p));
    }
    if (then != null) {
      b.add([0xC0, then]);
    } else {
      b.addByte(0);
    }
  }

  void rr(int type, List<int> data) => b
    ..add([0, type, 0x80, 1, 0, 0, 0, 120, data.length >> 8, data.length & 255])
    ..add(data);

  b.add([0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 3]);
  // _googlecast._tcp.local starts at byte 12
  name(['_googlecast', '_tcp', 'local']);
  final inst = BytesBuilder();
  inst
    ..addByte(19)
    ..add(utf8.encode('Chromecast-abc12345'))
    ..add([0xC0, 12]);
  rr(12, inst.toBytes());
  final instAt = b.length - inst.length;
  // SRV, TXT and A for it
  b.add([0xC0, instAt]);
  final target = [...utf8.encode('\x08abc12345'), 0xC0, 29];
  rr(33, [0, 0, 0, 0, 0x1F, 0x49, ...target]);
  final targetAt = b.length - target.length;
  b.add([0xC0, instAt]);
  final txt = BytesBuilder();
  for (final t in ['id=abc', 'md=Chromecast', 'fn=Living room TV']) {
    txt
      ..addByte(t.length)
      ..add(utf8.encode(t));
  }
  rr(16, txt.toBytes());
  b.add([0xC0, targetAt]);
  rr(1, [192, 168, 1, 40]);
  return b.toBytes();
}

class FakeTv implements TvLink {
  FakeTv(this.tv, {this.plays});
  @override
  final Tv tv;
  final bool Function(String url)? plays;
  final sent = <String>[];
  bool stopped = false;
  final _states = StreamController<TvState>.broadcast();
  @override
  Stream<TvState> get states => _states.stream;
  void say(TvState s) => _states.add(s);

  @override
  Future<void> play(String url, {required String title, required String sub, bool fmp4 = false}) async {
    sent.add(url);
    scheduleMicrotask(() => say(plays?.call(url) ?? true ? TvState.playing : TvState.failed));
  }

  @override
  Future<void> stop() async => stopped = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a cast message survives the trip there and back', () {
    final m = CastMessage('sender-0', 'receiver-0', 'urn:x-cast:com.google.cast.receiver', {'type': 'LAUNCH', 'appId': defaultReceiver, 'requestId': 3});
    final f = m.frame(), n = f[0] << 24 | f[1] << 16 | f[2] << 8 | f[3];
    expect(n, f.length - 4);
    final back = CastMessage.read(Uint8List.sublistView(f, 4));
    expect([back.source, back.target, back.space], ['sender-0', 'receiver-0', 'urn:x-cast:com.google.cast.receiver']);
    expect(back.data['appId'], 'CC1AD845');
  });

  test('a Chromecast answer gives its name, address and port', () {
    final tvs = castAnswers(chromecastAnswer(), '10.0.0.9');
    expect(tvs, hasLength(1));
    expect(tvs.first.name, 'Living room TV');
    expect(tvs.first.host, '192.168.1.40');
    expect(tvs.first.port, 8009);
    expect(tvs.first.cast, isTrue);
    // A broken packet gives nothing rather than an error
    expect(castAnswers(Uint8List.fromList([1, 2, 3]), '10.0.0.9'), isEmpty);
  });

  test('the multicast question asks for a direct answer', () {
    final q = mdnsQuestion('_googlecast._tcp.local');
    expect(q.sublist(q.length - 4), [0, 12, 0x80, 1]);
  });

  test('a smart TV description says where it takes orders', () {
    const xml = '''<?xml version="1.0"?><root><device><friendlyName>[TV] Samsung 7 Series</friendlyName><manufacturer>Samsung Electronics</manufacturer><modelName>UE55</modelName>
<serviceList><service><serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType><controlURL>/rc</controlURL></service>
<service><serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType><controlURL>/upnp/control/AVTransport1</controlURL></service></serviceList></device></root>''';
    final t = dlnaFrom(xml, Uri.parse('http://192.168.1.50:9197/dmr'))!;
    expect(t.name, '[TV] Samsung 7 Series');
    expect(t.control.toString(), 'http://192.168.1.50:9197/upnp/control/AVTransport1');
    expect(t.cast, isFalse);
    expect(dlnaFrom('<root><service><serviceType>ContentDirectory</serviceType></service></root>', Uri.parse('http://x/')), isNull);
    expect(ssdpLocation('HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=1800\r\nLocation: http://192.168.1.50:9197/dmr\r\n\r\n').toString(), 'http://192.168.1.50:9197/dmr');
  });

  test('orders to a smart TV are escaped', () {
    final s = soap('SetAVTransportURI', {'InstanceID': '0', 'CurrentURI': 'https://a.tv/live.m3u8?x=1&y=2', 'CurrentURIMetaData': didl('https://a.tv/live.m3u8?x=1&y=2', 'News & more')});
    expect(s, contains('<CurrentURI>https://a.tv/live.m3u8?x=1&amp;y=2</CurrentURI>'));
    expect(s, contains('News &amp;amp; more'));
    expect(s, isNot(contains('<DIDL-Lite')));
  });

  test('talks to a Google Cast device: connect, open the player, send the stream', () async {
    final dir = Directory.systemTemp.createTempSync('cast');
    final made = await Process.run('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=cast', '-days', '1', '-keyout', '${dir.path}/k.pem', '-out', '${dir.path}/c.pem']).catchError((_) => ProcessResult(0, 1, '', ''));
    if (made.exitCode != 0) return markTestSkipped('openssl is not here');
    final server = await SecureServerSocket.bind(InternetAddress.loopbackIPv4, 0, SecurityContext()..useCertificateChain('${dir.path}/c.pem')..usePrivateKey('${dir.path}/k.pem'));
    final heard = <CastMessage>[];
    server.listen((s) {
      var buf = <int>[];
      void send(String from, String space, Map<String, dynamic> data) => s.add(CastMessage(from, 'sender-0', space, data).frame());
      s.listen((part) {
        buf = [...buf, ...part];
        while (buf.length >= 4) {
          final n = buf[0] << 24 | buf[1] << 16 | buf[2] << 8 | buf[3];
          if (buf.length < 4 + n) return;
          final m = CastMessage.read(Uint8List.fromList(buf.sublist(4, 4 + n)));
          buf = buf.sublist(4 + n);
          heard.add(m);
          final id = m.data['requestId'];
          if (m.data['type'] == 'LAUNCH') {
            send('receiver-0', 'urn:x-cast:com.google.cast.receiver', {
              'type': 'RECEIVER_STATUS',
              'requestId': id,
              'status': {
                'applications': [
                  {'appId': defaultReceiver, 'transportId': 'web-7', 'sessionId': 's-1'},
                ],
              },
            });
          }
          if (m.data['type'] == 'LOAD') {
            send('web-7', 'urn:x-cast:com.google.cast.media', {
              'type': 'MEDIA_STATUS',
              'status': [
                {'playerState': 'PLAYING'},
              ],
            });
          }
        }
      });
    });
    final link = await CastLink.open(Tv.cast('Test TV', '127.0.0.1', port: server.port));
    final playing = link.states.firstWhere((s) => s == TvState.playing);
    await link.play('https://news.example/live.m3u8', title: 'News', sub: 'India, English', fmp4: true);
    await playing.timeout(const Duration(seconds: 5));
    final load = heard.firstWhere((m) => m.data['type'] == 'LOAD');
    expect(load.target, 'web-7');
    expect(load.data['media']['contentId'], 'https://news.example/live.m3u8');
    expect(load.data['media']['streamType'], 'LIVE');
    expect(load.data['media']['hlsVideoSegmentFormat'], 'fmp4');
    expect(heard.where((m) => m.data['type'] == 'CONNECT').map((m) => m.target), containsAll(['receiver-0', 'web-7']));
    await link.stop();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(heard.any((m) => m.data['type'] == 'STOP' && m.data['sessionId'] == 's-1'), isTrue);
    await server.close();
  });

  test('a channel goes to the TV, hops on there, and comes back to the phone', () async {
    final app = await makeApp(), opened = <String>[];
    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));
    // Waits until [done] holds, for slow test machines, then lets the rest settle
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await settle();
      }
      await settle();
    }
    final screen = Tv.cast('Living room TV', '192.168.1.40');
    late FakeTv fake;
    // A channel of its own, so the test doesn't hang on last night's stream results
    final first = Channel({
      'id': 'Two.in',
      'n': 'Two Feeds',
      'c': 'IN',
      'l': ['eng'],
      'g': ['News'],
      'z': 'Asia/Kolkata',
      'w': '',
      's': [
        ['https://one.example/live.m3u8', 720, 0],
        ['https://two.example/live.m3u8', 480, 0],
      ],
    });
    final w = makeWatch(app, opened: opened, connect: (t) async => fake = FakeTv(t, plays: (u) => u != first.feeds.first.url));
    w.play(first);
    await until(() => opened.isNotEmpty);
    expect(opened, isNotEmpty);
    opened.clear();
    expect(await w.castTo(screen), isTrue);
    await until(() => fake.sent.length >= 2 && w.phase == Phase.on);
    // The first feed fails on the TV, so the next one is sent
    expect(fake.sent.length, 2);
    expect(w.phase, Phase.on);
    expect(w.casting, isTrue);
    expect(opened, isEmpty, reason: 'nothing plays on the phone meanwhile');

    // A YouTube-only channel can't be sent, and says how to watch it on the TV instead
    final tube = Channel({
      'id': 'T.in',
      'n': 'Tube News',
      'c': 'IN',
      'l': ['eng'],
      'g': ['News'],
      'z': 'Asia/Kolkata',
      'w': '',
      's': [
        ['yt:UCxxxxxxxxxxxxxxxxxxxxxx|tube|list', 0, 0],
      ],
    });
    w.play(tube);
    await until(() => w.phase == Phase.lost);
    expect(w.phase, Phase.lost);
    expect(w.message, contains('YouTube app'));
    expect(w.link, contains('youtube.com/channel/'));

    // The TV is switched off from its own remote
    w.play(first);
    await until(() => w.phase == Phase.on);
    fake.say(TvState.gone);
    await until(() => !w.casting);
    expect(w.casting, isFalse);
    expect(w.message, contains('Living room TV stopped playing'));

    await w.castTo(screen);
    await until(() => w.phase == Phase.on);
    expect(w.phase, Phase.on);
    opened.clear();
    await w.endCast();
    await until(() => opened.isNotEmpty);
    expect(fake.stopped, isTrue);
    expect(w.casting, isFalse);
    expect(opened, isNotEmpty, reason: 'it plays on the phone again');
  });
}
