import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/freevpn/backend_client.dart';
import 'package:fl_clash/freevpn/device_fingerprint.dart';
import 'package:fl_clash/freevpn/device_reporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responseJson);

  final Map<String, Object?> responseJson;
  final List<({String path, Object? data})> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add((path: options.path, data: options.data));
    return ResponseBody.fromString(
      json.encode(responseJson),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

FreeVpnBackendClient _client(_FakeAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return FreeVpnBackendClient(dio: dio, endpoints: ['https://example.test']);
}

Map<String, Object?> _authJson({required bool restored, bool isGuest = true}) {
  return {
    'token': 'tok-1',
    'restored': restored,
    'user': {
      'id': 7,
      'email': 'guest7@example.test',
      'tier': 'free',
      'is_guest': isGuest,
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fingerprint hashing', () {
    test('is SHA256 hex of platform:id', () {
      expect(
        freeVpnFingerprintFor('android', 'abc'),
        '24d4d867cdfbb7c0519080ffdee45051a5db2b2a2faebc16de616000ae8137c8',
      );
      expect(
        freeVpnFingerprintFor(
          'windows',
          '{12345678-1234-1234-1234-1234567890ab}',
        ),
        '5b1eae38a31909c26f3f9c5a0ccaff5da8961ebecc12800734099d7437642bee',
      );
    });

    test('rejects empty and the broken shared ANDROID_ID', () {
      expect(sanitizeFreeVpnAndroidId(null), isNull);
      expect(sanitizeFreeVpnAndroidId('  '), isNull);
      expect(sanitizeFreeVpnAndroidId('9774d56d682e549c'), isNull);
      expect(sanitizeFreeVpnAndroidId(' ABC123 '), 'abc123');
    });

    test('caches the resolved fingerprint', () async {
      var calls = 0;
      final fingerprint = FreeVpnDeviceFingerprint(
        resolve: () async {
          calls++;
          return 'android:abc';
        },
      );
      expect(
        await fingerprint.fingerprint(),
        freeVpnFingerprintFor('android', 'abc'),
      );
      expect(
        await fingerprint.fingerprint(),
        freeVpnFingerprintFor('android', 'abc'),
      );
      expect(calls, 1);
    });

    test('null when the platform has no stable id', () async {
      final fingerprint = FreeVpnDeviceFingerprint(resolve: () async => null);
      expect(await fingerprint.fingerprint(), isNull);
    });
  });

  group('probe restore', () {
    test('unknown device: probe_only sent, nothing persisted', () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _FakeAdapter({'restored': false});
      final client = _client(adapter);
      final user = await client.probeRestore(deviceFingerprint: 'fp-1');
      expect(user, isNull);
      expect(adapter.requests.single.path, endsWith('/api/client/guest'));
      expect(adapter.requests.single.data, {
        'device_fingerprint': 'fp-1',
        'probe_only': true,
      });
      expect(await client.isLoggedIn, isFalse);
    });

    test('known device: restored account persisted', () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _FakeAdapter(_authJson(restored: true));
      final client = _client(adapter);
      final user = await client.probeRestore(deviceFingerprint: 'fp-1');
      expect(user?.restored, isTrue);
      expect(user?.isGuest, isTrue);
      expect(await client.token, 'tok-1');
      expect(await client.isGuest, isTrue);
      expect(await client.savedEmail, 'guest7@example.test');
    });

    test('no fingerprint: no request at all', () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _FakeAdapter({'restored': false});
      final client = _client(adapter);
      expect(await client.probeRestore(), isNull);
      expect(adapter.requests, isEmpty);
    });
  });

  group('fingerprint on auth requests', () {
    test(
      'guest sends fingerprint; restored formal account is not guest',
      () async {
        SharedPreferences.setMockInitialValues({});
        final adapter = _FakeAdapter(_authJson(restored: true, isGuest: false));
        final client = _client(adapter);
        final user = await client.guest(deviceFingerprint: 'fp-1');
        expect(adapter.requests.single.data, {'device_fingerprint': 'fp-1'});
        expect(user.restored, isTrue);
        expect(await client.isGuest, isFalse);
      },
    );

    test('fresh guest stays guest even if is_guest is omitted', () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _FakeAdapter({
        'token': 'tok-1',
        'user': {'id': 8, 'email': 'guest8@example.test', 'tier': 'free'},
      });
      final client = _client(adapter);
      await client.guest(deviceFingerprint: 'fp-1');
      expect(await client.isGuest, isTrue);
    });

    test('login and register send fingerprint', () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _FakeAdapter(_authJson(restored: false, isGuest: false));
      final client = _client(adapter);
      await client.login(
        'a@example.test',
        'secret1',
        deviceFingerprint: 'fp-1',
      );
      await client.register(
        'a@example.test',
        'secret1',
        deviceFingerprint: 'fp-1',
      );
      for (final request in adapter.requests) {
        expect((request.data as Map)['device_fingerprint'], 'fp-1');
      }
    });

    test('device report carries the fingerprint', () async {
      SharedPreferences.setMockInitialValues({'freevpn.token': 'tok-1'});
      final adapter = _FakeAdapter({'ok': true});
      final reporter = FreeVpnDeviceReporter(
        fingerprint: FreeVpnDeviceFingerprint(
          resolve: () async => 'android:abc',
        ),
      );
      await reporter.report(_client(adapter));
      final body = adapter.requests.single.data as Map;
      expect(
        body['device_fingerprint'],
        freeVpnFingerprintFor('android', 'abc'),
      );
    });
  });
}
