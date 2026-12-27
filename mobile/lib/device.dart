import 'package:flutter/services.dart';

/// What to do when the app is left while something is playing.
enum Leaving { window, sound, stop }

/// The few things that need Android itself.
class Device {
  static const _ch = MethodChannel('channelhop/device');

  /// The small window opened or closed. [closed] means it was dismissed, not expanded.
  void Function(bool on, bool closed)? onWindow;

  /// A channelhop://watch/ID link was opened.
  void Function(String id)? onLink;

  Future<T?> _ask<T>(String m, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String> start() async {
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'window') onWindow?.call(c.arguments['on'] as bool, c.arguments['closed'] as bool);
      if (c.method == 'link') onLink?.call(c.arguments as String);
    });
    return await _ask<String>('launch') ?? '';
  }

  /// Time zone name, and the country the phone's network is in.
  Future<(String, String)> place() async => (await _ask<String>('zone') ?? '', (await _ask<String>('country') ?? '').toUpperCase());
  Future<bool> metered() async => await _ask<bool>('metered') ?? false;

  /// A TV, or a Fire TV stick: no touch screen, only a remote.
  Future<bool> isTv() async => await _ask<bool>('tv') ?? false;
  Future<void> awake(bool on) => _ask<void>('awake', on);
  Future<void> allowNotifications() => _ask<void>('notifications');

  /// Lets Android shrink the picture into a small window when the app is left.
  Future<void> armWindow(bool on, {int w = 16, int h = 9}) => _ask<void>('arm', {'on': on, 'w': w, 'h': h});
  Future<bool> openWindow() async => await _ask<bool>('shrink') ?? false;

  /// Lets the app hear answers sent to everyone on the Wi-Fi, while it looks for TVs.
  Future<void> hearAll(bool on) => _ask<void>('multicast', on);

  /// Sets an alarm that shows a notification a few minutes before a show, which opens its channel when tapped.
  Future<void> remind({required int key, required String id, required String title, required String text, required DateTime at}) =>
      _ask<void>('remind', {'key': key, 'id': id, 'title': title, 'text': text, 'at': at.millisecondsSinceEpoch});
  Future<void> forget(int key) => _ask<void>('forget', key);

  /// Reads the first picture out of a saved piece of video and writes it as a JPEG.
  Future<bool> firstPicture(String from, String to) async => await _ask<bool>('picture', {'from': from, 'to': to}) ?? false;
}
