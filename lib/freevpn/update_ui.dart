import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken, DioException;
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend_client.dart';
import 'traffic_reporter.dart';
import 'update_checker.dart';

bool _promptShowing = false;

/// Startup prompt: throttled inside the checker and silent unless an
/// update is actually waiting. Safe to call on every login; a second
/// call while a prompt is up does nothing.
Future<void> maybeShowFreeVpnUpdatePrompt({
  FreeVpnUpdateChecker? checker,
}) async {
  if (_promptShowing) {
    return;
  }
  final result = await (checker ?? FreeVpnUpdateChecker())
      .maybeCheckOnStartup();
  if (result == null) {
    return;
  }
  await showFreeVpnUpdatePrompt(result, checker: checker);
}

/// Manual check from the 我的 page: always runs and always reports —
/// update prompt, 已是最新版， or the failure.
Future<void> checkFreeVpnUpdateManually({FreeVpnUpdateChecker? checker}) async {
  final effective = checker ?? FreeVpnUpdateChecker();
  final FreeVpnUpdateCheckResult result;
  try {
    result = await effective.checkManually();
  } on FreeVpnApiException catch (e) {
    await dialogs.showAlert(
      title: '检查更新',
      message: TextSpan(text: '检查更新失败：${e.message}'),
    );
    return;
  } catch (_) {
    await dialogs.showAlert(
      title: '检查更新',
      message: const TextSpan(text: '检查更新失败，请检查网络后重试'),
    );
    return;
  }
  if (!result.hasUpdate) {
    await dialogs.showAlert(
      title: '检查更新',
      message: TextSpan(text: '已是最新版（${result.currentVersion}）'),
    );
    return;
  }
  await showFreeVpnUpdatePrompt(result, checker: effective);
}

/// The update dialog and everything after it: download with
/// progress, install, and the retry / browser fallbacks. A forced
/// update has no 稍后 and cannot be dismissed; cancelling or failing
/// a step returns to the dialog instead of letting the user through.
Future<void> showFreeVpnUpdatePrompt(
  FreeVpnUpdateCheckResult result, {
  FreeVpnUpdateChecker? checker,
}) async {
  if (_promptShowing) {
    return;
  }
  _promptShowing = true;
  try {
    final effective = checker ?? FreeVpnUpdateChecker();
    var skipDialog = false;
    while (true) {
      if (!skipDialog) {
        final go = await _showUpdateDialog(result);
        if (go != true) {
          return;
        }
      }
      skipDialog = false;
      final outcome = await _downloadAndInstall(result, effective);
      switch (outcome) {
        case _UpdateOutcome.done:
          return;
        case _UpdateOutcome.redownload:
          skipDialog = true;
        case _UpdateOutcome.reprompt:
          break;
        case _UpdateOutcome.dismissed:
          if (!result.isForced) {
            return;
          }
      }
    }
  } finally {
    _promptShowing = false;
  }
}

enum _UpdateOutcome { done, redownload, reprompt, dismissed }

