import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// FreeVPN backend client.
const freeVpnApiBaseUrl = String.fromEnvironment(
  'FREEVPN_API_BASE_URL',
  defaultValue: 'https://64-118-150-115.sslip.io:9443',
);

/// Extra endpoints via dart-define, comma-separated, tried in order.
const _freeVpnApiBackupEnv = String.fromEnvironment(
  'FREEVPN_API_BACKUP_BASE_URLS',
);

/// Backup API endpoints, tried in order when the primary is unreachable.
/// Fill in real backup domains here when they exist; empty slots are
/// skipped, so an unfilled backup never slows a request down.
const freeVpnApiBackupBaseUrls = <String>[
  // 'https://backup1.example.com:9443',
  // 'https://backup2.example.com:9443',
];

/// Placeholder product name until the brand is decided.
const freeVpnAppName = 'FreeVPN';

enum FreeVpnTier { free, premium }

enum FreeVpnSelectionMode { auto, manual }

class FreeVpnUser {
  const FreeVpnUser({
    required this.id,
    required this.email,
    required this.tier,
    this.premiumUntil,
    this.deviceLimit = 3,
    this.isGuest = false,
    this.restored = false,
  });

  final int id;
  final String email;
  final FreeVpnTier tier;
  final DateTime? premiumUntil;
  final int deviceLimit;
  final bool isGuest;

  /// The backend matched this device fingerprint to an existing
  /// account instead of creating a new one.
  final bool restored;

  bool get isPremium => tier == FreeVpnTier.premium;

  factory FreeVpnUser.fromJson(Map<String, Object?> json) {
    return FreeVpnUser(
      id: _asInt(json['id']),
      email: _asString(json['email']),
      tier: json['tier'] == 'premium' ? FreeVpnTier.premium : FreeVpnTier.free,
      premiumUntil: DateTime.tryParse(_asString(json['premium_until'])),
      deviceLimit: _asInt(json['device_limit'], fallback: 3),
      isGuest: _asBool(json['is_guest']),
      restored: _asBool(json['restored']),
    );
  }
}

class FreeVpnAd {
  const FreeVpnAd({
    required this.id,
    required this.title,
    required this.imageUrl,
    required this.linkUrl,
    required this.placement,
    this.weight = 1,
  });

  final int id;
  final String title;
  final String imageUrl;
  final String linkUrl;

  /// `banner` or `interstitial`, as configured in the admin console.
  final String placement;
  final int weight;

  bool get isBanner => placement == 'banner';
  bool get isInterstitial => placement == 'interstitial';

