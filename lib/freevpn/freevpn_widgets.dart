import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'freevpn_theme.dart';
import 'node_meta.dart';
import 'tcp_ping.dart';

/// Latest TCP ping for a node, as text.
class FreeVpnDelayText extends ConsumerWidget {
  const FreeVpnDelayText({
    super.key,
    required this.proxyName,
    this.emphasized = true,
  });

  final String proxyName;
  final bool emphasized;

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
    if (ping.testing) {
      text = '测速中…';
    } else if (ping.ms != null) {
      text = '${ping.ms} ms';
    } else if (ping.tested) {
      text = '超时';
    } else {
      text = '— ms';
    }
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: AppTextStyle.subheadline
          .of(context, emphasized: emphasized)
          .copyWith(
            color: ping.testing
                ? FreeVpnPalette.inkMuted
                : freeVpnDelayColor(ping.ms, tested: ping.tested),
          ),
    );
  }
}

/// Round flag badge for a country.
class FreeVpnFlagBadge extends StatelessWidget {
  const FreeVpnFlagBadge({super.key, required this.country, this.size = 44});

  final FreeVpnCountry country;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: FreeVpnPalette.mintSoft,
        shape: CircleBorder(side: BorderSide(color: FreeVpnPalette.border)),
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: EmojiText(
            country.flag,
            style: TextStyle(fontSize: size * 0.52, height: 1),
          ),
        ),
      ),
    );
  }
}

/// Star toggle for favourites.
class FreeVpnStarButton extends StatelessWidget {
  const FreeVpnStarButton({
    super.key,
    required this.starred,
    required this.onPressed,
  });

  final bool starred;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: starred ? '取消收藏' : '收藏',
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: const CircleBorder(),
        inkColor: FreeVpnPalette.pink,
        foreground: starred ? FreeVpnPalette.pink : FreeVpnPalette.mutedFill,
        onPressed: onPressed,
        padding: const EdgeInsets.all(8),
        child: GlyphIcon(
          AppGlyphs.star,
          size: 21,
          color: starred ? FreeVpnPalette.pink : FreeVpnPalette.mutedFill,
        ),
      ),
    );
  }
}
