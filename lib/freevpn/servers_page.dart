import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend_client.dart';
import 'freevpn_controller.dart';
import 'freevpn_theme.dart';
import 'freevpn_widgets.dart';
import 'node_meta.dart';
import 'refresh_nodes_button.dart';
import 'tcp_ping.dart';

const _favoritesKey = 'freevpn_favorite_nodes';

enum _TierTab { free, premium, favorites }

class FreeVpnServersPage extends ConsumerStatefulWidget {
  const FreeVpnServersPage({super.key});

  @override
  ConsumerState<FreeVpnServersPage> createState() => _FreeVpnServersPageState();
}

class _FreeVpnServersPageState extends ConsumerState<FreeVpnServersPage> {
  final _searchController = TextEditingController();
  _TierTab _tab = _TierTab.free;
  String _query = '';
  Set<String> _favorites = {};
  final Set<String> _expanded = {};
  bool _expandedInit = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFavorites());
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

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(
          () => _favorites = (prefs.getStringList(_favoritesKey) ?? []).toSet(),
        );
      }
    } catch (_) {}
  }

  Future<void> _toggleFavorite(String name) async {
    setState(() {
      if (!_favorites.remove(name)) {
        _favorites.add(name);
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesKey, _favorites.toList());
    } catch (_) {}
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
    final ping = ref.watch(tcpPingProvider);
    final entries = _entries(state);
    final current = _currentNode(state);
    final freeEntries = entries.where((e) => !e.isPremium).toList();
    final premiumEntries = entries.where((e) => e.isPremium).toList();
    final favoriteEntries = entries
        .where((e) => _favorites.contains(e.name))
        .toList();
    final tabEntries = switch (_tab) {
      _TierTab.free => freeEntries,
      _TierTab.premium => premiumEntries,
      _TierTab.favorites => favoriteEntries,
    };
    final query = _query.trim().toLowerCase();
    final visible = query.isEmpty
        ? tabEntries
        : tabEntries
              .where(
                (e) =>
                    e.displayName.toLowerCase().contains(query) ||
                    e.country.name.contains(query),
              )
              .toList();
    final groups = freeVpnGroupByCountry(visible, ping.results);
    if (!_expandedInit && groups.isNotEmpty) {
      _expandedInit = true;
      _expanded.add(groups.first.$1.code);
    }
    final accessible = entries.where((e) => !e.locked).toList();
    final ranked = [...accessible]
      ..sort((a, b) {
        final da = ping.results[a.name] ?? (1 << 30);
        final db = ping.results[b.name] ?? (1 << 30);
        return da.compareTo(db);
      });
    final recommended = ranked
        .where((e) => ping.results[e.name] != null)
        .take(3)
        .toList();
    final fastest = recommended.firstOrNull;
    final autoMode = state.selectionMode == FreeVpnSelectionMode.auto;

    return Scaffold(
      title: '服务器',
      body: FreeVpnPageBody(
        children: [
          FreeVpnCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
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
                    decoration: const InputDecoration(hintText: '搜索地点'),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
              ],
            ),
          ),
          _TierSegmented(
            tab: _tab,
            freeCount: freeEntries.length,
            premiumCount: premiumEntries.length,
            favoriteCount: favoriteEntries.length,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 10,
            children: [
              TonalButton(
                glyph: AppGlyphs.bolt,
                label: ping.isTesting ? '测速中…' : '测速',
                onPressed: ping.isTesting
                    ? null
                    : () => unawaited(
                        ref
                            .read(freeVpnControllerProvider.notifier)
                            .pingAllNodes(),
                      ),
              ),
              const FreeVpnRefreshNodesButton(),
            ],
          ),
          if (query.isEmpty && _tab == _TierTab.free) ...[
            const FreeVpnSectionTitle('最佳位置'),
            _BestCard(
              fastest: fastest,
              autoMode: autoMode,
              current: current,
              onTap: () => unawaited(
                ref
                    .read(freeVpnControllerProvider.notifier)
                    .selectNode(freeVpnLegacySmartGroup),
              ),
            ),
            if (recommended.isNotEmpty) ...[
              const FreeVpnSectionTitle('推荐给你'),
              for (final entry in recommended)
                _NodeRow(
                  entry: entry,
                  inUse: entry.name == current,
                  starred: _favorites.contains(entry.name),
                  onTap: () => _select(entry),
                  onStar: () => unawaited(_toggleFavorite(entry.name)),
                ),
            ],
          ],
          if (visible.isEmpty)
            _EmptyState(
              tab: _tab,
              searching: query.isNotEmpty,
              isPremium: state.isPremium,
            )
          else
            for (final (country, nodes) in groups)
              _CountryGroup(
                country: country,
                nodes: nodes,
                delays: ping.results,
                expanded: query.isNotEmpty || _expanded.contains(country.code),
                current: current,
                favorites: _favorites,
                onToggle: () => setState(() {
                  if (!_expanded.remove(country.code)) {
                    _expanded.add(country.code);
                  }
                }),
                onSelect: _select,
                onStar: (name) => unawaited(_toggleFavorite(name)),
              ),
        ],
      ),
    );
  }
}

