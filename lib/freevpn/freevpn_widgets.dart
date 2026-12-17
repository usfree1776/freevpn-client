import 'dart:async';

import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'freevpn_controller.dart';
import 'freevpn_theme.dart';
import 'node_meta.dart';
import 'tcp_ping.dart';
import 'world_map.dart';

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
      text = '未测速';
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
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
    );
  }
}

/// Dark rounded-square avatar with the mint country code; filled
/// mint with black code when selected.
class FreeVpnCodeAvatar extends StatelessWidget {
  const FreeVpnCodeAvatar({
    super.key,
    required this.country,
    this.size = 44,
    this.selected = false,
  });

  final FreeVpnCountry country;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final code = country.code.isEmpty ? '··' : country.code;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: selected ? FreeVpnPalette.accent : FreeVpnPalette.cardDeep,
        shape: AppShape.all(12).copyWith(
          side: BorderSide(
            color: selected ? FreeVpnPalette.accent : FreeVpnPalette.border,
          ),
        ),
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: Text(
            code,
            maxLines: 1,
            softWrap: false,
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(
                  color: selected
                      ? FreeVpnPalette.onAccent
                      : FreeVpnPalette.accent,
                  fontSize: size * 0.34,
                ),
          ),
        ),
      ),
    );
  }
}

/// Flag badge kept for compact spots, dark restyled.
class FreeVpnFlagBadge extends StatelessWidget {
  const FreeVpnFlagBadge({super.key, required this.country, this.size = 44});

  final FreeVpnCountry country;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: FreeVpnPalette.cardDeep,
        shape: AppShape.all(
          12,
        ).copyWith(side: const BorderSide(color: FreeVpnPalette.border)),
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

/// Signal bars from TCP delay, colour-coded.
class FreeVpnSignalBars extends StatelessWidget {
  const FreeVpnSignalBars({super.key, required this.ms, this.tested = false});

  final int? ms;
  final bool tested;

  @override
  Widget build(BuildContext context) {
    final value = ms;
    final filled = value == null
        ? 0
        : value < 120
        ? 4
        : value < 250
        ? 3
        : value < 450
        ? 2
        : 1;
    final color = freeVpnDelayColor(ms, tested: tested);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 2.5,
      children: [
        for (var i = 0; i < 4; i++)
          DecoratedBox(
            decoration: ShapeDecoration(
              color: i < filled
                  ? color
                  : FreeVpnPalette.mutedFill.withValues(alpha: 0.55),
              shape: AppShape.all(2),
            ),
            child: SizedBox(width: 3.5, height: 5.0 + i * 3.2),
          ),
      ],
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
        inkColor: FreeVpnPalette.accent,
        foreground: starred
            ? FreeVpnPalette.accent
            : FreeVpnPalette.mutedFillDeep,
        onPressed: onPressed,
        padding: const EdgeInsets.all(8),
        child: GlyphIcon(
          AppGlyphs.star,
          size: 21,
          color: starred ? FreeVpnPalette.accent : FreeVpnPalette.mutedFillDeep,
        ),
      ),
    );
  }
}

/// Full-width dark segmented control; selected is a dark-emerald
/// pill with mint text (or solid mint when [solidSelected]).
class FreeVpnSegmented<T> extends StatelessWidget {
  const FreeVpnSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.solidSelected = false,
    this.compact = false,
  });

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final bool solidSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: FreeVpnPalette.track,
        shape: AppShape.full.copyWith(
          side: const BorderSide(color: FreeVpnPalette.border),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          spacing: 4,
          children: [
            for (final (segmentValue, label) in segments)
              Expanded(child: _segment(context, segmentValue, label)),
          ],
        ),
      ),
    );
  }

  Widget _segment(BuildContext context, T segmentValue, String label) {
    final selected = segmentValue == value;
    final foreground = selected
        ? (solidSelected ? FreeVpnPalette.onAccent : FreeVpnPalette.accent)
        : FreeVpnPalette.inkMuted;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: selected
            ? (solidSelected
                  ? FreeVpnPalette.accent
                  : FreeVpnPalette.emeraldPill)
            : const Color(0x00000000),
        shape: AppShape.full,
      ),
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: AppShape.full,
        inkColor: foreground,
        foreground: foreground,
        selected: selected,
        onPressed: () => onChanged(segmentValue),
        padding: EdgeInsets.symmetric(vertical: compact ? 7 : 10),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .copyWith(color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}

