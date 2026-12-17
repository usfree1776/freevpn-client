import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend_client.dart';
import 'battery_prompt.dart';
import 'boot_auto_connect.dart';
import 'device_fingerprint.dart';
import 'device_reporter.dart';
import 'node_meta.dart';
import 'tcp_ping.dart';
import 'traffic_reporter.dart';

const freeVpnProxyGroup = 'PROXY';

const _selectionModeKey = 'freevpn_selection_mode';
const _manualNodeKey = 'freevpn_manual_node';
const _poolModeKey = 'freevpn_pool_mode';
const freeVpnFavoritesKey = 'freevpn_favorite_nodes';

/// The manual node to keep, or null for auto selection (TCP-ping all
/// concrete nodes on connect and take the fastest). The legacy smart
/// group, an empty selection and a node that no longer exists all
/// migrate to auto; with no known nodes nothing is judged stale.
String? sanitizeFreeVpnSelection(String selection, Set<String> validNames) {
  if (selection.isEmpty || selection == freeVpnLegacySmartGroup) {
    return null;
  }
  if (validNames.isEmpty || validNames.contains(selection)) {
    return selection;
  }
  return null;
}

enum FreeVpnAuthStatus { unknown, loggedOut, loggedIn, disabled }

/// Outcome of a manual node refresh, for the UI toast.
typedef FreeVpnRefreshResult = ({String message, bool success});

class FreeVpnState {
  const FreeVpnState({
    this.status = FreeVpnAuthStatus.unknown,
    this.email,
    this.user,
    this.config,
    this.traffic = const FreeVpnTrafficTotals(),
    this.busy = false,
    this.message,
    this.hasPendingConfig = false,
    this.unreportedUp = 0,
    this.unreportedDown = 0,
    this.isGuest = false,
    this.usingCachedConfig = false,
    this.autoNode,
    this.refreshingNodes = false,
    this.selectionMode = FreeVpnSelectionMode.auto,
    this.manualNode,
    this.bootAutoConnect = false,
    this.poolMode = FreeVpnPoolMode.smart,
    this.favorites = const {},
  });

  final FreeVpnAuthStatus status;
  final String? email;
  final FreeVpnUser? user;
  final FreeVpnClientConfig? config;
  final FreeVpnTrafficTotals traffic;
  final bool busy;
  final String? message;
  final bool hasPendingConfig;
  final int unreportedUp;
  final int unreportedDown;
  final bool isGuest;

  /// Backend unreachable; home/connect run on the cached profile.
  final bool usingCachedConfig;

  /// Concrete node auto selection picked by TCP ping, kept after
  /// disconnect for display; the next auto connect pings and picks
  /// again. Null before the first pick and in manual selection.
  final String? autoNode;

  /// A manual 刷新节点 fetch/apply is in flight; buttons disable.
  final bool refreshingNodes;

  /// Persisted selection mode: auto picks the fastest concrete node
  /// on every connect; manual keeps [manualNode] until changed.
  final FreeVpnSelectionMode selectionMode;
  final String? manualNode;

  /// Android: connect automatically after boot. Default off.
  final bool bootAutoConnect;
  final FreeVpnPoolMode poolMode;
  final Set<String> favorites;

  bool get isLoggedIn => status == FreeVpnAuthStatus.loggedIn;
  bool get isPremium => user?.isPremium ?? config?.isPremium ?? false;
  List<FreeVpnAd> get ads => config?.ads ?? const [];

  FreeVpnState copyWith({
    FreeVpnAuthStatus? status,
    String? email,
    FreeVpnUser? user,
    FreeVpnClientConfig? config,
    FreeVpnTrafficTotals? traffic,
    bool? busy,
    String? message,
    bool clearMessage = false,
    bool? hasPendingConfig,
    int? unreportedUp,
    int? unreportedDown,
    bool? isGuest,
    bool? usingCachedConfig,
    String? autoNode,
    bool clearAutoNode = false,
    bool? refreshingNodes,
    FreeVpnSelectionMode? selectionMode,
    String? manualNode,
    bool clearManualNode = false,
    bool? bootAutoConnect,
    FreeVpnPoolMode? poolMode,
    Set<String>? favorites,
  }) {
    return FreeVpnState(
      status: status ?? this.status,
      email: email ?? this.email,
      user: user ?? this.user,
      config: config ?? this.config,
      traffic: traffic ?? this.traffic,
      busy: busy ?? this.busy,
      message: clearMessage ? null : message ?? this.message,
      hasPendingConfig: hasPendingConfig ?? this.hasPendingConfig,
      unreportedUp: unreportedUp ?? this.unreportedUp,
      unreportedDown: unreportedDown ?? this.unreportedDown,
      isGuest: isGuest ?? this.isGuest,
      usingCachedConfig: usingCachedConfig ?? this.usingCachedConfig,
      autoNode: clearAutoNode ? null : autoNode ?? this.autoNode,
      refreshingNodes: refreshingNodes ?? this.refreshingNodes,
      selectionMode: selectionMode ?? this.selectionMode,
      manualNode: clearManualNode ? null : manualNode ?? this.manualNode,
      bootAutoConnect: bootAutoConnect ?? this.bootAutoConnect,
      poolMode: poolMode ?? this.poolMode,
      favorites: favorites ?? this.favorites,
    );
  }
}