class _TierSegmented extends StatelessWidget {
  const _TierSegmented({
    required this.tab,
    required this.freeCount,
    required this.premiumCount,
    required this.favoriteCount,
    required this.onChanged,
  });

  final _TierTab tab;
  final int freeCount;
  final int premiumCount;
  final int favoriteCount;
  final ValueChanged<_TierTab> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget segment(_TierTab value, String label, int count) {
      final selected = tab == value;
      return Expanded(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            gradient: selected ? FreeVpnPalette.accentGradient : null,
            color: selected ? null : const Color(0x00000000),
            shape: AppShape.full,
          ),
          child: PressSurface(
            fill: const Color(0x00000000),
            shape: AppShape.full,
            inkColor: selected
                ? const Color(0xFFFFFFFF)
                : FreeVpnPalette.accentDeep,
            foreground: selected
                ? const Color(0xFFFFFFFF)
                : FreeVpnPalette.inkMuted,
            selected: selected,
            onPressed: () => onChanged(value),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: Text(
                '$label $count',
                maxLines: 1,
                softWrap: false,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(
                      color: selected
                          ? const Color(0xFFFFFFFF)
                          : FreeVpnPalette.inkMuted,
                    ),
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: FreeVpnPalette.mintSoft,
        shape: AppShape.full.copyWith(
          side: const BorderSide(color: FreeVpnPalette.border),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          spacing: 4,
          children: [
            segment(_TierTab.free, '免费', freeCount),
            segment(_TierTab.premium, '会员', premiumCount),
            segment(_TierTab.favorites, '收藏', favoriteCount),
          ],
        ),
      ),
    );
  }
}

class _BestCard extends StatelessWidget {
  const _BestCard({
    required this.fastest,
    required this.autoMode,
    required this.current,
    required this.onTap,
  });

