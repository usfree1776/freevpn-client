import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'freevpn_controller.dart';
import 'freevpn_theme.dart';
import 'freevpn_widgets.dart';
import 'node_meta.dart';
import 'tcp_ping.dart';

enum _Phase { idle, latency, download, upload, done }

class FreeVpnSpeedPage extends ConsumerStatefulWidget {
  const FreeVpnSpeedPage({super.key});

  @override
  ConsumerState<FreeVpnSpeedPage> createState() => _FreeVpnSpeedPageState();
}

class _FreeVpnSpeedPageState extends ConsumerState<FreeVpnSpeedPage> {
  _Phase _phase = _Phase.idle;
  double? _downloadBps;
  double? _uploadBps;
  String? _downloadError;
  String? _uploadError;
  double _progress = 0;
  bool _cancelled = false;
  HttpClient? _client;

  bool get _testing =>
      _phase == _Phase.latency ||
      _phase == _Phase.download ||
      _phase == _Phase.upload;

  @override
  void dispose() {
    _cancelled = true;
    _client?.close(force: true);
    super.dispose();
  }

  void _cancel() {
    _cancelled = true;
    _client?.close(force: true);
    if (mounted) {
      setState(() {
        _phase = _Phase.idle;
        _progress = 0;
      });
    }
  }

  Future<void> _start(String? currentNode) async {
    setState(() {
      _phase = _Phase.latency;
      _downloadBps = null;
      _uploadBps = null;
      _downloadError = null;
      _uploadError = null;
      _progress = 0;
      _cancelled = false;
    });
    final controller = ref.read(freeVpnControllerProvider.notifier);
    if (currentNode != null && currentNode.isNotEmpty) {
      await controller.pingNode(currentNode);
    }
    if (_cancelled || !mounted) {
      return;
    }
    await controller.pingAllNodes();
    if (_cancelled || !mounted) {
      return;
    }
    setState(() {
      _phase = _Phase.download;
      _progress = 0;
    });
    final download = await _measureDownload();
    if (_cancelled || !mounted) {
      return;
    }
    setState(() {
      _downloadBps = download.$1;
      _downloadError = download.$2;
      _phase = _Phase.upload;
      _progress = 0;
    });
    final upload = await _measureUpload();
    if (_cancelled || !mounted) {
      return;
    }
    setState(() {
      _uploadBps = upload.$1;
      _uploadError = upload.$2;
      _phase = _Phase.done;
      _progress = 1;
    });
  }

