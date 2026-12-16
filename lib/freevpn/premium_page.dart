import 'dart:async';

import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'freevpn_controller.dart';
import 'freevpn_theme.dart';
import 'traffic_reporter.dart';

class FreeVpnPremiumPage extends ConsumerStatefulWidget {
  const FreeVpnPremiumPage({super.key});

  @override
  ConsumerState<FreeVpnPremiumPage> createState() => _FreeVpnPremiumPageState();
}

class _FreeVpnPremiumPageState extends ConsumerState<FreeVpnPremiumPage> {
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
    final session = ref.watch(totalTrafficProvider);
    final cumulativeUp = state.traffic.totalUp + state.unreportedUp;
    final cumulativeDown = state.traffic.totalDown + state.unreportedDown;
    final error = _error ?? state.message;
    return Scaffold(
      title: '套餐',
      body: FreeVpnPageBody(
        children: [
          FreeVpnCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Row(
                  spacing: 14,
                  children: [
                    const DecoratedBox(
                      decoration: ShapeDecoration(
                        gradient: FreeVpnPalette.accentGradient,
                        shape: CircleBorder(),
                      ),
                      child: SizedBox.square(
                        dimension: 52,
                        child: Center(
                          child: GlyphIcon(
                            freeVpnCrownGlyph,
                            size: 28,
                            color: Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            state.isPremium ? '付费会员' : '免费用户',
                            style: AppTextStyle.title3
                                .of(context, emphasized: true)
                                .copyWith(color: FreeVpnPalette.ink),
                          ),
                          Text(
                            state.isPremium ? '已是付费会员，感谢支持' : '永久免费使用，兑换激活码可升级',
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: FreeVpnPalette.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (state.isPremium)
                  FreeVpnInfoRow(
                    label: '付费到期',
                    value: _formatDate(state.user?.premiumUntil),
                  ),
                FreeVpnInfoRow(
                  label: '账号',
                  value: state.isGuest
                      ? '游客账号（免注册）'
                      : (state.user?.email ?? state.email ?? '-'),
                ),
              ],
            ),
          ),
          FreeVpnCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const FreeVpnSectionTitle('兑换激活码'),
                TextField(
                  controller: _codeController,
                  autocorrect: false,
                  decoration: const InputDecoration(hintText: '请输入激活码'),
                ),
                if (error != null && error.isNotEmpty)
                  Text(
                    error,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: context.colorScheme.error),
                  ),
                FreeVpnGradientButton(
                  label: state.busy ? '处理中…' : '立即兑换',
                  onPressed: state.busy ? null : () => unawaited(_redeem()),
                ),
                if (state.isGuest)
                  Text(
                    '提示：兑换的付费权益绑定当前游客账号，切换账号后不保留。',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: FreeVpnPalette.inkMuted),
                  ),
              ],
            ),
          ),
          FreeVpnCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                const FreeVpnSectionTitle('流量统计'),
                FreeVpnInfoRow(
                  label: '本次上传',
                  value: freeVpnFormatBytes(session.up),
                ),
                FreeVpnInfoRow(
                  label: '本次下载',
                  value: freeVpnFormatBytes(session.down),
                ),
                const Divider(height: 1),
                FreeVpnInfoRow(
                  label: '累计上传',
                  value: freeVpnFormatBytes(cumulativeUp),
                ),
                FreeVpnInfoRow(
                  label: '累计下载',
                  value: freeVpnFormatBytes(cumulativeDown),
                ),
                FreeVpnInfoRow(
                  label: '累计合计',
                  value: freeVpnFormatBytes(cumulativeUp + cumulativeDown),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
