import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'battery_prompt.dart';
import 'boot_auto_connect.dart';
import 'freevpn_controller.dart';
import 'traffic_reporter.dart';
import 'update_checker.dart';
import 'update_ui.dart';

class FreeVpnAccountPage extends ConsumerStatefulWidget {
  const FreeVpnAccountPage({super.key});

  @override
  ConsumerState<FreeVpnAccountPage> createState() => _FreeVpnAccountPageState();
}

class _FreeVpnAccountPageState extends ConsumerState<FreeVpnAccountPage> {
  final _codeController = TextEditingController();
  String? _error;
  String? _version;
  bool _checkingUpdate = false;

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
      final current = await FreeVpnUpdateChecker().currentVersion();
      if (mounted) {
        setState(() => _version = current.version);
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
              '请先回首页手动连接成功一次，授权后开机自动连接才会生效。',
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

  Future<void> _checkUpdate() async {
    if (_checkingUpdate) {
      return;
    }
    setState(() => _checkingUpdate = true);
    try {
      await checkFreeVpnUpdateManually();
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
      }
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入激活码');
      return;
    }
    setState(() => _error = null);
    try {
      await ref.read(freeVpnControllerProvider.notifier).redeem(code);
      _codeController.clear();
    } on FreeVpnApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    }
  }

  String _formatDate(DateTime? value) {
    if (value == null) {
      return '-';
    }
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    final controller = ref.read(freeVpnControllerProvider.notifier);
    final cumulativeUp = state.traffic.totalUp + state.unreportedUp;
    final cumulativeDown = state.traffic.totalDown + state.unreportedDown;
    final error = _error ?? state.message;
    return Scaffold(
      title: '我的',
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding + 4,
          16,
          32 + context.bottomInset,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Card(
                  inert: true,
                  radius: AppCorner.xl,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      _InfoRow(
                        label: '账号',
                        value: state.isGuest
                            ? '游客账号（免注册）'
                            : (state.user?.email ?? state.email ?? '-'),
                      ),
                      _InfoRow(
                        label: '档位',
                        value: state.isPremium ? '付费用户' : '免费用户',
                      ),
                      if (state.isPremium)
                        _InfoRow(
                          label: '付费到期',
                          value: _formatDate(state.user?.premiumUntil),
                        ),
                      const Divider(height: 1),
                      Text(
                        '累计流量',
                        style: AppTextStyle.headline
                            .of(context, emphasized: true)
                            .copyWith(color: context.colorScheme.onSurface),
                      ),
                      _InfoRow(
                        label: '上传',
                        value: freeVpnFormatBytes(cumulativeUp),
                      ),
                      _InfoRow(
                        label: '下载',
                        value: freeVpnFormatBytes(cumulativeDown),
                      ),
                      _InfoRow(
                        label: '合计',
                        value: freeVpnFormatBytes(
                          cumulativeUp + cumulativeDown,
                        ),
                      ),
                    ],
                  ),
                ),
                const Text('兑换激活码'),
                TextField(
                  controller: _codeController,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    hintText: 'XXXX-XXXX-XXXX-XXXX',
                  ),
                ),
                if (error != null && error.isNotEmpty) Text(error),
                FilledButton(
                  onPressed: state.busy ? null : () => unawaited(_redeem()),
                  child: Text(state.busy ? '处理中…' : '兑换'),
                ),
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => unawaited(controller.syncConfig(force: true)),
                  child: const Text('刷新配置'),
                ),
                if (system.isAndroid) ...[
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            const Text('开机自动连接'),
                            Text(
                              '手机开机后自动连接 VPN（使用上次的路由模式和节点）。'
                              '需先手动连接成功一次，并允许自启动和后台运行。',
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(
                                    color: context.colorScheme.onSurfaceVariant,
                                  ),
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
                ],
                TextButton(
                  onPressed: () => unawaited(
                    showFreeVpnBatteryGuide(
                      onRequest: () => ref
                          .read(batteryOptimizationIgnoredProvider.notifier)
                          .request(),
                    ),
                  ),
                  child: const Text('后台运行设置（防杀）'),
                ),
                if (state.isGuest) ...[
                  const Text('提示：兑换的付费权益绑定当前游客账号，切换账号后不保留。'),
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : () => unawaited(controller.logout()),
                    child: const Text('注册/登录正式账号'),
                  ),
                ],
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => unawaited(controller.logout()),
                  child: const Text('退出登录'),
                ),
                const Divider(height: 1),
                _InfoRow(label: '版本', value: _version ?? '-'),
                TextButton(
                  onPressed: _checkingUpdate
                      ? null
                      : () => unawaited(_checkUpdate()),
                  child: Text(_checkingUpdate ? '检查中…' : '检查更新'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Row(
      spacing: 12,
      children: [
        Text(
          label,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: colorScheme.onSurfaceVariant),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}