/// 一国一卡 horizontal row: pool depth, failover badge, best delay.
/// Tap connects the fastest node in that country.
class FreeVpnCountryCards extends ConsumerWidget {
  const FreeVpnCountryCards({
    super.key,
    required this.entries,
    required this.currentNode,
  });

  final List<FreeVpnNodeEntry> entries;
  final String? currentNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ping = ref.watch(tcpPingProvider);
    final usable = entries.where((e) => !e.locked).toList();
    final groups = freeVpnGroupByCountry(usable, ping.results);
    if (groups.isEmpty) {
      return const SizedBox.shrink();
    }
    final currentCode = currentNode == null
        ? ''
        : freeVpnCountryOf(currentNode!).code;
    return SizedBox(
      height: 134,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: groups.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final (country, nodes) = groups[index];
          final measured = nodes
              .map((n) => ping.results[n.name])
              .whereType<int>()
              .toList();
          final best = measured.isEmpty
              ? null
              : measured.reduce((a, b) => a < b ? a : b);
          final selected = country.code == currentCode;
          return SizedBox(
            width: 176,
            child: FreeVpnCard(
              selected: selected,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              onPressed: () => unawaited(
                ref
                    .read(freeVpnControllerProvider.notifier)
                    .connectCountry(country.code),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      FreeVpnMiniWorldMap(
                        country: country,
                        width: 44,
                        selected: selected,
                      ),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: country.name,
                            children: [
                              TextSpan(
                                text: ' ${country.code}',
                                style: AppTextStyle.footnote
                                    .of(context, emphasized: true)
                                    .copyWith(color: FreeVpnPalette.accent),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.headline
                              .of(context, emphasized: true)
                              .copyWith(color: FreeVpnPalette.ink),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '池厚 ${nodes.length} 条线路',
                    maxLines: 1,
                    softWrap: false,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: FreeVpnPalette.inkMuted),
                  ),
                  const Row(children: [FreeVpnPill(label: '自动故障转移')]),
                  Text(
                    best == null ? '最低延迟 未测速' : '最低延迟 $best ms',
                    maxLines: 1,
                    softWrap: false,
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(
                          color: best == null
                              ? FreeVpnPalette.inkMuted
                              : freeVpnDelayColor(best),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Slim one-row country quick-connect chips for the home page:
/// flag + country + line count, tap connects that country's fastest.
class FreeVpnCountryChips extends ConsumerWidget {
  const FreeVpnCountryChips({
    super.key,
    required this.entries,
    required this.currentNode,
  });

  final List<FreeVpnNodeEntry> entries;
  final String? currentNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ping = ref.watch(tcpPingProvider);
    final usable = entries.where((e) => !e.locked).toList();
    final groups = freeVpnGroupByCountry(usable, ping.results);
    if (groups.isEmpty) {
      return const SizedBox.shrink();
    }
    final currentCode = currentNode == null
        ? ''
        : freeVpnCountryOf(currentNode!).code;
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: groups.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (country, nodes) = groups[index];
          final selected = country.code == currentCode;
          final foreground = selected
              ? FreeVpnPalette.accent
              : FreeVpnPalette.ink;
          return DecoratedBox(
            decoration: ShapeDecoration(
              color: selected
                  ? FreeVpnPalette.emeraldPill
                  : FreeVpnPalette.card,
              shape: AppShape.full.copyWith(
                side: BorderSide(
                  color: selected
                      ? FreeVpnPalette.accent
                      : FreeVpnPalette.border,
                  width: selected ? 1.4 : 1,
                ),
              ),
            ),
            child: PressSurface(
              fill: const Color(0x00000000),
              shape: AppShape.full,
              inkColor: FreeVpnPalette.accent,
              foreground: foreground,
              selected: selected,
              onPressed: () => unawaited(
                ref
                    .read(freeVpnControllerProvider.notifier)
                    .connectCountry(country.code),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 7,
                children: [
                  FreeVpnMiniWorldMap(
                    country: country,
                    width: 34,
                    selected: selected,
                  ),
                  EmojiText(
                    country.flag,
                    style: const TextStyle(fontSize: 17, height: 1),
                  ),
                  Text(
                    country.name,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: foreground),
                  ),
                  Text(
                    '${nodes.length} 条',
                    maxLines: 1,
                    softWrap: false,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(
                          color: selected
                              ? FreeVpnPalette.accent
                              : FreeVpnPalette.inkMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