  factory FreeVpnAd.fromJson(Map<String, Object?> json) {
    return FreeVpnAd(
      id: _asInt(json['id']),
      title: _asString(json['title']),
      imageUrl: _asString(json['image_url']),
      linkUrl: _asString(json['link_url']),
      placement: _asString(json['placement'], fallback: 'banner'),
      weight: _asInt(json['weight'], fallback: 1),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'image_url': imageUrl,
    'link_url': linkUrl,
    'placement': placement,
    'weight': weight,
  };
}

/// A node the UI may show (premium only; free users get none).
class FreeVpnNodeInfo {
  const FreeVpnNodeInfo({
    required this.id,
    required this.name,
    required this.tier,
    this.enabled = true,
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final String tier;
  final bool enabled;
  final int sortOrder;

  factory FreeVpnNodeInfo.fromJson(Map<String, Object?> json) {
    return FreeVpnNodeInfo(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      tier: _asString(json['tier'], fallback: 'free'),
      enabled: _asBool(json['enabled'], fallback: true),
      sortOrder: _asInt(json['sort_order']),
    );
  }
}

/// Account traffic totals (bytes); zero until the backend sends them.
class FreeVpnTrafficTotals {
  const FreeVpnTrafficTotals({
    this.todayUp = 0,
    this.todayDown = 0,
    this.totalUp = 0,
    this.totalDown = 0,
  });

  final int todayUp;
  final int todayDown;
  final int totalUp;
  final int totalDown;

  int get todayTotal => todayUp + todayDown;
  int get grandTotal => totalUp + totalDown;
  bool get isEmpty => grandTotal == 0 && todayTotal == 0;

  factory FreeVpnTrafficTotals.fromJson(Map<String, Object?> json) {
    int pick(List<String> keys) {
      for (final key in keys) {
        if (json.containsKey(key)) return _asInt(json[key]);
      }
      return 0;
    }

    return FreeVpnTrafficTotals(
      todayUp: pick(['today_up', 'today_upload', 'day_up']),
      todayDown: pick(['today_down', 'today_download', 'day_down']),
      totalUp: pick(['total_up', 'total_upload', 'up_total', 'upload_total']),
      totalDown: pick([
        'total_down',
        'total_download',
        'down_total',
        'download_total',
      ]),
    );
  }

  Map<String, Object?> toJson() => {
    'today_up': todayUp,
    'today_down': todayDown,
    'total_up': totalUp,
    'total_down': totalDown,
  };
}

class FreeVpnClientConfig {
  const FreeVpnClientConfig({
    required this.configVersion,
    required this.tier,
    required this.selectionMode,
    required this.canChooseNode,
    required this.ads,
    required this.nodes,
    required this.nodeCount,
    required this.clashConfigYaml,
    this.traffic = const FreeVpnTrafficTotals(),
    this.apiEndpoints = const [],
  });

  final int configVersion;
  final FreeVpnTier tier;
  final FreeVpnSelectionMode selectionMode;
  final bool canChooseNode;

  /// Always empty for premium users (server-side, not a UI decision).
  final List<FreeVpnAd> ads;
  final List<FreeVpnNodeInfo> nodes;
  final int nodeCount;

  /// Complete Mihomo YAML; save as a local file-type profile.
  final String clashConfigYaml;

  final FreeVpnTrafficTotals traffic;

  /// Console-managed API endpoints, primary first, https only.
  /// Empty when the backend sent none; the client then keeps the
  /// previously persisted list (see FreeVpnBackendClient).
  final List<String> apiEndpoints;

  bool get isPremium => tier == FreeVpnTier.premium;
  bool get showAds => ads.isNotEmpty;

  factory FreeVpnClientConfig.fromJson(Map<String, Object?> json) {
    return FreeVpnClientConfig(
      configVersion: _asInt(json['config_version']),
      tier: json['tier'] == 'premium' ? FreeVpnTier.premium : FreeVpnTier.free,
      selectionMode: json['selection_mode'] == 'manual'
          ? FreeVpnSelectionMode.manual
          : FreeVpnSelectionMode.auto,
      canChooseNode: _asBool(json['can_choose_node']),
      ads: _asMapList(json['ads']).map(FreeVpnAd.fromJson).toList(),
      nodes: _asMapList(json['nodes']).map(FreeVpnNodeInfo.fromJson).toList(),
      nodeCount: _asInt(json['node_count']),
      clashConfigYaml: _asString(json['clash_config_yaml']),
      traffic: FreeVpnTrafficTotals.fromJson(_asMap(json['traffic'])),
      apiEndpoints: validatedApiEndpoints(json['api_endpoints']),
    );
  }

  /// Offline UI meta; deliberately excludes the YAML credentials.
  Map<String, Object?> toMetaJson() => {
    'config_version': configVersion,
    'tier': isPremium ? 'premium' : 'free',
    'selection_mode': selectionMode == FreeVpnSelectionMode.manual
        ? 'manual'
        : 'auto',
    'can_choose_node': canChooseNode,
    'ads': ads.map((ad) => ad.toJson()).toList(),
    'nodes': [
      for (final node in nodes)
        {
          'id': node.id,
          'name': node.name,
          'tier': node.tier,
          'enabled': node.enabled,
          'sort_order': node.sortOrder,
        },
    ],
    'node_count': nodeCount,
    'traffic': traffic.toJson(),
  };
}

/// Fresh config, or notModified when the ETag still matches (304).
class FreeVpnConfigResult {
  const FreeVpnConfigResult({this.config, this.notModified = false});

  final FreeVpnClientConfig? config;
  final bool notModified;
}

/// Node total for display; free users get a count but no node list.
int freeVpnNodeCount(FreeVpnClientConfig config) =>
    config.nodeCount > 0 ? config.nodeCount : config.nodes.length;

/// Whether a force-fetched config is the one already applied, so a
/// manual refresh can report 已是最新 instead of reloading the core.
/// The cached offline meta has no YAML and no node list; those fields
/// only vote when both sides carry them.
bool freeVpnConfigUnchanged(
  FreeVpnClientConfig? previous,
  FreeVpnClientConfig next,
) {
  if (previous == null ||
      previous.configVersion != next.configVersion ||
      freeVpnNodeCount(previous) != freeVpnNodeCount(next)) {
    return false;
  }
  if (previous.clashConfigYaml.isNotEmpty &&
      next.clashConfigYaml.isNotEmpty &&
      previous.clashConfigYaml != next.clashConfigYaml) {
    return false;
  }
  if (previous.nodes.isNotEmpty && next.nodes.isNotEmpty) {
    final before = previous.nodes.map((node) => node.name).toList();
    final after = next.nodes.map((node) => node.name).toList();
    if (before.length != after.length) {
      return false;
    }
    for (var i = 0; i < before.length; i++) {
      if (before[i] != after[i]) {
        return false;
      }
    }
  }
  return true;
}

class FreeVpnApiException implements Exception {
  const FreeVpnApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// Token missing/expired: send the user to the login page.
  bool get isUnauthorized => statusCode == 401;

  /// Account disabled by an admin: show a notice, do not retry.
  bool get isForbidden => statusCode == 403;

  /// No response at all: DNS/connect/TLS failure or timeout.
  bool get isNetworkError => statusCode == null;

  bool get isServerError => (statusCode ?? 0) >= 500;

  /// Backend unreachable or broken; cached config may be used instead.
  bool get isOfflineFailure => isNetworkError || isServerError;

  @override
  String toString() => 'FreeVpnApiException($statusCode): $message';
}

class FreeVpnBackendClient {
  FreeVpnBackendClient({
    Dio? dio,
    String baseUrl = freeVpnApiBaseUrl,
    List<String>? endpoints,
  }) : _dio = dio ?? _createDio(),
       _bootstrapEndpoints = _normalizeEndpoints(
         endpoints ??
             [
               baseUrl,
               ..._freeVpnApiBackupEnv.split(','),
               ...freeVpnApiBackupBaseUrls,
             ],
       );

  final Dio _dio;

  /// Baked-in primary plus dart-define backups: bootstrap fallback,
  /// tried after the console-managed list.
  final List<String> _bootstrapEndpoints;

  /// Console-managed endpoints persisted from the last config fetch.
  List<String> _consoleEndpoints = const [];
  Future<void>? _consoleEndpointsLoad;

  /// Endpoint that last answered this session; tried first.
  String? _lastWorkingEndpoint;

  String get activeEndpoint =>
      _lastWorkingEndpoint ??
      (_consoleEndpoints.isNotEmpty
          ? _consoleEndpoints.first
          : _bootstrapEndpoints.first);

  /// Console-managed endpoints currently in effect (may be empty
  /// until the persisted list has loaded or a config fetch lands).
  List<String> get consoleEndpoints => List.unmodifiable(_consoleEndpoints);

  /// Resolution order: last working endpoint, then the persisted
  /// console list in order, then the baked-in bootstrap endpoints.
  List<String> get _resolvedEndpoints {
    final seen = <String>{};
    return [
      ?_lastWorkingEndpoint,
      ..._consoleEndpoints,
      ..._bootstrapEndpoints,
    ].where(seen.add).toList();
  }

  Future<void> _ensureConsoleEndpointsLoaded() {
    return _consoleEndpointsLoad ??= () async {
      try {
        final prefs = await _prefs;
        final stored = prefs.getStringList(_apiEndpointsKey);
        _consoleEndpoints = validatedApiEndpoints(stored);
        if (stored != null && stored.isNotEmpty && _consoleEndpoints.isEmpty) {
          await prefs.remove(_apiEndpointsKey);
        }
      } catch (_) {
        _consoleEndpoints = const [];
      }
    }();
  }

  static List<String> _normalizeEndpoints(List<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final entry in raw) {
      final endpoint = entry.trim().replaceAll(RegExp(r'/+$'), '');
      if (endpoint.isNotEmpty && seen.add(endpoint)) {
        result.add(endpoint);
      }
    }
    return result.isEmpty ? const [freeVpnApiBaseUrl] : result;
  }

  static const _tokenKey = 'freevpn.token';
  static const _emailKey = 'freevpn.email';
  static const _guestKey = 'freevpn.is_guest';
  static const _etagKey = 'freevpn.config_etag';
  static const _metaKey = 'freevpn.config_meta';

  /// Survives logout/account switch on purpose: an admin rotation
  /// must still apply to the next login.
  static const _apiEndpointsKey = 'freevpn.api_endpoints';

  /// API traffic goes DIRECT, never through the VPN core.
  static Dio _createDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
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

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<String?> get token async => (await _prefs).getString(_tokenKey);

  Future<bool> get isLoggedIn async {
    final value = await token;
    return value != null && value.isNotEmpty;
  }

  Future<String?> get savedEmail async => (await _prefs).getString(_emailKey);

  Future<bool> get isGuest async => (await _prefs).getBool(_guestKey) ?? false;

  Future<FreeVpnUser> register(
    String email,
    String password, {
    String? deviceFingerprint,
  }) {
    return _auth(
      '/api/auth/register',
      email,
      password,
      deviceFingerprint: deviceFingerprint,
    );
  }

  Future<FreeVpnUser> login(
    String email,
    String password, {
    String? deviceFingerprint,
  }) {
    return _auth(
      '/api/auth/login',
      email,
      password,
      deviceFingerprint: deviceFingerprint,
    );
  }

  Future<FreeVpnUser> _auth(
    String path,
    String email,
    String password, {
    String? deviceFingerprint,
  }) async {
    final data = await _requestJson(
      'POST',
      path,
      body: {
        'email': email.trim(),
        'password': password,
        if (deviceFingerprint != null && deviceFingerprint.isNotEmpty)
          'device_fingerprint': deviceFingerprint,
      },
      authenticated: false,
    );
    return _persistAuth(data, email: email.trim(), guest: false);
  }

  /// One-tap guest account: no typing, token persisted like a login.
  /// With a known [deviceFingerprint] the backend returns the
  /// account already bound to this device (`restored: true`) instead
  /// of creating another guest. [keepCache] is for silently
  /// re-minting a dead guest token: the cached config stays usable
  /// if the next fetch fails.
  Future<FreeVpnUser> guest({
    bool keepCache = false,
    String? deviceFingerprint,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/client/guest',
      body: _fingerprintBody(deviceFingerprint),
      authenticated: false,
    );
    final user = _userFromAuthData(data);
    return _persistAuth(
      data,
      email: user.email,
      guest: user.isGuest || !user.restored,
      user: user,
      keepCache: keepCache,
    );
  }

  /// Reinstall probe: asks whether [deviceFingerprint] already has
  /// an account, without creating one (`probe_only`). Returns the
  /// restored user with its token persisted, or null when the device
  /// is unknown so the normal login choices can show.
  Future<FreeVpnUser?> probeRestore({String? deviceFingerprint}) async {
    if (deviceFingerprint == null || deviceFingerprint.isEmpty) {
      return null;
    }
    final data = await _requestJson(
      'POST',
      '/api/client/guest',
      body: {'device_fingerprint': deviceFingerprint, 'probe_only': true},
      authenticated: false,
    );
    final user = _userFromAuthData(data);
    if (!user.restored) {
      return null;
    }
    return _persistAuth(
      data,
      email: user.email,
      guest: user.isGuest,
      user: user,
    );
  }

  static Map<String, Object?>? _fingerprintBody(String? deviceFingerprint) {
    if (deviceFingerprint == null || deviceFingerprint.isEmpty) {
      return null;
    }
    return {'device_fingerprint': deviceFingerprint};
  }

  /// `restored` rides at the top level of the auth response, next to
  /// the token, not inside the user object.
  static FreeVpnUser _userFromAuthData(Map<String, Object?> data) {
    return FreeVpnUser.fromJson({
      ..._asMap(data['user']),
      'restored': data['restored'],
    });
  }

  Future<FreeVpnUser> _persistAuth(
    Map<String, Object?> data, {
    required String email,
    required bool guest,
    FreeVpnUser? user,
    bool keepCache = false,
  }) async {
    final newToken = _asString(data['token']);
    if (newToken.isEmpty) {
      throw const FreeVpnApiException('服务器没有返回登录令牌');
    }
    final prefs = await _prefs;
    await prefs.setString(_tokenKey, newToken);
    await prefs.setString(_emailKey, email);
    await prefs.setBool(_guestKey, guest);
    if (!keepCache) {
      // A different account must not reuse the previous account's ETag,
      // or it could get a 304 for a config it never received.
      await prefs.remove(_etagKey);
      await prefs.remove(_metaKey);
    }
    return user ?? FreeVpnUser.fromJson(_asMap(data['user']));
  }

  /// Drop only the token; cached profile/meta survive for offline use
  /// and for the next login.
  Future<void> clearToken() async {
    await (await _prefs).remove(_tokenKey);
  }

  Future<void> logout() async {
    final prefs = await _prefs;
    await prefs.remove(_tokenKey);
    await prefs.remove(_guestKey);
    await prefs.remove(_etagKey);
    await prefs.remove(_metaKey);
  }

  Future<FreeVpnUser> me() async {
    final data = await _requestJson('GET', '/api/client/me');
    return FreeVpnUser.fromJson(_asMap(data['user'] ?? data));
  }

  /// Redeem an activation code; then fetchConfig(force: true).
  Future<FreeVpnUser> redeem(String code) async {
    final data = await _requestJson(
      'POST',
      '/api/client/redeem',
      body: {'code': code.trim()},
    );
    return FreeVpnUser.fromJson(_asMap(data['user'] ?? data));
  }

  /// Report traffic deltas (bytes); null until the backend supports it.
  Future<FreeVpnTrafficTotals?> reportTraffic(
    int upDelta,
    int downDelta,
  ) async {
    if (upDelta <= 0 && downDelta <= 0) return null;
    try {
      final data = await _requestJson(
        'POST',
        '/api/client/traffic/report',
        body: {'up_delta': upDelta, 'down_delta': downDelta},
      );
      final traffic = _asMap(data['traffic']);
      return traffic.isEmpty ? null : FreeVpnTrafficTotals.fromJson(traffic);
    } on FreeVpnApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) return null;
      rethrow;
    }
  }

