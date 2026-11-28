import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';

import '../storage/app_storage.dart';

/// A stable id for this install, sent as `device_id` on FCM registration, login, and
/// logout — the backend uses it to know which device a push token or session belongs to.
///
/// On iOS this is Apple's own `identifierForVendor` (stable per vendor per device).
/// On Android it is NOT `device_info_plus`'s `androidInfo.id` — that field is
/// `Build.ID`, the OS build string, identical on every device running the same build,
/// not a per-device id. Using it let two unrelated users on the same Android build
/// collide in the backend's device-based account matching (fixed 2026-11-28). Instead
/// we generate a random id ourselves the first time the app runs and keep it in local
/// storage for as long as the app stays installed.
class DeviceId {
  DeviceId._();

  static String? _cached;

  static Future<String> get() async {
    if (_cached != null) return _cached!;

    if (Platform.isIOS) {
      try {
        final id = (await DeviceInfoPlugin().iosInfo).identifierForVendor;
        if (id != null && id.isNotEmpty) return _cached = id;
      } catch (_) {
        // falls through to the generated id below
      }
    }

    final stored = AppStorage.installDeviceId;
    if (stored != null && stored.isNotEmpty) return _cached = stored;

    final generated = _generate();
    await AppStorage.setInstallDeviceId(generated);
    return _cached = generated;
  }

  static String _generate() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant
    String hex(int i) => bytes[i].toRadixString(16).padLeft(2, '0');
    final h = List.generate(16, hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
