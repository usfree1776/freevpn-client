import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'freevpn_controller.dart';
import 'freevpn_theme.dart';
import 'refresh_nodes_button.dart';
import 'tcp_ping.dart';
import 'traffic_reporter.dart';

class FreeVpnHomePage extends ConsumerStatefulWidget {
  const FreeVpnHomePage({super.key});

  @override
  ConsumerState<FreeVpnHomePage> createState() => _FreeVpnHomePageState();
}

class _FreeVpnHomePageState extends ConsumerState<FreeVpnHomePage> {
  final List<double> _downloadSamples = [];
  double _displayDown = 0;
  double _displayUp = 0;
  bool _disconnecting = false;

  @override
  void initState() {
    super.initState();
    for (final traffic in ref.read(trafficsProvider).list) {
      _appendSample(traffic.down.toDouble());
    }
    ref.listenManual(trafficsProvider, (previous, next) {
      final latest = next.list.lastOrNull;
      if (latest == null || !mounted) {
        return;
      }
      setState(() {
        _displayDown = freeVpnSmoothSpeed(_displayDown, latest.down.toDouble());
        _displayUp = freeVpnSmoothSpeed(_displayUp, latest.up.toDouble());
        _appendSample(_displayDown);
      });
    });
    ref.listenManual(isStartProvider, (previous, next) {
      if (!mounted) {
        return;
      }
      if (!next) {
        setState(() {
          _downloadSamples.clear();
          _displayDown = 0;
          _displayUp = 0;
        });
      } else {
        _pingCurrentNode();
      }
    });
    ref.listenManual(
      freeVpnControllerProvider.select(
        (state) => state.autoNode ?? state.manualNode,
      ),
      (previous, next) {
        if (next != null && next != previous && ref.read(isStartProvider)) {
          _pingCurrentNode();
        }
      },
    );
    ref.listenManual(freeVpnControllerProvider.select((state) => state.busy), (
      previous,
      next,
    ) {
      if (!next && _disconnecting && mounted) {
        setState(() => _disconnecting = false);
      }
    });
  }

  void _appendSample(double value) {
    _downloadSamples.add(value);
    if (_downloadSamples.length > 60) {
      _downloadSamples.removeRange(0, _downloadSamples.length - 60);
    }
  }

  /// The delay shown is the latest TCP ping of the node in use:
  /// re-measure on connect and whenever the node changes, instead of
  /// leaving the connect-time value on screen for the whole session.
  void _pingCurrentNode() {
    final state = ref.read(freeVpnControllerProvider);
    final node = state.autoNode ?? state.manualNode;
    if (node == null || node.isEmpty) {
      return;
    }
    unawaited(ref.read(freeVpnControllerProvider.notifier).pingNode(node));
  }

