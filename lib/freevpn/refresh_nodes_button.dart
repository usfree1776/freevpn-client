import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'freevpn_controller.dart';

/// 刷新节点 button shared by the home status card and the node page.
class FreeVpnRefreshNodesButton extends ConsumerWidget {
  const FreeVpnRefreshNodesButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refreshing = ref.watch(
      freeVpnControllerProvider.select((state) => state.refreshingNodes),
    );
    final busy = ref.watch(
      freeVpnControllerProvider.select((state) => state.busy),
    );
    return TonalButton(
      glyph: AppGlyphs.refresh,
      label: refreshing ? '刷新中…' : '刷新节点',
      onPressed: refreshing || busy ? null : () => unawaited(_refresh(ref)),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    final result = await ref
        .read(freeVpnControllerProvider.notifier)
        .refreshNodes();
    dialogs.showBanner(
      result.message,
      level: result.success ? BannerLevel.success : BannerLevel.error,
    );
  }
}
