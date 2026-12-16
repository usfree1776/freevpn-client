import 'package:fl_clash/freevpn/freevpn_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('speed formats across units', () {
    expect(freeVpnFormatSpeed(0), '0 B/s');
    expect(freeVpnFormatSpeed(512), '512 B/s');
    expect(freeVpnFormatSpeed(2048), '2.0 KB/s');
    expect(freeVpnFormatSpeed(3 * 1024 * 1024), '3.00 MB/s');
  });

  test('duration formats as HH:MM:SS and resets when null', () {
    expect(freeVpnFormatDuration(null), '00:00:00');
    expect(freeVpnFormatDuration(0), '00:00:00');
    expect(freeVpnFormatDuration(3723000), '01:02:03');
    expect(freeVpnFormatDuration(360000000), '99:59:59');
  });
}
