import 'backend_client.dart';
import 'tcp_ping.dart';

/// Country guessed from a node display name: flag emoji first, then
/// Chinese/English keywords. Unknown names group under 其他地区.
class FreeVpnCountry {
  const FreeVpnCountry(this.code, this.name);

  /// ISO code, or '' when unknown.
  final String code;
  final String name;

  String get flag {
    if (code.length != 2) {
      return '🌐';
    }
    return String.fromCharCodes([
      0x1F1E6 + code.codeUnitAt(0) - 0x41,
      0x1F1E6 + code.codeUnitAt(1) - 0x41,
    ]);
  }
}

const _countryNames = <String, String>{
  'US': '美国',
  'CA': '加拿大',
  'GB': '英国',
  'NL': '荷兰',
  'DE': '德国',
  'FR': '法国',
  'JP': '日本',
  'KR': '韩国',
  'HK': '香港',
  'TW': '台湾',
  'SG': '新加坡',
  'AU': '澳大利亚',
  'IN': '印度',
  'BR': '巴西',
  'ES': '西班牙',
  'IT': '意大利',
  'CH': '瑞士',
  'SE': '瑞典',
  'PL': '波兰',
  'TR': '土耳其',
  'AE': '阿联酋',
  'VN': '越南',
  'TH': '泰国',
  'MY': '马来西亚',
  'ID': '印度尼西亚',
  'PH': '菲律宾',
  'MX': '墨西哥',
  'AR': '阿根廷',
  'ZA': '南非',
  'NG': '尼日利亚',
  'RU': '俄罗斯',
  'UA': '乌克兰',
  'FI': '芬兰',
  'NO': '挪威',
  'DK': '丹麦',
  'IE': '爱尔兰',
  'AT': '奥地利',
  'BE': '比利时',
  'CZ': '捷克',
  'PT': '葡萄牙',
  'GR': '希腊',
  'NZ': '新西兰',
  'CL': '智利',
  'CO': '哥伦比亚',
  'EG': '埃及',
  'IL': '以色列',
  'SA': '沙特阿拉伯',
  'QA': '卡塔尔',
  'KW': '科威特',
  'PK': '巴基斯坦',
  'BD': '孟加拉国',
  'LK': '斯里兰卡',
  'NP': '尼泊尔',
  'KH': '柬埔寨',
  'MM': '缅甸',
  'LA': '老挝',
  'MN': '蒙古',
  'KZ': '哈萨克斯坦',
  'UZ': '乌兹别克斯坦',
  'GE': '格鲁吉亚',
  'AM': '亚美尼亚',
  'AZ': '阿塞拜疆',
  'RO': '罗马尼亚',
  'HU': '匈牙利',
  'BG': '保加利亚',
  'HR': '克罗地亚',
  'RS': '塞尔维亚',
  'SK': '斯洛伐克',
  'LT': '立陶宛',
  'LV': '拉脱维亚',
  'EE': '爱沙尼亚',
  'IS': '冰岛',
  'LU': '卢森堡',
  'MT': '马耳他',
  'CY': '塞浦路斯',
  'PA': '巴拿马',
  'CR': '哥斯达黎加',
  'PE': '秘鲁',
  'VE': '委内瑞拉',
  'EC': '厄瓜多尔',
  'UY': '乌拉圭',
  'PY': '巴拉圭',
  'BO': '玻利维亚',
  'KE': '肯尼亚',
  'GH': '加纳',
  'MA': '摩洛哥',
  'DZ': '阿尔及利亚',
  'TN': '突尼斯',
  'IQ': '伊拉克',
  'IR': '伊朗',
  'JO': '约旦',
  'LB': '黎巴嫩',
  'OM': '阿曼',
  'BH': '巴林',
  'MO': '澳门',
  'BN': '文莱',
  'FJ': '斐济',
  'PG': '巴布亚新几内亚',
  'CN': '中国',
};

