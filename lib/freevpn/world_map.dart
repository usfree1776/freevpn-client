import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'freevpn_theme.dart';

/// Faint dotted world map drawn in code from simplified continent
/// outlines; the current node's country gets a soft pulsing glow.
class FreeVpnWorldMap extends StatefulWidget {
  const FreeVpnWorldMap({
    super.key,
    required this.countryCode,
    this.active = false,
  });

  final String countryCode;
  final bool active;

  @override
  State<FreeVpnWorldMap> createState() => _FreeVpnWorldMapState();
}

class _FreeVpnWorldMapState extends State<FreeVpnWorldMap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      _pulse.repeat();
    }
  }

  @override
  void didUpdateWidget(FreeVpnWorldMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!widget.active && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) => CustomPaint(
        painter: _WorldMapPainter(
          countryCode: widget.countryCode,
          active: widget.active,
          pulse: _pulse.value,
        ),
        size: Size.infinite,
      ),
    );
  }
}

/// Approximate map positions (x: 0..1 west to east, y: 0..1 north
/// to south) for the countries our nodes usually sit in.
const _countryPositions = <String, Offset>{
  'US': Offset(0.20, 0.34),
  'CA': Offset(0.20, 0.22),
  'MX': Offset(0.17, 0.45),
  'BR': Offset(0.33, 0.68),
  'AR': Offset(0.30, 0.84),
  'GB': Offset(0.465, 0.26),
  'IE': Offset(0.45, 0.27),
  'NL': Offset(0.49, 0.28),
  'DE': Offset(0.505, 0.29),
  'FR': Offset(0.48, 0.33),
  'ES': Offset(0.465, 0.37),
  'IT': Offset(0.515, 0.37),
  'CH': Offset(0.50, 0.34),
  'SE': Offset(0.52, 0.20),
  'FI': Offset(0.545, 0.19),
  'PL': Offset(0.53, 0.29),
  'TR': Offset(0.57, 0.38),
  'AE': Offset(0.615, 0.46),
  'IN': Offset(0.68, 0.47),
  'SG': Offset(0.755, 0.60),
  'HK': Offset(0.79, 0.48),
  'TW': Offset(0.805, 0.48),
  'CN': Offset(0.775, 0.40),
  'JP': Offset(0.845, 0.38),
  'KR': Offset(0.825, 0.40),
  'AU': Offset(0.845, 0.78),
  'NZ': Offset(0.93, 0.88),
  'ZA': Offset(0.535, 0.80),
  'RU': Offset(0.70, 0.20),
};

/// Simplified continent outlines in the same normalised space.
const _continents = <List<Offset>>[
  // North America
  [
    Offset(0.03, 0.24),
    Offset(0.08, 0.16),
    Offset(0.16, 0.13),
    Offset(0.24, 0.15),
    Offset(0.29, 0.20),
    Offset(0.30, 0.27),
    Offset(0.27, 0.33),
    Offset(0.26, 0.40),
    Offset(0.22, 0.45),
    Offset(0.19, 0.47),
    Offset(0.16, 0.44),
    Offset(0.13, 0.42),
    Offset(0.10, 0.36),
    Offset(0.06, 0.31),
  ],
  // South America
  [
    Offset(0.24, 0.52),
    Offset(0.30, 0.52),
    Offset(0.36, 0.58),
    Offset(0.37, 0.66),
    Offset(0.33, 0.78),
    Offset(0.30, 0.90),
    Offset(0.27, 0.90),
    Offset(0.27, 0.74),
    Offset(0.24, 0.62),
  ],
  // Europe
  [
    Offset(0.44, 0.30),
    Offset(0.46, 0.22),
    Offset(0.50, 0.16),
    Offset(0.55, 0.15),
    Offset(0.58, 0.20),
    Offset(0.57, 0.28),
    Offset(0.54, 0.34),
    Offset(0.52, 0.40),
    Offset(0.49, 0.38),
    Offset(0.46, 0.40),
    Offset(0.44, 0.36),
  ],
  // Africa
  [
    Offset(0.45, 0.44),
    Offset(0.52, 0.42),
    Offset(0.58, 0.45),
    Offset(0.60, 0.52),
    Offset(0.57, 0.66),
    Offset(0.54, 0.80),
    Offset(0.51, 0.82),
    Offset(0.48, 0.68),
    Offset(0.45, 0.56),
  ],
  // Asia
  [
    Offset(0.57, 0.22),
    Offset(0.66, 0.14),
    Offset(0.78, 0.13),
    Offset(0.88, 0.18),
    Offset(0.90, 0.26),
    Offset(0.85, 0.34),
    Offset(0.86, 0.42),
    Offset(0.81, 0.50),
    Offset(0.77, 0.58),
    Offset(0.75, 0.64),
    Offset(0.72, 0.56),
    Offset(0.68, 0.54),
    Offset(0.66, 0.46),
    Offset(0.62, 0.44),
    Offset(0.58, 0.38),
    Offset(0.57, 0.30),
  ],
  // Australia
  [
    Offset(0.79, 0.72),
    Offset(0.85, 0.69),
    Offset(0.90, 0.74),
    Offset(0.89, 0.83),
    Offset(0.83, 0.86),
    Offset(0.79, 0.80),
  ],
];

