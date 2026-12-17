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
import 'freevpn_widgets.dart';
import 'node_meta.dart';
import 'refresh_nodes_button.dart';
import 'tcp_ping.dart';
import 'traffic_reporter.dart';
import 'world_map.dart';

class FreeVpnHomePage extends ConsumerStatefulWidget {
  const FreeVpnHomePage({super.key});

  @override
  ConsumerState<FreeVpnHomePage> createState() => _FreeVpnHomePageState();
}

class _FreeVpnHomePageState extends ConsumerState<FreeVpnHomePage> {
  final List<double> _downloadSamples = [];
  final List<double> _uploadSamples = [];
  double _displayDown = 0;
  double _displayUp = 0;
  bool _disconnecting = false;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    for (final traffic in ref.read(trafficsProvider).list) {
      _appendSample(traffic.down.toDouble(), traffic.up.toDouble());
      _displayDown = traffic.down.toDouble();
      _displayUp = traffic.up.toDouble();
    }
    ref.listenManual(trafficsProvider, (previous, next) {
      final latest = next.list.lastOrNull;
      if (latest == null || !mounted) {
        return;
      }
      setState(() {
        _displayDown = freeVpnSmoothSpeed(_displayDown, latest.down.toDouble());
        _displayUp = freeVpnSmoothSpeed(_displayUp, latest.up.toDouble());
        _appendSample(_displayDown, _displayUp);
      });
    });
    ref.listenManual(isStartProvider, (previous, next) {
      if (!mounted) {
        return;
      }
      if (!next) {
        setState(() {
          _downloadSamples.clear();
          _uploadSamples.clear();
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
    _delayTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && ref.read(isStartProvider)) {
        _pingCurrentNode();
      }
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    super.dispose();
  }

  void _appendSample(double down, double up) {
    _downloadSamples.add(down);
    _uploadSamples.add(up);
    if (_downloadSamples.length > 60) {
      _downloadSamples.removeRange(0, _downloadSamples.length - 60);
      _uploadSamples.removeRange(0, _uploadSamples.length - 60);
    }
  }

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

  void _toPage(PageLabel label) {
    ref.read(currentPageLabelProvider.notifier).toPage(label);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    final running = ref.watch(isStartProvider);
    final total = ref.watch(totalTrafficProvider);
    final runTime = ref.watch(runTimeProvider);
    final ping = ref.watch(tcpPingProvider);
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
    final controller = ref.read(freeVpnControllerProvider.notifier);
    final entries = controller.nodeEntries();
    final downSpeed = running ? _displayDown : 0.0;
    final upSpeed = running ? _displayUp : 0.0;
    final showAd = !state.isPremium && state.ads.isNotEmpty;
    final country = currentNode == null
        ? const FreeVpnCountry('', '其他地区')
        : freeVpnCountryOf(currentNode);
    final health = freeVpnPoolHealth(entries, ping.results);
    final delayMs = currentNode == null ? null : ping.results[currentNode];
    final delayTested =
        currentNode != null && ping.results.containsKey(currentNode);
    final delayUpdatedAt = currentNode == null
        ? null
        : ping.updatedAt[currentNode];
    final currentEntry = entries
        .where((e) => e.name == currentNode)
        .firstOrNull;
    return Scaffold(
      backgroundColor: FreeVpnPalette.bg,
      titleWidget: const FreeVpnLogo(),
      actions: [
        FreeVpnPill(
          label: state.isPremium ? '会员' : '升级会员',
          glyph: freeVpnCrownGlyph,
          fill: state.isPremium
              ? FreeVpnPalette.emeraldPill
              : FreeVpnPalette.accent,
          foreground: state.isPremium
              ? FreeVpnPalette.accent
              : FreeVpnPalette.onAccent,
          onPressed: () => _toPage(PageLabel.tools),
        ),
        const SizedBox(width: 6),
        Semantics(
          button: true,
          label: '隐私保护',
          child: PressSurface(
            fill: FreeVpnPalette.card,
            shape: const CircleBorder(
              side: BorderSide(color: FreeVpnPalette.border),
            ),
            inkColor: FreeVpnPalette.accent,
            foreground: FreeVpnPalette.accent,
            onPressed: () => _toPage(PageLabel.tools),
            padding: const EdgeInsets.all(8),
            child: const GlyphIcon(
              freeVpnShieldGlyph,
              size: 20,
              color: FreeVpnPalette.accent,
            ),
          ),
        ),
      ],
      body: FreeVpnPageBody(
        compact: true,
        children: [
          if (state.hasPendingConfig) const _NoticeBanner('有新配置，将在下次连接时生效'),
          if (state.usingCachedConfig)
            const _NoticeBanner('服务器暂时连不上，已使用本地缓存线路'),
          if (state.message != null && state.message!.isNotEmpty)
            _NoticeBanner(state.message!),
          FreeVpnSegmented<FreeVpnPoolMode>(
            segments: const [
              (FreeVpnPoolMode.smart, '智能'),
              (FreeVpnPoolMode.free, '免费池'),
              (FreeVpnPoolMode.premium, '会员池'),
              (FreeVpnPoolMode.favorites, '收藏池'),
            ],
            value: state.poolMode,
            onChanged: (pool) => unawaited(controller.setPoolMode(pool)),
          ),
          Text(
            freeVpnPoolCaption(
              entries: entries,
              mode: state.poolMode,
              favorites: state.favorites,
              isPremiumUser: state.isPremium,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
          Builder(
            builder: (context) {
              final wide = MediaQuery.sizeOf(context).width > 900;
              final hero = _Hero(
                running: running,
                busy: state.busy,
                disconnecting: _disconnecting,
                countryCodes: {
                  for (final entry in entries)
                    if (!entry.locked && entry.country.code.isNotEmpty)
                      entry.country.code,
                },
                selectedCode: country.code,
                onToggle: state.busy ? null : () => _toggle(running),
              );
              final status = _StatusBlock(
                running: running,
                busy: state.busy,
                disconnecting: _disconnecting,
                runTime: runTime,
                country: country,
                health: health,
                hasNode: currentNode != null,
              );
              final stats = _StatsCard(
                delayMs: delayMs,
                delayTested: delayTested,
                delayUpdatedAt: delayUpdatedAt,
                hasNode: currentNode != null,
                downSpeed: downSpeed,
                upSpeed: upSpeed,
                sessionBytes: total.down.toInt() + total.up.toInt(),
                downloadSamples: running ? List.of(_downloadSamples) : const [],
                uploadSamples: running ? List.of(_uploadSamples) : const [],
              );
              final selectedCard = _SelectedNodeCard(
                currentNode: currentNode,
                country: country,
                manual: state.selectionMode == FreeVpnSelectionMode.manual,
                isPremiumNode: currentEntry?.isPremium ?? false,
                onTap: () => _toPage(PageLabel.proxies),
              );
              final chips = FreeVpnCountryChips(
                entries: entries,
                currentNode: currentNode,
              );
              final routing = Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: FreeVpnSegmented<bool>(
                      segments: const [(false, '智能路由'), (true, '代理全局')],
                      value: mode == Mode.global,
                      compact: true,
                      onChanged: (global) =>
                          unawaited(controller.setGlobalMode(global)),
                    ),
                  ),
                  const FreeVpnRefreshNodesButton(),
                ],
              );
              final ad = showAd ? _AdBanner(ads: state.ads) : null;
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 16,
                  children: [
                    Expanded(
                      child: Column(
                        spacing: 8,
                        children: [hero, status, stats],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        spacing: 8,
                        children: [selectedCard, chips, routing, ?ad],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                spacing: 8,
                children: [
                  hero,
                  status,
                  stats,
                  selectedCard,
                  chips,
                  routing,
                  ?ad,
                ],
              );
            },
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
      decoration: ShapeDecoration(
        color: FreeVpnPalette.amberSoft,
        shape: AppShape.all(12).copyWith(
          side: BorderSide(color: FreeVpnPalette.amber.withValues(alpha: 0.4)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          message,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: FreeVpnPalette.amber),
        ),
      ),
    );
  }
}

/// Globe behind the power button: one hero, no separate globe block.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.running,
    required this.busy,
    required this.disconnecting,
    required this.countryCodes,
    required this.selectedCode,
    required this.onToggle,
  });

  final bool running;
  final bool busy;
  final bool disconnecting;
  final Set<String> countryCodes;
  final String selectedCode;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 184,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          FreeVpnGlobe(
            countryCodes: countryCodes,
            selectedCode: selectedCode,
            active: running && !disconnecting,
            size: 296,
          ),
          _PowerButton(
            running: running,
            busy: busy,
            disconnecting: disconnecting,
            onToggle: onToggle,
          ),
        ],
      ),
    );
  }
}

