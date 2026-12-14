import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/freevpn/backend_client.dart';
import 'package:fl_clash/freevpn/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _currentCode = freeVpnBuildNumber;

FreeVpnUpdateInfo _info({
  bool hasUpdate = true,
  bool forceUpdate = false,
  int latestVersionCode = 2026121501,
  int minSupportedVersionCode = 0,
  String downloadUrl = 'https://example.com/files/FreeVPN-1.0.1.apk',
}) {
  return FreeVpnUpdateInfo(
    platform: 'android',
    currentVersionCode: _currentCode,
    latestVersion: '1.0.1',
    latestVersionCode: latestVersionCode,
    hasUpdate: hasUpdate,
    forceUpdate: forceUpdate,
    downloadUrl: downloadUrl,
    changelog: '修复若干问题',
    minSupportedVersionCode: minSupportedVersionCode,
  );
}

class _FakeBackend extends FreeVpnBackendClient {
  _FakeBackend(this.answer);

  final Future<FreeVpnUpdateInfo> Function() answer;
  int calls = 0;
  String? seenPlatform;
  int? seenVersionCode;

  @override
  Future<FreeVpnUpdateInfo> checkUpdate({
    required String platform,
    required int versionCode,
  }) {
    calls++;
    seenPlatform = platform;
    seenVersionCode = versionCode;
    return answer();
  }
}

class _BytesAdapter implements HttpClientAdapter {
  _BytesAdapter(this.bytes, {this.contentLength});

