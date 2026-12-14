import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _batteryPromptShownKey = 'freevpn_battery_prompt_shown';

const freeVpnBatteryGuideText =
    '为了让 VPN 在后台长期稳定运行、不被系统杀掉，请允许本应用忽略电池优化。\n\n'
    '点「去设置」后选择允许即可。\n\n'
    '部分国产手机还需要手动开：\n'
    '· 小米/红米：设置 → 应用设置 → 应用管理 → 本应用 → 省电策略选「无限制」，并打开「自启动」\n'
    '· 华为/荣耀：设置 → 应用 → 应用启动管理 → 本应用改为手动管理，打开自启动、关联启动、后台活动\n'
    '· OPPO/一加/realme：设置 → 应用 → 本应用 → 耗电管理 → 允许后台运行，并打开自启动\n'
    '· vivo/iQOO：设置 → 电池 → 后台高耗电 → 允许本应用，并打开自启动';

/// Shows the battery-optimization guide. Used by the first-connect prompt
/// and by the entry on the 我的 page.
Future<void> showFreeVpnBatteryGuide({
  required Future<void> Function() onRequest,
}) async {
  if (!system.isAndroid) {
    return;
  }
  final go = await dialogs.showMessage(
    title: '后台运行设置',
    message: const TextSpan(text: freeVpnBatteryGuideText),
    confirmText: '去设置',
    cancelText: '以后再说',
  );
  if (go == true) {
    await onRequest();
  }
}

/// After the first successful connect on Android, if the app is not yet
/// exempt from battery optimization, prompt once. The dismissal (or the
/// trip to settings) is remembered; the guide stays reachable from 我的.
Future<void> maybeShowFreeVpnBatteryPrompt({
  required Future<bool> Function() isIgnored,
  required Future<void> Function() onRequest,
}) async {
  if (!system.isAndroid) {
    return;
  }
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_batteryPromptShownKey) ?? false) {
      return;
    }
    final ignored = await isIgnored().timeout(
      const Duration(seconds: 3),
      onTimeout: () => false,
    );
    if (ignored) {
      await prefs.setBool(_batteryPromptShownKey, true);
      return;
    }
    await prefs.setBool(_batteryPromptShownKey, true);
    await showFreeVpnBatteryGuide(onRequest: onRequest);
  } catch (_) {
    // A failed prompt must never break connecting.
  }
}
