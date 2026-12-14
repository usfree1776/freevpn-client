import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'battery_prompt.dart';
import 'device_reporter.dart';
import 'tcp_ping.dart';
import 'traffic_reporter.dart';

const freeVpnProxyGroup = 'PROXY';
const freeVpnSmartGroup = '智能线路';

/// The selection to keep: a manual pick survives only while a node
/// with that name exists; with no known nodes nothing is judged stale.
String sanitizeFreeVpnSelection(String selection, Set<String> validNames) {
  if (selection == freeVpnSmartGroup ||
      validNames.isEmpty ||
      validNames.contains(selection)) {
    return selection;
  }
  return freeVpnSmartGroup;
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

  /// Node the smart selection picked by TCP ping for this connection.
  /// Null in manual selection and when the smart group itself is the
  /// fallback. Disconnecting restores the smart selection, so the next
  /// connect pings and picks again.
  final String? autoNode;

  /// A manual 刷新节点 fetch/apply is in flight; buttons disable.
  final bool refreshingNodes;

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
    if (ref.read(patchClashConfigProvider).mode == Mode.direct) {
      ref.read(setupActionProvider.notifier).changeMode(Mode.rule);
    }
    final loggedIn = await _client.isLoggedIn;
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
    );
    _startConfigTimer();
    unawaited(refreshMe());
    unawaited(syncConfig().whenComplete(_startDeviceHeartbeat));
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
    await _auth(() => _client.login(email, password));
  }

  Future<void> register(String email, String password) async {
    await _auth(() => _client.register(email, password));
  }

  Future<void> guestLogin() async {
    await _auth(_client.guest, guest: true);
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
        isGuest: guest,
        usingCachedConfig: false,
      );
      _startConfigTimer();
      await syncConfig(force: true);
      _startDeviceHeartbeat();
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
      final user = await _client.guest(keepCache: true);
      _pendingConfig = null;
      state = state.copyWith(
        status: FreeVpnAuthStatus.loggedIn,
        user: user,
        email: user.email,
        isGuest: true,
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

  String get rememberedSelection {
    final selected = ref.read(currentProfileProvider)?.selectedMap;
    final value = selected?[freeVpnProxyGroup];
    return value == null || value.isEmpty ? freeVpnSmartGroup : value;
  }

  /// Valid node names: the union of the synced config's node list and
  /// the saved profile file (offline cache). Either source naming the
  /// selection keeps a manual pick; a name absent from both is stale.
  Future<Set<String>> _validNodeNames() async {
    final names = <String>{...?state.config?.nodes.map((node) => node.name)};
    final targets = await loadPingTargets();
    names.addAll(targets.map((target) => target.name));
    return names;
  }

  /// A persisted selection can outlive the node it names (e.g. nodes
  /// renamed server-side). Such a stale name makes the core refuse to
  /// start, so reset it to the smart group directly in the selected
  /// map -- changeProxy would roll back to the stale name on failure.
  /// Returns the sanitized selection.
  Future<String> _sanitizeSelection() async {
    final selection = rememberedSelection;
    if (selection == freeVpnSmartGroup) {
      return selection;
    }
    final sanitized = sanitizeFreeVpnSelection(
      selection,
      await _validNodeNames(),
    );
    if (sanitized == selection) {
      return selection;
    }
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(freeVpnProxyGroup, freeVpnSmartGroup);
    state = state.copyWith(clearAutoNode: true);
    return freeVpnSmartGroup;
  }

  /// Sanitizes the persisted selection and re-asserts it, returning
  /// the effective selection the core will start (or is running) with.
  Future<String> _ensureSelection() async {
    final selection = await _sanitizeSelection();
    final groups = ref.read(groupsProvider);
    final proxyGroup = groups.getGroup(freeVpnProxyGroup);
    if (proxyGroup == null) {
      return selection;
    }
    var effective = selection;
    final isMember = proxyGroup.all.any((proxy) => proxy.name == effective);
    if (!isMember) {
      effective = proxyGroup.all.any((proxy) => proxy.name == freeVpnSmartGroup)
          ? freeVpnSmartGroup
          : (proxyGroup.all.isEmpty ? '' : proxyGroup.all.first.name);
      if (effective.isNotEmpty && effective != selection) {
        ref
            .read(profilesActionProvider.notifier)
            .updateCurrentSelectedMap(freeVpnProxyGroup, effective);
      }
    }
    if (effective.isNotEmpty && ref.read(isStartProvider)) {
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(groupName: freeVpnProxyGroup, proxyName: effective);
    }
    if (ref.read(patchClashConfigProvider).mode == Mode.global) {
      final globalGroup = groups.getGroup('GLOBAL');
      if (globalGroup != null &&
          globalGroup.all.any((proxy) => proxy.name == freeVpnProxyGroup)) {
        ref
            .read(profilesActionProvider.notifier)
            .updateCurrentSelectedMap('GLOBAL', freeVpnProxyGroup);
        if (ref.read(isStartProvider)) {
          await ref
              .read(proxiesActionProvider.notifier)
              .changeProxy(groupName: 'GLOBAL', proxyName: freeVpnProxyGroup);
        }
      }
    }
    return effective;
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

  /// Smart selection measurement: TCP-ping every node and return the
  /// fastest reachable name, without touching the core selection.
  /// The caller applies it after the core has started, because
  /// changeProxy against a stopped core fails and rolls the
  /// persisted selection back. Null when nothing answered.
  Future<String?> _pingFastestNode() async {
    try {
      final targets = await loadPingTargets();
      if (targets.isEmpty) {
        return null;
      }
      final results = await ref
          .read(tcpPingProvider.notifier)
          .pingAll(targets, deadline: const Duration(seconds: 4));
      return fastestPingNode(results);
    } catch (_) {
      return null;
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

  Future<void> _selectSmartGroupFallback() async {
    state = state.copyWith(clearAutoNode: true);
    await ref
        .read(proxiesActionProvider.notifier)
        .changeProxy(
          groupName: freeVpnProxyGroup,
          proxyName: freeVpnSmartGroup,
        );
    if (ref.read(isStartProvider)) {
      _delayTestSmartGroup();
    }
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
      var started = await _connectOnce();
      final retried = !started;
      if (retried) {
        // One automatic retry: force-refresh the config (nodes may
        // have been renamed/rotated server-side), reset any stale
        // selection to smart, and start again before giving up.
        state = state.copyWith(message: '连接失败，正在刷新节点自动重试…');
        await syncConfig(force: true);
        ref
            .read(profilesActionProvider.notifier)
            .updateCurrentSelectedMap(freeVpnProxyGroup, freeVpnSmartGroup);
        state = state.copyWith(clearAutoNode: true);
        started = await _connectOnce();
      }
      if (!started) {
        state = state.copyWith(message: '连接失败：节点不可达或配置异常，请点「刷新节点」后重试');
        return;
      }
      if (retried || state.usingCachedConfig) {
        state = state.copyWith(clearMessage: true);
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

  /// One connect attempt. Selection changes are applied only after
  /// the core is running; before that the persisted selected map is
  /// what the core starts with, so it must hold a valid name.
  Future<bool> _connectOnce() async {
    final selection = await _ensureSelection();
    String? fastest;
    var smartFallback = false;
    if (selection == freeVpnSmartGroup || selection.isEmpty) {
      fastest = await _pingFastestNode();
      smartFallback = fastest == null;
    } else {
      state = state.copyWith(clearAutoNode: true);
      await pingNode(selection);
    }
    bool started;
    try {
      started = await ref
          .read(setupActionProvider.notifier)
          .setRunning(true, initialize: !ref.read(initProvider));
    } catch (_) {
      return false;
    }
    if (!started) {
      return false;
    }
    if (fastest != null) {
      if (await _applySelection(fastest)) {
        state = state.copyWith(autoNode: fastest);
      } else {
        smartFallback = true;
      }
    }
    if (smartFallback) {
      await _selectSmartGroupFallback();
    }
    return true;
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
      if (state.autoNode != null) {
        // The picked node was this connection's smart choice, not a manual
        // selection; restore smart so reconnecting pings and picks again.
        ref
            .read(profilesActionProvider.notifier)
            .updateCurrentSelectedMap(freeVpnProxyGroup, freeVpnSmartGroup);
        state = state.copyWith(clearAutoNode: true);
      }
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

  void _delayTestSmartGroup() {
    final group = ref.read(groupsProvider).getGroup(freeVpnSmartGroup);
    if (group == null || group.all.isEmpty) {
      return;
    }
    unawaited(
      ref.read(proxiesActionProvider.notifier).delayTestGroups([group]),
    );
  }

  Future<void> selectNode(String proxyName) async {
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(freeVpnProxyGroup, proxyName);
    if (!ref.read(isStartProvider)) {
      await connect();
      return;
    }
    if (proxyName == freeVpnSmartGroup) {
      final fastest = await _pingFastestNode();
      if (fastest != null && await _applySelection(fastest)) {
        state = state.copyWith(autoNode: fastest);
      } else {
        await _selectSmartGroupFallback();
      }
      return;
    }
    state = state.copyWith(clearAutoNode: true);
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
      state = const FreeVpnState(status: FreeVpnAuthStatus.loggedOut);
    }
  }
}
