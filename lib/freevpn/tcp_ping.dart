import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:fl_clash/common/yaml.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Legacy auto group in older cached configs. Never shown; concrete
/// nodes are selected directly, so this entry is filtered out of the
/// node list and a persisted selection naming it migrates to auto.
const freeVpnLegacySmartGroup = '智能线路';

/// Display-only cleanup for node names from older cached profiles, whose
/// names still carry the source branding the backend no longer sends.
String displayNodeName(String name) {
  var result = String.fromCharCodes(
    name.runes.where((rune) => rune < 0x1F1E6 || rune > 0x1F1FF),
  );
  result = result.replaceAll('官方优选', '线路');
  result = result.replaceAll(
    RegExp(r'(?<![A-Za-z])CF(?![A-Za-z])', caseSensitive: false),
    '',
  );
  result = result
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(RegExp(r'^[-·|]\s*'), '');
  return result.isEmpty ? name : result;
}

/// Display-only group name; internal core group names never change.
String displayGroupName(String name) {
  return switch (name) {
    'PROXY' => '线路选择',
    'GLOBAL' => '全局',
    _ => displayNodeName(name),
  };
}

/// Display-only proxy/group type label.
String displayProxyType(String type) {
  return switch (type) {
    'Selector' => '手动选择',
    'URLTest' => '智能选择',
    'Fallback' => '自动切换',
    'LoadBalance' => '负载均衡',
    _ => '加密线路',
  };
}

class TcpPingTarget {
  const TcpPingTarget({
    required this.name,
    required this.server,
    required this.port,
  });

  final String name;
  final String server;
  final int port;
}

/// Node endpoints from the saved profile YAML (`proxies:` entries).
/// Server and port stay in memory for the ping only; never displayed.
List<TcpPingTarget> parseProxyTargets(String yamlContent) {
  final Object? root;
  try {
    root = loadPlainYaml(yamlContent);
  } catch (_) {
    return const [];
  }
  if (root is! Map) {
    return const [];
  }
  final proxies = root['proxies'];
  if (proxies is! List) {
    return const [];
  }
  final targets = <TcpPingTarget>[];
  final seen = <String>{};
  for (final entry in proxies) {
    if (entry is! Map) {
      continue;
    }
    final name = entry['name']?.toString() ?? '';
    final server = entry['server']?.toString() ?? '';
    final rawPort = entry['port'];
    final port = rawPort is int
        ? rawPort
        : int.tryParse(rawPort?.toString() ?? '');
    if (name.isEmpty ||
        server.isEmpty ||
        port == null ||
        port <= 0 ||
        port > 65535 ||
        !seen.add(name)) {
      continue;
    }
    targets.add(TcpPingTarget(name: name, server: server, port: port));
  }
  return targets;
}

/// TCP connect time in milliseconds, or null when unreachable in time.
Future<int?> tcpPingMs(
  TcpPingTarget target, {
  Duration timeout = const Duration(milliseconds: 2500),
}) async {
  final stopwatch = Stopwatch()..start();
  Socket? socket;
  try {
    socket = await Socket.connect(target.server, target.port, timeout: timeout);
    stopwatch.stop();
    return max(1, stopwatch.elapsedMilliseconds);
  } catch (_) {
    return null;
  } finally {
    socket?.destroy();
  }
}

/// Reachable node names in [results], fastest first.
List<String> rankedPingNodes(Map<String, int?> results) {
  final reachable = [
    for (final entry in results.entries)
      if (entry.value != null) entry,
  ]..sort((a, b) => a.value!.compareTo(b.value!));
  return [for (final entry in reachable) entry.key];
}

/// Fastest reachable node name in [results], or null when none answered.
String? fastestPingNode(Map<String, int?> results) =>
    rankedPingNodes(results).firstOrNull;

class TcpPingState {
  const TcpPingState({
    this.results = const {},
    this.testing = const {},
    this.isTesting = false,
    this.updatedAt = const {},
  });

  /// Last measured connect time per node name; null means it timed out.
  /// A name absent from the map has not been tested yet.
  final Map<String, int?> results;
  final Set<String> testing;
  final bool isTesting;

  /// When each node's result last landed, for the freshness label.
  final Map<String, DateTime> updatedAt;

