import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A screen across the room that can take a channel: a Chromecast or a TV with Google Cast built in,
/// or a smart TV that plays what it is sent over the home network (DLNA).
class Tv {
  Tv.cast(this.name, this.host, {this.port = 8009, this.model = ''}) : control = null;
  Tv.dlna(this.name, this.host, Uri this.control, {this.model = ''}) : port = control.port;

  final String name, host, model;
  final int port;

  /// Where a DLNA TV takes its orders. Null for Google Cast.
  final Uri? control;

  bool get cast => control == null;
  String get id => '${cast ? 'cast' : 'dlna'}:$host:$port';
  String get kind => cast ? 'Google Cast' : 'Smart TV';

  @override
  bool operator ==(Object other) => other is Tv && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// What the TV says it is doing with the channel it was sent.
enum TvState { starting, playing, failed, gone }

/// An open line to one TV.
abstract class TvLink {
  Tv get tv;
  Stream<TvState> get states;
  Future<void> play(String url, {required String title, required String sub, bool fmp4 = false});

  /// Stops the picture on the TV and hangs up.
  Future<void> stop();
  static Future<TvLink> open(Tv tv) async => tv.cast ? await CastLink.open(tv) : DlnaLink(tv);
}

// ---- finding TVs ----

/// Looks for TVs on this Wi-Fi for [time], reporting each one once as it answers.
Stream<Tv> findTvs({Duration time = const Duration(seconds: 5)}) {
  final out = StreamController<Tv>();
  final seen = <String>{}, sockets = <RawDatagramSocket>[];
  void found(Tv t) {
    if (seen.add(t.id) && !out.isClosed) out.add(t);
  }

  Future<void> run() async {
    await Future.wait([_castSearch(found, sockets), _dlnaSearch(found, sockets)]);
    await Future<void>.delayed(time);
    for (final s in sockets) {
      s.close();
    }
    await out.close();
  }

  out.onListen = () => unawaited(run());
  out.onCancel = () {
    for (final s in sockets) {
      s.close();
    }
  };
  return out.stream;
}

final _mdnsGroup = InternetAddress('224.0.0.251'), _ssdpGroup = InternetAddress('239.255.255.250');

/// Asks for Google Cast devices over multicast DNS. Asked from an ordinary port, devices answer straight back
/// to it; a second socket on the shared port also hears answers sent to everyone.
Future<void> _castSearch(void Function(Tv) found, List<RawDatagramSocket> sockets) async {
  final ask = mdnsQuestion('_googlecast._tcp.local');
  Future<void> listen(RawDatagramSocket s) async {
    sockets.add(s);
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = s.receive();
      if (d == null) return;
      for (final t in castAnswers(d.data, d.address.address)) {
        found(t);
      }
    });
  }

  try {
    final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    await listen(s);
    for (final wait in const [0, 700, 1800]) {
      Timer(Duration(milliseconds: wait), () {
        try {
          s.send(ask, _mdnsGroup, 5353);
        } catch (_) {}
      });
    }
  } catch (_) {}
  try {
    final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 5353, reuseAddress: true, reusePort: !Platform.isWindows);
    s.joinMulticast(_mdnsGroup);
    await listen(s);
  } catch (_) {
    // Another app holds the port, or the network refuses it: the first socket still works
  }
}

