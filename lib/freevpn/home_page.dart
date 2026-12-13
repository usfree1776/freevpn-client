import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'freevpn_controller.dart';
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
    final groups = ref.watch(groupsProvider);
    final selected = ref.watch(
      currentProfileProvider.select(
        (profile) => profile?.selectedMap[freeVpnProxyGroup],
      ),
    );
    final selection = selected == null || selected.isEmpty
        ? freeVpnSmartGroup
        : selected;
    final smartNow = groups.getGroup(freeVpnSmartGroup)?.now;
    final currentLine = selection == freeVpnSmartGroup
        ? (smartNow == null || smartNow.isEmpty
              ? freeVpnSmartGroup
              : '$freeVpnSmartGroup · $smartNow')
        : selection;
    final delayName = selection == freeVpnSmartGroup ? smartNow : selection;
    final controller = ref.read(freeVpnControllerProvider.notifier);
    final cumulativeUp = state.traffic.totalUp + state.unreportedUp;
    final cumulativeDown = state.traffic.totalDown + state.unreportedDown;
    return Scaffold(
      title: '首页',
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Text(
                  running ? '已连接' : '未连接',
                  textAlign: TextAlign.center,
                ),
                Text('当前线路：$currentLine', textAlign: TextAlign.center),
                if (delayName != null && delayName.isNotEmpty)
                  _DelayLine(proxyName: delayName),
                if (state.hasPendingConfig)
                  const Text(
                    '有新配置，将在下次连接时生效',
                    textAlign: TextAlign.center,
                  ),
                if (state.message != null && state.message!.isNotEmpty)
                  Text(state.message!, textAlign: TextAlign.center),
                FilledButton(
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
                const Text('路由模式'),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: _ModeButton(
                        label: '智能路由',
                        selected: mode != Mode.global,
                        onPressed: () =>
                            unawaited(controller.setGlobalMode(false)),
                      ),
                    ),
                    Expanded(
                      child: _ModeButton(
                        label: '代理全局',
                        selected: mode == Mode.global,
                        onPressed: () =>
                            unawaited(controller.setGlobalMode(true)),
                      ),
                    ),
                  ],
                ),
                const Text(
                  '智能路由：国内网站直连，国外走代理。代理全局：全部流量走代理。',
                ),
                const Text('流量'),
                Text(
                  '本次连接：上传 ${freeVpnFormatBytes(total.up)}，'
                  '下载 ${freeVpnFormatBytes(total.down)}',
                ),
                Text(
                  '账号累计：上传 ${freeVpnFormatBytes(cumulativeUp)}，'
                  '下载 ${freeVpnFormatBytes(cumulativeDown)}，'
                  '合计 ${freeVpnFormatBytes(cumulativeUp + cumulativeDown)}',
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

class _DelayLine extends ConsumerWidget {
  const _DelayLine({required this.proxyName});

  final String proxyName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final delay = ref.watch(delayProvider(proxyName: proxyName));
    final text = delay == null
        ? '延迟：-'
        : delay > 0
        ? '延迟：$delay ms'
        : '延迟：超时';
    return Text(text, textAlign: TextAlign.center);
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return FilledButton(onPressed: onPressed, child: Text(label));
    }
    return TextButton(onPressed: onPressed, child: Text(label));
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
    return GestureDetector(
      onTap: () {
        if (ad.linkUrl.isNotEmpty) {
          unawaited(dialogs.openUrl(ad.linkUrl));
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (ad.imageUrl.isNotEmpty)
            Image.network(
              ad.imageUrl,
              height: 120,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  const SizedBox.shrink(),
            ),
          if (ad.title.isNotEmpty) Text(ad.title),
          const Text('广告'),
        ],
      ),
    );
  }
}
