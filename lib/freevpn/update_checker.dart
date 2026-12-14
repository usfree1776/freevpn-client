import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend_client.dart';

enum FreeVpnUpdateDecision { none, optional, forced }

/// Build number compared against the console's latest_version_code.
/// Kept as a constant because Android split-per-ABI builds add an
/// ABI offset to the installed versionCode (arm64: +2000), which
/// would corrupt the comparison. Bump together with pubspec.
const freeVpnBuildNumber = 2026121402;

/// What the UI should do with a server answer. The server decides
/// [FreeVpnUpdateInfo.hasUpdate], but a latest build that is not
/// actually newer than the installed one never prompts, so a console
/// typo cannot push a downgrade. A build under the supported floor
/// is forced even when the release itself is marked optional.
FreeVpnUpdateDecision freeVpnUpdateDecision(
  FreeVpnUpdateInfo info,
  int currentVersionCode,
) {
  if (!info.hasUpdate || info.latestVersionCode <= currentVersionCode) {
    return FreeVpnUpdateDecision.none;
  }
  if (info.forceUpdate ||
      (info.minSupportedVersionCode > 0 &&
          currentVersionCode < info.minSupportedVersionCode)) {
    return FreeVpnUpdateDecision.forced;
  }
  return FreeVpnUpdateDecision.optional;
}

const freeVpnAutoCheckInterval = Duration(hours: 6);

/// Startup checks run at most once per [freeVpnAutoCheckInterval];
/// a clock that moved backwards counts as due rather than muting
/// checks until it catches up.
bool freeVpnAutoCheckDue(int? lastCheckMs, int nowMs) {
  if (lastCheckMs == null) {
    return true;
  }
  final elapsed = nowMs - lastCheckMs;
  return elapsed < 0 || elapsed >= freeVpnAutoCheckInterval.inMilliseconds;
}

/// Local name for the downloaded installer, taken from the URL but
/// reduced to a plain file name with the platform's extension, so a
/// console-entered URL cannot write outside the update directory or
/// hand the installer a file it will refuse.
String freeVpnUpdateFileName(String downloadUrl, String platform) {
  final extension = platform == 'windows' ? '.exe' : '.apk';
  var name = '';
  final uri = Uri.tryParse(downloadUrl);
  if (uri != null && uri.pathSegments.isNotEmpty) {
    name = Uri.decodeComponent(uri.pathSegments.last);
  }
  name = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  name = name.replaceAll(RegExp(r'^\.+'), '');
  if (name.isEmpty || name == extension) {
    return 'freevpn-update$extension';
  }
  if (!name.toLowerCase().endsWith(extension)) {
    name = '$name$extension';
  }
  return name.length > 120 ? name.substring(name.length - 120) : name;
}

/// A finished download is usable only when it holds bytes and, when
/// the server sent a content length, exactly that many.
bool freeVpnDownloadSizeOk(int actualBytes, int expectedBytes) {
  if (actualBytes <= 0) {
    return false;
  }
  return expectedBytes <= 0 || actualBytes == expectedBytes;
}

class FreeVpnUpdateException implements Exception {
  const FreeVpnUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FreeVpnUpdateCheckResult {
  const FreeVpnUpdateCheckResult({
    required this.info,
    required this.decision,
    required this.currentVersion,
    required this.currentVersionCode,
  });

  final FreeVpnUpdateInfo info;
  final FreeVpnUpdateDecision decision;
  final String currentVersion;
  final int currentVersionCode;

  bool get hasUpdate => decision != FreeVpnUpdateDecision.none;
  bool get isForced => decision == FreeVpnUpdateDecision.forced;
}

/// `android` / `windows`, or null where in-app update does not apply.
String? freeVpnUpdatePlatform() {
  if (Platform.isAndroid) {
    return 'android';
  }
  if (Platform.isWindows) {
    return 'windows';
  }
  return null;
}

class FreeVpnUpdateChecker {
  FreeVpnUpdateChecker({
    FreeVpnBackendClient? client,
    Dio? downloadDio,
    String? platform,
    Future<PackageInfo> Function()? packageInfo,
    Future<Directory> Function()? supportDirectory,
    DateTime Function()? now,
  }) : _client = client ?? FreeVpnBackendClient(),
       _downloadDio = downloadDio ?? _createDownloadDio(),
       _platform = platform ?? freeVpnUpdatePlatform(),
       _packageInfo = packageInfo ?? PackageInfo.fromPlatform,
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _now = now ?? DateTime.now;