class _StatusBlock extends StatelessWidget {
  const _StatusBlock({
    required this.running,
    required this.busy,
    required this.disconnecting,
    required this.runTime,
    required this.country,
    required this.health,
    required this.hasNode,
  });

  final bool running;
  final bool busy;
  final bool disconnecting;
  final int? runTime;
  final FreeVpnCountry country;
  final ({int available, int total, int tested}) health;
  final bool hasNode;

  @override
  Widget build(BuildContext context) {
    final active = running && !disconnecting;
    final status = disconnecting
        ? '断开中…'
        : busy && !running
        ? '连接中…'
        : running
        ? '已保护'
        : '未连接';
    final healthText = health.total == 0
        ? '暂无线路'
        : health.tested == 0
        ? '共 ${health.total} 条线路'
        : '${health.available}/${health.total} 条可用';
    final caption = active && hasNode
        ? '出口 ${country.flag} ${country.name} · $healthText'
        : active
        ? '网络已加密 · $healthText'
        : '点上方按钮，一键加密连接 · $healthText';
    return Column(
      spacing: 3,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 9,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: active
                    ? FreeVpnPalette.accent
                    : FreeVpnPalette.mutedFillDeep,
                shape: const CircleBorder(),
                shadows: active
                    ? [
                        BoxShadow(
                          color: FreeVpnPalette.accent.withValues(alpha: 0.6),
                          blurRadius: 10,
                        ),
                      ]
                    : null,
              ),
              child: const SizedBox.square(dimension: 10),
            ),
            Text(
              status,
              style: AppTextStyle.largeTitle
                  .of(context, emphasized: true)
                  .copyWith(color: FreeVpnPalette.ink, fontSize: 30),
            ),
            if (running)
              Text(
                freeVpnFormatDuration(runTime),
                style: AppTextStyle.callout
                    .of(context, emphasized: true)
                    .copyWith(
                      color: FreeVpnPalette.accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
          ],
        ),
        EmojiText(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: FreeVpnPalette.inkMuted),
        ),
      ],
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({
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
        ? '断开中'
        : busy && !running
        ? '连接中'
        : running
        ? '断开'
        : '连接';
    return SizedBox.square(
      dimension: 152,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              shape: CircleBorder(
                side: BorderSide(
                  color: running
                      ? FreeVpnPalette.accent.withValues(alpha: 0.55)
                      : FreeVpnPalette.border,
                  width: 1.4,
                ),
              ),
            ),
            child: const SizedBox.square(dimension: 150),
          ),
          DecoratedBox(
            decoration: ShapeDecoration(
              color: const Color(0xB30B120E),
              shape: CircleBorder(
                side: BorderSide(
                  color: running
                      ? FreeVpnPalette.accent
                      : FreeVpnPalette.mutedFill,
                  width: running ? 2 : 1.2,
                ),
              ),
              shadows: running
                  ? [
                      BoxShadow(
                        color: FreeVpnPalette.accent.withValues(alpha: 0.5),
                        blurRadius: 36,
                      ),
                    ]
                  : null,
            ),
            child: const SizedBox.square(dimension: 122),
          ),
          SizedBox.square(
            dimension: 132,
            child: PressSurface(
              fill: const Color(0x00000000),
              shape: const CircleBorder(),
              inkColor: FreeVpnPalette.accent,
              foreground: FreeVpnPalette.accent,
              onPressed: onToggle,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    if (busy)
                      const ActivityIndicator(
                        size: 40,
                        color: FreeVpnPalette.accent,
                        semanticLabel: '处理中',
                      )
                    else
                      GlyphIcon(
                        freeVpnPowerGlyph,
                        size: 48,
                        color: running
                            ? FreeVpnPalette.accent
                            : FreeVpnPalette.inkMuted,
                      ),
                    Text(
                      label,
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(
                            color: running
                                ? FreeVpnPalette.accent
                                : FreeVpnPalette.inkMuted,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The one stats card: delay / download / upload / session values
/// plus the dual-line chart. Nothing on home repeats these numbers.
class _StatsCard extends StatelessWidget {
  const _StatsCard({
    required this.delayMs,
    required this.delayTested,
    required this.delayUpdatedAt,
    required this.hasNode,
    required this.downSpeed,
    required this.upSpeed,
    required this.sessionBytes,
    required this.downloadSamples,
    required this.uploadSamples,
  });

  final int? delayMs;
  final bool delayTested;
  final DateTime? delayUpdatedAt;
  final bool hasNode;
  final double downSpeed;
  final double upSpeed;
  final int sessionBytes;
  final List<double> downloadSamples;
  final List<double> uploadSamples;

  String get _delayLabel {
    final updatedAt = delayUpdatedAt;
    if (!delayTested || updatedAt == null) {
      return '延迟';
    }
    final seconds = DateTime.now().difference(updatedAt).inSeconds;
    if (seconds < 5) {
      return '延迟 · 刚测';
    }
    if (seconds < 120) {
      return '延迟 · ${seconds}s前';
    }
    return '延迟 · ${seconds ~/ 60}分前';
  }

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              _StatValue(
                label: _delayLabel,
                value: !hasNode
                    ? '—'
                    : delayMs != null
                    ? '$delayMs ms'
                    : delayTested
                    ? '超时'
                    : '未测速',
                color: freeVpnDelayColor(delayMs, tested: delayTested),
              ),
              _StatValue(
                label: '↓ 下载',
                value: freeVpnFormatSpeed(downSpeed),
                color: FreeVpnPalette.accent,
              ),
              _StatValue(
                label: '↑ 上传',
                value: freeVpnFormatSpeed(upSpeed),
                color: FreeVpnPalette.amber,
              ),
              _StatValue(
                label: '本会话',
                value: freeVpnFormatBytes(sessionBytes),
                color: FreeVpnPalette.ink,
              ),
            ],
          ),
          SizedBox(
            height: 38,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _DualLinePainter(downloadSamples, uploadSamples),
                size: Size.infinite,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatValue extends StatelessWidget {
  const _StatValue({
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context, emphasized: true)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: AppTextStyle.title3
                  .of(context, emphasized: true)
                  .copyWith(
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedNodeCard extends StatelessWidget {
  const _SelectedNodeCard({
    required this.currentNode,
    required this.country,
    required this.manual,
    required this.isPremiumNode,
    required this.onTap,
  });

  final String? currentNode;
  final FreeVpnCountry country;
  final bool manual;
  final bool isPremiumNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = currentNode == null
        ? '自动选择最快节点'
        : freeVpnNodeTitle(currentNode!, country);
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      onPressed: onTap,
      child: Row(
        spacing: 11,
        children: [
          FreeVpnMiniWorldMap(country: country, width: 56, selected: true),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Row(
                  spacing: 7,
                  children: [
                    Flexible(
                      child: EmojiText(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.headline
                            .of(context, emphasized: true)
                            .copyWith(color: FreeVpnPalette.ink),
                      ),
                    ),
                    FreeVpnPill(label: isPremiumNode ? '会员' : '免费'),
                  ],
                ),
                Text(
                  manual ? '手动选择 · 点按更换节点' : '智能选择 · 最快线路 · 点按更换节点',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ],
            ),
          ),
          const GlyphIcon(
            AppGlyphs.chevronForward,
            size: 20,
            color: FreeVpnPalette.inkMuted,
          ),
        ],
      ),
    );
  }
}

class _DualLinePainter extends CustomPainter {
  const _DualLinePainter(this.download, this.upload);

  final List<double> download;
  final List<double> upload;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = FreeVpnPalette.border.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final peak = math.max(
      1024.0,
      math.max(
        download.fold<double>(0, math.max),
        upload.fold<double>(0, math.max),
      ),
    );
    _line(canvas, size, download, peak, FreeVpnPalette.accent, fill: true);
    _line(canvas, size, upload, peak, FreeVpnPalette.amber, fill: false);
  }

  void _line(
    Canvas canvas,
    Size size,
    List<double> samples,
    double peak,
    Color color, {
    required bool fill,
  }) {
    final points = <Offset>[];
    if (samples.length < 2) {
      points.addAll([
        Offset(0, size.height - 4),
        Offset(size.width, size.height - 4),
      ]);
    } else {
      for (final (index, sample) in samples.indexed) {
        final x = size.width * index / (samples.length - 1);
        final ratio = (sample / peak).clamp(0.0, 1.0);
        final y = size.height - 4 - ratio * (size.height - 14);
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
    if (fill) {
      final area = Path.from(line)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.26),
              color.withValues(alpha: 0.02),
            ],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(points.last, 3.4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DualLinePainter oldDelegate) =>
      oldDelegate.download.length != download.length ||
      oldDelegate.upload.length != upload.length ||
      (download.isNotEmpty &&
          oldDelegate.download.isNotEmpty &&
          oldDelegate.download.last != download.last) ||
      (upload.isNotEmpty &&
          oldDelegate.upload.isNotEmpty &&
          oldDelegate.upload.last != upload.last);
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      onPressed: ad.linkUrl.isEmpty
          ? null
          : () => unawaited(dialogs.openUrl(ad.linkUrl)),
      child: Row(
        spacing: 10,
        children: [
          if (ad.imageUrl.isNotEmpty)
            ClipRSuperellipse(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                ad.imageUrl,
                width: 56,
                height: 34,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
          DecoratedBox(
            decoration: ShapeDecoration(
              color: FreeVpnPalette.cardDeep,
              shape: AppShape.all(6),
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
