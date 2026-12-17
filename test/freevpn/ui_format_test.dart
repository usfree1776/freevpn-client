import 'package:fl_clash/freevpn/freevpn_theme.dart';
import 'package:flutter/widgets.dart';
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

  test('speed smoothing decays instead of flickering to zero', () {
    var value = freeVpnSmoothSpeed(0, 1024 * 1024);
    expect(value, 1024 * 1024);
    value = freeVpnSmoothSpeed(value, 0);
    expect(value, greaterThan(1024 * 512));
    value = freeVpnSmoothSpeed(value, 0);
    value = freeVpnSmoothSpeed(value, 0);
    expect(value, greaterThan(0));
    for (var i = 0; i < 20; i++) {
      value = freeVpnSmoothSpeed(value, 0);
    }
    expect(value, 0);
    expect(freeVpnSmoothSpeed(1000, 3000), 1700);
  });

  test('delay colours band fast to timeout, muted when unknown', () {
    expect(freeVpnDelayColor(66), FreeVpnPalette.accentDeep);
    expect(freeVpnDelayColor(200), FreeVpnPalette.amber);
    expect(freeVpnDelayColor(450), const Color(0xFFFB923C));
    expect(freeVpnDelayColor(900), const Color(0xFFF87171));
    expect(freeVpnDelayColor(null, tested: true), const Color(0xFFF87171));
    expect(freeVpnDelayColor(null), FreeVpnPalette.inkMuted);
  });
}
