import 'package:fl_clash/freevpn/freevpn_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sanitizeFreeVpnSelection', () {
    const valid = {'🇺🇸 美国1', '🇺🇸 美国2'};

    test('stale renamed selection resets to the smart group', () {
      expect(sanitizeFreeVpnSelection('CF美国1', valid), freeVpnSmartGroup);
    });

    test('existing manual selection is kept', () {
      expect(sanitizeFreeVpnSelection('🇺🇸 美国2', valid), '🇺🇸 美国2');
    });

    test('smart selection is kept', () {
      expect(
        sanitizeFreeVpnSelection(freeVpnSmartGroup, valid),
        freeVpnSmartGroup,
      );
    });

    test('no known nodes judges nothing stale', () {
      expect(sanitizeFreeVpnSelection('CF美国1', const {}), 'CF美国1');
    });
  });
}
