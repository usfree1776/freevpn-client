import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/freevpn/freevpn_theme.dart';
import 'package:fl_clash/freevpn/home_page.dart';
import 'package:fl_clash/freevpn/my_page.dart';
import 'package:fl_clash/freevpn/servers_page.dart';
import 'package:fl_clash/freevpn/speed_page.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';

class Navigation implements NavigationPort {
  static Navigation? _instance;

  @override
  List<NavigationItem> getItems({
    bool openLogs = false,
    bool hasProxies = false,
    bool capturing = false,
  }) {
    return [
      NavigationItem(
        glyph: freeVpnShieldGlyph,
        label: PageLabel.dashboard,
        builder: (_) => const FreeVpnHomePage(),
      ),
      NavigationItem(
        glyph: AppGlyphs.proxies,
        label: PageLabel.proxies,
        builder: (_) => const FreeVpnServersPage(),
      ),
      NavigationItem(
        glyph: AppGlyphs.speed,
        label: PageLabel.speedTest,
        builder: (_) => const FreeVpnSpeedPage(),
      ),
      NavigationItem(
        glyph: AppGlyphs.account,
        label: PageLabel.tools,
        builder: (_) => const FreeVpnMyPage(),
      ),
    ];
  }

  Navigation._internal();

  factory Navigation() {
    _instance ??= Navigation._internal();
    return _instance!;
  }
}

final navigation = Navigation();