/// A multicast DNS question for [name]'s PTR records, asking for a direct reply.
Uint8List mdnsQuestion(String name) {
  final b = BytesBuilder()..add([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
  for (final part in name.split('.')) {
    final p = utf8.encode(part);
    b
      ..addByte(p.length)
      ..add(p);
  }
  b.add([0, 0, 12, 0x80, 1]);
  return b.toBytes();
}

/// Reads a multicast DNS answer and returns the Google Cast devices in it.
/// [from] is the sender's address, used when the answer leaves out its own.
List<Tv> castAnswers(Uint8List p, String from) {
  final ptr = <String>[], srv = <String, (int, String)>{}, txt = <String, Map<String, String>>{}, ip = <String, String>{};
  try {
    var o = 12;
    final qd = _u16(p, 4), rr = _u16(p, 6) + _u16(p, 8) + _u16(p, 10);
    for (var i = 0; i < qd; i++) {
      o = _name(p, o).$2 + 4;
    }
    for (var i = 0; i < rr; i++) {
      final (name, at) = _name(p, o);
      final type = _u16(p, at), len = _u16(p, at + 8), d = at + 10;
      o = d + len;
      if (o > p.length) break;
      switch (type) {
        case 12:
          if (name.toLowerCase().startsWith('_googlecast._tcp')) ptr.add(_name(p, d).$1);
        case 33:
          srv[name] = (_u16(p, d + 4), _name(p, d + 6).$1);
        case 16:
          final m = <String, String>{};
          for (var k = d; k < d + len;) {
            final n = p[k], s = utf8.decode(p.sublist(k + 1, k + 1 + n), allowMalformed: true), eq = s.indexOf('=');
            if (eq > 0) m[s.substring(0, eq)] = s.substring(eq + 1);
            k += 1 + n;
          }
          txt[name] = m;
        case 1:
          if (len == 4) ip[name] = p.sublist(d, d + 4).join('.');
      }
    }
  } catch (_) {
    // A broken packet: keep whatever was read before the break
  }
  return [
    for (final inst in {...ptr, ...srv.keys.where((k) => k.toLowerCase().contains('_googlecast'))})
      Tv.cast(txt[inst]?['fn'] ?? inst.split('._googlecast').first, ip[srv[inst]?.$2] ?? from, port: srv[inst]?.$1 ?? 8009, model: txt[inst]?['md'] ?? ''),
  ];
}

int _u16(Uint8List p, int o) => p[o] << 8 | p[o + 1];

/// A name in a DNS packet, following pointers, and where the bytes after it start.
(String, int) _name(Uint8List p, int o) {
  final parts = <String>[];
  var end = -1, jumps = 0;
  while (o < p.length) {
    final n = p[o];
    if (n == 0) {
      o++;
      break;
    }
    if (n & 0xC0 == 0xC0) {
      if (end < 0) end = o + 2;
      o = (n & 0x3F) << 8 | p[o + 1];
      if (++jumps > 20) break;
      continue;
    }
    parts.add(utf8.decode(p.sublist(o + 1, o + 1 + n), allowMalformed: true));
    o += 1 + n;
  }
  return (parts.join('.'), end < 0 ? o : end);
}

/// Asks smart TVs that take pictures sent over the home network (UPnP AV) to say where they are.
Future<void> _dlnaSearch(void Function(Tv) found, List<RawDatagramSocket> sockets) async {
  try {
    final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    sockets.add(s);
    final asked = <String>{};
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = s.receive();
      if (d == null) return;
      final at = ssdpLocation(utf8.decode(d.data, allowMalformed: true));
      if (at == null || !asked.add(at.toString())) return;
      dlnaDescribe(at).then((t) {
        if (t != null) found(t);
      }).ignore();
    });
    final ask = utf8.encode('M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 2\r\nST: urn:schemas-upnp-org:service:AVTransport:1\r\n\r\n');
    for (final wait in const [0, 900]) {
      Timer(Duration(milliseconds: wait), () {
        try {
          s.send(ask, _ssdpGroup, 1900);
        } catch (_) {}
      });
    }
  } catch (_) {}
}

/// The LOCATION line of an SSDP answer.
Uri? ssdpLocation(String text) {
  final m = RegExp(r'^location:\s*(\S+)', caseSensitive: false, multiLine: true).firstMatch(text);
  return m == null ? null : Uri.tryParse(m[1]!);
}

final _http = HttpClient()..connectionTimeout = const Duration(seconds: 4);

/// Reads a TV's description and finds where it takes play and stop orders.
Future<Tv?> dlnaDescribe(Uri at) async {
  try {
    final q = await _http.getUrl(at);
    final r = await q.close().timeout(const Duration(seconds: 5));
    final xml = await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 5));
    return dlnaFrom(xml, at);
  } catch (_) {
    return null;
  }
}

