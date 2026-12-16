import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/freevpn/freevpn_theme.dart';
import 'package:fl_clash/freevpn/home_page.dart';
import 'package:fl_clash/freevpn/premium_page.dart';
import 'package:fl_clash/freevpn/settings_page.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/views/views.dart';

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
        glyph: freeVpnPowerGlyph,
        label: PageLabel.dashboard,
        builder: (_) => const FreeVpnHomePage(),
      ),
      NavigationItem(
        glyph: AppGlyphs.proxies,
        label: PageLabel.proxies,
        builder: (_) => const ProxiesView(),
      ),
      NavigationItem(
        glyph: freeVpnCrownGlyph,
        label: PageLabel.premium,
        builder: (_) => const FreeVpnPremiumPage(),
      ),
      NavigationItem(
        glyph: AppGlyphs.settings,
        label: PageLabel.settings,
        builder: (_) => const FreeVpnSettingsPage(),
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