final freeVpnControllerProvider =
    NotifierProvider<FreeVpnController, FreeVpnState>(FreeVpnController.new);

class FreeVpnController extends Notifier<FreeVpnState>
    with WidgetsBindingObserver {
  final FreeVpnBackendClient _client = FreeVpnBackendClient();
  final FreeVpnTrafficReporter _reporter = FreeVpnTrafficReporter();
  final FreeVpnDeviceReporter _deviceReporter = FreeVpnDeviceReporter();
  Timer? _configTimer;
  Timer? _trafficTimer;
  Timer? _deviceTimer;
  FreeVpnClientConfig? _pendingConfig;
  (String, List<TcpPingTarget>)? _pingTargetsCache;
  bool _initialized = false;
  bool _syncing = false;
  bool _reguesting = false;
  bool _selectionLoaded = false;
  bool _autoConnectPending = false;

  @override
  FreeVpnState build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _configTimer?.cancel();
      _trafficTimer?.cancel();
      _deviceTimer?.cancel();
    });
    ref.listen(isStartProvider, (previous, next) {
      unawaited(reportDeviceNow());
      if (next) {
        _startTrafficTimer();
      } else {
        _trafficTimer?.cancel();
        _trafficTimer = null;
        unawaited(reportTrafficNow());
      }
    });
    ref.listen(totalTrafficProvider, (previous, next) {
      if (!ref.read(isStartProvider)) {
        return;
      }
      _reporter.observe(next);
      if (_reporter.pendingUp != state.unreportedUp ||
          _reporter.pendingDown != state.unreportedDown) {
        state = state.copyWith(
          unreportedUp: _reporter.pendingUp,
          unreportedDown: _reporter.pendingDown,
        );
      }
    });
    unawaited(Future<void>.microtask(_initialize));
    return const FreeVpnState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(reportTrafficNow());
    }
  }

  Future<void> _initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    listenFreeVpnAutoConnectRequests(() => unawaited(_connectFromRequest()));
    state = state.copyWith(bootAutoConnect: await loadFreeVpnBootAutoConnect());
    await _loadSelection();
    if (ref.read(patchClashConfigProvider).mode == Mode.direct) {
      ref.read(setupActionProvider.notifier).changeMode(Mode.rule);
    }
    // Desktop must run the TUN, not just the system proxy: UDP/WebRTC,
    // DNS and IPv6 bypass a TCP system proxy entirely and leak. The
    // setup flow asks for admin authorization when the core starts.
    if (system.isDesktop && !ref.read(patchClashConfigProvider).tun.enable) {
      ref
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith.tun(enable: true));
    }
    var loggedIn = await _client.isLoggedIn;
    var restored = false;
    if (!loggedIn) {
      restored = await _probeRestore();
      loggedIn = restored;
    }
    if (!loggedIn) {
      state = state.copyWith(status: FreeVpnAuthStatus.loggedOut);
      unawaited(
        _waitForInit().then((_) async {
          if (state.status == FreeVpnAuthStatus.loggedOut) {
            await _stopCore();
          }
        }),
      );
      return;
    }
    final email = await _client.savedEmail;
    final guest = await _client.isGuest;
    final cached = await _client.cachedConfigMeta();
    state = state.copyWith(
      status: FreeVpnAuthStatus.loggedIn,
      email: email,
      config: cached,
      traffic: cached?.traffic ?? state.traffic,
      isGuest: guest,
      message: restored ? '已恢复你的账号' : null,
    );
    _startConfigTimer();
    unawaited(refreshMe());
    unawaited(
      syncConfig().whenComplete(() {
        _startDeviceHeartbeat();
        if (restored && state.isLoggedIn) {
          state = state.copyWith(message: '已恢复你的账号');
        }
      }),
    );
    if (await consumeFreeVpnAutoConnectRequest()) {
      unawaited(_connectFromRequest());
    }
  }

  /// First launch with no token and no remembered account (fresh
  /// install or reinstall): silently ask the backend whether this
  /// device already has an account. A remembered email means the
  /// user logged out on purpose, so the login choices must show.
  /// Any failure falls through to the normal login page.
  Future<bool> _probeRestore() async {
    try {
      final email = await _client.savedEmail;
      if (email != null && email.isNotEmpty) {
        return false;
      }
      final fingerprint = await FreeVpnDeviceFingerprint.shared.fingerprint();
      final user = await _client
          .probeRestore(deviceFingerprint: fingerprint)
          .timeout(const Duration(seconds: 6));
      return user != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> setBootAutoConnect(bool enabled) async {
    state = state.copyWith(bootAutoConnect: enabled);
    try {
      await saveFreeVpnBootAutoConnect(enabled);
    } catch (_) {}
  }

  /// Boot-failure notification tap: reuse the normal connect flow,
  /// which syncs config, pings for the fastest node and prompts for
  /// VPN permission when it was never granted.
  Future<void> _connectFromRequest() async {
    if (!state.isLoggedIn) {
      _autoConnectPending = true;
      return;
    }
    if (ref.read(isStartProvider)) {
      return;
    }
    await connect();
  }

  void _startConfigTimer() {
    _configTimer?.cancel();
    _configTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      unawaited(syncConfig());
    });
  }

  void _startTrafficTimer() {
    _trafficTimer?.cancel();
    _reporter.observe(ref.read(totalTrafficProvider));
    _trafficTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(reportTrafficNow());
    });
  }

  void _startDeviceHeartbeat() {
    if (!state.isLoggedIn) {
      return;
    }
    _deviceTimer?.cancel();
    unawaited(reportDeviceNow());
    _deviceTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(reportDeviceNow());
    });
  }

  Future<void> reportDeviceNow() async {
    if (!state.isLoggedIn) {
      return;
    }
    await _deviceReporter.report(_client);
  }

  Future<void> _waitForInit() async {
    for (var i = 0; i < 200; i++) {
      if (ref.read(initProvider)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  Future<void> login(String email, String password) async {
    final fingerprint = await FreeVpnDeviceFingerprint.shared.fingerprint();
    await _auth(
      () => _client.login(email, password, deviceFingerprint: fingerprint),
    );
  }

  Future<void> register(String email, String password) async {
    final fingerprint = await FreeVpnDeviceFingerprint.shared.fingerprint();
    await _auth(
      () => _client.register(email, password, deviceFingerprint: fingerprint),
    );
  }

  Future<void> guestLogin() async {
    final fingerprint = await FreeVpnDeviceFingerprint.shared.fingerprint();
    await _auth(
      () => _client.guest(deviceFingerprint: fingerprint),
      guest: true,
    );
  }

  Future<void> _auth(
    Future<FreeVpnUser> Function() action, {
    bool guest = false,
  }) async {
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final user = await action();
      _pendingConfig = null;
      _reporter.reset();
      state = state.copyWith(
        status: FreeVpnAuthStatus.loggedIn,
        email: user.email,
        user: user,
        busy: false,
        hasPendingConfig: false,
        isGuest: guest && (user.isGuest || !user.restored),
        usingCachedConfig: false,
      );
      _startConfigTimer();
      await syncConfig(force: true);
      _startDeviceHeartbeat();
      if (_autoConnectPending || await consumeFreeVpnAutoConnectRequest()) {
        _autoConnectPending = false;
        unawaited(_connectFromRequest());
      }
    } on FreeVpnApiException catch (e) {
      state = state.copyWith(
        busy: false,
        status: e.isForbidden
            ? FreeVpnAuthStatus.disabled
            : FreeVpnAuthStatus.loggedOut,
        message: e.isForbidden ? '账号已被禁用，请联系管理员' : e.message,
      );
      rethrow;
    } catch (e) {
      state = state.copyWith(busy: false, message: e.toString());
      rethrow;
    }
  }

  Future<void> refreshMe() async {
    if (!state.isLoggedIn) {
      return;
    }
    try {
      final user = await _client.me();
      state = state.copyWith(
        user: user,
        email: user.email,
        isGuest: state.isGuest || user.isGuest,
      );
    } on FreeVpnApiException catch (e) {
      if (e.isOfflineFailure) {
        _enterOfflineCacheMode();
      } else {
        await _handleAuthError(e);
      }
    } catch (_) {}
  }

  Future<bool> syncConfig({
    bool force = false,
    bool applyIfConnected = false,
  }) async {
    if (_syncing || !state.isLoggedIn) {
      return false;
    }
    _syncing = true;
    try {
      return await _syncConfigOnce(
        force: force,
        applyIfConnected: applyIfConnected,
        allowGuestRetry: true,
      );
    } finally {
      _syncing = false;
    }
  }

  /// Manual 刷新节点: force-fetch bypassing the ETag and apply at once,
  /// connected or not. applyProfile hot-pushes the config to the core
  /// without stopping the listener or the VPN tunnel (the redeem flow
  /// already relies on this), and _ensureSelection re-asserts the
  /// remembered selection, so a live connection keeps its node. Any
  /// failure keeps the existing nodes and session untouched; only a
  /// dead guest token is silently re-minted, as in syncConfig.
  Future<FreeVpnRefreshResult> refreshNodes() async {
    const failure = (message: '刷新失败，已保留原节点', success: false);
    if (state.refreshingNodes) {
      return (message: '正在刷新节点…', success: true);
    }
    if (!state.isLoggedIn) {
      return failure;
    }
    if (state.busy) {
      return (message: '正在处理中，请稍后再刷新', success: false);
    }
    state = state.copyWith(refreshingNodes: true);
    try {
      // Let an in-flight periodic sync land first; _syncing then
      // blocks the next one until the refresh is done.
      for (var i = 0; _syncing && i < 75; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      if (_syncing) {
        return failure;
      }
      _syncing = true;
      try {
        return await _refreshNodesOnce(allowGuestRetry: true);
      } finally {
        _syncing = false;
      }
    } finally {
      state = state.copyWith(refreshingNodes: false);
    }
  }

  Future<FreeVpnRefreshResult> _refreshNodesOnce({
    required bool allowGuestRetry,
  }) async {
    const failure = (message: '刷新失败，已保留原节点', success: false);
    final FreeVpnClientConfig config;
    try {
      final result = await _client.fetchConfig(force: true);
      final fetched = result.config;
      if (result.notModified || fetched == null) {
        return failure;
      }
      config = fetched;
    } on FreeVpnApiException catch (e) {
      if (e.isUnauthorized && allowGuestRetry && state.isGuest) {
        if (await _reguest()) {
          return _refreshNodesOnce(allowGuestRetry: false);
        }
      }
      state = state.copyWith(message: failure.message);
      return failure;
    } catch (_) {
      state = state.copyWith(message: failure.message);
      return failure;
    }
    final count = freeVpnNodeCount(config);
    if (freeVpnConfigUnchanged(state.config, config) &&
        _freeVpnProfile != null) {
      _pendingConfig = null;
      state = state.copyWith(
        config: config,
        traffic: config.traffic,
        hasPendingConfig: false,
        usingCachedConfig: false,
        clearMessage: true,
      );
      unawaited(pingAllNodes());
      return (message: '已是最新，共 $count 个节点', success: true);
    }
    final wasConnected = ref.read(isStartProvider);
    try {
      await _applyConfig(config);
    } catch (_) {
      state = state.copyWith(message: failure.message);
      return failure;
    }
    _pendingConfig = null;
    final autoNode = state.autoNode;
    final members =
        ref.read(groupsProvider).getGroup(freeVpnProxyGroup)?.all ?? const [];
    final autoNodeGone =
        autoNode != null && !members.any((proxy) => proxy.name == autoNode);
    state = state.copyWith(
      config: config,
      traffic: config.traffic,
      hasPendingConfig: false,
      usingCachedConfig: false,
      clearMessage: true,
      clearAutoNode: autoNodeGone,
    );
    // _applyConfig cleared the stale TCP ping results; measure the
    // new node set so the node page and home delay refill.
    unawaited(pingAllNodes());
    if (wasConnected && !ref.read(isStartProvider)) {
      final restarted = await ref
          .read(setupActionProvider.notifier)
          .setRunning(true);
      return (
        message: restarted
            ? '已更新，共 $count 个节点，已自动重新连接'
            : '已更新，共 $count 个节点，请手动重新连接',
        success: restarted,
      );
    }
    return (message: '已更新，共 $count 个节点', success: true);
  }

  Future<bool> _syncConfigOnce({
    required bool force,
    required bool applyIfConnected,
    required bool allowGuestRetry,
  }) async {
    try {
      final result = await _client.fetchConfig(force: force);
      if (result.notModified) {
        state = state.copyWith(usingCachedConfig: false, clearMessage: true);
        final pending = _pendingConfig;
        if (pending != null &&
            (applyIfConnected || !ref.read(isStartProvider))) {
          await _applyConfig(pending);
          _pendingConfig = null;
          state = state.copyWith(hasPendingConfig: false);
        }
        return true;
      }
      final config = result.config;
      if (config == null) {
        return false;
      }
      state = state.copyWith(
        config: config,
        traffic: config.traffic,
        clearMessage: true,
        usingCachedConfig: false,
      );
      if (ref.read(isStartProvider) && !applyIfConnected) {
        _pendingConfig = config;
        state = state.copyWith(hasPendingConfig: true);
        return true;
      }
      await _applyConfig(config);
      _pendingConfig = null;
      state = state.copyWith(hasPendingConfig: false);
      return true;
    } on FreeVpnApiException catch (e) {
      if (e.isUnauthorized && allowGuestRetry && state.isGuest) {
        if (await _reguest()) {
          return _syncConfigOnce(
            force: true,
            applyIfConnected: applyIfConnected,
            allowGuestRetry: false,
          );
        }
        // Re-mint failed (backend went away): keep the cached profile
        // usable instead of kicking the user back to the login page.
        if (await _enterOfflineCacheModeAfterInit()) {
          return false;
        }
        await _handleAuthError(e, allowReguest: false);
        return false;
      }
      if (e.isOfflineFailure) {
        if (!await _enterOfflineCacheModeAfterInit()) {
          state = state.copyWith(message: '服务器暂时连不上，请检查网络后重试');
        }
        return false;
      }
      await _handleAuthError(e, allowReguest: false);
      if (!e.isUnauthorized && !e.isForbidden) {
        state = state.copyWith(message: e.message);
      }
      return false;
    } catch (e) {
      state = state.copyWith(message: '配置同步失败：$e');
      return false;
    }
  }

  /// Dead guest token: silently mint a fresh guest account once.
  Future<bool> _reguest() async {
    if (_reguesting || !state.isGuest) {
      return false;
    }
    _reguesting = true;
    try {
      final fingerprint = await FreeVpnDeviceFingerprint.shared.fingerprint();
      final user = await _client.guest(
        keepCache: true,
        deviceFingerprint: fingerprint,
      );
      _pendingConfig = null;
      state = state.copyWith(
        status: FreeVpnAuthStatus.loggedIn,
        user: user,
        email: user.email,
        isGuest: user.isGuest || !user.restored,
        hasPendingConfig: false,
        clearMessage: true,
      );
      unawaited(reportDeviceNow());
      return true;
    } catch (_) {
      return false;
    } finally {
      _reguesting = false;
    }
  }

  bool get _hasCachedConfig => state.config != null || _freeVpnProfile != null;

  /// Stay logged in on the cached profile; returns false when there is
  /// no cache to fall back on (first-ever use still needs the backend).
  bool _enterOfflineCacheMode() {
    if (!state.isLoggedIn || !_hasCachedConfig) {
      return false;
    }
    state = state.copyWith(usingCachedConfig: true, clearMessage: true);
    return true;
  }

  /// At launch the profile list may not be loaded yet when the first
  /// sync fails; wait for it before deciding there is no cache.
  Future<bool> _enterOfflineCacheModeAfterInit() async {
    if (_enterOfflineCacheMode()) {
      return true;
    }
    await _waitForInit();
    return _enterOfflineCacheMode();
  }

  Future<void> _handleAuthError(
    FreeVpnApiException e, {
    bool allowReguest = true,
  }) async {
    if (e.isUnauthorized && allowReguest && state.isGuest) {
      if (await _reguest()) {
        unawaited(syncConfig(force: true));
        return;
      }
      if (await _enterOfflineCacheModeAfterInit()) {
        return;
      }
    }
    if (e.isUnauthorized) {
      _configTimer?.cancel();
      _trafficTimer?.cancel();
      _deviceTimer?.cancel();
      await _client.clearToken();
      state = state.copyWith(
        status: FreeVpnAuthStatus.loggedOut,
        message: '登录已过期，请重新登录',
        usingCachedConfig: false,
      );
      await _stopCore();
    } else if (e.isForbidden) {
      _configTimer?.cancel();
      _trafficTimer?.cancel();
      _deviceTimer?.cancel();
      await _client.clearToken();
      state = state.copyWith(
        status: FreeVpnAuthStatus.disabled,
        message: '账号已被禁用，请联系管理员',
        usingCachedConfig: false,
      );
      await _stopCore();
    }
  }

  Future<void> _stopCore() async {
    if (!ref.read(isStartProvider)) {
      return;
    }
    try {
      await ref.read(setupActionProvider.notifier).setRunning(false);
    } catch (_) {}
  }

  Profile? get _freeVpnProfile {
    for (final profile in ref.read(profilesProvider)) {
      if (profile.label == freeVpnAppName &&
          profile.type == ProfileType.file &&
          profile.url.isEmpty) {
        return profile;
      }
    }
    return null;
  }

  Future<void> _applyConfig(FreeVpnClientConfig config) async {
    await _waitForInit();
    final existing = _freeVpnProfile;
    final base = existing ?? Profile.normal(label: freeVpnAppName);
    final saved = await base
        .copyWith(
          label: freeVpnAppName,
          type: ProfileType.file,
          url: '',
          autoUpdate: false,
        )
        .saveFile(
          utf8.encode(config.clashConfigYaml),
          validate: (path, key) =>
              ref.read(coreHandlerProvider).validateProfile(path, key),
        );
    ref.read(profilesActionProvider.notifier).putProfile(saved);
    _pingTargetsCache = null;
    ref.read(tcpPingProvider.notifier).clear();
    ref.read(currentProfileIdProvider.notifier).value = saved.id;
    await ref.read(setupActionProvider.notifier).applyProfile(force: true);
    await _ensureSelection();
  }

  /// Raw PROXY selection persisted in the profile; may still name the
  /// legacy smart group or a removed node until [_ensureSelection]
  /// or a connect migrates it to a concrete node.
  String get rememberedSelection {
    final selected = ref.read(currentProfileProvider)?.selectedMap;
    return selected?[freeVpnProxyGroup] ?? '';
  }

  Future<void> _loadSelection() async {
    if (_selectionLoaded) {
      return;
    }
    _selectionLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final mode = prefs.getString(_selectionModeKey);
      state = state.copyWith(
        poolMode: FreeVpnPoolModeLabel.fromStorage(
          prefs.getString(_poolModeKey),
        ),
        favorites: (prefs.getStringList(freeVpnFavoritesKey) ?? []).toSet(),
        selectionMode: mode == 'manual'
            ? FreeVpnSelectionMode.manual
            : FreeVpnSelectionMode.auto,
        manualNode: mode == null ? null : prefs.getString(_manualNodeKey),
      );
    } catch (_) {}
  }

  Future<void> _saveSelection(
    FreeVpnSelectionMode mode,
    String? manualNode,
  ) async {
    _selectionLoaded = true;
    state = state.copyWith(
      selectionMode: mode,
      manualNode: manualNode,
      clearManualNode: manualNode == null,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _selectionModeKey,
        mode == FreeVpnSelectionMode.manual ? 'manual' : 'auto',
      );
      if (manualNode == null) {
        await prefs.remove(_manualNodeKey);
      } else {
        await prefs.setString(_manualNodeKey, manualNode);
      }
    } catch (_) {}
  }

  /// Valid concrete node names: the union of the synced config's node
  /// list and the saved profile file (offline cache), never the
  /// legacy smart group. Either source naming the selection keeps a
  /// manual pick; a name absent from both is stale.
  Future<Set<String>> _validNodeNames() async {
    final names = <String>{
      ...?state.config?.nodes
          .map((node) => node.name)
          .where((name) => name != freeVpnLegacySmartGroup),
    };
    final targets = await loadPingTargets();
    names.addAll(targets.map((target) => target.name));
    names.remove(freeVpnLegacySmartGroup);
    return names;
  }

  /// Concrete members of the PROXY group, legacy smart group removed.
  /// Falls back to the synced config's node list while the core has
  /// not published groups yet.
  List<String> _concreteMembers() {
    final group = ref.read(groupsProvider).getGroup(freeVpnProxyGroup);
    final members = [
      for (final proxy in group?.all ?? const <Proxy>[])
        if (proxy.name != freeVpnLegacySmartGroup) proxy.name,
    ];
    if (members.isNotEmpty) {
      return members;
    }
    return [
      for (final node in state.config?.nodes ?? const <FreeVpnNodeInfo>[])
        if (node.name != freeVpnLegacySmartGroup) node.name,
    ];
  }

  List<FreeVpnNodeEntry> nodeEntries() {
    return freeVpnNodeEntries(
      profileMembers: _concreteMembers(),
      configNodes: state.config?.nodes ?? const [],
      isPremiumUser: state.isPremium,
    );
  }

  Set<String> _poolCandidateNames() {
    final result = freeVpnPoolCandidates(
      entries: nodeEntries(),
      mode: state.poolMode,
      favorites: state.favorites,
      isPremiumUser: state.isPremium,
    );
    return result.names.toSet();
  }

  Future<void> setPoolMode(FreeVpnPoolMode mode) async {
    if (mode == state.poolMode &&
        state.selectionMode == FreeVpnSelectionMode.auto) {
      return;
    }
    state = state.copyWith(poolMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_poolModeKey, mode.storageValue);
    } catch (_) {}
    await _saveSelection(FreeVpnSelectionMode.auto, null);
    if (ref.read(isStartProvider) && !state.busy) {
      final ranked = await _pingRankedNodes(only: _poolCandidateNames());
      for (final next in ranked) {
        if (await _applySelection(next)) {
          state = state.copyWith(autoNode: next);
          unawaited(pingNode(next));
          return;
        }
      }
    }
  }

  Future<void> toggleFavorite(String name) async {
    final next = {...state.favorites};
    if (!next.remove(name)) {
      next.add(name);
    }
    state = state.copyWith(favorites: next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(freeVpnFavoritesKey, next.toList());
    } catch (_) {}
  }

  /// Tap a country card: ping that country's usable nodes, connect
  /// (or switch to) the fastest; it becomes the manual pick so a
  /// reconnect stays in that country.
  Future<void> connectCountry(String countryCode) async {
    if (state.busy) {
      return;
    }
    final names = {
      for (final entry in nodeEntries())
        if (!entry.locked && entry.country.code == countryCode) entry.name,
    };
    if (names.isEmpty) {
      return;
    }
    state = state.copyWith(busy: true, clearMessage: true);
    String? picked;
    try {
      final ranked = await _pingRankedNodes(only: names);
      picked = ranked.firstOrNull ?? names.first;
    } finally {
      state = state.copyWith(busy: false);
    }
    await selectNode(picked);
  }

  /// The manual node to respect, or null for auto selection. First
  /// run after the smart group was removed infers the mode from the
  /// persisted profile selection; a manual node that no longer
  /// exists migrates to auto.
  Future<String?> _manualSelection() async {
    await _loadSelection();
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_selectionModeKey) == null) {
      final inferred = sanitizeFreeVpnSelection(
        rememberedSelection,
        await _validNodeNames(),
      );
      await _saveSelection(
        inferred == null
            ? FreeVpnSelectionMode.auto
            : FreeVpnSelectionMode.manual,
        inferred,
      );
      return inferred;
    }
    if (state.selectionMode != FreeVpnSelectionMode.manual) {
      return null;
    }
    final manual = sanitizeFreeVpnSelection(
      state.manualNode ?? '',
      await _validNodeNames(),
    );
    if (manual == null) {
      await _saveSelection(FreeVpnSelectionMode.auto, null);
    }
    return manual;
  }

  /// Re-asserts a concrete selection in the selected map (directly,
  /// since changeProxy rolls back on failure) so the core never
  /// starts on the legacy smart group or a stale name, including
  /// starts that bypass [connect] such as the quick-settings tile.
  /// In auto mode this only parks a provisional concrete node; the
  /// fastest is measured and applied by [connect]. Returns the
  /// effective selection, or '' when no concrete node is known.
  Future<String> _ensureSelection() async {
    final manual = await _manualSelection();
    final concrete = _concreteMembers();
    String? effective;
    if (manual != null && (concrete.isEmpty || concrete.contains(manual))) {
      effective = manual;
    } else if (state.autoNode != null && concrete.contains(state.autoNode)) {
      effective = state.autoNode;
    } else if (concrete.contains(rememberedSelection)) {
      effective = rememberedSelection;
    } else if (concrete.isNotEmpty) {
      effective = concrete.first;
    } else {
      effective = manual;
    }
    if (effective != null && effective != rememberedSelection) {
      ref
          .read(profilesActionProvider.notifier)
          .updateCurrentSelectedMap(freeVpnProxyGroup, effective);
    }
    if (manual == null && effective != null && state.autoNode == null) {
      state = state.copyWith(autoNode: effective);
    }
    if (effective != null &&
        effective.isNotEmpty &&
        ref.read(isStartProvider)) {
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(groupName: freeVpnProxyGroup, proxyName: effective);
    }
    await _ensureGlobalSelection();
    return effective ?? '';
  }

  Future<void> _ensureGlobalSelection() async {
    if (ref.read(patchClashConfigProvider).mode != Mode.global) {
      return;
    }
    final globalGroup = ref.read(groupsProvider).getGroup('GLOBAL');
    if (globalGroup == null ||
        !globalGroup.all.any((proxy) => proxy.name == freeVpnProxyGroup)) {
      return;
    }
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap('GLOBAL', freeVpnProxyGroup);
    if (ref.read(isStartProvider)) {
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(groupName: 'GLOBAL', proxyName: freeVpnProxyGroup);
    }
  }

  /// Node endpoints parsed from the saved profile file, cached until the
  /// profile is rewritten. Empty when no profile is saved yet.
  Future<List<TcpPingTarget>> loadPingTargets() async {
    final profile = _freeVpnProfile;
    if (profile == null) {
      return const [];
    }
    try {
      final file = await profile.file;
      final stat = await file.stat();
      final key =
          '${profile.id}_${stat.modified.millisecondsSinceEpoch}_${stat.size}';
      final cached = _pingTargetsCache;
      if (cached != null && cached.$1 == key) {
        return cached.$2;
      }
      final targets = parseProxyTargets(await file.readAsString());
      _pingTargetsCache = (key, targets);
      return targets;
    } catch (_) {
      return const [];
    }
  }

  /// 测速 button: TCP-ping every node in the profile.
  Future<void> pingAllNodes() async {
    final targets = await loadPingTargets();
    if (targets.isEmpty) {
      return;
    }
    await ref.read(tcpPingProvider.notifier).pingAll(targets);
  }

  /// First node-page visit of a session with nothing measured yet.
  Future<void> pingAllNodesIfStale() async {
    final ping = ref.read(tcpPingProvider);
    if (ping.isTesting || ping.results.isNotEmpty) {
      return;
    }
    await pingAllNodes();
  }

  Future<void> pingNode(String proxyName) async {
    final targets = await loadPingTargets();
    for (final target in targets) {
      if (target.name == proxyName) {
        await ref.read(tcpPingProvider.notifier).pingOne(target);
        return;
      }
    }
  }

  /// Auto selection measurement: TCP-ping every concrete node and
  /// return the reachable names fastest first, without touching the
  /// core selection.
  Future<List<String>> _pingRankedNodes({
    Set<String> exclude = const {},
    Set<String>? only,
  }) async {
    try {
      final targets = [
        for (final target in await loadPingTargets())
          if (target.name != freeVpnLegacySmartGroup &&
              !exclude.contains(target.name) &&
              (only == null || only.contains(target.name)))
            target,
      ];
      if (targets.isEmpty) {
        return const [];
      }
      final results = await ref
          .read(tcpPingProvider.notifier)
          .pingAll(targets, deadline: const Duration(seconds: 4));
      return rankedPingNodes(results);
    } catch (_) {
      return const [];
    }
  }

  /// Apply a selection to the running core and confirm it stuck;
  /// changeProxy swallows errors and rolls back, so verify.
  Future<bool> _applySelection(String proxyName) async {
    await ref
        .read(proxiesActionProvider.notifier)
        .changeProxy(groupName: freeVpnProxyGroup, proxyName: proxyName);
    return rememberedSelection == proxyName;
  }

  Future<void> connect() async {
    if (state.busy || ref.read(isStartProvider)) {
      return;
    }
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await _waitForInit();
      await syncConfig();
      if (!state.isLoggedIn) {
        return;
      }
      if (_freeVpnProfile == null) {
        state = state.copyWith(message: '还没有可用配置，请检查网络后重试');
        return;
      }
      var attempt = await _connectOnce();
      final retried = !attempt.started;
      if (retried) {
        // One automatic retry: force-refresh the config (nodes may
        // have been renamed/rotated server-side), then ping again
        // and try the next fastest concrete node.
        state = state.copyWith(message: '连接失败，正在刷新节点自动重试…');
        await syncConfig(force: true);
        attempt = await _connectOnce(
          exclude: {if (attempt.target != null) attempt.target!},
        );
      }
      if (!attempt.started) {
        state = state.copyWith(message: '连接失败：节点不可达或配置异常，请点「刷新节点」后重试');
        return;
      }
      if (retried || state.usingCachedConfig) {
        state = state.copyWith(clearMessage: true);
      }
      final connectedNode = state.autoNode ?? state.manualNode;
      if (connectedNode != null && connectedNode.isNotEmpty) {
        unawaited(pingNode(connectedNode));
      }
      _reporter.observe(ref.read(totalTrafficProvider));
      _startTrafficTimer();
      unawaited(
        maybeShowFreeVpnBatteryPrompt(
          isIgnored: () => ref.read(batteryOptimizationIgnoredProvider.future),
          onRequest: () =>
              ref.read(batteryOptimizationIgnoredProvider.notifier).request(),
        ),
      );
    } catch (e) {
      state = state.copyWith(message: '连接失败：$e');
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// One connect attempt on a concrete node: the manual pick when
  /// there is one (unless [exclude]d by the retry), otherwise the
  /// fastest node by TCP ping. The pick is written to the selected
  /// map before the core starts, since that map is what the core
  /// starts with; it is re-asserted once running. No periodic
  /// retest while connected.
  Future<({bool started, String? target})> _connectOnce({
    Set<String> exclude = const {},
  }) async {
    final manual = await _manualSelection();
    final concrete = _concreteMembers();
    var ranked = const <String>[];
    String? target;
    if (manual != null && !exclude.contains(manual)) {
      target = manual;
      await pingNode(manual);
    } else {
      final pool = _poolCandidateNames();
      ranked = await _pingRankedNodes(exclude: exclude, only: pool);
      target =
          ranked.firstOrNull ??
          concrete
              .where((name) => pool.contains(name) && !exclude.contains(name))
              .firstOrNull ??
          concrete.where((name) => !exclude.contains(name)).firstOrNull ??
          concrete.firstOrNull;
    }
    if (target == null || target.isEmpty) {
      return (started: false, target: null);
    }
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(freeVpnProxyGroup, target);
    await _ensureGlobalSelection();
    bool started;
    try {
      started = await ref
          .read(setupActionProvider.notifier)
          .setRunning(true, initialize: !ref.read(initProvider));
    } catch (_) {
      return (started: false, target: target);
    }
    if (!started) {
      return (started: false, target: target);
    }
    if (!await _applySelection(target)) {
      // The core is up but refused the pick; walk the ranked list
      // to the next fastest concrete node that sticks.
      for (final next in ranked.skip(1)) {
        if (await _applySelection(next)) {
          target = next;
          break;
        }
      }
    }
    final auto = manual == null || exclude.contains(manual);
    state = state.copyWith(
      autoNode: auto ? target : null,
      clearAutoNode: !auto,
    );
    return (started: true, target: target);
  }

  Future<void> disconnect() async {
    if (state.busy) {
      return;
    }
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await reportTrafficNow();
      await ref.read(setupActionProvider.notifier).setRunning(false);
      _trafficTimer?.cancel();
      _trafficTimer = null;
      // autoNode stays for display; the persisted mode decides
      // whether the next connect re-pings (auto) or reuses the
      // manual node.
      final pending = _pendingConfig;
      if (pending != null) {
        await _applyConfig(pending);
        _pendingConfig = null;
        state = state.copyWith(hasPendingConfig: false);
      }
    } catch (e) {
      state = state.copyWith(message: '断开失败：$e');
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// Manual node pick from the node page. The legacy smart group is
  /// never listed; if it is ever passed, it means auto selection.
  Future<void> selectNode(String proxyName) async {
    if (proxyName == freeVpnLegacySmartGroup) {
      await _saveSelection(FreeVpnSelectionMode.auto, null);
      if (!ref.read(isStartProvider)) {
        await connect();
        return;
      }
      final ranked = await _pingRankedNodes(only: _poolCandidateNames());
      for (final next in ranked) {
        if (await _applySelection(next)) {
          state = state.copyWith(autoNode: next);
          return;
        }
      }
      return;
    }
    await _saveSelection(FreeVpnSelectionMode.manual, proxyName);
    state = state.copyWith(clearAutoNode: true);
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(freeVpnProxyGroup, proxyName);
    if (!ref.read(isStartProvider)) {
      await connect();
      return;
    }
    await ref
        .read(proxiesActionProvider.notifier)
        .changeProxy(groupName: freeVpnProxyGroup, proxyName: proxyName);
    unawaited(pingNode(proxyName));
  }

  Future<void> setGlobalMode(bool global) async {
    final mode = global ? Mode.global : Mode.rule;
    if (ref.read(patchClashConfigProvider).mode == mode) {
      return;
    }
    ref.read(setupActionProvider.notifier).changeMode(mode);
    ref
        .read(proxiesActionProvider.notifier)
        .updateCurrentGroupName(freeVpnProxyGroup);
    if (global) {
      await _ensureSelection();
    }
  }

  Future<void> redeem(String code) async {
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await _redeemOnce(code, allowGuestRetry: true);
    } on FreeVpnApiException catch (e) {
      await _handleAuthError(e, allowReguest: false);
      state = state.copyWith(message: e.message);
      rethrow;
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  Future<void> _redeemOnce(String code, {required bool allowGuestRetry}) async {
    try {
      final user = await _client.redeem(code);
      state = state.copyWith(user: user, email: user.email);
      final synced = await syncConfig(force: true, applyIfConnected: true);
      if (synced) {
        state = state.copyWith(message: '兑换成功');
      }
    } on FreeVpnApiException catch (e) {
      if (e.isUnauthorized && allowGuestRetry && state.isGuest) {
        if (await _reguest()) {
          await _redeemOnce(code, allowGuestRetry: false);
          return;
        }
      }
      rethrow;
    }
  }

  Future<void> reportTrafficNow() async {
    if (!state.isLoggedIn) {
      return;
    }
    try {
      final onlyProxy = ref.read(
        appSettingProvider.select((setting) => setting.onlyStatisticsProxy),
      );
      Traffic total;
      try {
        total = await ref.read(coreHandlerProvider).getTotalTraffic(onlyProxy);
      } catch (_) {
        total = ref.read(totalTrafficProvider);
      }
      final totals = await _reporter.report(_client, total);
      state = state.copyWith(
        traffic: totals ?? state.traffic,
        unreportedUp: _reporter.pendingUp,
        unreportedDown: _reporter.pendingDown,
      );
    } on FreeVpnApiException catch (e) {
      await _handleAuthError(e);
    } catch (_) {}
  }

  Future<void> logout() async {
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await reportTrafficNow();
      await _stopCore();
    } finally {
      _configTimer?.cancel();
      _trafficTimer?.cancel();
      _deviceTimer?.cancel();
      _pendingConfig = null;
      _pingTargetsCache = null;
      ref.read(tcpPingProvider.notifier).clear();
      _reporter.reset();
      await _client.logout();
      state = FreeVpnState(
        status: FreeVpnAuthStatus.loggedOut,
        selectionMode: state.selectionMode,
        manualNode: state.manualNode,
        bootAutoConnect: state.bootAutoConnect,
        poolMode: state.poolMode,
        favorites: state.favorites,
      );
    }
  }
}