const _countryKeywords = <String, List<String>>{
  'US': [
    '美国',
    '洛杉矶',
    '纽约',
    '芝加哥',
    '达拉斯',
    '西雅图',
    '圣何塞',
    '硅谷',
    '凤凰城',
    '迈阿密',
    'United States',
    'USA',
    'America',
  ],
  'CA': ['加拿大', '多伦多', '温哥华', '蒙特利尔', 'Canada'],
  'GB': ['英国', '伦敦', 'United Kingdom', 'Britain', 'London'],
  'NL': ['荷兰', '阿姆斯特丹', 'Netherlands', 'Amsterdam'],
  'DE': ['德国', '法兰克福', '柏林', 'Germany', 'Frankfurt'],
  'FR': ['法国', '巴黎', 'France', 'Paris'],
  'JP': ['日本', '东京', '大阪', 'Japan', 'Tokyo'],
  'KR': ['韩国', '首尔', 'Korea', 'Seoul'],
  'HK': ['香港', 'Hong Kong'],
  'TW': ['台湾', '台北', 'Taiwan', 'Taipei'],
  'SG': ['新加坡', 'Singapore'],
  'AU': ['澳大利亚', '澳洲', '悉尼', '墨尔本', 'Australia', 'Sydney'],
  'IN': ['印度', '孟买', 'India', 'Mumbai'],
  'BR': ['巴西', '圣保罗', 'Brazil'],
  'ES': ['西班牙', '马德里', 'Spain'],
  'IT': ['意大利', '米兰', 'Italy'],
  'CH': ['瑞士', '苏黎世', 'Switzerland'],
  'SE': ['瑞典', '斯德哥尔摩', 'Sweden'],
  'PL': ['波兰', '华沙', 'Poland'],
  'TR': ['土耳其', '伊斯坦布尔', 'Turkey'],
  'AE': ['阿联酋', '迪拜', 'Dubai'],
  'VN': ['越南', 'Vietnam'],
  'TH': ['泰国', '曼谷', 'Thailand', 'Bangkok'],
  'MY': ['马来西亚', '吉隆坡', 'Malaysia'],
  'ID': ['印度尼西亚', '印尼', '雅加达', 'Indonesia'],
  'PH': ['菲律宾', '马尼拉', 'Philippines'],
  'MX': ['墨西哥', 'Mexico'],
  'AR': ['阿根廷', 'Argentina'],
  'ZA': ['南非', 'South Africa'],
  'RU': ['俄罗斯', '莫斯科', 'Russia'],
  'FI': ['芬兰', '赫尔辛基', 'Finland'],
  'IE': ['爱尔兰', '都柏林', 'Ireland'],
  'NZ': ['新西兰', 'New Zealand'],
  'CN': ['中国', 'China'],
};

FreeVpnCountry freeVpnCountryOf(String nodeName) {
  final runes = nodeName.runes.toList();
  for (var i = 0; i + 1 < runes.length; i++) {
    final a = runes[i];
    final b = runes[i + 1];
    if (a >= 0x1F1E6 && a <= 0x1F1FF && b >= 0x1F1E6 && b <= 0x1F1FF) {
      final code = String.fromCharCodes([
        0x41 + a - 0x1F1E6,
        0x41 + b - 0x1F1E6,
      ]);
      return FreeVpnCountry(code, _countryNames[code] ?? code);
    }
  }
  final lower = nodeName.toLowerCase();
  for (final entry in _countryKeywords.entries) {
    for (final keyword in entry.value) {
      if (lower.contains(keyword.toLowerCase())) {
        return FreeVpnCountry(entry.key, _countryNames[entry.key]!);
      }
    }
  }
  return const FreeVpnCountry('', '其他地区');
}

/// One selectable (or locked) node for the servers/speed pages.
class FreeVpnNodeEntry {
  const FreeVpnNodeEntry({
    required this.name,
    required this.tier,
    required this.locked,
  });

  final String name;

  /// `free` or `premium` as the backend labelled it; nodes that only
  /// exist in the applied profile carry no tier and count as free.
  final String tier;

  /// Premium node shown to a free user: visible, not selectable.
  final bool locked;

  bool get isPremium => tier == 'premium';
  FreeVpnCountry get country => freeVpnCountryOf(name);
  String get displayName => displayNodeName(name);
}

/// Merge the applied profile's concrete members with the config
/// payload's node list. Profile members are always selectable;
/// payload-only premium nodes appear locked for free users. When the
/// backend sends free users no premium nodes at all, none are shown.
List<FreeVpnNodeEntry> freeVpnNodeEntries({
  required List<String> profileMembers,
  required List<FreeVpnNodeInfo> configNodes,
  required bool isPremiumUser,
}) {
  final tiers = <String, String>{};
  for (final node in configNodes) {
    if (node.enabled && node.name != freeVpnLegacySmartGroup) {
      tiers[node.name] = node.tier;
    }
  }
  final entries = <FreeVpnNodeEntry>[];
  final seen = <String>{};
  for (final name in profileMembers) {
    if (name == freeVpnLegacySmartGroup || !seen.add(name)) {
      continue;
    }
    entries.add(
      FreeVpnNodeEntry(name: name, tier: tiers[name] ?? 'free', locked: false),
    );
  }
  for (final node in configNodes) {
    if (!node.enabled ||
        node.name == freeVpnLegacySmartGroup ||
        !seen.add(node.name)) {
      continue;
    }
    entries.add(
      FreeVpnNodeEntry(
        name: node.name,
        tier: node.tier,
        locked: node.isPremiumTier && !isPremiumUser,
      ),
    );
  }
  return entries;
}

extension on FreeVpnNodeInfo {
  bool get isPremiumTier => tier == 'premium';
}

