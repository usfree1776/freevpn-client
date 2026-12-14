import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:flutter/services.dart';
import 'package:win32_registry/win32_registry.dart';

/// SHA256 hex of `platform:id`; the raw id never leaves the device.
String freeVpnFingerprintFor(String platform, String id) =>
    sha256.convert(utf8.encode('$platform:$id')).toString();

/// The well-known broken ANDROID_ID shared by many old devices; using
/// it would merge unrelated users into one account.
const _brokenAndroidId = '9774d56d682e549c';

String? sanitizeFreeVpnAndroidId(String? value) {
  final id = value?.trim().toLowerCase() ?? '';
  if (id.isEmpty || id == _brokenAndroidId) {
    return null;
  }
  return id;
}

const _deviceChannel = MethodChannel('$packageName/device');

/// Stable per-device fingerprint so a reinstall finds its account:
/// Android ANDROID_ID (survives uninstall for the same signing key),
/// Windows MachineGuid from the registry, hostname as last resort on
/// Windows only. Null when no stable id exists; callers then simply
/// omit the fingerprint and keep the old behaviour.
class FreeVpnDeviceFingerprint {
  FreeVpnDeviceFingerprint({Future<String?> Function()? resolve})
    : _resolve = resolve ?? _resolvePlatformId;

  static final shared = FreeVpnDeviceFingerprint();

  final Future<String?> Function() _resolve;
  Future<String?>? _cached;

  Future<String?> fingerprint() => _cached ??= _compute();

  Future<String?> _compute() async {
    try {
      final resolved = await _resolve();
      if (resolved == null || resolved.isEmpty) {
        return null;
      }
      final separator = resolved.indexOf(':');
      if (separator <= 0 || separator == resolved.length - 1) {
        return null;
      }
      return freeVpnFingerprintFor(
        resolved.substring(0, separator),
        resolved.substring(separator + 1),
      );
    } catch (_) {
      return null;
    }
  }

  /// Returns `platform:id`, or null when this platform has no stable id.
  static Future<String?> _resolvePlatformId() async {
    if (Platform.isAndroid) {
      final androidId = sanitizeFreeVpnAndroidId(
        await _deviceChannel.invokeMethod<String>('androidId'),
      );
      return androidId == null ? null : 'android:$androidId';
    }
    if (Platform.isWindows) {
      final machineGuid = _windowsMachineGuid();
      if (machineGuid != null) {
        return 'windows:$machineGuid';
      }
      final hostname = Platform.localHostname.trim().toLowerCase();
      return hostname.isEmpty ? null : 'windows:$hostname';
    }
    return null;
  }

  static String? _windowsMachineGuid() {
    try {
      final key = LOCAL_MACHINE.open(r'SOFTWARE\Microsoft\Cryptography');
      try {
        final guid = key.getString('MachineGuid')?.trim().toLowerCase();
        return guid == null || guid.isEmpty ? null : guid;
      } finally {
        key.close();
      }
    } catch (_) {
      return null;
    }
  }
}
