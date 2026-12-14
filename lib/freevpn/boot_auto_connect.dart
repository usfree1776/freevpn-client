import 'package:fl_clash/common/common.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'battery_prompt.dart';

/// Persisted by SharedPreferences; BootReceiver reads the same value
/// natively as `flutter.freevpn_boot_auto_connect` in the
/// FlutterSharedPreferences file, so this key must not change alone.
const freeVpnBootAutoConnectKey = 'freevpn_boot_auto_connect';

const _bootChannel = MethodChannel('$packageName/boot');

Future<bool> loadFreeVpnBootAutoConnect() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(freeVpnBootAutoConnectKey) ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> saveFreeVpnBootAutoConnect(bool enabled) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(freeVpnBootAutoConnectKey, enabled);
}

Future<bool> freeVpnVpnPermissionGranted() async {
  if (!system.isAndroid) {
    return true;
  }
  try {
    return await _bootChannel.invokeMethod<bool>('isVpnPermissionGranted') ??
        false;
  } catch (_) {
    return false;
  }
}

/// True once when the app was opened by tapping the boot-failure
/// notification; the native side clears the request as it is read.
Future<bool> consumeFreeVpnAutoConnectRequest() async {
  if (!system.isAndroid) {
    return false;
  }
  try {
    return await _bootChannel.invokeMethod<bool>('consumeAutoConnectRequest') ??
        false;
  } catch (_) {
    return false;
  }
}

/// Later taps of that notification while the app is already running.
void listenFreeVpnAutoConnectRequests(void Function() onRequest) {
  if (!system.isAndroid) {
    return;
  }
  _bootChannel.setMethodCallHandler((call) async {
    if (call.method == 'autoConnectRequested') {
      onRequest();
    }
    return null;
  });
}

const _bootGuideText =
    '开启后，手机开机（或应用更新后）会自动连接 VPN，使用上次的路由模式和节点，不用手动打开应用。\n\n'
    '需要先手动连接成功一次，让系统记住 VPN 授权；没授权时开机只会发一条通知，点通知即可连接。\n\n'
    '国产手机还必须允许本应用自启动和后台运行，否则开机时系统不会唤醒它。\n\n';

/// Explains boot auto-connect and offers the battery/autostart
/// settings trip. Returns whether the user chose to go to settings.
Future<bool> showFreeVpnBootGuide({
  required Future<void> Function() onRequestBattery,
}) async {
  final go = await dialogs.showMessage(
    title: '开机自动连接',
    message: const TextSpan(text: '$_bootGuideText$freeVpnBatteryGuideText'),
    confirmText: '去设置',
    cancelText: '知道了',
  );
  if (go == true) {
    await onRequestBattery();
    return true;
  }
  return false;
}
