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
    final downSpeed = running ? _displayDown : 0.0;
    final upSpeed = running ? _displayUp : 0.0;
    final showAd = !state.isPremium && state.ads.isNotEmpty;
    final country = currentNode == null
        ? const FreeVpnCountry('', '其他地区')
        : freeVpnCountryOf(currentNode);
    return Scaffold(
      titleWidget: const FreeVpnLogo(),
      actions: [
        FreeVpnPill(
          label: state.isPremium ? '会员' : '升级会员',
          glyph: freeVpnCrownGlyph,
          fill: FreeVpnPalette.pinkSoft,
          foreground: FreeVpnPalette.pinkDeep,
          onPressed: () => _toPage(PageLabel.tools),
        ),
        const SizedBox(width: 6),
        Semantics(
          button: true,
          label: '隐私保护',
          child: PressSurface(
            fill: FreeVpnPalette.mintSoft,
            shape: const CircleBorder(),
            inkColor: FreeVpnPalette.accentDeep,
            foreground: FreeVpnPalette.accentDeep,
            onPressed: () => _toPage(PageLabel.tools),
            padding: const EdgeInsets.all(8),
            child: const GlyphIcon(
              freeVpnShieldGlyph,
              size: 20,
              color: FreeVpnPalette.accentDeep,
            ),
          ),
        ),
      ],
      body: FreeVpnPageBody(
        background: FreeVpnWorldMap(
          countryCode: country.code,
          active: running && !_disconnecting,
        ),
        children: [
          if (state.hasPendingConfig) const _NoticeBanner('有新配置，将在下次连接时生效'),
          if (state.usingCachedConfig)
            const _NoticeBanner('服务器暂时连不上，已使用本地缓存线路'),
          if (state.message != null && state.message!.isNotEmpty)
            _NoticeBanner(state.message!),
          _StatusBlock(
            running: running,
            busy: state.busy,
            disconnecting: _disconnecting,
            runTime: runTime,
            currentNode: currentNode,
          ),
          _PowerButton(
            running: running,
            busy: state.busy,
            disconnecting: _disconnecting,
            onToggle: state.busy ? null : () => _toggle(running),
          ),
          _LocationCard(
            currentNode: currentNode,
            country: country,
            manual: state.selectionMode == FreeVpnSelectionMode.manual,
            onTap: () => _toPage(PageLabel.proxies),
          ),
          _ThroughputCard(
            downSpeed: downSpeed,
            upSpeed: upSpeed,
            sessionDown: total.down.toInt(),
            sessionUp: total.up.toInt(),
            downloadSamples: running ? _downloadSamples : const [],
            uploadSamples: running ? _uploadSamples : const [],
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: ConnectedButtonBar<bool>(
                  segments: const [(false, '智能路由'), (true, '代理全局')],
                  value: mode == Mode.global,
                  onChanged: (global) =>
                      unawaited(controller.setGlobalMode(global)),
                ),
              ),
              const FreeVpnRefreshNodesButton(),
            ],
          ),
          Text(
            mode == Mode.global ? '全部流量走代理，国内网站也走代理。' : '国内网站直连，国外网站走代理，速度更快。',
            textAlign: TextAlign.center,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
          if (showAd) _AdBanner(ads: state.ads),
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
        color: FreeVpnPalette.mintSoft,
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

class _StatusBlock extends StatelessWidget {
  const _StatusBlock({
    required this.running,
    required this.busy,
    required this.disconnecting,
    required this.runTime,
    required this.currentNode,
  });

  final bool running;
  final bool busy;
  final bool disconnecting;
  final int? runTime;
  final String? currentNode;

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
    final subtitle = active && currentNode != null
        ? '通过 ${displayNodeName(currentNode!)} 保护中'
        : active
        ? '网络已加密，安心使用'
        : '尚未连接，点下方按钮即可连接';
    return Column(
      spacing: 8,
      children: [
        FreeVpnPill(
          label: active ? '加密连接中' : '未加密',
          glyph: freeVpnShieldGlyph,
          fill: active ? FreeVpnPalette.mintSoft : FreeVpnPalette.pinkSoft,
          foreground: active
              ? FreeVpnPalette.accentDeep
              : FreeVpnPalette.pinkDeep,
        ),
        Text(
          status,
          style: AppTextStyle.largeTitle
              .of(context, emphasized: true)
              .copyWith(
                color: active ? FreeVpnPalette.accentDeep : FreeVpnPalette.ink,
                fontSize: 36,
              ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: FreeVpnPalette.card,
                shape: AppShape.full.copyWith(
                  side: const BorderSide(color: FreeVpnPalette.border),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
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
        ),
        EmojiText(
          subtitle,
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
    final glow = running ? FreeVpnPalette.accent : FreeVpnPalette.mutedFill;
    return Center(
      child: SizedBox.square(
        dimension: 152,
        child: Stack(
          alignment: Alignment.center,
          children: [
            for (final (diameter, alpha) in [
              (152.0, 0.10),
              (132.0, 0.14),
              (114.0, 0.18),
            ])
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: glow.withValues(alpha: alpha),
                  shape: const CircleBorder(),
                ),
                child: SizedBox.square(dimension: diameter),
              ),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: FreeVpnPalette.card,
                shape: CircleBorder(
                  side: BorderSide(
                    color: running
                        ? FreeVpnPalette.accent
                        : FreeVpnPalette.border,
                    width: 2,
                  ),
                ),
                shadows: [
                  BoxShadow(
                    color: glow.withValues(alpha: 0.45),
                    blurRadius: 32,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const SizedBox.square(dimension: 118),
            ),
            SizedBox.square(
              dimension: 132,
              child: PressSurface(
                fill: const Color(0x00000000),
                shape: const CircleBorder(),
                inkColor: FreeVpnPalette.accent,
                foreground: FreeVpnPalette.accentDeep,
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
                          size: 46,
                          color: running
                              ? FreeVpnPalette.accent
                              : FreeVpnPalette.mutedFillDeep,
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
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.currentNode,
    required this.country,
    required this.manual,
    required this.onTap,
  });

  final String? currentNode;
  final FreeVpnCountry country;
  final bool manual;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      onPressed: onTap,
      child: Row(
        spacing: 14,
        children: [
          FreeVpnFlagBadge(country: country, size: 50),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  '已选地点',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
                EmojiText(
                  currentNode == null
                      ? '自动选择最快节点'
                      : displayNodeName(currentNode!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
                Text(
                  manual ? '手动选择' : '智能选择 · 最快线路',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ],
            ),
          ),
          if (currentNode != null && currentNode!.isNotEmpty)
            FreeVpnDelayText(proxyName: currentNode!)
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
    );
  }
}

class _ThroughputCard extends StatelessWidget {
  const _ThroughputCard({
    required this.downSpeed,
    required this.upSpeed,
    required this.sessionDown,
    required this.sessionUp,
    required this.downloadSamples,
    required this.uploadSamples,
  });

  final double downSpeed;
  final double upSpeed;
  final int sessionDown;
  final int sessionUp;
  final List<double> downloadSamples;
  final List<double> uploadSamples;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: _SpeedValue(
                  glyph: AppGlyphs.arrowDown,
                  label: '下载',
                  value: freeVpnFormatBitRate(downSpeed),
                  color: FreeVpnPalette.cyan,
                ),
              ),
              Expanded(
                child: _SpeedValue(
                  glyph: AppGlyphs.arrowUp,
                  label: '上传',
                  value: freeVpnFormatBitRate(upSpeed),
                  color: FreeVpnPalette.pink,
                ),
              ),
            ],
          ),
          SizedBox(
            height: 56,
            child: CustomPaint(
              painter: _DualLinePainter(downloadSamples, uploadSamples),
              size: Size.infinite,
            ),
          ),
          const _Legend(),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  '下载 ${freeVpnFormatBytes(sessionDown)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ),
              Expanded(
                child: Text(
                  '上传 ${freeVpnFormatBytes(sessionUp)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '本次合计 ${freeVpnFormatBytes(sessionDown + sessionUp)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpeedValue extends StatelessWidget {
  const _SpeedValue({
    required this.glyph,
    required this.label,
    required this.value,
    required this.color,
  });

  final Glyph glyph;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Row(
          spacing: 5,
          children: [
            GlyphIcon(glyph, size: 16, color: color),
            Text(
              label,
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(color: FreeVpnPalette.inkMuted),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            softWrap: false,
            style: AppTextStyle.title2
                .of(context, emphasized: true)
                .copyWith(color: FreeVpnPalette.ink),
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(color: color, shape: AppShape.full),
            child: const SizedBox(width: 16, height: 3),
          ),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
        ],
      );
    }

    return Row(
      spacing: 12,
      children: [
        Text(
          '实时流量',
          maxLines: 1,
          softWrap: false,
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: FreeVpnPalette.ink),
        ),
        item(FreeVpnPalette.cyan, '↓下载'),
        item(FreeVpnPalette.pink, '↑上传'),
      ],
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
      ..color = FreeVpnPalette.border.withValues(alpha: 0.55)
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
    _line(canvas, size, download, peak, FreeVpnPalette.cyan, fill: true);
    _line(canvas, size, upload, peak, FreeVpnPalette.pink, fill: false);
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
              color.withValues(alpha: 0.28),
              color.withValues(alpha: 0.03),
            ],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(points.last, 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DualLinePainter oldDelegate) => true;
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
              color: FreeVpnPalette.mintSoft,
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
