import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/freevpn/freevpn_controller.dart';
import 'package:fl_clash/freevpn/freevpn_theme.dart';
import 'package:fl_clash/freevpn/tcp_ping.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

class _FakeController extends FreeVpnController {
  @override
  FreeVpnState build() => const FreeVpnState(
    status: FreeVpnAuthStatus.loggedIn,
    isGuest: true,
    autoNode: '日本东京 01',
  );
}

void main() {
  testWidgets('bottom nav shows four tabs and switches', (tester) async {
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(value: navigation.getItems()),
        ),
        freeVpnControllerProvider.overrideWith(_FakeController.new),
        isStartProvider.overrideWithValue(false),
        totalTrafficProvider.overrideWithBuild((_, _) => const Traffic()),
        runTimeProvider.overrideWithBuild((_, _) => null),
        trafficsProvider.overrideWithBuild((_, _) => FixedList<Traffic>(30)),
        currentProfileProvider.overrideWith((ref) => null),
        tcpPingProvider.overrideWithBuild(
          (_, _) => const TcpPingState(results: {'日本东京 01': 86}),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(390, 844);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('zh'),
          theme: ThemeData(colorScheme: freeVpnColorScheme()),
          themeMode: ThemeMode.light,
          child: const HomePage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
    for (final label in ['首页', '服务器', '测速', '我的']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    for (final label in ['智能', '免费池', '会员池', '收藏池', '连接']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('86 ms'), findsWidgets);
    await tester.tap(find.text('测速').last);
    await tester.pump(const Duration(milliseconds: 800));
    expect(container.read(currentPageLabelProvider), PageLabel.speedTest);
    await tester.tap(find.text('我的').last);
    await tester.pump(const Duration(milliseconds: 800));
    expect(container.read(currentPageLabelProvider), PageLabel.tools);
    await tester.tap(find.text('首页').last);
    await tester.pump(const Duration(milliseconds: 800));
    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(tester.takeException(), isNull);
  });
}