String _tag(String xml, String name) => _unxml(RegExp('<(?:\\w+:)?$name>([^<]*)</', caseSensitive: false).firstMatch(xml)?[1]?.trim() ?? '');
String _unxml(String s) => s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll('&amp;', '&');

/// The TV a UPnP description belongs to, if it can play what it's sent.
Tv? dlnaFrom(String xml, Uri at) {
  final service = RegExp(r'<service>(.*?)</service>', dotAll: true).allMatches(xml).map((m) => m[1]!).where((s) => s.contains('AVTransport')).firstOrNull;
  if (service == null) return null;
  final control = _tag(service, 'controlURL');
  if (control.isEmpty) return null;
  final base = _tag(xml, 'URLBase');
  final url = (base.isEmpty ? at : Uri.parse(base)).resolve(control);
  final name = _tag(xml, 'friendlyName');
  return Tv.dlna(name.isEmpty ? at.host : name, url.host, url, model: [_tag(xml, 'manufacturer'), _tag(xml, 'modelName')].where((x) => x.isNotEmpty).join(' '));
}

// ---- Google Cast ----

/// One CastV2 message: who it is from and to, which conversation, and its JSON.
class CastMessage {
  CastMessage(this.source, this.target, this.space, this.data);
  final String source, target, space;
  final Map<String, dynamic> data;

  /// The protocol buffer the device expects, after a four-byte length.
  Uint8List frame() {
    final b = BytesBuilder();
    void varint(int v) {
      while (v > 0x7F) {
        b.addByte(v & 0x7F | 0x80);
        v >>= 7;
      }
      b.addByte(v);
    }

    void text(int field, String s) {
      final x = utf8.encode(s);
      b.addByte(field << 3 | 2);
      varint(x.length);
      b.add(x);
    }

    b.add([0x08, 0]);
    text(2, source);
    text(3, target);
    text(4, space);
    b.add([0x28, 0]);
    text(6, jsonEncode(data));
    final body = b.toBytes(), n = body.length;
    return Uint8List.fromList([n >> 24 & 255, n >> 16 & 255, n >> 8 & 255, n & 255, ...body]);
  }

  /// Reads one message body (without its length). Binary messages come back with empty data.
  static CastMessage read(Uint8List p) {
    final s = <int, String>{};
    var o = 0;
    int varint() {
      var v = 0, shift = 0;
      while (true) {
        final x = p[o++];
        v |= (x & 0x7F) << shift;
        if (x & 0x80 == 0) return v;
        shift += 7;
      }
    }

    while (o < p.length) {
      final key = varint(), field = key >> 3, kind = key & 7;
      if (kind == 0) {
        varint();
      } else if (kind == 2) {
        final n = varint();
        s[field] = utf8.decode(p.sublist(o, o + n), allowMalformed: true);
        o += n;
      } else {
        break;
      }
    }
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(s[6] ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    return CastMessage(s[2] ?? '', s[3] ?? '', s[4] ?? '', data);
  }
}

const _conn = 'urn:x-cast:com.google.cast.tp.connection', _beat = 'urn:x-cast:com.google.cast.tp.heartbeat', _recv = 'urn:x-cast:com.google.cast.receiver', _media = 'urn:x-cast:com.google.cast.media';

/// Google's own player on the TV, which plays the stream it's given.
const defaultReceiver = 'CC1AD845';

/// Talks to a Google Cast device on its encrypted port, the way the Chrome sender does.
class CastLink implements TvLink {
  CastLink._(this.tv, this._socket) {
    _socket.listen(_read, onError: (_) => _end(), onDone: _end, cancelOnError: true);
    _say(_conn, 'receiver-0', {'type': 'CONNECT'});
    _beatT = Timer.periodic(const Duration(seconds: 5), (_) => _say(_beat, 'receiver-0', {'type': 'PING'}));
  }

  static Future<CastLink> open(Tv tv) async => CastLink._(tv, await SecureSocket.connect(tv.host, tv.port, onBadCertificate: (_) => true, timeout: const Duration(seconds: 6)));