  final FreeVpnNodeEntry? fastest;
  final bool autoMode;
  final String? current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final entry = fastest;
    return FreeVpnCard(
      selected: autoMode,
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      onPressed: onTap,
      child: Row(
        spacing: 14,
        children: [
          const DecoratedBox(
            decoration: ShapeDecoration(
              gradient: FreeVpnPalette.accentGradient,
              shape: CircleBorder(),
            ),
            child: SizedBox.square(
              dimension: 50,
              child: Center(
                child: GlyphIcon(
                  AppGlyphs.bolt,
                  size: 27,
                  color: Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                EmojiText(
                  entry == null ? '智能选择 · 最快线路' : displayNodeName(entry.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
                Text(
                  autoMode ? '使用中 · 连接时自动选最快' : '点按切换为智能选择',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: FreeVpnPalette.inkMuted),
                ),
              ],
            ),
          ),
          if (entry != null) FreeVpnDelayText(proxyName: entry.name),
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

class _CountryGroup extends StatelessWidget {
  const _CountryGroup({
    required this.country,
    required this.nodes,
    required this.delays,
    required this.expanded,
    required this.current,
    required this.favorites,
    required this.onToggle,
    required this.onSelect,
    required this.onStar,
  });

  final FreeVpnCountry country;
  final List<FreeVpnNodeEntry> nodes;
  final Map<String, int?> delays;
  final bool expanded;
  final String? current;
  final Set<String> favorites;
  final VoidCallback onToggle;
  final ValueChanged<FreeVpnNodeEntry> onSelect;
  final ValueChanged<String> onStar;

  @override
  Widget build(BuildContext context) {
    final measured = nodes
        .map((node) => delays[node.name])
        .whereType<int>()
        .toList();
    final best = measured.isEmpty
        ? null
        : measured.reduce((a, b) => a < b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        FreeVpnCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          onPressed: onToggle,
          child: Row(
            spacing: 12,
            children: [
              FreeVpnFlagBadge(country: country, size: 42),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Text(
                      country.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: FreeVpnPalette.ink),
                    ),
                    Text(
                      best == null
                          ? '${nodes.length} 条线路'
                          : '${nodes.length} 条线路 · 最低 $best ms',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: FreeVpnPalette.inkMuted),
                    ),
                  ],
                ),
              ),
              if (nodes.any((node) => node.isPremium))
                const FreeVpnPill(
                  label: '会员',
                  fill: FreeVpnPalette.pinkSoft,
                  foreground: FreeVpnPalette.pinkDeep,
                ),
              GlyphIcon(
                expanded ? AppGlyphs.chevronDown : AppGlyphs.chevronForward,
                size: 20,
                color: FreeVpnPalette.inkMuted,
              ),
            ],
          ),
        ),
        if (expanded)
          for (final entry in nodes)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: _NodeRow(
                entry: entry,
                inUse: entry.name == current,
                starred: favorites.contains(entry.name),
                onTap: () => onSelect(entry),
                onStar: () => onStar(entry.name),
              ),
            ),
      ],
    );
  }
}

class _NodeRow extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return FreeVpnCard(
      selected: inUse,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      onPressed: onTap,
      child: Row(
        spacing: 12,
        children: [
          FreeVpnFlagBadge(country: entry.country, size: 40),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                EmojiText(
                  entry.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: FreeVpnPalette.ink),
                ),
                Row(
                  spacing: 6,
                  children: [
                    if (inUse)
                      const FreeVpnPill(label: '使用中')
                    else if (entry.isPremium)
                      const FreeVpnPill(
                        label: '会员',
                        fill: FreeVpnPalette.pinkSoft,
                        foreground: FreeVpnPalette.pinkDeep,
                      )
                    else
                      const FreeVpnPill(label: '免费'),
                  ],
                ),
              ],
            ),
          ),
          if (entry.locked)
            const GlyphIcon(
              AppGlyphs.lock,
              size: 20,
              color: FreeVpnPalette.pink,
            )
          else
            FreeVpnDelayText(proxyName: entry.name),
          if (inUse)
            const GlyphIcon(
              AppGlyphs.checkCircle,
              size: 23,
              color: FreeVpnPalette.accent,
            ),
          FreeVpnStarButton(starred: starred, onPressed: onStar),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.tab,
    required this.searching,
    required this.isPremium,
  });

  final _TierTab tab;
  final bool searching;
  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    final String title;
    final String subtitle;
    if (searching) {
      title = '没有找到这个地点';
      subtitle = '换个关键词试试，或点「刷新节点」更新线路。';
    } else if (tab == _TierTab.premium) {
      title = '暂无会员线路，敬请期待';
      subtitle = isPremium
          ? '会员线路上线后会自动出现在这里。'
          : '当前账号还没有会员线路可看，升级会员后如有会员线路会在这里显示。';
    } else if (tab == _TierTab.favorites) {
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
            color: FreeVpnPalette.mutedFill,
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