  final List<int> bytes;
  final int? contentLength;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentLengthHeader: ['${contentLength ?? bytes.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

FreeVpnUpdateChecker _checker(
  _FakeBackend backend, {
  DateTime Function()? now,
  Dio? downloadDio,
  Directory? supportDirectory,
}) {
  return FreeVpnUpdateChecker(
    client: backend,
    platform: 'android',
    now: now,
    downloadDio: downloadDio,
    supportDirectory: supportDirectory == null
        ? null
        : () async => supportDirectory,
    packageInfo: () async => PackageInfo(
      appName: 'FreeVPN',
      packageName: 'com.follow.clash',
      version: '1.0.0',
      buildNumber: '$_currentCode',
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('freeVpnUpdateDecision', () {
    test('newer optional release prompts optionally', () {
      expect(
        freeVpnUpdateDecision(_info(), _currentCode),
        FreeVpnUpdateDecision.optional,
      );
    });

    test('force_update prompts forced', () {
      expect(
        freeVpnUpdateDecision(_info(forceUpdate: true), _currentCode),
        FreeVpnUpdateDecision.forced,
      );
    });

    test('below the supported floor is forced even when optional', () {
      expect(
        freeVpnUpdateDecision(
          _info(minSupportedVersionCode: _currentCode + 1),
          _currentCode,
        ),
        FreeVpnUpdateDecision.forced,
      );
      expect(
        freeVpnUpdateDecision(
          _info(minSupportedVersionCode: _currentCode),
          _currentCode,
        ),
        FreeVpnUpdateDecision.optional,
      );
    });

    test('no update, same build, and downgrade never prompt', () {
      expect(
        freeVpnUpdateDecision(_info(hasUpdate: false), _currentCode),
        FreeVpnUpdateDecision.none,
      );
      expect(
        freeVpnUpdateDecision(
          _info(latestVersionCode: _currentCode, forceUpdate: true),
          _currentCode,
        ),
        FreeVpnUpdateDecision.none,
      );
      expect(
        freeVpnUpdateDecision(
          _info(latestVersionCode: 2026110401, forceUpdate: true),
          _currentCode,
        ),
        FreeVpnUpdateDecision.none,
      );
    });
  });

  group('freeVpnAutoCheckDue', () {
    final now = DateTime(2026, 12, 14, 12).millisecondsSinceEpoch;

    test('never checked is due', () {
      expect(freeVpnAutoCheckDue(null, now), isTrue);
    });

    test('inside six hours is throttled, at six hours is due', () {
      final hour = const Duration(hours: 1).inMilliseconds;
      expect(freeVpnAutoCheckDue(now - hour, now), isFalse);
      expect(freeVpnAutoCheckDue(now - 6 * hour + 1, now), isFalse);
      expect(freeVpnAutoCheckDue(now - 6 * hour, now), isTrue);
      expect(freeVpnAutoCheckDue(now - 24 * hour, now), isTrue);
    });

    test('a clock that moved backwards is due', () {
      expect(freeVpnAutoCheckDue(now + 1000, now), isTrue);
    });
  });

  group('freeVpnUpdateFileName', () {
    test('keeps a plain installer name', () {
      expect(
        freeVpnUpdateFileName(
          'https://example.com/files/FreeVPN-1.0.1.apk?token=x',
          'android',
        ),
        'FreeVPN-1.0.1.apk',
      );
      expect(
        freeVpnUpdateFileName(
          'https://example.com/FreeVPN-setup.exe',
          'windows',
        ),
        'FreeVPN-setup.exe',
      );
    });

    test('adds the platform extension when missing or wrong', () {
      expect(
        freeVpnUpdateFileName('https://example.com/download', 'android'),
        'download.apk',
      );
      expect(
        freeVpnUpdateFileName('https://example.com/app.zip', 'windows'),
        'app.zip.exe',
      );
    });

    test('path traversal and junk cannot escape the update directory', () {
      final name = freeVpnUpdateFileName(
        'https://example.com/%2E%2E%2Fevil.apk',
        'android',
      );
      expect(name, isNot(contains('/')));
      expect(name, isNot(startsWith('.')));
      expect(freeVpnUpdateFileName('', 'android'), 'freevpn-update.apk');
      expect(freeVpnUpdateFileName('not a url', 'windows'), endsWith('.exe'));
    });
  });

  group('freeVpnDownloadSizeOk', () {
    test('empty is never ok, unknown length accepts any bytes', () {
      expect(freeVpnDownloadSizeOk(0, 0), isFalse);
      expect(freeVpnDownloadSizeOk(0, 100), isFalse);
      expect(freeVpnDownloadSizeOk(100, 0), isTrue);
      expect(freeVpnDownloadSizeOk(100, -1), isTrue);
    });

    test('known length must match exactly', () {
      expect(freeVpnDownloadSizeOk(100, 100), isTrue);
      expect(freeVpnDownloadSizeOk(99, 100), isFalse);
      expect(freeVpnDownloadSizeOk(101, 100), isFalse);
    });
  });

  group('FreeVpnUpdateInfo.fromJson', () {
    test('parses the backend contract', () {
      final info = FreeVpnUpdateInfo.fromJson({
        'platform': 'windows',
        'current_version_code': _currentCode,
        'latest_version': '1.0.1',
        'latest_version_code': 2026121501,
        'has_update': true,
        'force_update': true,
        'download_url': 'https://example.com/FreeVPN-setup.exe',
        'changelog': '更新说明',
        'min_supported_version_code': 2026120101,
      });
      expect(info.platform, 'windows');
      expect(info.latestVersion, '1.0.1');
      expect(info.latestVersionCode, 2026121501);
      expect(info.hasUpdate, isTrue);
      expect(info.forceUpdate, isTrue);
      expect(info.minSupportedVersionCode, 2026120101);
    });

    test('missing fields degrade to no-update values', () {
      final info = FreeVpnUpdateInfo.fromJson(const {});
      expect(info.hasUpdate, isFalse);
      expect(info.latestVersionCode, 0);
      expect(info.downloadUrl, isEmpty);
    });
  });

  group('FreeVpnUpdateChecker', () {
    final start = DateTime(2026, 12, 14, 12);

    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('startup check prompts once, then throttles for six hours', () async {
      final backend = _FakeBackend(() async => _info());
      var now = start;
      final checker = _checker(backend, now: () => now);

      final first = await checker.maybeCheckOnStartup();
      expect(first, isNotNull);
      expect(first!.decision, FreeVpnUpdateDecision.optional);
      expect(first.currentVersion, '1.0.0');
      expect(backend.seenPlatform, 'android');
      expect(backend.seenVersionCode, _currentCode);

      now = start.add(const Duration(hours: 5));
      expect(await checker.maybeCheckOnStartup(), isNull);
      expect(backend.calls, 1);

      now = start.add(const Duration(hours: 6));
      expect(await checker.maybeCheckOnStartup(), isNotNull);
      expect(backend.calls, 2);
    });

    test('startup check is silent on failure and on no-update', () async {
      final failing = _checker(
        _FakeBackend(() async => throw const FreeVpnApiException('网络连接失败')),
        now: () => start,
      );
      expect(await failing.maybeCheckOnStartup(), isNull);

      SharedPreferences.setMockInitialValues({});
      final current = _checker(
        _FakeBackend(() async => _info(hasUpdate: false)),
        now: () => start,
      );
      expect(await current.maybeCheckOnStartup(), isNull);
    });

    test('manual check always runs and reports failure', () async {
      final backend = _FakeBackend(() async => _info(hasUpdate: false));
      final checker = _checker(backend, now: () => start);
      await checker.maybeCheckOnStartup();
      final manual = await checker.checkManually();
      expect(backend.calls, 2);
      expect(manual.hasUpdate, isFalse);

      final failing = _checker(
        _FakeBackend(() async => throw const FreeVpnApiException('网络连接失败')),
        now: () => start,
      );
      await expectLater(
        failing.checkManually(),
        throwsA(isA<FreeVpnApiException>()),
      );
    });

    test('download writes the installer and reports progress', () async {
      final support = await Directory.systemTemp.createTemp('freevpn-update');
      addTearDown(() => support.delete(recursive: true));
      final bytes = List<int>.filled(2048, 7);
      final dio = Dio()..httpClientAdapter = _BytesAdapter(bytes);
      final checker = _checker(
        _FakeBackend(() async => _info()),
        downloadDio: dio,
        supportDirectory: support,
      );
      final progress = <(int, int)>[];
      final path = await checker.download(
        _info(),
        onProgress: (received, total) => progress.add((received, total)),
      );
      expect(path, endsWith('FreeVPN-1.0.1.apk'));
      expect(await File(path).length(), bytes.length);
      expect(progress.last, (bytes.length, bytes.length));
    });

    test('download rejects empty and truncated files', () async {
      final support = await Directory.systemTemp.createTemp('freevpn-update');
      addTearDown(() => support.delete(recursive: true));

      final emptyDio = Dio()..httpClientAdapter = _BytesAdapter(const []);
      final emptyChecker = _checker(
        _FakeBackend(() async => _info()),
        downloadDio: emptyDio,
        supportDirectory: support,
      );
      await expectLater(
        emptyChecker.download(_info()),
        throwsA(isA<FreeVpnUpdateException>()),
      );

      final truncatedDio = Dio()
        ..httpClientAdapter = _BytesAdapter(
          List<int>.filled(10, 1),
          contentLength: 100,
        );
      final truncatedChecker = _checker(
        _FakeBackend(() async => _info()),
        downloadDio: truncatedDio,
        supportDirectory: support,
      );
      await expectLater(
        truncatedChecker.download(_info()),
        throwsA(isA<FreeVpnUpdateException>()),
      );
      expect(
        File('${support.path}/updates/FreeVPN-1.0.1.apk').existsSync(),
        isFalse,
      );
    });
  });
}
