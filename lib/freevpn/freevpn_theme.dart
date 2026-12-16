import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

abstract final class FreeVpnPalette {
  static const cream = Color(0xFFF6F3E9);
  static const card = Color(0xFFEDF5DF);
  static const cardDeep = Color(0xFFDDEBC8);
  static const accent = Color(0xFF57A83B);
  static const accentDeep = Color(0xFF4C9633);
  static const accentLight = Color(0xFF8FD45F);
  static const ink = Color(0xFF24301D);
  static const inkMuted = Color(0xFF68755E);
  static const mutedFill = Color(0xFFB7C8A8);
  static const mutedFillDeep = Color(0xFF93AC82);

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
}

ColorScheme freeVpnColorScheme() {
  return const ColorScheme(
    brightness: Brightness.light,
    primary: FreeVpnPalette.accent,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD8EFC0),
    onPrimaryContainer: Color(0xFF2C5A1B),
    secondary: Color(0xFF7C9A4E),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE4EED3),
    onSecondaryContainer: Color(0xFF3E5226),
    tertiary: Color(0xFFA8B56B),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFEDF0D8),
    onTertiaryContainer: Color(0xFF4A521F),
    error: Color(0xFFBA1A1A),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF9DEDC),
    onErrorContainer: Color(0xFF410E0B),
    surface: Color(0xFFFCFBF5),
    onSurface: FreeVpnPalette.ink,
    surfaceDim: Color(0xFFE9E6D6),
    surfaceBright: FreeVpnPalette.card,
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF1EFE2),
    surfaceContainer: FreeVpnPalette.cream,
    surfaceContainerHigh: Color(0xFFE3EFD2),
    surfaceContainerHighest: FreeVpnPalette.cardDeep,
    onSurfaceVariant: FreeVpnPalette.inkMuted,
    outline: Color(0xFFA9B99A),
    outlineVariant: Color(0xFFD3DEC4),
    shadow: Color(0xFF3A4A2E),
    scrim: FreeVpnPalette.ink,
    inverseSurface: Color(0xFF2E3D26),
    onInverseSurface: FreeVpnPalette.card,
    inversePrimary: Color(0xFF9BD67A),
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

class FreeVpnCard extends StatelessWidget {
  const FreeVpnCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onPressed,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      inert: onPressed == null,
      radius: AppCorner.xxl,
      padding: padding,
      onPressed: onPressed,
      child: child,
    );
  }
}

class FreeVpnPageBody extends StatelessWidget {
  const FreeVpnPageBody({super.key, required this.children, this.footer});

  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final footer = this.footer;
    final scroll = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        context.contentTopPadding,
        16,
        24 + (footer == null ? context.bottomInset : 0),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: children,
          ),
        ),
      ),
    );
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
        Text(
          label,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: FreeVpnPalette.inkMuted),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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

class FreeVpnGradientButton extends StatelessWidget {
  const FreeVpnGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              gradient: enabled
                  ? FreeVpnPalette.accentGradient
                  : FreeVpnPalette.mutedGradient,
              shape: AppShape.full,
              shadows: enabled
                  ? [
                      BoxShadow(
                        color: FreeVpnPalette.accent.withValues(alpha: 0.35),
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
