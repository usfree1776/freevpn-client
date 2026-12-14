import 'dart:async';

import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'battery_prompt.dart';
import 'freevpn_controller.dart';
import 'traffic_reporter.dart';

class FreeVpnAccountPage extends ConsumerStatefulWidget {
  const FreeVpnAccountPage({super.key});

  @override
  ConsumerState<FreeVpnAccountPage> createState() => _FreeVpnAccountPageState();
}

class _FreeVpnAccountPageState extends ConsumerState<FreeVpnAccountPage> {
  final _codeController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(freeVpnControllerProvider.notifier).refreshMe());
    });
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
          context.contentTopPadding,
          16,
          24 + context.bottomInset,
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
                    spacing: 10,
                    children: [
                      Text(
                        state.isGuest
                            ? '账号：游客账号（免注册）'
                            : '邮箱：${state.user?.email ?? state.email ?? '-'}',
                      ),
                      Text('档位：${state.isPremium ? '付费用户' : '免费用户'}'),
                      if (state.isPremium)
                        Text('付费到期：${_formatDate(state.user?.premiumUntil)}'),
                      Text(
                        '累计流量：上传 ${freeVpnFormatBytes(cumulativeUp)}，'
                        '下载 ${freeVpnFormatBytes(cumulativeDown)}，'
                        '合计 ${freeVpnFormatBytes(cumulativeUp + cumulativeDown)}',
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