/// Entries grouped by country, countries ordered by their fastest
/// measured node (unmeasured last), nodes inside by delay.
List<(FreeVpnCountry, List<FreeVpnNodeEntry>)> freeVpnGroupByCountry(
  List<FreeVpnNodeEntry> entries,
  Map<String, int?> delays,
) {
  final byCode = <String, (FreeVpnCountry, List<FreeVpnNodeEntry>)>{};
  for (final entry in entries) {
    final country = entry.country;
    byCode.putIfAbsent(country.code, () => (country, [])).$2.add(entry);
  }
  int bestDelay(List<FreeVpnNodeEntry> nodes) {
    var best = 1 << 30;
    for (final node in nodes) {
      final ms = delays[node.name];
      if (ms != null && ms < best) {
        best = ms;
      }
    }
    return best;
  }

  final groups = byCode.values.toList();
  for (final group in groups) {
    group.$2.sort((a, b) {
      final da = delays[a.name] ?? (1 << 30);
      final db = delays[b.name] ?? (1 << 30);
      return da != db ? da.compareTo(db) : a.name.compareTo(b.name);
    });
  }
  groups.sort((a, b) {
    final da = bestDelay(a.$2);
    final db = bestDelay(b.$2);
    if (da != db) {
      return da.compareTo(db);
    }
    final byCount = b.$2.length.compareTo(a.$2.length);
    return byCount != 0 ? byCount : a.$1.name.compareTo(b.$1.name);
  });
  return groups;
}

/// Home pool mode: which candidate set auto-fastest picks from.
enum FreeVpnPoolMode { smart, free, premium, favorites }

extension FreeVpnPoolModeLabel on FreeVpnPoolMode {
  String get label => switch (this) {
    FreeVpnPoolMode.smart => '智能',
    FreeVpnPoolMode.free => '免费池',
    FreeVpnPoolMode.premium => '会员池',
    FreeVpnPoolMode.favorites => '收藏池',
  };

  String get storageValue => name;

  static FreeVpnPoolMode fromStorage(String? value) =>
      FreeVpnPoolMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => FreeVpnPoolMode.smart,
      );
}

/// Candidate node names for auto selection in [mode], plus whether
/// the pool was empty/locked and selection fell back to all usable
/// nodes. Locked premium nodes are never candidates.
({List<String> names, bool fellBack}) freeVpnPoolCandidates({
  required List<FreeVpnNodeEntry> entries,
  required FreeVpnPoolMode mode,
  required Set<String> favorites,
  required bool isPremiumUser,
}) {
  final usable = [
    for (final entry in entries)
      if (!entry.locked) entry,
  ];
  final all = [for (final entry in usable) entry.name];
  final picked = switch (mode) {
    FreeVpnPoolMode.smart => all,
    FreeVpnPoolMode.free => [
      for (final entry in usable)
        if (!entry.isPremium) entry.name,
    ],
    FreeVpnPoolMode.premium => [
      for (final entry in usable)
        if (entry.isPremium) entry.name,
    ],
    FreeVpnPoolMode.favorites => [
      for (final entry in usable)
        if (favorites.contains(entry.name)) entry.name,
    ],
  };
  if (picked.isEmpty && all.isNotEmpty) {
    return (names: all, fellBack: true);
  }
  return (names: picked, fellBack: false);
}

/// Honest one-line caption under the pool segmented control.
String freeVpnPoolCaption({
  required List<FreeVpnNodeEntry> entries,
  required FreeVpnPoolMode mode,
  required Set<String> favorites,
  required bool isPremiumUser,
}) {
  final usable = entries.where((e) => !e.locked).toList();
  final freeCount = usable.where((e) => !e.isPremium).length;
  final premiumCount = usable.where((e) => e.isPremium).length;
  final premiumShown = entries.where((e) => e.isPremium).length;
  final favoriteCount = usable.where((e) => favorites.contains(e.name)).length;
  return switch (mode) {
    FreeVpnPoolMode.smart => '全部 ${usable.length} 条线路里自动选最快',
    FreeVpnPoolMode.free =>
      freeCount == 0 ? '暂无免费线路，将从全部线路里自动选最快' : '只在 $freeCount 条免费线路里自动选最快',
    FreeVpnPoolMode.premium =>
      premiumCount > 0
          ? '只在 $premiumCount 条会员线路里自动选最快'
          : premiumShown > 0 && !isPremiumUser
          ? '会员线路需升级会员，暂从全部线路里自动选最快'
          : '暂无会员线路，敬请期待，暂从全部线路里自动选最快',
    FreeVpnPoolMode.favorites =>
      favoriteCount == 0
          ? '还没有收藏，暂从全部线路里自动选最快'
          : '只在收藏的 $favoriteCount 条线路里自动选最快',
  };
}

/// Pool health from the latest ping results: reachable / total over
/// usable nodes. Untested nodes count in the total only.
({int available, int total, int tested}) freeVpnPoolHealth(
  List<FreeVpnNodeEntry> entries,
  Map<String, int?> delays,
) {
  final usable = entries.where((e) => !e.locked).toList();
  var available = 0;
  var tested = 0;
  for (final entry in usable) {
    if (delays.containsKey(entry.name)) {
      tested++;
      if (delays[entry.name] != null) {
        available++;
      }
    }
  }
  return (available: available, total: usable.length, tested: tested);
}

/// Selected-node title: the cleaned node name alone when it already
/// carries the country (美国线路42), otherwise country + name.
String freeVpnNodeTitle(String nodeName, FreeVpnCountry country) {
  final display = displayNodeName(nodeName);
  if (country.name.isEmpty || display.contains(country.name)) {
    return display;
  }
  return '${country.name} · $display';
}
