import 'package:fl_clash/freevpn/node_meta.dart';
import 'package:flutter_test/flutter_test.dart';

FreeVpnNodeEntry entry(String name, String tier, {bool locked = false}) =>
    FreeVpnNodeEntry(name: name, tier: tier, locked: locked);

void main() {
  final entries = [
    entry('🇺🇸 美国1', 'free'),
    entry('🇨🇦 加拿大1', 'free'),
    entry('🇬🇧 英国1', 'premium', locked: true),
  ];

  test('smart pool is every usable node, locked never included', () {
    final result = freeVpnPoolCandidates(
      entries: entries,
      mode: FreeVpnPoolMode.smart,
      favorites: const {},
      isPremiumUser: false,
    );
    expect(result.names, ['🇺🇸 美国1', '🇨🇦 加拿大1']);
    expect(result.fellBack, isFalse);
  });

  test('premium pool falls back honestly when locked or empty', () {
    final result = freeVpnPoolCandidates(
      entries: entries,
      mode: FreeVpnPoolMode.premium,
      favorites: const {},
      isPremiumUser: false,
    );
    expect(result.fellBack, isTrue);
    expect(result.names, hasLength(2));
    final caption = freeVpnPoolCaption(
      entries: entries,
      mode: FreeVpnPoolMode.premium,
      favorites: const {},
      isPremiumUser: false,
    );
    expect(caption, contains('升级会员'));
  });

  test('empty favorites fall back to all usable nodes', () {
    final result = freeVpnPoolCandidates(
      entries: entries,
      mode: FreeVpnPoolMode.favorites,
      favorites: const {},
      isPremiumUser: false,
    );
    expect(result.fellBack, isTrue);
    final picked = freeVpnPoolCandidates(
      entries: entries,
      mode: FreeVpnPoolMode.favorites,
      favorites: const {'🇨🇦 加拿大1'},
      isPremiumUser: false,
    );
    expect(picked.names, ['🇨🇦 加拿大1']);
    expect(picked.fellBack, isFalse);
  });

  test('pool health counts reachable over usable total', () {
    final health = freeVpnPoolHealth(entries, {
      '🇺🇸 美国1': 120,
      '🇨🇦 加拿大1': null,
    });
    expect(health.available, 1);
    expect(health.total, 2);
    expect(health.tested, 2);
    final untested = freeVpnPoolHealth(entries, const {});
    expect(untested.tested, 0);
    expect(untested.total, 2);
  });
}