  void _toggle(bool running) {
    final controller = ref.read(freeVpnControllerProvider.notifier);
    if (running) {
      setState(() => _disconnecting = true);
      unawaited(controller.disconnect());
    } else {
      unawaited(controller.connect());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    final running = ref.watch(isStartProvider);
    final total = ref.watch(totalTrafficProvider);
    final runTime = ref.watch(runTimeProvider);
    final mode = ref.watch(
      patchClashConfigProvider.select((config) => config.mode),
    );
    final selected = ref.watch(
      currentProfileProvider.select(
        (profile) => profile?.selectedMap[freeVpnProxyGroup],
      ),
    );
    final String? currentNode;
    if (running && state.autoNode != null) {
      currentNode = state.autoNode;
    } else if (state.selectionMode == FreeVpnSelectionMode.manual &&
        state.manualNode != null) {
      currentNode = state.manualNode;
    } else if (state.autoNode != null) {
      currentNode = state.autoNode;
    } else if (selected != null &&
        selected.isNotEmpty &&
        selected != freeVpnLegacySmartGroup) {
      currentNode = selected;
    } else {
      currentNode = null;
    }
    final currentLine = currentNode == null
        ? '自动选择最快节点'
        : displayNodeName(currentNode);
    final controller = ref.read(freeVpnControllerProvider.notifier);
    final cumulativeUp = state.traffic.totalUp + state.unreportedUp;
    final cumulativeDown = state.traffic.totalDown + state.unreportedDown;
    final downSpeed = running ? _displayDown : 0.0;
    final upSpeed = running ? _displayUp : 0.0;
    final showAd = !state.isPremium && state.ads.isNotEmpty;
    return Scaffold(
      title: '连接',
      body: FreeVpnPageBody(
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            if (showAd) _AdBanner(ads: state.ads),
            _PowerDock(
              running: running,
              busy: state.busy,
              disconnecting: _disconnecting,
              onToggle: state.busy ? null : () => _toggle(running),
            ),
          ],
        ),
        children: [
          if (state.hasPendingConfig) const _NoticeBanner('有新配置，将在下次连接时生效'),
          if (state.usingCachedConfig)
            const _NoticeBanner('服务器暂时连不上，已使用本地缓存线路'),
          if (state.message != null && state.message!.isNotEmpty)
            _NoticeBanner(state.message!),
          _StatusHeader(
            running: running,
            busy: state.busy,
            disconnecting: _disconnecting,
            runTime: runTime,
          ),
          _LocationCard(
            currentLine: currentLine,
            delayName: currentNode,
            manual: state.selectionMode == FreeVpnSelectionMode.manual,
            onTap: () => ref
                .read(currentPageLabelProvider.notifier)
                .toPage(PageLabel.proxies),
          ),
          _RoutingCard(
            global: mode == Mode.global,
            onChanged: (global) => unawaited(controller.setGlobalMode(global)),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Expanded(
                  child: _StatCard(
                    glyph: AppGlyphs.arrowDown,
                    label: '下载速度',
                    value: freeVpnFormatSpeed(downSpeed),
                  ),
                ),
                Expanded(
                  child: _StatCard(
                    glyph: AppGlyphs.arrowUp,
                    label: '上传速度',
                    value: freeVpnFormatSpeed(upSpeed),
                  ),
                ),
                Expanded(child: _LatencyCard(delayName: currentNode)),
              ],
            ),
          ),
          Expanded(
            child: _SparklineCard(
              samples: running ? _downloadSamples : const [],
              currentSpeed: downSpeed,
            ),
          ),
          _TrafficCard(
            sessionUp: total.up.toInt(),
            sessionDown: total.down.toInt(),
            cumulativeUp: cumulativeUp,
            cumulativeDown: cumulativeDown,
            isPremium: state.isPremium,
            onUpgrade: () => ref
                .read(currentPageLabelProvider.notifier)
                .toPage(PageLabel.premium),
          ),
        ],
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: FreeVpnPalette.cardDeep,
        shape: AppShape.xl,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(
          message,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: FreeVpnPalette.ink),
        ),
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({
    required this.running,
    required this.busy,
    required this.disconnecting,
    required this.runTime,
  });

  final bool running;
  final bool busy;
  final bool disconnecting;
  final int? runTime;

  @override
  Widget build(BuildContext context) {
    final status = disconnecting
        ? '断开中…'
        : busy && !running
        ? '连接中…'
        : running
        ? '已保护'
        : '未连接';
    final active = running && !disconnecting;
    return Row(
      spacing: 12,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            gradient: active
                ? FreeVpnPalette.accentGradient
                : FreeVpnPalette.mutedGradient,
            shape: const CircleBorder(),
          ),
          child: const SizedBox.square(
            dimension: 46,
            child: Center(
              child: GlyphIcon(
                AppGlyphs.vpn,
                size: 25,
                color: Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 1,
            children: [
              Text(
                status,
                style: AppTextStyle.title2
                    .of(context, emphasized: true)
                    .copyWith(
                      color: active
                          ? FreeVpnPalette.accentDeep
                          : FreeVpnPalette.inkMuted,
                    ),
              ),
              Text(
                active ? '网络已加密，安心使用' : '点下方开关即可连接',
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: FreeVpnPalette.inkMuted),
              ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: const ShapeDecoration(
            color: FreeVpnPalette.card,
            shape: AppShape.full,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              running ? freeVpnFormatDuration(runTime) : '00:00:00',
              style: AppTextStyle.callout
                  .of(context, emphasized: true)
                  .copyWith(
                    color: FreeVpnPalette.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PowerDock extends StatelessWidget {
  const _PowerDock({
    required this.running,
    required this.busy,
    required this.disconnecting,
    required this.onToggle,
  });

  final bool running;
  final bool busy;
  final bool disconnecting;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final label = disconnecting
        ? '断开中…'
        : busy && !running
        ? '连接中…'
        : running
        ? '断开连接'
        : '开始连接';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 136,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final (diameter, alpha) in [
                (136.0, 0.07),
                (116.0, 0.11),
                (98.0, 0.16),
              ])
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: FreeVpnPalette.accent.withValues(
                      alpha: running ? alpha : alpha * 0.45,
                    ),
                    shape: const CircleBorder(),
                  ),
                  child: SizedBox.square(dimension: diameter),
                ),
              SizedBox.square(
                dimension: 88,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        gradient: running
                            ? FreeVpnPalette.accentGradient
                            : FreeVpnPalette.mutedGradient,
                        shape: const CircleBorder(),
                        shadows: [
                          BoxShadow(
                            color:
                                (running
                                        ? FreeVpnPalette.accent
                                        : FreeVpnPalette.mutedFillDeep)
                                    .withValues(alpha: 0.45),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                    ),
                    PressSurface(
                      fill: const Color(0x00000000),
                      shape: const CircleBorder(),
                      inkColor: const Color(0xFFFFFFFF),
                      foreground: const Color(0xFFFFFFFF),
                      onPressed: onToggle,
                      child: Center(
                        child: busy
                            ? const ActivityIndicator(
                                size: 36,
                                color: Color(0xFFFFFFFF),
                                semanticLabel: '处理中',
                              )
                            : const GlyphIcon(
                                freeVpnPowerGlyph,
                                size: 40,
                                color: Color(0xFFFFFFFF),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Text(
          label,
          style: AppTextStyle.headline
              .of(context, emphasized: true)
              .copyWith(
                color: running
                    ? FreeVpnPalette.accentDeep
                    : FreeVpnPalette.inkMuted,
              ),
        ),
      ],
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.currentLine,
    required this.delayName,
    required this.manual,
    required this.onTap,
  });

  final String currentLine;
  final String? delayName;
  final bool manual;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
      onPressed: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 14,
            children: [
              const DecoratedBox(
                decoration: ShapeDecoration(
                  gradient: FreeVpnPalette.accentGradient,
                  shape: CircleBorder(),
                ),
                child: SizedBox.square(
                  dimension: 50,
                  child: Center(
                    child: GlyphIcon(
                      AppGlyphs.proxies,
                      size: 27,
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
                    Text(
                      '线路',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: FreeVpnPalette.inkMuted),
                    ),
                    EmojiText(
                      currentLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: FreeVpnPalette.ink),
                    ),
                  ],
                ),
              ),
              if (delayName != null && delayName!.isNotEmpty)
                _DelayText(proxyName: delayName!)
              else
                Text(
                  '— ms',
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              const GlyphIcon(
                AppGlyphs.chevronForward,
                size: 20,
                color: FreeVpnPalette.inkMuted,
              ),
            ],
          ),
          Row(
            spacing: 10,
            children: [
              const FreeVpnRefreshNodesButton(),
              Expanded(
                child: Text(
                  manual ? '手动选择节点' : '连接时自动选择最快节点',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DelayText extends ConsumerWidget {
  const _DelayText({required this.proxyName});

  final String proxyName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ping = ref.watch(
      tcpPingProvider.select(
        (state) => (
          ms: state.results[proxyName],
          tested: state.results.containsKey(proxyName),
          testing: state.testing.contains(proxyName),
        ),
      ),
    );
    final String text;
    final Color color;
    if (ping.testing) {
      text = '测速中…';
      color = FreeVpnPalette.inkMuted;
    } else if (ping.ms != null) {
      text = '${ping.ms} ms';
      color = freeVpnDelayColor(ping.ms);
    } else if (ping.tested) {
      text = '超时';
      color = freeVpnDelayColor(null, tested: true);
    } else {
      text = '— ms';
      color = freeVpnDelayColor(null);
    }
    return Text(
      text,
      style: AppTextStyle.subheadline
          .of(context, emphasized: true)
          .copyWith(color: color),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.glyph,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final Glyph glyph;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            spacing: 6,
            children: [
              DecoratedBox(
                decoration: const ShapeDecoration(
                  color: FreeVpnPalette.cardDeep,
                  shape: CircleBorder(),
                ),
                child: SizedBox.square(
                  dimension: 26,
                  child: Center(
                    child: GlyphIcon(
                      glyph,
                      size: 15,
                      color: FreeVpnPalette.accentDeep,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.callout
                .of(context, emphasized: true)
                .copyWith(color: valueColor ?? FreeVpnPalette.ink),
          ),
        ],
      ),
    );
  }
}

class _LatencyCard extends ConsumerWidget {
  const _LatencyCard({required this.delayName});

  final String? delayName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = delayName;
    final ping = name == null
        ? null
        : ref.watch(
            tcpPingProvider.select(
              (state) => (
                ms: state.results[name],
                tested: state.results.containsKey(name),
                testing: state.testing.contains(name),
              ),
            ),
          );
    final value = switch (ping) {
      null => '— ms',
      (testing: true, ms: _, tested: _) => '测速中…',
      (ms: final int ms, testing: _, tested: _) => '$ms ms',
      (tested: true, ms: _, testing: _) => '超时',
      _ => '— ms',
    };
    return _StatCard(
      glyph: AppGlyphs.bolt,
      label: '延迟',
      value: value,
      valueColor: freeVpnDelayColor(ping?.ms, tested: ping?.tested ?? false),
    );
  }
}

class _SparklineCard extends StatelessWidget {
  const _SparklineCard({required this.samples, required this.currentSpeed});

  final List<double> samples;
  final num currentSpeed;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              const Expanded(child: FreeVpnSectionTitle('下载速度曲线')),
              Text(
                freeVpnFormatSpeed(currentSpeed),
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(color: FreeVpnPalette.accentDeep),
              ),
            ],
          ),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: CustomPaint(
                painter: _SparklinePainter(samples),
                size: Size.infinite,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter(this.samples);

  final List<double> samples;

  @override
  void paint(Canvas canvas, Size size) {
    final peak = samples.fold<double>(1024, math.max);
    final points = <Offset>[];
    if (samples.length < 2) {
      points.addAll([
        Offset(0, size.height - 6),
        Offset(size.width, size.height - 6),
      ]);
    } else {
      for (final (index, sample) in samples.indexed) {
        final x = size.width * index / (samples.length - 1);
        final ratio = (sample / peak).clamp(0.0, 1.0);
        final y = size.height - 6 - ratio * (size.height - 16);
        points.add(Offset(x, y));
      }
    }
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final point = points[i];
      final midX = (previous.dx + point.dx) / 2;
      line.cubicTo(midX, previous.dy, midX, point.dy, point.dx, point.dy);
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            FreeVpnPalette.accent.withValues(alpha: 0.32),
            FreeVpnPalette.accent.withValues(alpha: 0.03),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = FreeVpnPalette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) => true;
}

class _RoutingCard extends StatelessWidget {
  const _RoutingCard({required this.global, required this.onChanged});

  final bool global;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const FreeVpnSectionTitle('路由模式'),
          ConnectedButtonBar<bool>(
            segments: const [(false, '智能路由'), (true, '代理全局')],
            value: global,
            onChanged: onChanged,
          ),
          Text(
            global ? '全部流量走代理，国内网站也走代理。' : '国内网站直连，国外网站走代理，速度更快。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
        ],
      ),
    );
  }
}

class _TrafficCard extends StatelessWidget {
  const _TrafficCard({
    required this.sessionUp,
    required this.sessionDown,
    required this.cumulativeUp,
    required this.cumulativeDown,
    required this.isPremium,
    required this.onUpgrade,
  });

  final int sessionUp;
  final int sessionDown;
  final int cumulativeUp;
  final int cumulativeDown;
  final bool isPremium;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            children: [
              const Expanded(child: FreeVpnSectionTitle('流量')),
              if (isPremium)
                DecoratedBox(
                  decoration: const ShapeDecoration(
                    color: FreeVpnPalette.cardDeep,
                    shape: AppShape.full,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      '已是付费会员',
                      style: AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: FreeVpnPalette.accentDeep),
                    ),
                  ),
                )
              else
                SizedBox(
                  width: 104,
                  child: FreeVpnGradientButton(
                    label: '升级会员',
                    height: 40,
                    onPressed: onUpgrade,
                  ),
                ),
            ],
          ),
          FreeVpnInfoRow(
            label: '本次上传 / 下载',
            value:
                '${freeVpnFormatBytes(sessionUp)} / '
                '${freeVpnFormatBytes(sessionDown)}',
          ),
          FreeVpnInfoRow(
            label: '累计上传 / 下载',
            value:
                '${freeVpnFormatBytes(cumulativeUp)} / '
                '${freeVpnFormatBytes(cumulativeDown)}',
          ),
        ],
      ),
    );
  }
}

