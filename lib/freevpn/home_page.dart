import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'freevpn_controller.dart';
import 'refresh_nodes_button.dart';
import 'tcp_ping.dart';
import 'traffic_reporter.dart';

class FreeVpnHomePage extends ConsumerWidget {
  const FreeVpnHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(freeVpnControllerProvider);
    final running = ref.watch(isStartProvider);
    final total = ref.watch(totalTrafficProvider);
    final mode = ref.watch(
      patchClashConfigProvider.select((config) => config.mode),
    );
    final selected = ref.watch(
      currentProfileProvider.select(
        (profile) => profile?.selectedMap[freeVpnProxyGroup],
      ),
    );
    // Only a concrete node name is ever shown: the auto pick, the
    // manual pick, or the persisted selection when it still names a
    // concrete node (never the legacy smart group).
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
    final delayName = currentNode;
    final controller = ref.read(freeVpnControllerProvider.notifier);
    final cumulativeUp = state.traffic.totalUp + state.unreportedUp;
    final cumulativeDown = state.traffic.totalDown + state.unreportedDown;
    return Scaffold(
      title: '首页',
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding,
          16,
          32 + context.bottomInset,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                if (state.hasPendingConfig)
                  const _NoticeBanner('有新配置，将在下次连接时生效'),
                if (state.usingCachedConfig)
                  const _NoticeBanner('服务器暂时连不上，已使用本地缓存线路'),
                if (state.message != null && state.message!.isNotEmpty)
                  _NoticeBanner(state.message!),
                _StatusCard(
                  running: running,
                  busy: state.busy,
                  currentLine: currentLine,
                  delayName: delayName,
                ),
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    style: ButtonStyle(
                      textStyle: AppTextStyle.headline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    onPressed: state.busy
                        ? null
                        : () => unawaited(
                            running
                                ? controller.disconnect()
                                : controller.connect(),
                          ),
                    child: Text(
                      state.busy ? '处理中…' : (running ? '断开连接' : '连接'),
                    ),
                  ),
                ),
                _RoutingCard(
                  global: mode == Mode.global,
                  onChanged: (global) =>
                      unawaited(controller.setGlobalMode(global)),
                ),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Expanded(
                        child: _TrafficCard(
                          title: '本次连接',
                          up: total.up.toInt(),
                          down: total.down.toInt(),
                          showTotal: true,
                        ),
                      ),
                      Expanded(
                        child: _TrafficCard(
                          title: '账号累计',
                          up: cumulativeUp,
                          down: cumulativeDown,
                          showTotal: true,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.ads.isNotEmpty) _AdBanner(ads: state.ads),
              ],
            ),
          ),
        ),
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
        color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
        shape: AppShape.all(AppCorner.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(
          message,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.running,
    required this.busy,
    required this.currentLine,
    required this.delayName,
  });

  final bool running;
  final bool busy;
  final String currentLine;
  final String? delayName;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Card(
      inert: true,
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 8,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: ShapeDecoration(
                  color: running
                      ? colorScheme.success
                      : colorScheme.onSurfaceVariant.opacity38,
                  shape: AppShape.full,
                ),
              ),
              Text(
                busy ? '处理中…' : (running ? '已连接' : '未连接'),
                style: AppTextStyle.headline
                    .of(context, emphasized: true)
                    .copyWith(color: colorScheme.onSurface),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '当前线路',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          EmojiText(
            currentLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.title3
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          if (delayName != null && delayName!.isNotEmpty)
            _DelayLine(proxyName: delayName!)
          else
            Text(
              '延迟：—',
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
          const SizedBox(height: 12),
          const Align(
            alignment: Alignment.centerLeft,
            child: FreeVpnRefreshNodesButton(),
          ),
        ],
      ),
    );
  }
}

class _DelayLine extends ConsumerWidget {
  const _DelayLine({required this.proxyName});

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
    final colorScheme = context.colorScheme;
    final String text;
    final Color color;
    if (ping.testing) {
      text = '延迟：测速中…';
      color = colorScheme.onSurfaceVariant;
    } else if (ping.ms != null) {
      text = '延迟：${ping.ms} ms';
      color = colorScheme.delayColor(ping.ms) ?? colorScheme.onSurface;
    } else if (ping.tested) {
      text = '延迟：超时';
      color = colorScheme.error;
    } else {
      text = '延迟：—';
      color = colorScheme.onSurfaceVariant;
    }
    return Text(
      text,
      style: AppTextStyle.subheadline
          .of(context, emphasized: true)
          .copyWith(color: color),
    );
  }
}

class _RoutingCard extends StatelessWidget {
  const _RoutingCard({required this.global, required this.onChanged});

  final bool global;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Card(
      inert: true,
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '路由模式',
            style: AppTextStyle.headline
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.onSurface),
          ),
          const SizedBox(height: 12),
          ConnectedButtonBar<bool>(
            segments: const [(false, '智能路由'), (true, '代理全局')],
            value: global,
            onChanged: onChanged,
          ),
          const SizedBox(height: 10),
          Text(
            global ? '全部流量走代理，国内网站也走代理。' : '国内网站直连，国外网站走代理，速度更快。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _TrafficCard extends StatelessWidget {
  const _TrafficCard({
    required this.title,
    required this.up,
    required this.down,
    this.showTotal = false,
  });

  final String title;
  final int up;
  final int down;
  final bool showTotal;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    Widget row(String label, int bytes) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(
            label,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant),
          ),
          Flexible(
            child: Text(
              freeVpnFormatBytes(bytes),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .copyWith(color: colorScheme.onSurface),
            ),
          ),
        ],
      );
    }

    return Card(
      inert: true,
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            title,
            style: AppTextStyle.headline
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.onSurface),
          ),
          row('上传', up),
          row('下载', down),
          if (showTotal) row('合计', up + down),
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
    final colorScheme = context.colorScheme;
    return Card(
      inert: ad.linkUrl.isEmpty,
      radius: AppCorner.xl,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onPressed: ad.linkUrl.isEmpty
          ? null
          : () => unawaited(dialogs.openUrl(ad.linkUrl)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (ad.imageUrl.isNotEmpty)
            ClipRSuperellipse(
              borderRadius: BorderRadius.circular(AppCorner.lg),
              child: Image.network(
                ad.imageUrl,
                height: 100,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
          Row(
            spacing: 8,
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colorScheme.onSurfaceVariant.opacity12,
                  shape: AppShape.all(AppCorner.sm),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    '广告',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  ad.title.isEmpty ? 'FreeVPN 永久免费' : ad.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: colorScheme.onSurface),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
