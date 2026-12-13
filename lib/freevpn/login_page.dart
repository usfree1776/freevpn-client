import 'dart:async';

import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_client.dart';
import 'freevpn_controller.dart';

class FreeVpnGate extends ConsumerWidget {
  const FreeVpnGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(
      freeVpnControllerProvider.select((state) => state.status),
    );
    return switch (status) {
      FreeVpnAuthStatus.unknown => const Scaffold(
        title: freeVpnAppName,
        body: Center(child: ActivityIndicator()),
      ),
      FreeVpnAuthStatus.loggedIn => const HomePage(),
      FreeVpnAuthStatus.loggedOut ||
      FreeVpnAuthStatus.disabled => const FreeVpnLoginPage(),
    };
  }
}

class FreeVpnLoginPage extends ConsumerStatefulWidget {
  const FreeVpnLoginPage({super.key});

  @override
  ConsumerState<FreeVpnLoginPage> createState() => _FreeVpnLoginPageState();
}

class _FreeVpnLoginPageState extends ConsumerState<FreeVpnLoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _register = false;
  bool _showManual = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _guest() async {
    setState(() => _error = null);
    try {
      await ref.read(freeVpnControllerProvider.notifier).guestLogin();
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

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入邮箱和密码');
      return;
    }
    if (_register && password.length < 6) {
      setState(() => _error = '密码至少 6 位');
      return;
    }
    setState(() => _error = null);
    final controller = ref.read(freeVpnControllerProvider.notifier);
    try {
      if (_register) {
        await controller.register(email, password);
      } else {
        await controller.login(email, password);
      }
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

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(freeVpnControllerProvider);
    final error = _error ?? state.message;
    return Scaffold(
      title: freeVpnAppName,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                const Text(freeVpnAppName, textAlign: TextAlign.center),
                const Text('永久免费 · 免注册 · 点一下就能用', textAlign: TextAlign.center),
                if (state.status == FreeVpnAuthStatus.disabled)
                  const Text('账号已被禁用，请联系管理员', textAlign: TextAlign.center),
                if (error != null && error.isNotEmpty)
                  Text(error, textAlign: TextAlign.center),
                FilledButton(
                  onPressed: state.busy ? null : () => unawaited(_guest()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(state.busy ? '处理中…' : '懒人一键开始'),
                  ),
                ),
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => setState(() {
                          _showManual = !_showManual;
                          _error = null;
                        }),
                  child: Text(_showManual ? '收起' : '手动注册/登录'),
                ),
                if (_showManual) ...[
                  Text(
                    _register ? '注册账号' : '登录账号',
                    textAlign: TextAlign.center,
                  ),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(hintText: '邮箱'),
                  ),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(hintText: '密码'),
                    onSubmitted: (_) => unawaited(_submit()),
                  ),
                  FilledButton(
                    onPressed: state.busy ? null : () => unawaited(_submit()),
                    child: Text(
                      state.busy ? '处理中…' : (_register ? '注册并登录' : '登录'),
                    ),
                  ),
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : () => setState(() {
                            _register = !_register;
                            _error = null;
                          }),
                    child: Text(_register ? '已有账号，去登录' : '没有账号，去注册'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