  final FreeVpnBackendClient _client;
  final Dio _downloadDio;
  final String? _platform;
  final Future<PackageInfo> Function() _packageInfo;
  final Future<Directory> Function() _supportDirectory;
  final DateTime Function() _now;

  static const _lastCheckKey = 'freevpn.update_last_check_ms';

  bool get isSupported => _platform != null;

  /// The installer download must not ride the VPN core either: the
  /// tunnel may be down exactly when an update is needed.
  static Dio _createDownloadDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        headers: {'User-Agent': '$freeVpnAppName/1.0'},
      ),
    );
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.findProxy = (_) => 'DIRECT';
        client.badCertificateCallback = (_, _, _) => false;
        return client;
      },
    );
    return dio;
  }

  Future<({String version, int versionCode})> currentVersion() async {
    final info = await _packageInfo();
    return (
      version: info.version,
      versionCode: freeVpnBuildNumber,
    );
  }

  /// Startup check: throttled, and silent on failure, offline, or
  /// no update. Returns a result only when an update should prompt.
  Future<FreeVpnUpdateCheckResult?> maybeCheckOnStartup() async {
    if (!isSupported) {
      return null;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!freeVpnAutoCheckDue(
        prefs.getInt(_lastCheckKey),
        _now().millisecondsSinceEpoch,
      )) {
        return null;
      }
      final result = await checkManually();
      return result.hasUpdate ? result : null;
    } catch (_) {
      return null;
    }
  }

  /// Manual check: always runs, failures throw for the UI to report.
  Future<FreeVpnUpdateCheckResult> checkManually() async {
    final platform = _platform;
    if (platform == null) {
      throw const FreeVpnUpdateException('当前平台不支持应用内更新');
    }
    final current = await currentVersion();
    try {
      final info = await _client.checkUpdate(
        platform: platform,
        versionCode: current.versionCode,
      );
      return FreeVpnUpdateCheckResult(
        info: info,
        decision: freeVpnUpdateDecision(info, current.versionCode),
        currentVersion: current.version,
        currentVersionCode: current.versionCode,
      );
    } finally {
      // Any completed attempt, manual or startup, restarts the
      // throttle so a dismissed prompt stays dismissed for a while.
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_lastCheckKey, _now().millisecondsSinceEpoch);
      } catch (_) {}
    }
  }

  /// Download the installer into the app support directory and
  /// return its path. Throws [FreeVpnUpdateException] with a
  /// user-readable message; cancellation rethrows [DioException].
  Future<String> download(
    FreeVpnUpdateInfo info, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final platform = _platform;
    if (platform == null || info.downloadUrl.isEmpty) {
      throw const FreeVpnUpdateException('服务器没有提供下载地址');
    }
    final support = await _supportDirectory();
    final directory = Directory(p.join(support.path, 'updates'));
    await directory.create(recursive: true);
    final path = p.join(
      directory.path,
      freeVpnUpdateFileName(info.downloadUrl, platform),
    );
    var expectedBytes = 0;
    try {
      await _downloadDio.download(
        info.downloadUrl,
        path,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            expectedBytes = total;
          }
          onProgress?.call(received, total);
        },
      );
    } on DioException catch (e) {
      await _deleteQuietly(path);
      if (CancelToken.isCancel(e)) {
        rethrow;
      }
      throw const FreeVpnUpdateException('下载失败，请检查网络后重试');
    }
    final actualBytes = await File(path).length().catchError((_) => 0);
    if (!freeVpnDownloadSizeOk(actualBytes, expectedBytes)) {
      await _deleteQuietly(path);
      throw const FreeVpnUpdateException('下载文件不完整，请重试');
    }
    return path;
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } catch (_) {}
  }
}