  /// Throughput from Cloudflare's speed endpoint. The default
  /// HttpClient honours the app proxy override, so while connected
  /// this measures through the tunnel; disconnected it is direct.
  Future<(double?, String?)> _measureDownload() async {
    const totalBytes = 10000000;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    _client = client;
    try {
      final request = await client.getUrl(
        Uri.parse('https://speed.cloudflare.com/__down?bytes=$totalBytes'),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200) {
        return (null, '测速失败（${response.statusCode}）');
      }
      final stopwatch = Stopwatch()..start();
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (_cancelled) {
          return (null, null);
        }
        received += chunk.length;
        if (mounted) {
          setState(() => _progress = (received / totalBytes).clamp(0.0, 1.0));
        }
      }
      stopwatch.stop();
      if (received == 0 || stopwatch.elapsedMilliseconds == 0) {
        return (null, '测速失败，请重试');
      }
      return (received / (stopwatch.elapsedMilliseconds / 1000), null);
    } catch (_) {
      return _cancelled ? (null, null) : (null, '测速失败，请检查网络后重试');
    } finally {
      client.close(force: true);
      if (identical(_client, client)) {
        _client = null;
      }
    }
  }

  Future<(double?, String?)> _measureUpload() async {
    const totalBytes = 2000000;
    const chunkBytes = 65536;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    _client = client;
    try {
      final request = await client.postUrl(
        Uri.parse('https://speed.cloudflare.com/__up'),
      );
      request.headers.contentType = ContentType.binary;
      request.contentLength = totalBytes;
      final payload = Uint8List(chunkBytes);
      final stopwatch = Stopwatch()..start();
      var sent = 0;
      while (sent < totalBytes) {
        if (_cancelled) {
          return (null, null);
        }
        final size = chunkBytes.clamp(0, totalBytes - sent);
        request.add(Uint8List.sublistView(payload, 0, size));
        sent += size;
        if (mounted) {
          setState(() => _progress = (sent / totalBytes).clamp(0.0, 1.0));
        }
        await request.flush();
      }
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      await response.drain<void>();
      stopwatch.stop();
      if (response.statusCode >= 400) {
        return (null, '上传测速暂不支持（${response.statusCode}）');
      }
      if (stopwatch.elapsedMilliseconds == 0) {
        return (null, '测速失败，请重试');
      }
      return (totalBytes / (stopwatch.elapsedMilliseconds / 1000), null);
    } catch (_) {
      return _cancelled ? (null, null) : (null, '上传测速失败，请重试');
    } finally {
      client.close(force: true);
      if (identical(_client, client)) {
        _client = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    final running = ref.watch(isStartProvider);
    final ping = ref.watch(tcpPingProvider);
    final currentNode = state.autoNode ?? state.manualNode;
    final group = ref.watch(groupsProvider).getGroup(freeVpnProxyGroup);
    final entries = freeVpnNodeEntries(
      profileMembers: [
        for (final proxy in group?.all ?? const <Proxy>[])
          if (proxy.name != freeVpnLegacySmartGroup) proxy.name,
      ],
      configNodes: state.config?.nodes ?? const [],
      isPremiumUser: state.isPremium,
    ).where((entry) => !entry.locked).toList();
    final ranked = [...entries]
      ..sort((a, b) {
        final da = ping.results[a.name] ?? (1 << 30);
        final db = ping.results[b.name] ?? (1 << 30);
        return da.compareTo(db);
      });
    final fastest = ranked
        .where((entry) => ping.results[entry.name] != null)
        .take(8)
        .toList();
    final phaseLabel = switch (_phase) {
      _Phase.idle => '点「开始测速」测延迟、下载和上传',
      _Phase.latency => '正在测各线路延迟…',
      _Phase.download => '正在测下载速度…',
      _Phase.upload => '正在测上传速度…',
      _Phase.done => '测速完成',
    };

    return Scaffold(
      title: '测速',
      body: FreeVpnPageBody(
        children: [
          FreeVpnCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    const DecoratedBox(
                      decoration: ShapeDecoration(
                        gradient: FreeVpnPalette.accentGradient,
                        shape: CircleBorder(),
                      ),
                      child: SizedBox.square(
                        dimension: 52,
                        child: Center(
                          child: GlyphIcon(
                            AppGlyphs.speed,
                            size: 29,
                            color: Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          EmojiText(
                            running && currentNode != null
                                ? displayNodeName(currentNode)
                                : '尚未连接',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.headline
                                .of(context, emphasized: true)
                                .copyWith(color: FreeVpnPalette.ink),
                          ),
                          Text(
                            running ? '通过当前线路测速' : '未连接时为直连测速，连接后测线路速度',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: FreeVpnPalette.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    if (currentNode != null)
                      FreeVpnDelayText(proxyName: currentNode),
                  ],
                ),
                Row(
                  spacing: 10,
                  children: [
                    _ResultBox(
                      label: '延迟',
                      value: currentNode == null
                          ? '—'
                          : switch (ping.results[currentNode]) {
                              final int ms => '$ms ms',
                              null =>
                                ping.results.containsKey(currentNode)
                                    ? '超时'
                                    : '— ms',
                            },
                      color: FreeVpnPalette.accentDeep,
                    ),
                    _ResultBox(
                      label: '下载',
                      value: _downloadError != null
                          ? '失败'
                          : _downloadBps == null
                          ? '—'
                          : freeVpnFormatBitRate(_downloadBps!),
                      color: FreeVpnPalette.cyan,
                    ),
                    _ResultBox(
                      label: '上传',
                      value: _uploadError != null
                          ? '失败'
                          : _uploadBps == null
                          ? '—'
                          : freeVpnFormatBitRate(_uploadBps!),
                      color: FreeVpnPalette.pink,
                    ),
                  ],
                ),
                if (_downloadError != null)
                  Text(
                    '下载：$_downloadError',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: context.colorScheme.error),
                  ),
                if (_uploadError != null)
                  Text(
                    '上传：$_uploadError',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: context.colorScheme.error),
                  ),
                if (_testing) ...[
                  _ProgressBar(
                    value: _phase == _Phase.latency ? null : _progress,
                  ),
                  Text(
                    phaseLabel,
                    textAlign: TextAlign.center,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: FreeVpnPalette.inkMuted),
                  ),
                  FreeVpnGradientButton(
                    label: '取消测速',
                    pink: true,
                    onPressed: _cancel,
                  ),
                ] else ...[
                  Text(
                    phaseLabel,
                    textAlign: TextAlign.center,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: FreeVpnPalette.inkMuted),
                  ),
                  FreeVpnGradientButton(
                    label: _phase == _Phase.done ? '重新测速' : '开始测速',
                    height: 56,
                    onPressed: () => unawaited(_start(currentNode)),
                  ),
                ],
              ],
            ),
          ),
          const FreeVpnSectionTitle('最快线路'),
          if (fastest.isEmpty)
            FreeVpnCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Text(
                '还没有延迟数据，点「开始测速」后这里会按延迟从低到高列出线路。',
                textAlign: TextAlign.center,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: FreeVpnPalette.inkMuted, height: 1.4),
              ),
            )
          else
            for (final (index, entry) in fastest.indexed)
              FreeVpnCard(
                selected: entry.name == currentNode,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                onPressed: () => unawaited(
                  ref
                      .read(freeVpnControllerProvider.notifier)
                      .selectNode(entry.name),
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${index + 1}',
                        textAlign: TextAlign.center,
                        style: AppTextStyle.headline
                            .of(context, emphasized: true)
                            .copyWith(
                              color: index == 0
                                  ? FreeVpnPalette.pink
                                  : FreeVpnPalette.inkMuted,
                            ),
                      ),
                    ),
                    FreeVpnFlagBadge(country: entry.country, size: 40),
                    Expanded(
                      child: EmojiText(
                        entry.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline
                            .of(context, emphasized: true)
                            .copyWith(color: FreeVpnPalette.ink),
                      ),
                    ),
                    if (entry.name == currentNode)
                      const FreeVpnPill(label: '使用中'),
                    FreeVpnDelayText(proxyName: entry.name),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _ResultBox extends StatelessWidget {
  const _ResultBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: FreeVpnPalette.bg,
          shape: AppShape.xl.copyWith(
            side: const BorderSide(color: FreeVpnPalette.border),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(
            spacing: 3,
            children: [
              Text(
                label,
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: color),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTextStyle.headline
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double? value;

  @override
  Widget build(BuildContext context) {
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(AppCorner.full),
      child: SizedBox(
        height: 8,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: FreeVpnPalette.mintSoft),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (value ?? 0.35).clamp(0.0, 1.0),
              child: const DecoratedBox(
                decoration: ShapeDecoration(
                  gradient: FreeVpnPalette.accentGradient,
                  shape: AppShape.full,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
