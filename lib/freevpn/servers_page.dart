import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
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
import 'world_map.dart';

enum _Filter { all, free, premium, favorites }

class FreeVpnServersPage extends ConsumerStatefulWidget {
  const FreeVpnServersPage({super.key});

  @override
  ConsumerState<FreeVpnServersPage> createState() => _FreeVpnServersPageState();
}

class _FreeVpnServersPageState extends ConsumerState<FreeVpnServersPage> {
  final _searchController = TextEditingController();
  _Filter _filter = _Filter.all;
  String _query = '';

  /// Delay snapshot used only for ordering. Refreshed when a sweep
  /// finishes, so rows do not reshuffle under the finger mid-test;
  /// live values reach each row through its own subscription.
  Map<String, int?> _sortDelays = const {};
  bool _sortDelaysReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        ref.read(freeVpnControllerProvider.notifier).pingAllNodesIfStale(),
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<FreeVpnNodeEntry> _entries(FreeVpnState state) {
    final group = ref.watch(groupsProvider).getGroup(freeVpnProxyGroup);
    final members = [
      for (final proxy in group?.all ?? const <Proxy>[])
        if (proxy.name != freeVpnLegacySmartGroup) proxy.name,
    ];
    return freeVpnNodeEntries(
      profileMembers: members,
      configNodes: state.config?.nodes ?? const [],
      isPremiumUser: state.isPremium,
    );
  }

  String? _currentNode(FreeVpnState state) {
    final running = ref.watch(isStartProvider);
    final selected = ref.watch(
      currentProfileProvider.select(
        (profile) => profile?.selectedMap[freeVpnProxyGroup],
      ),
    );
    if (running && state.autoNode != null) {
      return state.autoNode;
    }
    if (state.selectionMode == FreeVpnSelectionMode.manual &&
        state.manualNode != null) {
      return state.manualNode;
    }
    if (state.autoNode != null) {
      return state.autoNode;
    }
    if (selected != null &&
        selected.isNotEmpty &&
        selected != freeVpnLegacySmartGroup) {
      return selected;
    }
    return null;
  }

