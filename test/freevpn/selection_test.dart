import 'package:fl_clash/freevpn/freevpn_controller.dart';
import 'package:fl_clash/freevpn/tcp_ping.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sanitizeFreeVpnSelection', () {
    const valid = {'🇺🇸 美国1', '🇺🇸 美国2'};

    test('stale renamed selection migrates to auto', () {
      expect(sanitizeFreeVpnSelection('CF美国1', valid), isNull);
    });

    test('existing manual selection is kept', () {
      expect(sanitizeFreeVpnSelection('🇺🇸 美国2', valid), '🇺🇸 美国2');
    });

    test('legacy smart group migrates to auto', () {
      expect(sanitizeFreeVpnSelection(freeVpnLegacySmartGroup, valid), isNull);
      expect(
        sanitizeFreeVpnSelection(freeVpnLegacySmartGroup, const {}),
        isNull,
      );
    });

    test('empty selection is auto', () {
      expect(sanitizeFreeVpnSelection('', valid), isNull);
    });

    test('no known nodes judges nothing stale', () {
      expect(sanitizeFreeVpnSelection('CF美国1', const {}), 'CF美国1');
    });
  });
}
