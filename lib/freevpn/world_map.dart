import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'freevpn_theme.dart';

/// Rotating holographic wireframe globe: faint lat/long lines, a
/// dashed orbit ring, glowing dots at the countries that actually
/// have nodes, and arcs converging on the selected country. Dim
/// when disconnected, brighter with a pulse when connected.
class FreeVpnGlobe extends StatefulWidget {
  const FreeVpnGlobe({
    super.key,
    required this.countryCodes,
    required this.selectedCode,
    this.active = false,
    this.size = 230,
  });

  final Set<String> countryCodes;
  final String selectedCode;
  final bool active;
  final double size;

  @override
  State<FreeVpnGlobe> createState() => _FreeVpnGlobeState();
}

class _FreeVpnGlobeState extends State<FreeVpnGlobe>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 48),
  )..repeat();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_spin.isAnimating) {
        _spin.repeat();
      }
    } else {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _spin,
          builder: (context, _) => CustomPaint(
            painter: _GlobePainter(
              countryCodes: widget.countryCodes,
              selectedCode: widget.selectedCode,
              active: widget.active,
              phase: (_spin.value * 576).floor() / 576,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

/// Back-compat wrapper for the login page backdrop.
class FreeVpnWorldMap extends StatelessWidget {
  const FreeVpnWorldMap({
    super.key,
    required this.countryCode,
    this.active = false,
  });

  final String countryCode;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Opacity(
        opacity: 0.55,
        child: FreeVpnGlobe(
          countryCodes: {countryCode},
          selectedCode: countryCode,
          active: active,
          size: 320,
        ),
      ),
    );
  }
}

/// Approximate (latitude, longitude) for node countries.
const _countryLatLon = <String, (double, double)>{
  'US': (39, -98),
  'CA': (56, -106),
  'MX': (23, -102),
  'BR': (-10, -52),
  'AR': (-38, -63),
  'GB': (54, -2),
  'IE': (53, -8),
  'NL': (52, 5),
  'DE': (51, 10),
  'FR': (47, 2),
  'ES': (40, -4),
  'IT': (43, 12),
  'CH': (47, 8),
  'SE': (62, 15),
  'FI': (64, 26),
  'PL': (52, 19),
  'TR': (39, 35),
  'AE': (24, 54),
  'IN': (21, 78),
  'SG': (1, 104),
  'HK': (22, 114),
  'TW': (24, 121),
  'CN': (35, 105),
  'JP': (37, 138),
  'KR': (37, 128),
  'AU': (-25, 134),
  'NZ': (-42, 173),
  'ZA': (-29, 25),
  'RU': (60, 90),
};

class _GlobePainter extends CustomPainter {
  const _GlobePainter({
    required this.countryCodes,
    required this.selectedCode,
    required this.active,
    required this.phase,
  });

  final Set<String> countryCodes;
  final String selectedCode;
  final bool active;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.44;
    final baseAlpha = active ? 1.0 : 0.45;
    final line = Paint()
      ..color = FreeVpnPalette.accent.withValues(alpha: 0.30 * baseAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(
      center,
      radius * 1.18,
      Paint()
        ..shader = RadialGradient(
          colors: [
            FreeVpnPalette.accent.withValues(alpha: 0.16 * baseAlpha),
            const Color(0x00000000),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.18)),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = const Color(0xFF07120D).withValues(alpha: 0.85),
    );
    canvas.drawCircle(center, radius, line);

    final rot = phase * math.pi * 2 + 0.95;
    for (final lat in [-60.0, -30.0, 0.0, 30.0, 60.0]) {
      final rad = lat * math.pi / 180;
      final y = center.dy - radius * math.sin(rad);
      final rx = radius * math.cos(rad);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, y),
          width: rx * 2,
          height: rx * 0.36,
        ),
        line,
      );
    }
    for (var i = 0; i < 6; i++) {
      final lon = rot + i * math.pi / 6;
      final rx = radius * math.cos(lon).abs();
      final front = math.cos(lon) > 0;
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: math.max(rx * 2, 1),
          height: radius * 2,
        ),
        Paint()
          ..color = FreeVpnPalette.accent.withValues(
            alpha: (front ? 0.36 : 0.12) * baseAlpha,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    _orbitRing(canvas, center, radius, baseAlpha);

    final points = <String, Offset>{};
    for (final code in countryCodes) {
      final point = _project(code, center, radius, rot);
      if (point != null) {
        points[code] = point;
      }
    }
    final selected = points[selectedCode];
    if (selected != null) {
      for (final entry in points.entries) {
        if (entry.key == selectedCode) {
          continue;
        }
        final mid = Offset(
          (entry.value.dx + selected.dx) / 2,
          math.min(entry.value.dy, selected.dy) - radius * 0.34,
        );
        final arc = Path()
          ..moveTo(entry.value.dx, entry.value.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, selected.dx, selected.dy);
        canvas.drawPath(
          arc,
          Paint()
            ..color = FreeVpnPalette.accent.withValues(alpha: 0.55 * baseAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
    for (final entry in points.entries) {
      final isSelected = entry.key == selectedCode;
      final pulse = active ? 0.5 + 0.5 * math.sin(phase * math.pi * 16) : 0.0;
      canvas.drawCircle(
        entry.value,
        (isSelected ? 16 : 10) + pulse * 5,
        Paint()
          ..color = FreeVpnPalette.accent.withValues(
            alpha: (isSelected ? 0.32 : 0.20) * baseAlpha,
          ),
      );
      canvas.drawCircle(
        entry.value,
        isSelected ? 5.6 : 4.0,
        Paint()
          ..color = FreeVpnPalette.accentLight.withValues(alpha: baseAlpha),
      );
    }
    if (selected != null && active) {
      final t = (phase * 12) % 1.0;
      canvas.drawCircle(
        selected,
        8 + t * 22,
        Paint()
          ..color = FreeVpnPalette.accent.withValues(alpha: (1 - t) * 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  Offset? _project(String code, Offset center, double radius, double rot) {
    final latLon = _countryLatLon[code];
    if (latLon == null) {
      return null;
    }
    final lat = latLon.$1 * math.pi / 180;
    final lon = latLon.$2 * math.pi / 180 + rot;
    final x = math.cos(lat) * math.sin(lon);
    final z = math.cos(lat) * math.cos(lon);
    if (z < -0.08) {
      return null;
    }
    final y = math.sin(lat);
    return Offset(center.dx + x * radius, center.dy - y * radius);
  }

  void _orbitRing(
    Canvas canvas,
    Offset center,
    double radius,
    double baseAlpha,
  ) {
    final rect = Rect.fromCenter(
      center: center,
      width: radius * 2.7,
      height: radius * 0.62,
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.32);
    canvas.translate(-center.dx, -center.dy);
    final paint = Paint()
      ..color = FreeVpnPalette.accent.withValues(alpha: 0.32 * baseAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    const dashes = 42;
    for (var i = 0; i < dashes; i++) {
      if (i.isOdd) {
        continue;
      }
      canvas.drawArc(
        rect,
        i / dashes * math.pi * 2,
        math.pi * 2 / dashes * 0.72,
        false,
        paint,
      );
    }
    for (var i = 0; i < 5; i++) {
      final angle = phase * math.pi * 2 + i * 0.16;
      final point = Offset(
        center.dx + math.cos(angle) * rect.width / 2,
        center.dy + math.sin(angle) * rect.height / 2,
      );
      canvas.drawCircle(
        point,
        2.6 - i * 0.35,
        Paint()
          ..color = FreeVpnPalette.accentLight.withValues(
            alpha: (0.9 - i * 0.16) * baseAlpha,
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlobePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.active != active ||
      oldDelegate.selectedCode != selectedCode ||
      oldDelegate.countryCodes != countryCodes;
}