  @override
  final Tv tv;
  final SecureSocket _socket;
  final _states = StreamController<TvState>.broadcast();
  @override
  Stream<TvState> get states => _states.stream;
  Timer? _beatT;
  var _buf = Uint8List(0);
  int _ask = 1;
  String? _transport, _session;
  final _waiting = <int, Completer<Map<String, dynamic>>>{};
  bool _over = false, _seenPlay = false;

  void _say(String space, String to, Map<String, dynamic> data) {
    if (_over) return;
    try {
      _socket.add(CastMessage('sender-0', to, space, data).frame());
    } catch (_) {
      _end();
    }
  }

  Future<Map<String, dynamic>> _request(String space, String to, Map<String, dynamic> data) {
    final id = _ask++, c = Completer<Map<String, dynamic>>();
    _waiting[id] = c;
    _say(space, to, {...data, 'requestId': id});
    return c.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () {
        _waiting.remove(id);
        throw TimeoutException('No answer from ${tv.name}');
      },
    );
  }

  void _read(Uint8List part) {
    _buf = Uint8List.fromList([..._buf, ...part]);
    while (_buf.length >= 4) {
      final n = _buf[0] << 24 | _buf[1] << 16 | _buf[2] << 8 | _buf[3];
      if (_buf.length < 4 + n) return;
      final m = CastMessage.read(Uint8List.sublistView(_buf, 4, 4 + n));
      _buf = Uint8List.fromList(_buf.sublist(4 + n));
      _heard(m);
    }
  }

  void _heard(CastMessage m) {
    final d = m.data, type = d['type'];
    if (m.space == _beat && type == 'PING') return _say(_beat, m.source, {'type': 'PONG'});
    if (m.space == _conn && type == 'CLOSE' && m.source == 'receiver-0') return _end();
    final id = (d['requestId'] as num?)?.toInt() ?? 0;
    if (id > 0) _waiting.remove(id)?.complete(d);
    if (type == 'RECEIVER_STATUS' && _session != null) {
      final apps = (d['status']?['applications'] as List?) ?? const [];
      // Someone else took the TV over, or it was switched off from its own remote
      if (!apps.any((a) => a is Map && a['sessionId'] == _session)) _gone();
    }
    if (m.space != _media) return;
    if (type == 'LOAD_FAILED' || type == 'LOAD_CANCELLED' || type == 'INVALID_REQUEST') return _states.add(TvState.failed);
    if (type != 'MEDIA_STATUS') return;
    for (final s in (d['status'] as List?) ?? const []) {
      if (s is! Map) continue;
      final p = s['playerState'];
      if (p == 'PLAYING') {
        _seenPlay = true;
        _states.add(TvState.playing);
      } else if (p == 'BUFFERING' && !_seenPlay) {
        _states.add(TvState.starting);
      } else if (p == 'IDLE' && (s['idleReason'] == 'ERROR' || s['idleReason'] == 'FINISHED')) {
        _states.add(TvState.failed);
      }
    }
  }

  void _gone() {
    if (!_states.isClosed) _states.add(TvState.gone);
    _end();
  }

  void _end() {
    if (_over) return;
    _over = true;
    _beatT?.cancel();
    for (final c in _waiting.values) {
      if (!c.isCompleted) c.completeError(const SocketException('The TV hung up'));
    }
    _waiting.clear();
    if (!_states.isClosed) {
      _states.add(TvState.gone);
      unawaited(_states.close());
    }
    _socket.destroy();
  }

  Future<void> _launch() async {
    if (_transport != null) return;
    final d = await _request(_recv, 'receiver-0', {'type': 'LAUNCH', 'appId': defaultReceiver});
    final app = ((d['status']?['applications'] as List?) ?? const []).whereType<Map>().where((a) => a['appId'] == defaultReceiver).firstOrNull;
    if (app == null) throw const SocketException('The TV would not open its player');
    _transport = app['transportId'] as String;
    _session = app['sessionId'] as String?;
    _say(_conn, _transport!, {'type': 'CONNECT'});
  }

