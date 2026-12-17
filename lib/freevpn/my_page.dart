import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'backend_client.dart';
import 'battery_prompt.dart';
import 'boot_auto_connect.dart';
import 'freevpn_controller.dart';
import 'freevpn_theme.dart';
import 'traffic_reporter.dart';

class FreeVpnMyPage extends ConsumerStatefulWidget {
  const FreeVpnMyPage({super.key});

  @override
  ConsumerState<FreeVpnMyPage> createState() => _FreeVpnMyPageState();
}

class _FreeVpnMyPageState extends ConsumerState<FreeVpnMyPage> {
  final _codeController = TextEditingController();
  String? _error;
  String? _version;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(freeVpnControllerProvider.notifier).refreshMe());
      unawaited(_loadVersion());
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = info.version);
      }
    } catch (_) {}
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
    final session = ref.watch(totalTrafficProvider);
    final cumulativeUp = state.traffic.totalUp + state.unreportedUp;
    final cumulativeDown = state.traffic.totalDown + state.unreportedDown;
    final todayUp = state.traffic.todayUp;
    final todayDown = state.traffic.todayDown;
    final error = _error ?? state.message;
    return Scaffold(
      title: '我的',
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
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        gradient: state.isPremium
                            ? FreeVpnPalette.pinkGradient
                            : FreeVpnPalette.accentGradient,
                        shape: const CircleBorder(),
                      ),
                      child: SizedBox.square(
                        dimension: 54,
                        child: Center(
                          child: GlyphIcon(
                            state.isPremium
                                ? freeVpnCrownGlyph
                                : AppGlyphs.account,
                            size: 29,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 3,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Flexible(
                                child: Text(
                                  state.isPremium ? '付费会员' : '免费用户',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.title3
                                      .of(context, emphasized: true)
                                      .copyWith(color: FreeVpnPalette.ink),
                                ),
                              ),
                              FreeVpnPill(
                                label: state.isPremium ? '会员' : '免费',
                                fill: state.isPremium
                                    ? FreeVpnPalette.pinkSoft
                                    : FreeVpnPalette.mintSoft,
                                foreground: state.isPremium
                                    ? FreeVpnPalette.pinkDeep
                                    : FreeVpnPalette.accentDeep,
                              ),
                            ],
                          ),
                          Text(
                            state.isPremium
                                ? '已是付费会员，感谢支持'
                                : '永久免费使用，兑换激活码可升级会员',
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: FreeVpnPalette.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                FreeVpnInfoRow(
                  label: '账号',
                  value: state.isGuest
                      ? '游客账号（免注册）'
                      : (state.user?.email ?? state.email ?? '-'),
                ),
                if (state.isPremium)
                  FreeVpnInfoRow(
                    label: '付费到期',
                    value: _formatDate(state.user?.premiumUntil),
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
                  pink: !state.isPremium,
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
                  label: '本次上传 / 下载',
                  value:
                      '${freeVpnFormatBytes(session.up)} / '
                      '${freeVpnFormatBytes(session.down)}',
                ),
                FreeVpnInfoRow(
                  label: '今日上传 / 下载',
                  value:
                      '${freeVpnFormatBytes(todayUp)} / '
                      '${freeVpnFormatBytes(todayDown)}',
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
          FreeVpnCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (system.isAndroid) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                '开机自动连接',
                                softWrap: true,
                                style: AppTextStyle.subheadline
                                    .of(context, emphasized: true)
                                    .copyWith(color: FreeVpnPalette.ink),
                              ),
                              Text(
                                '手机开机后自动连接（使用上次的路由模式和节点）。'
                                '需先手动连接成功一次，并允许自启动和后台运行。',
                                softWrap: true,
                                style: AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(
                                      color: FreeVpnPalette.inkMuted,
                                      height: 1.4,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Switch(
                            value: state.bootAutoConnect,
                            semanticLabel: '开机自动连接',
                            onChanged: (value) =>
                                unawaited(_setBootAutoConnect(value)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                ],
                _MyRow(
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
                _MyRow(
                  label: '刷新配置',
                  onPressed: state.busy
                      ? null
                      : () => unawaited(controller.syncConfig(force: true)),
                ),
                if (state.isGuest) ...[
                  const Divider(height: 1),
                  _MyRow(
                    label: '注册/登录正式账号',
                    onPressed: state.busy
                        ? null
                        : () => unawaited(controller.logout()),
                  ),
                ],
              ],
            ),
          ),
          const FreeVpnCard(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [FreeVpnSectionTitle('隐私保护'), _WebRtcNote()],
            ),
          ),
          FreeVpnCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MyRow(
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

class _MyRow extends StatelessWidget {
  const _MyRow({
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

class _WebRtcNote extends StatelessWidget {
  const _WebRtcNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        const DecoratedBox(
          decoration: ShapeDecoration(
            color: FreeVpnPalette.mintSoft,
            shape: CircleBorder(),
          ),
          child: SizedBox.square(
            dimension: 30,
            child: Center(
              child: GlyphIcon(
                AppGlyphs.checkCircle,
                size: 18,
                color: FreeVpnPalette.accentDeep,
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                '已防 WebRTC 泄漏',
                softWrap: true,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(color: FreeVpnPalette.ink),
              ),
              Text(
                '连接后网页无法通过 WebRTC 探测到你的真实 IP，'
                '浏览器里也不会暴露本地网络地址。',
                softWrap: true,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: FreeVpnPalette.inkMuted, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
