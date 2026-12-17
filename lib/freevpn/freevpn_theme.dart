import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// Icy-white / mint-teal palette with a sparing rose accent.
abstract final class FreeVpnPalette {
  static const bg = Color(0xFFF4FAF8);
  static const cream = bg;
  static const card = Color(0xFFFFFFFF);
  static const cardDeep = Color(0xFFE3F4EC);
  static const mintSoft = Color(0xFFDFF3EA);
  static const border = Color(0xFFCBE9DA);
  static const accent = Color(0xFF12B981);
  static const accentDeep = Color(0xFF0B7A55);
  static const accentLight = Color(0xFF3ED3A3);
  static const cyan = Color(0xFF0EA5C6);
  static const pink = Color(0xFFF4537A);
  static const pinkDeep = Color(0xFFD6335C);
  static const pinkSoft = Color(0xFFFDE7EE);
  static const ink = Color(0xFF12312A);
  static const inkMuted = Color(0xFF4E6B62);
  static const mutedFill = Color(0xFF9FC4B6);
  static const mutedFillDeep = Color(0xFF6E9687);

  static const accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentLight, accent],
  );

  static const mutedGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [mutedFill, mutedFillDeep],
  );

  static const pinkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF7D9C), pink],
  );
}

ColorScheme freeVpnColorScheme() {
  return const ColorScheme(
    brightness: Brightness.light,
    primary: FreeVpnPalette.accent,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD8F3E7),
    onPrimaryContainer: Color(0xFF075C3E),
    secondary: Color(0xFF0B7A55),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE0F2EA),
    onSecondaryContainer: Color(0xFF14503C),
    tertiary: FreeVpnPalette.pink,
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: FreeVpnPalette.pinkSoft,
    onTertiaryContainer: Color(0xFF7A1030),
    error: Color(0xFFBA1A1A),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF9DEDC),
    onErrorContainer: Color(0xFF410E0B),
    surface: FreeVpnPalette.bg,
    onSurface: FreeVpnPalette.ink,
    surfaceDim: Color(0xFFDDEBE4),
    surfaceBright: Color(0xFFFFFFFF),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFEFF7F3),
    surfaceContainer: FreeVpnPalette.bg,
    surfaceContainerHigh: Color(0xFFE7F2ED),
    surfaceContainerHighest: FreeVpnPalette.mintSoft,
    onSurfaceVariant: FreeVpnPalette.inkMuted,
    outline: Color(0xFF7FA99A),
    outlineVariant: FreeVpnPalette.border,
    shadow: Color(0xFF1D4A3C),
    scrim: FreeVpnPalette.ink,
    inverseSurface: Color(0xFF173B32),
    onInverseSurface: Color(0xFFEAF6F1),
    inversePrimary: Color(0xFF5EDDB2),
    surfaceTint: FreeVpnPalette.accent,
  );
}

const freeVpnPowerGlyph = Glyph([
  GlyphPolyline([GlyphVertex(12, 3.4), GlyphVertex(12, 11.4)]),
  GlyphArc(12, 13.4, 7.4, -math.pi / 2 - 0.72, -(math.pi * 2 - 1.44)),
]);

const freeVpnCrownGlyph = Glyph([
  GlyphPolyline([
    GlyphVertex(4.2, 18.6, 1),
    GlyphVertex(3.4, 8.2, 1),
    GlyphVertex(8.6, 12.2, 0.8),
    GlyphVertex(12, 5.6, 1),
    GlyphVertex(15.4, 12.2, 0.8),
    GlyphVertex(20.6, 8.2, 1),
    GlyphVertex(19.8, 18.6, 1),
  ], closed: true),
]);

/// Own shield mark: outline shield with a check inside.
const freeVpnShieldGlyph = Glyph([
  GlyphPolyline([
    GlyphVertex(12, 3.2, 1),
    GlyphVertex(18.4, 5.6, 1),
    GlyphVertex(18.4, 11.4, 0.8),
    GlyphVertex(12, 20.6, 1),
    GlyphVertex(5.6, 11.4, 0.8),
    GlyphVertex(5.6, 5.6, 1),
  ], closed: true),
  GlyphPolyline([
    GlyphVertex(9.2, 11.8),
    GlyphVertex(11.2, 13.8),
    GlyphVertex(15, 9.6),
  ]),
]);

String freeVpnFormatSpeed(num bytesPerSecond) {
  final value = bytesPerSecond.toDouble();
  if (value < 1024) {
    return '${value.toStringAsFixed(0)} B/s';
  }
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB/s';
  }
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
}

/// Bit-rate display for the throughput card and speed test.
String freeVpnFormatBitRate(num bytesPerSecond) {
  final bits = bytesPerSecond.toDouble() * 8;
  if (bits < 1000) {
    return '${bits.toStringAsFixed(0)} bps';
  }
  if (bits < 1000 * 1000) {
    return '${(bits / 1000).toStringAsFixed(1)} Kbps';
  }
  if (bits < 1000 * 1000 * 1000) {
    return '${(bits / (1000 * 1000)).toStringAsFixed(2)} Mbps';
  }
  return '${(bits / (1000 * 1000 * 1000)).toStringAsFixed(2)} Gbps';
}

String freeVpnFormatDuration(int? milliseconds) {
  final totalSeconds = milliseconds == null
      ? 0
      : (milliseconds / 1000).floor().clamp(0, 359999);
  final hours = totalSeconds ~/ 3600;
  final minutes = totalSeconds % 3600 ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(hours)}:${two(minutes)}:${two(seconds)}';
}

