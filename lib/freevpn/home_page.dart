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
    final currentEntry = entries
        .where((e) => e.name == currentNode)
        .firstOrNull;
    return Scaffold(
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
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
          Center(
            child: FreeVpnGlobe(
              countryCodes: {
                for (final entry in entries)
                  if (!entry.locked && entry.country.code.isNotEmpty)
                    entry.country.code,
              },
              selectedCode: country.code,
              active: running && !_disconnecting,
              size: 238,
            ),
          ),
          _GlanceStrip(
            running: running && !_disconnecting,
            busy: state.busy,
            country: country,
            delayMs: delayMs,
            delayTested:
                currentNode != null && ping.results.containsKey(currentNode),
            health: health,
          ),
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
          Row(
            spacing: 10,
            children: [
              _StatCard(
                label: '延迟',
                value: currentNode == null
                    ? '—'
                    : delayMs != null
                    ? '$delayMs ms'
                    : ping.results.containsKey(currentNode)
                    ? '超时'
                    : '未测速',
                color: freeVpnDelayColor(
                  delayMs,
                  tested:
                      currentNode != null &&
                      ping.results.containsKey(currentNode),
                ),
              ),
              _StatCard(
                label: '下载',
                value: freeVpnFormatBitRate(downSpeed),
                color: FreeVpnPalette.accent,
              ),
              _StatCard(
                label: '本会话',
                value: freeVpnFormatBytes(total.down + total.up),
                color: FreeVpnPalette.ink,
              ),
            ],
          ),
          _ThroughputCard(
            downSpeed: downSpeed,
            upSpeed: upSpeed,
            sessionDown: total.down.toInt(),
            sessionUp: total.up.toInt(),
            downloadSamples: running ? _downloadSamples : const [],
            uploadSamples: running ? _uploadSamples : const [],
          ),
          _SelectedNodeCard(
            currentNode: currentNode,
            country: country,
            manual: state.selectionMode == FreeVpnSelectionMode.manual,
            isPremiumNode: currentEntry?.isPremium ?? false,
            onTap: () => _toPage(PageLabel.proxies),
          ),
          const FreeVpnSectionTitle('按国家连接'),
          FreeVpnCountryCards(entries: entries, currentNode: currentNode),
          Row(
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
      decoration: ShapeDecoration(
        color: FreeVpnPalette.amberSoft,
        shape: AppShape.all(12).copyWith(
          side: BorderSide(color: FreeVpnPalette.amber.withValues(alpha: 0.4)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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

/// At-a-glance strip under the globe: status / exit country /
/// delay / pool health, all from real state and ping results.
class _GlanceStrip extends StatelessWidget {
  const _GlanceStrip({
    required this.running,
    required this.busy,
    required this.country,
    required this.delayMs,
    required this.delayTested,
    required this.health,
  });

  final bool running;
  final bool busy;
  final FreeVpnCountry country;
  final int? delayMs;
  final bool delayTested;
  final ({int available, int total, int tested}) health;

  @override
  Widget build(BuildContext context) {
    final healthText = health.total == 0
        ? '暂无线路'
        : health.tested == 0
        ? '共 ${health.total} 条 · 待测速'
        : '${health.available}/${health.total} 可用';
    return FreeVpnCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        spacing: 8,
        children: [
          _GlanceItem(
            label: '连接状态',
            value: running ? '已保护' : (busy ? '连接中' : '未连接'),
            color: running ? FreeVpnPalette.accent : FreeVpnPalette.inkMuted,
          ),
          _GlanceItem(
            label: '当前出口',
            value: country.code.isEmpty
                ? country.name
                : '${country.flag} ${country.name}',
            color: FreeVpnPalette.ink,
          ),
          _GlanceItem(
            label: '延迟',
            value: delayMs != null
                ? '$delayMs ms'
                : delayTested
                ? '超时'
                : '未测速',
            color: freeVpnDelayColor(delayMs, tested: delayTested),
          ),
          _GlanceItem(
            label: '池子健康度',
            value: healthText,
            color: FreeVpnPalette.ink,
          ),
        ],
      ),
    );
  }
}

class _GlanceItem extends StatelessWidget {
  const _GlanceItem({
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
        spacing: 3,
        children: [
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: EmojiText(
              value,
              maxLines: 1,
              style: AppTextStyle.subheadline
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
    final caption = active && currentNode != null
        ? '正通过 ${displayNodeName(currentNode!)} 加密传输'
        : active
        ? '网络已加密，安心使用'
        : '点下方按钮，一键加密连接';
    return Column(
      spacing: 6,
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
                  .copyWith(color: FreeVpnPalette.ink, fontSize: 34),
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
    return Center(
      child: SizedBox.square(
        dimension: 168,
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
              child: const SizedBox.square(dimension: 166),
            ),
            DecoratedBox(
              decoration: ShapeDecoration(
                shape: CircleBorder(
                  side: BorderSide(
                    color: running
                        ? FreeVpnPalette.accent.withValues(alpha: 0.3)
                        : FreeVpnPalette.border.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: const SizedBox.square(dimension: 148),
            ),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: const Color(0xFF151B18),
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
                          color: FreeVpnPalette.accent.withValues(alpha: 0.45),
                          blurRadius: 36,
                        ),
                      ]
                    : null,
              ),
              child: const SizedBox.square(dimension: 128),
            ),
            SizedBox.square(
              dimension: 140,
              child: PressSurface(
                fill: const Color(0x00000000),
                shape: const CircleBorder(),
                inkColor: FreeVpnPalette.accent,
                foreground: FreeVpnPalette.accent,
                onPressed: onToggle,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      if (busy)
                        const ActivityIndicator(
                          size: 42,
                          color: FreeVpnPalette.accent,
                          semanticLabel: '处理中',
                        )
                      else
                        GlyphIcon(
                          freeVpnPowerGlyph,
                          size: 50,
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
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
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
      child: FreeVpnCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: AppTextStyle.caption1
                  .of(context)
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
        : '${country.name} · ${displayNodeName(currentNode!)}';
    return FreeVpnCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      onPressed: onTap,
      child: Row(
        spacing: 12,
        children: [
          FreeVpnCodeAvatar(country: country, size: 46),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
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
          if (currentNode != null && currentNode!.isNotEmpty)
            FreeVpnDelayText(proxyName: currentNode!)
          else
            Text(
              '未测速',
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: _SpeedValue(
                  label: '↓ 下载',
                  value: freeVpnFormatBitRate(downSpeed),
                  color: FreeVpnPalette.accent,
                ),
              ),
              Expanded(
                child: _SpeedValue(
                  label: '↑ 上传',
                  value: freeVpnFormatBitRate(upSpeed),
                  color: FreeVpnPalette.amber,
                ),
              ),
            ],
          ),
          SizedBox(
            height: 52,
            child: CustomPaint(
              painter: _DualLinePainter(downloadSamples, uploadSamples),
              size: Size.infinite,
            ),
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  '本会话下载 ${freeVpnFormatBytes(sessionDown)}',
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

class _SpeedValue extends StatelessWidget {
  const _SpeedValue({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          label,
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: color),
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
                .copyWith(
                  color: FreeVpnPalette.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
        ),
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
              borderRadius: BorderRadius.circular(8),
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