  @override
  Future<void> play(String url, {required String title, required String sub, bool fmp4 = false}) async {
    _seenPlay = false;
    _states.add(TvState.starting);
    await _launch();
    _say(_media, _transport!, {
      'type': 'LOAD',
      'requestId': _ask++,
      'autoplay': true,
      'media': {
        'contentId': url,
        'contentUrl': url,
        'streamType': 'LIVE',
        'contentType': 'application/x-mpegURL',
        if (fmp4) 'hlsVideoSegmentFormat': 'fmp4',
        if (fmp4) 'hlsSegmentFormat': 'fmp4',
        'metadata': {'metadataType': 0, 'title': title, 'subtitle': sub},
      },
    });
  }

  @override
  Future<void> stop() async {
    if (_session != null && !_over) {
      _say(_recv, 'receiver-0', {'type': 'STOP', 'sessionId': _session, 'requestId': _ask++});
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    _end();
  }
}

// ---- DLNA ----

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// The description of a live stream that DLNA TVs read before playing it.
String didl(String url, String title) =>
    '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
    '<item id="0" parentID="-1" restricted="1"><dc:title>${_esc(title)}</dc:title><upnp:class>object.item.videoItem.videoBroadcast</upnp:class>'
    '<res protocolInfo="http-get:*:application/vnd.apple.mpegurl:*">${_esc(url)}</res></item></DIDL-Lite>';

/// One order to a DLNA TV, as SOAP.
String soap(String action, Map<String, String> args) =>
    '<?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
    '<s:Body><u:$action xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">${args.entries.map((e) => '<${e.key}>${_esc(e.value)}</${e.key}>').join()}</u:$action></s:Body></s:Envelope>';

/// Sends a stream to a smart TV over UPnP AV, then asks now and then how it's going.
class DlnaLink implements TvLink {
  DlnaLink(this.tv);
  @override
  final Tv tv;
  final _states = StreamController<TvState>.broadcast();
  @override
  Stream<TvState> get states => _states.stream;
  Timer? _poll;
  int _turn = 0;

  Future<String> _order(String action, Map<String, String> args) async {
    final q = await _http.postUrl(tv.control!);
    q.headers
      ..set('Content-Type', 'text/xml; charset="utf-8"')
      ..set('SOAPACTION', '"urn:schemas-upnp-org:service:AVTransport:1#$action"');
    q.add(utf8.encode(soap(action, args)));
    final r = await q.close().timeout(const Duration(seconds: 8));
    final body = await r.transform(utf8.decoder).join();
    if (r.statusCode != 200) throw HttpException('$action refused: ${r.statusCode}');
    return body;
  }

  @override
  Future<void> play(String url, {required String title, required String sub, bool fmp4 = false}) async {
    final me = ++_turn;
    _poll?.cancel();
    _states.add(TvState.starting);
    try {
      try {
        await _order('Stop', {'InstanceID': '0'});
      } catch (_) {}
      await _order('SetAVTransportURI', {'InstanceID': '0', 'CurrentURI': url, 'CurrentURIMetaData': didl(url, title)});
      await _order('Play', {'InstanceID': '0', 'Speed': '1'});
    } catch (_) {
      if (me == _turn) _states.add(TvState.failed);
      return;
    }
    var waited = 0, played = false;
    _poll = Timer.periodic(const Duration(seconds: 3), (t) async {
      waited += 3;
      try {
        final s = _tag(await _order('GetTransportInfo', {'InstanceID': '0'}), 'CurrentTransportState');
        if (me != _turn) return;
        if (s == 'PLAYING') {
          if (!played) _states.add(TvState.playing);
          played = true;
        } else if (s == 'STOPPED' || s == 'NO_MEDIA_PRESENT') {
          if (played || waited > 12) {
            t.cancel();
            _states.add(played ? TvState.gone : TvState.failed);
          }
        }
        if (!played && waited > 30) {
          t.cancel();
          _states.add(TvState.failed);
        }
      } catch (_) {
        if (waited > 30 && !played) {
          t.cancel();
          _states.add(TvState.failed);
        }
      }
    });
  }

  @override
  Future<void> stop() async {
    _turn++;
    _poll?.cancel();
    try {
      await _order('Stop', {'InstanceID': '0'});
    } catch (_) {}
    if (!_states.isClosed) await _states.close();
  }
}