/// Delay colour bands: green fast, amber fair, orange slow,
/// red timeout, muted unknown.
Color freeVpnDelayColor(int? ms, {bool tested = false}) {
  if (ms == null) {
    return tested ? const Color(0xFFB3261E) : FreeVpnPalette.inkMuted;
  }
  if (ms < 150) {
    return FreeVpnPalette.accentDeep;
  }
  if (ms < 300) {
    return const Color(0xFF8A6D00);
  }
  if (ms < 600) {
    return const Color(0xFFB3540A);
  }
  return const Color(0xFFB3261E);
}

/// One smoothing step for the displayed speed. Traffic samples arrive
/// in bursts, so a raw zero between bursts must decay the reading
/// instead of flickering it to 0 B/s; a real stop still reaches zero
/// within a few samples.
double freeVpnSmoothSpeed(double previous, double sample) {
  if (sample <= 0) {
    final decayed = previous * 0.55;
    return decayed < 512 ? 0 : decayed;
  }
  if (previous <= 0) {
    return sample;
  }
  return previous * 0.45 + sample * 0.55;
}

/// White card, thin mint border, soft shadow.
class FreeVpnCard extends StatelessWidget {
  const FreeVpnCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onPressed,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: AppShape.xxl,
        shadows: [
          BoxShadow(
            color: FreeVpnPalette.accentDeep.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Card(
        inert: onPressed == null,
        radius: AppCorner.xxl,
        fill: FreeVpnPalette.card,
        shape: AppShape.xxl.copyWith(
          side: BorderSide(
            color: selected ? FreeVpnPalette.accent : FreeVpnPalette.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        padding: padding,
        onPressed: onPressed,
        child: child,
      ),
    );
  }
}

/// Scrollable page body, content centred with a max width so the
/// Windows window shows the same composition as the phone.
class FreeVpnPageBody extends StatelessWidget {
  const FreeVpnPageBody({
    super.key,
    required this.children,
    this.footer,
    this.background,
  });

  final List<Widget> children;
  final Widget? footer;

  /// Painted behind the scroll content (home world map).
  final Widget? background;

  @override
  Widget build(BuildContext context) {
    final footer = this.footer;
    final topPadding = context.contentTopPadding;
    final bottomPadding = 40.0 + (footer == null ? context.bottomInset : 0);
    Widget scroll = LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              minHeight: math.max(
                0.0,
                constraints.maxHeight - topPadding - bottomPadding,
              ),
            ),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
    final background = this.background;
    if (background != null) {
      scroll = Stack(
        children: [
          Positioned.fill(child: background),
          Positioned.fill(child: scroll),
        ],
      );
    }
    if (footer == null) {
      return scroll;
    }
    return Column(
      children: [
        Expanded(child: scroll),
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            12 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: footer,
            ),
          ),
        ),
      ],
    );
  }
}

class FreeVpnInfoRow extends StatelessWidget {
  const FreeVpnInfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 12,
      children: [
        Flexible(
          child: Text(
            label,
            softWrap: true,
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: FreeVpnPalette.inkMuted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            softWrap: true,
            textAlign: TextAlign.end,
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: FreeVpnPalette.ink),
          ),
        ),
      ],
    );
  }
}

class FreeVpnSectionTitle extends StatelessWidget {
  const FreeVpnSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyle.headline
          .of(context, emphasized: true)
          .copyWith(color: FreeVpnPalette.ink),
    );
  }
}

/// Small rounded label chip.
class FreeVpnPill extends StatelessWidget {
  const FreeVpnPill({
    super.key,
    required this.label,
    this.fill = FreeVpnPalette.mintSoft,
    this.foreground = FreeVpnPalette.accentDeep,
    this.glyph,
    this.onPressed,
  });

  final String label;
  final Color fill;
  final Color foreground;
  final Glyph? glyph;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          if (glyph != null) GlyphIcon(glyph!, size: 15, color: foreground),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: AppTextStyle.footnote
                .of(context, emphasized: true)
                .copyWith(color: foreground),
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(color: fill, shape: AppShape.full),
      child: onPressed == null
          ? content
          : PressSurface(
              fill: const Color(0x00000000),
              shape: AppShape.full,
              inkColor: foreground,
              foreground: foreground,
              onPressed: onPressed,
              child: content,
            ),
    );
  }
}

/// Shield logo + wordmark used in the home top bar and login page.
class FreeVpnLogo extends StatelessWidget {
  const FreeVpnLogo({super.key, this.size = 34, this.showName = true});

  final double size;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 9,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            gradient: FreeVpnPalette.accentGradient,
            shape: AppShape.all(size * 0.32),
            shadows: [
              BoxShadow(
                color: FreeVpnPalette.accent.withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: GlyphIcon(
                freeVpnShieldGlyph,
                size: size * 0.62,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
        if (showName)
          Text(
            'FreeVPN',
            maxLines: 1,
            softWrap: false,
            style: AppTextStyle.title3
                .of(context, emphasized: true)
                .copyWith(color: FreeVpnPalette.ink),
          ),
      ],
    );
  }
}

class FreeVpnGradientButton extends StatelessWidget {
  const FreeVpnGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = 52,
    this.pink = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final bool pink;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final gradient = !enabled
        ? FreeVpnPalette.mutedGradient
        : pink
        ? FreeVpnPalette.pinkGradient
        : FreeVpnPalette.accentGradient;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              gradient: gradient,
              shape: AppShape.full,
              shadows: enabled
                  ? [
                      BoxShadow(
                        color:
                            (pink ? FreeVpnPalette.pink : FreeVpnPalette.accent)
                                .withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
          ),
          PressSurface(
            fill: const Color(0x00000000),
            shape: AppShape.full,
            inkColor: const Color(0xFFFFFFFF),
            foreground: const Color(0xFFFFFFFF),
            onPressed: onPressed,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: AppTextStyle.headline
                    .of(context, emphasized: true)
                    .copyWith(color: const Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
