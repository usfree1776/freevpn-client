import 'package:fl_clash/freevpn/boot_auto_connect.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('boot auto-connect toggle', () {
    test('defaults to off when never set', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await loadFreeVpnBootAutoConnect(), isFalse);
    });

    test('persists on and off under the native-read key', () async {
      SharedPreferences.setMockInitialValues({});
      await saveFreeVpnBootAutoConnect(true);
      expect(await loadFreeVpnBootAutoConnect(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      // BootReceiver reads this exact key natively; it must not drift.
      expect(freeVpnBootAutoConnectKey, 'freevpn_boot_auto_connect');
      expect(prefs.getBool('freevpn_boot_auto_connect'), isTrue);
      await saveFreeVpnBootAutoConnect(false);
      expect(await loadFreeVpnBootAutoConnect(), isFalse);
    });
  });
}
