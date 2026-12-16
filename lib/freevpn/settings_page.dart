import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'battery_prompt.dart';
import 'boot_auto_connect.dart';
import 'freevpn_controller.dart';
import 'freevpn_theme.dart';

class FreeVpnSettingsPage extends ConsumerStatefulWidget {
  const FreeVpnSettingsPage({super.key});

  @override
  ConsumerState<FreeVpnSettingsPage> createState() =>
      _FreeVpnSettingsPageState();
}

class _FreeVpnSettingsPageState extends ConsumerState<FreeVpnSettingsPage> {
  String? _version;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(freeVpnControllerProvider.notifier).refreshMe());
      unawaited(_loadVersion());
    });
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = info.version);
      }
    } catch (_) {}
  }

  Future<void> _setBootAutoConnect(bool enabled) async {
    await ref
        .read(freeVpnControllerProvider.notifier)
        .setBootAutoConnect(enabled);
    if (!enabled || !mounted) {
      return;
    }
    final granted = await freeVpnVpnPermissionGranted();
    if (!mounted) {
      return;
    }
    if (!granted) {
      await dialogs.showMessage(
        title: '开机自动连接',
        message: const TextSpan(
          text:
              '还差一步：系统还没有给本应用 VPN 授权，开机时无法自动连接。'
              '请先回连接页手动连接成功一次，授权后开机自动连接才会生效。',
        ),
        confirmText: '知道了',
      );
      return;
    }
    await showFreeVpnBootGuide(
      onRequestBattery: () =>
          ref.read(batteryOptimizationIgnoredProvider.notifier).request(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    final controller = ref.read(freeVpnControllerProvider.notifier);
    return Scaffold(
      title: '设置',
      body: FreeVpnPageBody(
        children: [
          FreeVpnCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const FreeVpnSectionTitle('账号'),
                FreeVpnInfoRow(
                  label: '当前账号',
                  value: state.isGuest
                      ? '游客账号（免注册）'
                      : (state.user?.email ?? state.email ?? '-'),
                ),
                FreeVpnInfoRow(
                  label: '会员档位',
                  value: state.isPremium ? '付费会员' : '免费用户',
                ),
              ],
            ),
          ),
          FreeVpnCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (system.isAndroid) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                '开机自动连接',
                                style: AppTextStyle.subheadline
                                    .of(context, emphasized: true)
                                    .copyWith(color: FreeVpnPalette.ink),
                              ),
                              Text(
                                '手机开机后自动连接（使用上次的路由模式和节点）。'
                                '需先手动连接成功一次，并允许自启动和后台运行。',
                                style: AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(color: FreeVpnPalette.inkMuted),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: state.bootAutoConnect,
                          semanticLabel: '开机自动连接',
                          onChanged: (value) =>
                              unawaited(_setBootAutoConnect(value)),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                ],
                _SettingsRow(
                  label: '后台运行设置（防杀）',
                  onPressed: () => unawaited(
                    showFreeVpnBatteryGuide(
                      onRequest: () => ref
                          .read(batteryOptimizationIgnoredProvider.notifier)
                          .request(),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _SettingsRow(
                  label: '刷新配置',
                  onPressed: state.busy
                      ? null
                      : () => unawaited(controller.syncConfig(force: true)),
                ),
                if (state.isGuest) ...[
                  const Divider(height: 1),
                  _SettingsRow(
                    label: '注册/登录正式账号',
                    onPressed: state.busy
                        ? null
                        : () => unawaited(controller.logout()),
                  ),
                ],
              ],
            ),
          ),
          FreeVpnCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SettingsRow(
                  label: '退出登录',
                  destructive: true,
                  showChevron: false,
                  onPressed: state.busy
                      ? null
                      : () => unawaited(controller.logout()),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: FreeVpnInfoRow(label: '版本', value: _version ?? '-'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.label,
    required this.onPressed,
    this.destructive = false,
    this.showChevron = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? context.colorScheme.error : FreeVpnPalette.ink;
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.all(AppCorner.lg),
      inkColor: color,
      onPressed: onPressed,
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .copyWith(color: color),
            ),
          ),
          if (showChevron)
            const GlyphIcon(
              AppGlyphs.chevronForward,
              size: 18,
              color: FreeVpnPalette.inkMuted,
            ),
        ],
      ),
    );
  }
}
