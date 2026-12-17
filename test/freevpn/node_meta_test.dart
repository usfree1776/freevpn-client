import 'package:fl_clash/freevpn/backend_client.dart';
import 'package:fl_clash/freevpn/freevpn_theme.dart';
import 'package:fl_clash/freevpn/node_meta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('node title does not duplicate the country prefix', () {
    expect(
      freeVpnNodeTitle('🇺🇸 美国线路42', const FreeVpnCountry('US', '美国')),
      '美国线路42',
    );
    expect(
      freeVpnNodeTitle('🇨🇦 线路3', const FreeVpnCountry('CA', '加拿大')),
      '加拿大 · 线路3',
    );
  });

  test('country comes from flag emoji, then keywords', () {
    expect(freeVpnCountryOf('🇺🇸 美国线路86').code, 'US');
    expect(freeVpnCountryOf('🇨🇦 线路3').name, '加拿大');
    expect(freeVpnCountryOf('荷兰阿姆斯特丹 01').code, 'NL');
    expect(freeVpnCountryOf('英国伦敦 02').code, 'GB');
    expect(freeVpnCountryOf('神秘线路').name, '其他地区');
    expect(freeVpnCountryOf('🇺🇸 美国线路86').flag, '🇺🇸');
  });

  test('premium payload nodes lock for free users, none are invented', () {
    final entries = freeVpnNodeEntries(
      profileMembers: const ['🇺🇸 美国线路1'],
      configNodes: const [
        FreeVpnNodeInfo(id: 1, name: '🇺🇸 美国线路1', tier: 'free'),
        FreeVpnNodeInfo(id: 2, name: '🇯🇵 日本会员1', tier: 'premium'),
      ],
      isPremiumUser: false,
    );
    expect(entries.length, 2);
    expect(entries.first.locked, isFalse);
    expect(entries.last.locked, isTrue);

    final freeOnly = freeVpnNodeEntries(
      profileMembers: const ['🇺🇸 美国线路1'],
      configNodes: const [],
      isPremiumUser: false,
    );
    expect(freeOnly.where((entry) => entry.isPremium), isEmpty);
  });

  test('bit rate formats in Mbps and Kbps', () {
    expect(freeVpnFormatBitRate(0), '0 bps');
    expect(freeVpnFormatBitRate(12500), '100.0 Kbps');
    expect(freeVpnFormatBitRate(1250000), '10.00 Mbps');
  });
}
