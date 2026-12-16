import 'dart:async';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/freevpn/freevpn_controller.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tab.dart';

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key, this.picker = false});

  /// Picking a proxy from a sheet; same clean list, no extra chrome.
  final bool picker;

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref.read(freeVpnControllerProvider.notifier).pingAllNodesIfStale(),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(loadingProvider(LoadingTag.proxies));
    // No search field, overflow menu or icon-only actions: they crowded
    // the 线路 title off the left edge and meant nothing to users. The
    // labelled 测速 / 刷新节点 buttons live in the tab view header.
    return Scaffold(
      isLoading: isLoading,
      resizeToAvoidBottomInset: false,
      title: '线路',
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: const SizedBox(
            height: double.infinity,
            child: ProxiesTabView(),
          ),
        ),
      ),
    );
  }
}