final _landDots = <Offset>[
  for (var y = 0.008; y < 1; y += 0.016)
    for (var x = 0.008; x < 1; x += 0.016)
      if (_continents.any((polygon) => _inside(Offset(x, y), polygon)))
        Offset(x, y),
];

bool _inside(Offset point, List<Offset> polygon) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i];
    final b = polygon[j];
    if ((a.dy > point.dy) != (b.dy > point.dy) &&
        point.dx < (b.dx - a.dx) * (point.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}

class _WorldMapPainter extends CustomPainter {
  const _WorldMapPainter({
    required this.countryCode,
    required this.active,
    required this.pulse,
  });

  final String countryCode;
  final bool active;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    // Map band across the upper part of the page, wider than tall.
    final mapWidth = size.width * 1.15;
    final mapHeight = mapWidth * 0.52;
    final origin = Offset(-size.width * 0.075, size.height * 0.02);
    Offset project(Offset p) =>
        origin + Offset(p.dx * mapWidth, p.dy * mapHeight);

    final highlight = _countryPositions[countryCode];
    final dotPaint = Paint()
      ..color = FreeVpnPalette.accent.withValues(alpha: 0.16);
    final nearPaint = Paint()
      ..color = FreeVpnPalette.accent.withValues(alpha: active ? 0.55 : 0.3);
    for (final point in _landDots) {
      final near = highlight != null && (point - highlight).distance < 0.055;
      canvas.drawCircle(
        project(point),
        near ? 2.4 : 1.7,
        near ? nearPaint : dotPaint,
      );
    }
    if (highlight == null) {
      return;
    }
    final center = project(highlight);
    final color = active ? FreeVpnPalette.accent : FreeVpnPalette.mutedFillDeep;
    for (final phase in [0.0, 0.5]) {
      final t = (pulse + phase) % 1.0;
      canvas.drawCircle(
        center,
        6 + t * 30,
        Paint()
          ..color = color.withValues(alpha: (1 - t) * (active ? 0.35 : 0.18))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    canvas.drawCircle(
      center,
      11,
      Paint()..color = color.withValues(alpha: 0.22),
    );
    canvas.drawCircle(center, 5, Paint()..color = color);
    canvas.drawCircle(
      center,
      5,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // Faint arc sweeping east from the highlighted country.
    final arc = Path()
      ..moveTo(center.dx, center.dy)
      ..quadraticBezierTo(
        center.dx + mapWidth * 0.16,
        center.dy - mapHeight * 0.30,
        math.min(size.width - 24, center.dx + mapWidth * 0.34),
        center.dy - mapHeight * 0.05,
      );
    canvas.drawPath(
      arc,
      Paint()
        ..color = color.withValues(alpha: active ? 0.35 : 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_WorldMapPainter oldDelegate) =>
      oldDelegate.countryCode != countryCode ||
      oldDelegate.active != active ||
      oldDelegate.pulse != pulse;
}