  Future<bool> reportDevice(Map<String, Object?> device) async {
    try {
      await _requestJson('POST', '/api/client/device/report', body: device);
      return true;
    } on FreeVpnApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) return false;
      rethrow;
    }
  }

  /// Fetch config with ETag caching; 304 keeps the applied profile.
  Future<FreeVpnConfigResult> fetchConfig({bool force = false}) async {
    final prefs = await _prefs;
    final etag = force ? null : prefs.getString(_etagKey);
    final response = await _rawRequest(
      'GET',
      '/api/client/config',
      headers: {if (etag != null && etag.isNotEmpty) 'If-None-Match': etag},
      allowNotModified: true,
    );
    if (response.statusCode == 304) {
      return const FreeVpnConfigResult(notModified: true);
    }
    final config = FreeVpnClientConfig.fromJson(_asMap(response.data));
    // An absent/empty/all-invalid list keeps the persisted one, so a
    // bad console edit cannot strand clients on a dead primary.
    if (config.apiEndpoints.isNotEmpty) {
      _consoleEndpoints = config.apiEndpoints;
      _consoleEndpointsLoad ??= Future<void>.value();
      try {
        await prefs.setStringList(_apiEndpointsKey, config.apiEndpoints);
      } catch (_) {}
    }
    final newEtag = response.headers.value('etag');
    if (newEtag != null && newEtag.isNotEmpty) {
      await prefs.setString(_etagKey, newEtag);
    } else {
      await prefs.remove(_etagKey);
    }
    await prefs.setString(_metaKey, json.encode(config.toMetaJson()));
    return FreeVpnConfigResult(config: config);
  }

  /// Last known config meta for offline home-screen display.
  Future<FreeVpnClientConfig?> cachedConfigMeta() async {
    final raw = (await _prefs).getString(_metaKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = json.decode(raw);
      if (decoded is! Map) return null;
      return FreeVpnClientConfig.fromJson(
        decoded.map((key, value) => MapEntry(key.toString(), value)),
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>> _requestJson(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) async {
    final response = await _rawRequest(
      method,
      path,
      body: body,
      authenticated: authenticated,
    );
    return _asMap(response.data);
  }

  Future<Response<Object?>> _rawRequest(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String> headers = const {},
    bool authenticated = true,
    bool allowNotModified = false,
  }) async {
    final allHeaders = <String, String>{...headers};
    if (authenticated) {
      final value = await token;
      if (value == null || value.isEmpty) {
        throw const FreeVpnApiException('请先登录', statusCode: 401);
      }
      allHeaders['Authorization'] = 'Bearer $value';
    }
    await _ensureConsoleEndpointsLoaded();
    // Only an unreachable endpoint (no response, or a gateway error)
    // falls through to the next one; a real answer such as 401/403/429
    // is returned as-is and never retried elsewhere.
    final endpoints = _resolvedEndpoints;
    for (var i = 0; i < endpoints.length; i++) {
      final endpoint = endpoints[i];
      try {
        final response = await _dio.request<Object?>(
          '$endpoint$path',
          data: body,
          options: Options(
            method: method,
            headers: allHeaders,
            responseType: ResponseType.json,
            validateStatus: (status) =>
                status != null &&
                (status < 400 || (allowNotModified && status == 304)),
          ),
        );
        _lastWorkingEndpoint = endpoint;
        return response;
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        final unreachable =
            status == null || status == 502 || status == 503 || status == 504;
        if (!unreachable) {
          _lastWorkingEndpoint = endpoint;
        }
        if (unreachable && i != endpoints.length - 1) {
          continue;
        }
        throw FreeVpnApiException(
          status == 429
              ? '请求太频繁，请稍后再试'
              : _errorMessage(e.response?.data) ??
                    (status == null ? '网络连接失败，请检查网络后重试' : '请求失败（$status）'),
          statusCode: status,
        );
      }
    }
    throw const FreeVpnApiException('网络连接失败，请检查网络后重试');
  }

  static String? _errorMessage(Object? data) {
    if (data is Map) {
      final message = data['error'] ?? data['message'];
      if (message is String && message.isNotEmpty) return message;
    }
    return null;
  }
}

/// Valid console endpoints from untrusted JSON or persisted data:
/// https base URLs only, deduped in order, anything else dropped.
List<String> validatedApiEndpoints(Object? value) {
  if (value is! List) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final entry in value) {
    if (entry is! String) continue;
    final trimmed = entry.trim();
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) continue;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      continue;
    }
    final endpoint = uri.toString().replaceAll(RegExp(r'/+$'), '');
    if (seen.add(endpoint)) {
      result.add(endpoint);
    }
  }
  return result;
}

Map<String, Object?> _asMap(Object? value) {
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return const {};
}

List<Map<String, Object?>> _asMapList(Object? value) {
  if (value is List) {
    return value.whereType<Map>().map(_asMap).toList();
  }
  return const [];
}

String _asString(Object? value, {String fallback = ''}) {
  return value is String && value.isNotEmpty ? value : fallback;
}

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

bool _asBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  return fallback;
}