class _AdBanner extends StatelessWidget {
  const _AdBanner({required this.ads});

  final List<FreeVpnAd> ads;

  @override
  Widget build(BuildContext context) {
    final banners = ads.where((ad) => ad.isBanner).toList();
    final pool = banners.isEmpty ? ads : banners;
    final sorted = [...pool]..sort((a, b) => b.weight.compareTo(a.weight));
    final ad = sorted.first;
    return FreeVpnCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onPressed: ad.linkUrl.isEmpty
          ? null
          : () => unawaited(dialogs.openUrl(ad.linkUrl)),
      child: Row(
        spacing: 10,
        children: [
          if (ad.imageUrl.isNotEmpty)
            ClipRSuperellipse(
              borderRadius: BorderRadius.circular(AppCorner.md),
              child: Image.network(
                ad.imageUrl,
                width: 64,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
          DecoratedBox(
            decoration: const ShapeDecoration(
              color: FreeVpnPalette.cardDeep,
              shape: AppShape.sm,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                '广告',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: FreeVpnPalette.inkMuted),
              ),
            ),
          ),
          Expanded(
            child: Text(
              ad.title.isEmpty ? '永久免费 · 点一下就能用' : ad.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: FreeVpnPalette.ink),
            ),
          ),
          if (ad.linkUrl.isNotEmpty)
            const GlyphIcon(
              AppGlyphs.chevronForward,
              size: 18,
              color: FreeVpnPalette.inkMuted,
            ),
        ],
      ),
    );
  }
}
