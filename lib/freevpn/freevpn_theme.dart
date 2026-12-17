import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// Near-black green-tinted dark theme, single mint accent, amber
/// only for warnings/uploads. Names kept from the light theme so
/// every page flips together: ink is now the white foreground.
abstract final class FreeVpnPalette {
  static const bg = Color(0xFF040706);
  static const cream = bg;
  static const card = Color(0xFF101613);
  static const cardDeep = Color(0xFF14201A);
  static const mintSoft = Color(0xFF123528);
  static const track = Color(0xFF0A0F0D);
  static const border = Color(0xFF26332C);
  static const accent = Color(0xFF2EE6A8);
  static const accentDeep = Color(0xFF34E3A5);
  static const accentLight = Color(0xFF6FF2C4);
  static const emeraldPill = Color(0xFF0E3B2A);
  static const cyan = accent;
  static const amber = Color(0xFFF5B544);
  static const amberSoft = Color(0xFF2A2110);
  static const pink = amber;
  static const pinkDeep = amber;
  static const pinkSoft = amberSoft;
  static const ink = Color(0xFFF4F7F5);
  static const inkMuted = Color(0xFFA9B8AF);
  static const mutedFill = Color(0xFF3A4741);
  static const mutedFillDeep = Color(0xFF5C6B63);
  static const onAccent = Color(0xFF04120B);

  static const accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentLight, accent],
  );

  static const mutedGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [mutedFill, Color(0xFF232D28)],
  );

  static const pinkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFC766), amber],
  );
}

ColorScheme freeVpnColorScheme() {
  return const ColorScheme(
    brightness: Brightness.dark,
    primary: FreeVpnPalette.accent,
    onPrimary: FreeVpnPalette.onAccent,
    primaryContainer: FreeVpnPalette.emeraldPill,
    onPrimaryContainer: FreeVpnPalette.accent,
    secondary: FreeVpnPalette.accent,
    onSecondary: FreeVpnPalette.onAccent,
    secondaryContainer: FreeVpnPalette.cardDeep,
    onSecondaryContainer: FreeVpnPalette.ink,
    tertiary: FreeVpnPalette.amber,
    onTertiary: FreeVpnPalette.onAccent,
    tertiaryContainer: FreeVpnPalette.amberSoft,
    onTertiaryContainer: FreeVpnPalette.amber,
    error: Color(0xFFF87171),
    onError: Color(0xFF1A0505),
    errorContainer: Color(0xFF3A1414),
    onErrorContainer: Color(0xFFFCA5A5),
    surface: FreeVpnPalette.bg,
    onSurface: FreeVpnPalette.ink,
    surfaceDim: Color(0xFF030504),
    surfaceBright: Color(0xFF18211C),
    surfaceContainerLowest: Color(0xFF030504),
    surfaceContainerLow: Color(0xFF090D0B),
    surfaceContainer: FreeVpnPalette.card,
    surfaceContainerHigh: Color(0xFF121915),
    surfaceContainerHighest: FreeVpnPalette.cardDeep,
    onSurfaceVariant: FreeVpnPalette.inkMuted,
    outline: Color(0xFF33423A),
    outlineVariant: FreeVpnPalette.border,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: FreeVpnPalette.ink,
    onInverseSurface: FreeVpnPalette.bg,
    inversePrimary: Color(0xFF0B7A55),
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
    return tested ? const Color(0xFFF87171) : FreeVpnPalette.inkMuted;
  }
  if (ms < 150) {
    return FreeVpnPalette.accentDeep;
  }
  if (ms < 300) {
    return FreeVpnPalette.amber;
  }
  if (ms < 600) {
    return const Color(0xFFFB923C);
  }
  return const Color(0xFFF87171);
}

/// One smoothing step for the displayed speed. Traffic samples arrive
/// in bursts, so a raw zero between bursts must decay the reading
/// instead of flickering it to 0 B/s; a real stop still reaches zero
/// within a few samples.
double freeVpnSmoothSpeed(double previous, double sample) {
  if (sample <= 0) {
    final decayed = previous * 0.65;
    return decayed < 128 ? 0 : decayed;
  }
  if (previous <= 0) {
    return sample;
  }
  return previous * 0.65 + sample * 0.35;
}

/// Dark card, hairline border, 16px corners.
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
      decoration: ShapeDecoration(shape: AppShape.all(16)),
      child: Card(
        inert: onPressed == null,
        radius: 16,
        fill: FreeVpnPalette.card,
        shape: AppShape.all(16).copyWith(
          side: BorderSide(
            color: selected ? FreeVpnPalette.accent : FreeVpnPalette.border,
            width: selected ? 1.4 : 1,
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
    this.compact = false,
  }) : slivers = null;

  /// Lazy variant for long lists: slivers build only what is on
  /// screen instead of every row up front.
  const FreeVpnPageBody.slivers({
    super.key,
    required List<Widget> this.slivers,
    this.footer,
    this.background,
    this.compact = false,
  }) : children = const [];

  final List<Widget> children;
  final List<Widget>? slivers;
  final Widget? footer;

  /// Painted behind the scroll content (home world map).
  final Widget? background;

  /// Tighter spacing and bottom padding for the one-screen home.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final footer = this.footer;
    final topPadding = context.contentTopPadding;
    final bottomPadding =
        (compact ? 10.0 : 40.0) + (footer == null ? context.bottomInset : 0);
    final slivers = this.slivers;
    Widget scroll = slivers != null
        ? LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth > 900 ? 1080.0 : 560.0;
              final hPad = math.max(
                16.0,
                (constraints.maxWidth - maxWidth) / 2,
              );
              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      topPadding,
                      hPad,
                      bottomPadding,
                    ),
                    sliver: SliverMainAxisGroup(slivers: slivers),
                  ),
                ],
              );
            },
          )
        : LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth > 900 ? 1080 : 560,
                    minHeight: math.max(
                      0.0,
                      constraints.maxHeight - topPadding - bottomPadding,
                    ),
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: compact ? 8 : 12,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
          );
    final background = this.background;
    scroll = Stack(
      children: [
        const Positioned.fill(child: _FreeVpnBackdrop()),
        if (background != null) Positioned.fill(child: background),
        Positioned.fill(child: scroll),
      ],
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
              constraints: const BoxConstraints(maxWidth: 1080),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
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
                color: FreeVpnPalette.onAccent,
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
            inkColor: FreeVpnPalette.onAccent,
            foreground: FreeVpnPalette.onAccent,
            onPressed: onPressed,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: AppTextStyle.headline
                    .of(context, emphasized: true)
                    .copyWith(color: FreeVpnPalette.onAccent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Flat near-black green backdrop; opaque so the device wallpaper
/// (and any tinted window background) never shows through.
class _FreeVpnBackdrop extends StatelessWidget {
  const _FreeVpnBackdrop();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: FreeVpnPalette.bg);
  }
}
