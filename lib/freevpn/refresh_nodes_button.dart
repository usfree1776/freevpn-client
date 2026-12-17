import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'freevpn_controller.dart';
import 'freevpn_theme.dart';

/// 刷新节点 button shared by the home page and the node page.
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
    final enabled = !refreshing && !busy;
    final foreground = enabled
        ? FreeVpnPalette.accent
        : FreeVpnPalette.inkMuted;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: FreeVpnPalette.card,
        shape: AppShape.full.copyWith(
          side: const BorderSide(color: FreeVpnPalette.border),
        ),
      ),
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: AppShape.full,
        inkColor: foreground,
        foreground: foreground,
        onPressed: enabled ? () => unawaited(_refresh(ref)) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            GlyphIcon(AppGlyphs.refresh, size: 17, color: foreground),
            Text(
              refreshing ? '刷新中…' : '刷新节点',
              maxLines: 1,
              softWrap: false,
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .copyWith(color: foreground),
            ),
          ],
        ),
      ),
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