Future<bool?> _showUpdateDialog(FreeVpnUpdateCheckResult result) {
  final info = result.info;
  final changelog = info.changelog.trim();
  return dialogs.showCommonDialog<bool>(
    dismissible: !result.isForced,
    child: Builder(
      builder: (context) {
        return AlertDialog(
          title: result.isForced ? '必须更新' : '发现新版本',
          actions: [
            if (!result.isForced)
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('稍后'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('立即更新'),
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text('新版本 ${info.latestVersion}（当前 ${result.currentVersion}）'),
                if (result.isForced) const Text('当前版本已停止支持，更新后才能继续使用。'),
                if (changelog.isNotEmpty) Text(changelog),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<_UpdateOutcome> _downloadAndInstall(
  FreeVpnUpdateCheckResult result,
  FreeVpnUpdateChecker checker,
) async {
  final info = result.info;
  final progress = ValueNotifier<({int received, int total})>((
    received: 0,
    total: 0,
  ));
  final cancelToken = CancelToken();
  BuildContext? dialogContext;
  final dialogClosed = dialogs.showCommonDialog<void>(
    dismissible: false,
    child: Builder(
      builder: (context) {
        dialogContext = context;
        return AlertDialog(
          title: '正在下载更新',
          actions: [
            TextButton(
              onPressed: () {
                if (!cancelToken.isCancelled) {
                  cancelToken.cancel();
                }
              },
              child: const Text('取消'),
            ),
          ],
          child: ValueListenableBuilder(
            valueListenable: progress,
            builder: (context, value, _) {
              final fraction = value.total > 0
                  ? value.received / value.total
                  : null;
              final detail = value.total > 0
                  ? '${freeVpnFormatBytes(value.received)} / '
                        '${freeVpnFormatBytes(value.total)}'
                  : freeVpnFormatBytes(value.received);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  LinearProgressIndicator(minHeight: 6, value: fraction),
                  Text(
                    fraction == null
                        ? detail
                        : '$detail（${(fraction * 100).round()}%）',
                  ),
                ],
              );
            },
          ),
        );
      },
    ),
  );
  String? path;
  Object? failure;
  try {
    path = await checker.download(
      info,
      cancelToken: cancelToken,
      onProgress: (received, total) {
        progress.value = (received: received, total: total);
      },
    );
  } catch (e) {
    failure = e;
  }
  final context = dialogContext;
  if (context != null && context.mounted) {
    Navigator.of(context).pop();
  }
  await dialogClosed;
  progress.dispose();
  if (failure != null || path == null) {
    if (failure is DioException && CancelToken.isCancel(failure)) {
      return _UpdateOutcome.reprompt;
    }
    final message = failure is FreeVpnUpdateException
        ? failure.message
        : '下载失败，请检查网络后重试';
    return _showFailureDialog(info, message);
  }
  return _install(result, path);
}

Future<_UpdateOutcome> _install(
  FreeVpnUpdateCheckResult result,
  String path,
) async {
  if (system.isAndroid) {
    int? status;
    try {
      // PackageInstaller session: the system shows its own confirm
      // UI and, on first use, the allow-installs-from-this-app flow.
      status = await app?.installPackage(path);
    } catch (_) {
      status = null;
    }
    if (status != null && !packageInstallFailed(status)) {
      // 0 is PackageInstaller.STATUS_SUCCESS; the other non-failure
      // is the user backing out of the system installer.
      return status == 0 ? _UpdateOutcome.done : _UpdateOutcome.dismissed;
    }
    return _showFailureDialog(result.info, '安装失败，请重试或在浏览器中下载安装');
  }
  if (system.isWindows) {
    try {
      await Process.start(path, const [], mode: ProcessStartMode.detached);
    } catch (_) {
      return _showFailureDialog(result.info, '安装程序启动失败，请重试或在浏览器中下载安装');
    }
    await dialogs.showAlert(
      title: '安装程序已启动',
      message: const TextSpan(
        text: '请关闭 FreeVPN，然后按安装程序的提示完成更新。更新完成后重新打开 FreeVPN 即可。',
      ),
    );
    return _UpdateOutcome.done;
  }
  return _showFailureDialog(result.info, '当前平台不支持应用内安装，请在浏览器中下载');
}

/// Download/install failure: retry the download, or hand the
/// download URL to the browser. A browser hand-off counts as
/// dismissed, so a forced update re-prompts afterwards.
Future<_UpdateOutcome> _showFailureDialog(
  FreeVpnUpdateInfo info,
  String message,
) async {
  final retry = await dialogs.showCommonDialog<bool>(
    dismissible: false,
    child: Builder(
      builder: (context) {
        return AlertDialog(
          title: '更新失败',
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('浏览器下载'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('重试'),
            ),
          ],
          child: Text(message),
        );
      },
    ),
  );
  if (retry == true) {
    return _UpdateOutcome.redownload;
  }
  final uri = Uri.tryParse(info.downloadUrl);
  if (uri != null) {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
  return _UpdateOutcome.dismissed;
}
