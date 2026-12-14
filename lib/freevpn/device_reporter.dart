import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend_client.dart';
import 'device_fingerprint.dart';

/// Device info for the admin console. The raw stable id stays on the
/// device; only its SHA256 fingerprint is reported, so the backend
/// can bind the account to this device for reinstall restore.
class FreeVpnDeviceReporter {
  FreeVpnDeviceReporter({FreeVpnDeviceFingerprint? fingerprint})
    : _fingerprint = fingerprint ?? FreeVpnDeviceFingerprint.shared;

  final FreeVpnDeviceFingerprint _fingerprint;

  static const _deviceIdKey = 'freevpn.device_id';

  Map<String, Object?>? _cachedBase;
  bool _reporting = false;

  Future<String> deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final created = _newUuidV4();
    await prefs.setString(_deviceIdKey, created);
    return created;
  }

  Future<void> report(FreeVpnBackendClient client) async {
    if (_reporting) {
      return;
    }
    _reporting = true;
    try {
      final body = await _collect();
      await client.reportDevice(body);
    } catch (_) {
    } finally {
      _reporting = false;
    }
  }

  Future<Map<String, Object?>> _collect() async {
    final base = _cachedBase ??= await _collectBase();
    return {...base, 'local_ip': await _localIp()};
  }

  Future<Map<String, Object?>> _collectBase() async {
    final id = await deviceId();
    var platform = Platform.operatingSystem;
    var deviceName = '';
    var serial = id;
    var model = '';
    var osVersion = '';
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        platform = 'android';
        final info = await plugin.androidInfo;
        model = info.model.trim();
        deviceName = info.name.trim();
        if (deviceName.isEmpty) {
          final manufacturer = info.manufacturer.trim();
          deviceName =
              manufacturer.isEmpty ||
                  model.toLowerCase().startsWith(manufacturer.toLowerCase())
              ? model
              : '$manufacturer $model';
        }
        osVersion =
            'Android ${info.version.release} (SDK ${info.version.sdkInt})';
      } else if (Platform.isWindows) {
        platform = 'windows';
        final info = await plugin.windowsInfo;
        deviceName = info.computerName.trim();
        model = info.productName.trim();
        if (info.deviceId.trim().isNotEmpty) {
          serial = info.deviceId.trim();
        }
        final display = info.displayVersion.trim();
        osVersion = [
          if (model.isNotEmpty) model,
          if (display.isNotEmpty) display,
          '(build ${info.buildNumber})',
        ].join(' ');
      }
    } catch (_) {}
    if (deviceName.isEmpty) {
      try {
        deviceName = Platform.localHostname;
      } catch (_) {}
    }
    var appVersion = '';
    try {
      final package = await PackageInfo.fromPlatform();
      appVersion = package.buildNumber.isEmpty
          ? package.version
          : '${package.version}+${package.buildNumber}';
    } catch (_) {}
    final fingerprint = await _fingerprint.fingerprint();
    return {
      'device_id': id,
      'device_fingerprint': ?fingerprint,
      'platform': platform,
      'device_name': deviceName,
      'serial': serial,
      'model': model,
      'os_version': osVersion,
      'app_version': appVersion,
    };
  }

  Future<String> _localIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      ).timeout(const Duration(seconds: 2));
      final candidates = <({int score, String address})>[];
      for (final interface in interfaces) {
        final name = interface.name.toLowerCase();
        final virtual =
            name.contains('tun') ||
            name.contains('tap') ||
            name.contains('vpn') ||
            name.contains('wintun') ||
            name.contains('clash') ||
            name.contains('meta');
        for (final address in interface.addresses) {
          final rank = _privateRank(address.address);
          if (rank == null) {
            continue;
          }
          candidates.add((
            score: rank + (virtual ? 10 : 0),
            address: address.address,
          ));
        }
      }
      if (candidates.isEmpty) {
        return '';
      }
      candidates.sort((a, b) => a.score.compareTo(b.score));
      return candidates.first.address;
    } catch (_) {
      return '';
    }
  }

  static int? _privateRank(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) {
      return null;
    }
    final octets = parts.map(int.tryParse).toList();
    if (octets.any((octet) => octet == null || octet < 0 || octet > 255)) {
      return null;
    }
    final a = octets[0]!;
    final b = octets[1]!;
    if (a == 192 && b == 168) return 0;
    if (a == 10) return 1;
    if (a == 172 && b >= 16 && b <= 31) return 2;
    return null;
  }

  static String _newUuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