  TcpPingState copyWith({
    Map<String, int?>? results,
    Set<String>? testing,
    bool? isTesting,
    Map<String, DateTime>? updatedAt,
  }) {
    return TcpPingState(
      results: results ?? this.results,
      testing: testing ?? this.testing,
      isTesting: isTesting ?? this.isTesting,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

final tcpPingProvider = NotifierProvider<TcpPingNotifier, TcpPingState>(
  TcpPingNotifier.new,
);

class TcpPingNotifier extends Notifier<TcpPingState> {
  /// Latest run token per node name. A single-node retest must not
  /// cancel an in-flight ping-all (that left stale values on screen),
  /// and a slow older run must not overwrite a newer result.
  final Map<String, int> _runs = {};
  int _epoch = 0;

  @override
  TcpPingState build() => const TcpPingState();

  int _claim(String name) {
    final token = (_runs[name] ?? 0) + 1;
    _runs[name] = token;
    return token;
  }

  bool _isCurrent(String name, int token, int epoch) =>
      epoch == _epoch && _runs[name] == token;

  void clear() {
    _epoch++;
    _runs.clear();
    state = const TcpPingState();
  }

  Future<int?> pingOne(
    TcpPingTarget target, {
    Duration timeout = const Duration(milliseconds: 2500),
  }) async {
    final epoch = _epoch;
    final token = _claim(target.name);
    state = state.copyWith(
      testing: {...state.testing, target.name},
      isTesting: true,
    );
    final ms = await tcpPingMs(target, timeout: timeout);
    if (_isCurrent(target.name, token, epoch)) {
      final testing = {...state.testing}..remove(target.name);
      state = state.copyWith(
        results: {...state.results, target.name: ms},
        updatedAt: {...state.updatedAt, target.name: DateTime.now()},
        testing: testing,
        isTesting: testing.isNotEmpty,
      );
    }
    return ms;
  }

  /// Pings every target with bounded concurrency. Results are published
  /// to state in batches (at most one update per 250 ms) so a 99-node
  /// sweep does not rebuild every listening row per landed result.
  /// Targets not started before [deadline] are left out of the returned
  /// map; a newer run for the same node supersedes this one.
  Future<Map<String, int?>> pingAll(
    List<TcpPingTarget> targets, {
    Duration timeout = const Duration(milliseconds: 2500),
    Duration? deadline,
    int concurrency = 6,
  }) async {
    final epoch = _epoch;
    final tokens = {
      for (final target in targets) target.name: _claim(target.name),
    };
    final results = <String, int?>{};
    if (targets.isEmpty) {
      state = state.copyWith(testing: const {}, isTesting: false);
      return results;
    }
    state = state.copyWith(
      testing: {...state.testing, for (final target in targets) target.name},
      isTesting: true,
    );
    final pending = <String, int?>{};
    Timer? flushTimer;
    void flush() {
      flushTimer?.cancel();
      flushTimer = null;
      if (pending.isEmpty || epoch != _epoch) {
        pending.clear();
        return;
      }
      final landed = Map<String, int?>.of(pending);
      pending.clear();
      final now = DateTime.now();
      state = state.copyWith(
        results: {...state.results, ...landed},
        updatedAt: {
          ...state.updatedAt,
          for (final name in landed.keys) name: now,
        },
        testing: {...state.testing}..removeAll(landed.keys),
      );
    }

    final startedAt = DateTime.now();
    var nextIndex = 0;
    Future<void> worker() async {
      while (nextIndex < targets.length) {
        if (deadline != null &&
            DateTime.now().difference(startedAt) >= deadline) {
          return;
        }
        final target = targets[nextIndex++];
        final ms = await tcpPingMs(target, timeout: timeout);
        results[target.name] = ms;
        if (_isCurrent(target.name, tokens[target.name]!, epoch)) {
          pending[target.name] = ms;
          flushTimer ??= Timer(const Duration(milliseconds: 250), flush);
        }
      }
    }

    final workers = min(concurrency, targets.length);
    await Future.wait([for (var i = 0; i < workers; i++) worker()]);
    flush();
    if (epoch == _epoch) {
      final testing = {
        for (final name in state.testing)
          if (!tokens.containsKey(name) ||
              !_isCurrent(name, tokens[name]!, epoch))
            name,
      };
      state = state.copyWith(testing: testing, isTesting: testing.isNotEmpty);
    }
    return results;
  }
}