  void _select(FreeVpnNodeEntry entry) {
    if (entry.locked) {
      dialogs.showBanner('会员线路，升级会员后可用', level: BannerLevel.warning);
      ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);
      return;
    }
    unawaited(
      ref.read(freeVpnControllerProvider.notifier).selectNode(entry.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    // Only the testing flag at page level: each row subscribes to its
    // own delay, so a landed result rebuilds one row, not the page.
    final isTesting = ref.watch(
      tcpPingProvider.select((ping) => ping.isTesting),
    );
    if (!_sortDelaysReady) {
      _sortDelaysReady = true;
      _sortDelays = ref.read(tcpPingProvider).results;
    }
    ref.listen(tcpPingProvider.select((ping) => ping.isTesting), (
      previous,
      next,
    ) {
      if (previous == true && next == false && mounted) {
        setState(() => _sortDelays = ref.read(tcpPingProvider).results);
      }
    });
    final entries = _entries(state);
    final current = _currentNode(state);
    final favorites = state.favorites;
    final freeEntries = entries.where((e) => !e.isPremium).toList();
    final premiumEntries = entries.where((e) => e.isPremium).toList();
    final favoriteEntries = entries
        .where((e) => favorites.contains(e.name))
        .toList();
    final filterEntries = switch (_filter) {
      _Filter.all => entries,
      _Filter.free => freeEntries,
      _Filter.premium => premiumEntries,
      _Filter.favorites => favoriteEntries,
    };
    final query = _query.trim().toLowerCase();
    final visible = query.isEmpty
        ? filterEntries
        : filterEntries
              .where(
                (e) =>
                    e.displayName.toLowerCase().contains(query) ||
                    e.country.name.contains(query) ||
                    e.country.code.toLowerCase() == query,
              )
              .toList();
    final groups = freeVpnGroupByCountry(visible, _sortDelays);
    final autoMode = state.selectionMode == FreeVpnSelectionMode.auto;
    final controller = ref.read(freeVpnControllerProvider.notifier);
    final showHeaderCards = query.isEmpty && _filter == _Filter.all;

    // Flattened header/row items for the lazy sliver list.
    final items = <Object>[
      for (final (country, nodes) in groups) ...[
        _CountryHeader(country, nodes.length),
        ...nodes,
      ],
    ];

    return Scaffold(
      backgroundColor: FreeVpnPalette.bg,
      title: '选择节点',
      body: FreeVpnPageBody.slivers(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                // Clearance so the filter chips never sit under the
                // translucent title bar.
                const SizedBox(height: 6),
                Text(
                  '共 ${entries.length} 条线路 · 点按即连，星星收藏常用线路',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
                FreeVpnCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      const GlyphIcon(
                        AppGlyphs.search,
                        size: 19,
                        color: FreeVpnPalette.inkMuted,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            hintText: '搜国家或线路',
                            border: NoInputBorder(),
                            enabledBorder: NoInputBorder(),
                            focusedBorder: NoInputBorder(),
                          ),
                          onChanged: (value) => setState(() => _query = value),
                        ),
                      ),
                    ],
                  ),
                ),
                FreeVpnSegmented<_Filter>(
                  solidSelected: true,
                  segments: [
                    (_Filter.all, '全部 ${entries.length}'),
                    (_Filter.free, '免费 ${freeEntries.length}'),
                    (_Filter.premium, '会员 ${premiumEntries.length}'),
                    (_Filter.favorites, '收藏 ${favoriteEntries.length}'),
                  ],
                  value: _filter,
                  onChanged: (filter) => setState(() => _filter = filter),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 10,
                  children: [
                    _DarkActionButton(
                      glyph: AppGlyphs.bolt,
                      label: isTesting ? '测速中…' : '测速',
                      onPressed: isTesting
                          ? null
                          : () => unawaited(controller.pingAllNodes()),
                    ),
                    const FreeVpnRefreshNodesButton(),
                  ],
                ),
                if (showHeaderCards) ...[
                  _AutoCard(
                    autoMode: autoMode,
                    poolLabel: state.poolMode.label,
                    onTap: () => unawaited(
                      controller.selectNode(freeVpnLegacySmartGroup),
                    ),
                  ),
                  const FreeVpnSectionTitle('按国家连接'),
                  FreeVpnCountryCards(entries: entries, currentNode: current),
                ],
                const SizedBox(height: 2),
              ],
            ),
          ),
          if (visible.isEmpty)
            SliverToBoxAdapter(
              child: _EmptyState(
                filter: _filter,
                searching: query.isNotEmpty,
                isPremium: state.isPremium,
              ),
            )
          else
            SliverVariedExtentList.builder(
              itemCount: items.length,
              itemExtentBuilder: (index, _) =>
                  items[index] is _CountryHeader ? 38 : 64,
              itemBuilder: (context, index) {
                final item = items[index];
                if (item is _CountryHeader) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Row(
                      spacing: 8,
                      children: [
                        FreeVpnMiniWorldMap(country: item.country, width: 36),
                        EmojiText(
                          item.country.flag,
                          style: const TextStyle(fontSize: 16, height: 1),
                        ),
                        Flexible(
                          child: Text(
                            '${item.country.name} ${item.country.code}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline
                                .of(context, emphasized: true)
                                .copyWith(color: FreeVpnPalette.ink),
                          ),
                        ),
                        Text(
                          '${item.count} 条',
                          style: AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: FreeVpnPalette.inkMuted),
                        ),
                      ],
                    ),
                  );
                }
                final entry = item as FreeVpnNodeEntry;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _NodeRow(
                    entry: entry,
                    inUse: entry.name == current,
                    starred: favorites.contains(entry.name),
                    onTap: () => _select(entry),
                    onStar: () =>
                        unawaited(controller.toggleFavorite(entry.name)),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _CountryHeader {
  const _CountryHeader(this.country, this.count);

  final FreeVpnCountry country;
  final int count;
}

class _DarkActionButton extends StatelessWidget {
  const _DarkActionButton({
    required this.glyph,
    required this.label,
    required this.onPressed,
  });

  final Glyph glyph;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final foreground = onPressed == null
        ? FreeVpnPalette.inkMuted
        : FreeVpnPalette.accent;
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
        onPressed: onPressed,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            GlyphIcon(glyph, size: 17, color: foreground),
            Text(
              label,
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
}

class _AutoCard extends StatelessWidget {
  const _AutoCard({
    required this.autoMode,
    required this.poolLabel,
    required this.onTap,
  });

  final bool autoMode;
  final String poolLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FreeVpnCard(
      selected: autoMode,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onPressed: onTap,
      child: Row(
        spacing: 12,
        children: [
          const DecoratedBox(
            decoration: ShapeDecoration(
              color: FreeVpnPalette.emeraldPill,
              shape: CircleBorder(),
            ),
            child: SizedBox.square(
              dimension: 46,
              child: Center(
                child: GlyphIcon(
                  AppGlyphs.bolt,
                  size: 25,
                  color: FreeVpnPalette.accent,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  '智能选择 · 最快线路',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
                Text(
                  autoMode
                      ? '使用中 · 在$poolLabel里自动选最快'
                      : '点按切换为智能选择（当前池：$poolLabel）',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ],
            ),
          ),
          if (autoMode)
            const GlyphIcon(
              AppGlyphs.checkCircle,
              size: 24,
              color: FreeVpnPalette.accent,
            ),
        ],
      ),
    );
  }
}

/// One node row. Subscribes only to its own delay so a ping sweep
/// rebuilds the rows that landed, never the whole list.
class _NodeRow extends ConsumerWidget {
  const _NodeRow({
    required this.entry,
    required this.inUse,
    required this.starred,
    required this.onTap,
    required this.onStar,
  });

  final FreeVpnNodeEntry entry;
  final bool inUse;
  final bool starred;
  final VoidCallback onTap;
  final VoidCallback onStar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ping = ref.watch(
      tcpPingProvider.select(
        (state) => (
          ms: state.results[entry.name],
          tested: state.results.containsKey(entry.name),
          testing: state.testing.contains(entry.name),
        ),
      ),
    );
    final ms = ping.ms;
    final tested = ping.tested;
    final testing = ping.testing;
    final sub = entry.locked
        ? '${entry.country.name} · 会员专享'
        : inUse
        ? '${entry.country.name} · 使用中'
        : '${entry.country.name} · ${entry.isPremium ? '会员线路' : '免费线路'}';
    return FreeVpnCard(
      selected: inUse,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      onPressed: onTap,
      child: Row(
        spacing: 11,
        children: [
          FreeVpnMiniWorldMap(
            country: entry.country,
            width: 44,
            selected: inUse,
          ),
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
                        entry.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline
                            .of(context, emphasized: true)
                            .copyWith(color: FreeVpnPalette.ink),
                      ),
                    ),
                    FreeVpnPill(label: entry.isPremium ? '会员' : '免费'),
                  ],
                ),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ],
            ),
          ),
          if (entry.locked)
            const GlyphIcon(
              AppGlyphs.lock,
              size: 20,
              color: FreeVpnPalette.amber,
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 4,
              children: [
                FreeVpnSignalBars(ms: ms, tested: tested),
                Text(
                  testing
                      ? '测速中…'
                      : ms != null
                      ? '$ms ms'
                      : tested
                      ? '超时'
                      : '未测速',
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.end,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(
                        color: testing
                            ? FreeVpnPalette.inkMuted
                            : freeVpnDelayColor(ms, tested: tested),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
            ),
          FreeVpnStarButton(starred: starred, onPressed: onStar),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.filter,
    required this.searching,
    required this.isPremium,
  });

  final _Filter filter;
  final bool searching;
  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    final String title;
    final String subtitle;
    if (searching) {
      title = '没有找到这个地点';
      subtitle = '换个关键词试试，或点「刷新节点」更新线路。';
    } else if (filter == _Filter.premium) {
      title = '暂无会员线路，敬请期待';
      subtitle = isPremium ? '会员线路上线后会自动出现在这里。' : '当前还没有会员线路，免费线路可永久免费使用。';
    } else if (filter == _Filter.favorites) {
      title = '还没有收藏的线路';
      subtitle = '点线路右边的星星，就能把常用线路收藏到这里。';
    } else {
      title = '暂无可用线路';
      subtitle = '点上方「刷新节点」拉取最新线路。';
    }
    return FreeVpnCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        spacing: 8,
        children: [
          const GlyphIcon(
            AppGlyphs.proxies,
            size: 36,
            color: FreeVpnPalette.mutedFillDeep,
          ),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyle.headline
                .of(context, emphasized: true)
                .copyWith(color: FreeVpnPalette.ink),
          ),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted, height: 1.4),
          ),
        ],
      ),
    );
  }
}
