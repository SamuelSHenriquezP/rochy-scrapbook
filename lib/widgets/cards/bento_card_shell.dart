import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/bento_node.dart';
import '../../theme/rochy_theme.dart';

/// Estado visual de un nodo dentro del grafo relacional tras pulsación prolongada.
enum BentoRelationHighlight {
  normal,
  selected,
  linked,
  dimmed,
}

/// A title fills its available line so alignment works even for short text.
class BentoAlignedText extends StatelessWidget {
  const BentoAlignedText(this.data,
      {super.key,
      required this.node,
      required this.style,
      this.maxLines,
      this.overflow,
      this.softWrap});

  final String data;
  final BentoNode node;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        return SizedBox(
            width: box.hasBoundedWidth ? box.maxWidth : null,
            child: Text(data,
                style: style,
                maxLines: maxLines,
                overflow: overflow,
                softWrap: softWrap,
                textAlign: RochyTypography.toFlutterTextAlign(node.textAlign)));
      });
}

/// Contenedor táctil optimizado (con [RepaintBoundary]) para las tarjetas Bento.
///
/// Soporta estilos de diseño ([BentoCardDesign]), degradado orgánico, radio
/// personalizable, borde fino translúcido y foco del grafo relacional.
class BentoCardShell extends StatefulWidget {
  const BentoCardShell({
    super.key,
    required this.theme,
    required this.backgroundColor,
    required this.child,
    this.node,
    this.relationHighlight = BentoRelationHighlight.normal,
    this.showPaperGrain = true,
    this.borderRadius,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.onLongPress,
    this.enablePressScale = true,
    this.clipBehavior = Clip.antiAlias,
    this.mediaFrame = false,
  });

  final RochyThemeData theme;
  final Color backgroundColor;
  final Widget child;
  final BentoNode? node;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;
  final double? borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enablePressScale;
  final Clip clipBehavior;
  final bool mediaFrame;

  @override
  State<BentoCardShell> createState() => _BentoCardShellState();
}

class _BentoCardShellState extends State<BentoCardShell> {
  bool _isPressed = false;

  void _setPressed(bool pressed) {
    if (!widget.enablePressScale || _isPressed == pressed) return;
    setState(() => _isPressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final effectiveRadius = widget.borderRadius ?? node?.borderRadius ?? 24.0;
    final design = node?.cardDesign ?? BentoCardDesign.editorial;
    final details = node?.cardDetails ?? const BentoCardDetails();
    final useGradient = node?.useGradient ?? false;
    final showFrame = widget.mediaFrame &&
        (node?.customBgColorHex != null ||
            node?.colorTheme != BentoColorTheme.ivory ||
            design != BentoCardDesign.editorial ||
            details.border == BentoCardBorder.fine ||
            details.border == BentoCardBorder.strong ||
            details.paperGrain == BentoPaperGrain.grain ||
            useGradient);
    final showGrain = switch (details.paperGrain) {
      BentoPaperGrain.smooth => false,
      BentoPaperGrain.grain => true,
      BentoPaperGrain.inherit => widget.showPaperGrain &&
          design != BentoCardDesign.glassTint &&
          design != BentoCardDesign.matte,
    };
    const grain = Positioned.fill(
      child: IgnorePointer(child: CustomPaint(painter: _PaperGrainPainter())),
    );

    final targetOpacity = switch (widget.relationHighlight) {
      BentoRelationHighlight.dimmed => 0.35,
      _ => 1.0,
    };

    final relationScale = switch (widget.relationHighlight) {
      BentoRelationHighlight.selected => 1.022,
      BentoRelationHighlight.linked => 1.01,
      BentoRelationHighlight.dimmed => 0.985,
      BentoRelationHighlight.normal => 1.0,
    };

    final pressScale = _isPressed ? 0.968 : 1.0;
    final radius = BorderRadius.circular(effectiveRadius);

    final baseBg = design == BentoCardDesign.glassTint
        ? widget.backgroundColor.withValues(alpha: 0.72)
        : widget.backgroundColor;
    final (gradientStart, gradientEnd) = switch (node?.gradientDirection) {
      BentoGradientDirection.vertical => (
          Alignment.topCenter,
          Alignment.bottomCenter
        ),
      BentoGradientDirection.horizontal => (
          Alignment.centerLeft,
          Alignment.centerRight
        ),
      _ => (Alignment.topLeft, Alignment.bottomRight),
    };
    final detailInk = node == null
        ? widget.theme.inkPrimary
        : widget.theme.nodeUsesLightInk(node)
            ? const Color(0xFFFAF7F2)
            : const Color(0xFF211713);

    final Gradient? bgGradient = useGradient
        ? LinearGradient(
            begin: gradientStart,
            end: gradientEnd,
            colors: <Color>[
              Color.lerp(baseBg, Colors.white, 0.14)!,
              baseBg,
              Color.lerp(baseBg, const Color(0xFF231610), 0.12)!,
            ],
          )
        : null;

    final styleShadows = switch (details.shadow) {
      BentoCardShadow.hidden => const <BoxShadow>[],
      BentoCardShadow.soft => const [
          BoxShadow(
            color: Color(0x1C2D1E16),
            blurRadius: 10,
            spreadRadius: -2,
            offset: Offset(0, 4),
          ),
        ],
      BentoCardShadow.deep => const [
          BoxShadow(
            color: Color(0x442D1E16),
            blurRadius: 18,
            spreadRadius: -2,
            offset: Offset(0, 9),
          ),
        ],
      BentoCardShadow.automatic => <BoxShadow>[
          if (design != BentoCardDesign.outlined &&
              design != BentoCardDesign.matte)
            const BoxShadow(
              color: Color(0x142D1E16),
              blurRadius: 16,
              spreadRadius: -3,
              offset: Offset(0, 8),
            ),
          if (design == BentoCardDesign.softGlow)
            BoxShadow(
              color: widget.backgroundColor.withValues(alpha: 0.34),
              blurRadius: 22,
              spreadRadius: 1,
              offset: const Offset(0, 6),
            ),
        ],
    };
    final shadows = <BoxShadow>[
      ...styleShadows,
      if (widget.relationHighlight == BentoRelationHighlight.selected ||
          widget.relationHighlight == BentoRelationHighlight.linked)
        BoxShadow(
          color: widget.theme.haloColor.withValues(
            alpha: widget.relationHighlight == BentoRelationHighlight.selected
                ? 0.42
                : 0.30,
          ),
          blurRadius: 20,
          spreadRadius: 2,
          offset: const Offset(0, 4),
        ),
    ];

    final borderColor = switch (widget.relationHighlight) {
      BentoRelationHighlight.selected =>
        widget.theme.haloColor.withValues(alpha: 0.85),
      BentoRelationHighlight.linked =>
        widget.theme.haloColor.withValues(alpha: 0.55),
      _ => switch (details.border) {
          BentoCardBorder.hidden => null,
          BentoCardBorder.fine => detailInk.withValues(alpha: .32),
          BentoCardBorder.strong => detailInk.withValues(alpha: .64),
          BentoCardBorder.automatic => switch (design) {
              BentoCardDesign.outlined => detailInk.withValues(alpha: .28),
              BentoCardDesign.doubleFrame => detailInk.withValues(alpha: .40),
              BentoCardDesign.glassTint => Colors.white.withValues(alpha: .55),
              BentoCardDesign.matte => detailInk.withValues(alpha: .09),
              _ => widget.theme.borderTint,
            },
        },
    };

    final borderWidth = switch (widget.relationHighlight) {
      BentoRelationHighlight.selected => 1.8,
      BentoRelationHighlight.linked => 1.3,
      _ => switch (details.border) {
          BentoCardBorder.strong => 2.5,
          BentoCardBorder.automatic when design == BentoCardDesign.outlined =>
            1.5,
          _ => 1.0,
        },
    };

    return RepaintBoundary(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        opacity: targetOpacity,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          scale: relationScale * pressScale,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            onLongPress: widget.onLongPress == null
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    widget.onLongPress!();
                  },
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bgGradient == null ? baseBg : null,
                gradient: bgGradient,
                borderRadius: radius,
                border: borderColor == null
                    ? null
                    : Border.all(color: borderColor, width: borderWidth),
                boxShadow: shadows,
              ),
              child: ClipRRect(
                borderRadius: radius,
                clipBehavior: widget.clipBehavior,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: <Widget>[
                    if (design == BentoCardDesign.notebookRuled)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _NotebookRuledPainter(
                              lineColor: detailInk.withValues(alpha: .12),
                            ),
                          ),
                        ),
                      ),
                    if (design == BentoCardDesign.dottedPaper)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _DottedPaperPainter(
                                detailInk.withValues(alpha: .15)),
                          ),
                        ),
                      ),
                    if (showGrain && showFrame) grain,
                    Padding(
                      padding: showFrame
                          ? widget.padding.add(const EdgeInsets.all(6))
                          : widget.padding,
                      child: showFrame
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(
                                  math.max(0, effectiveRadius - 6)),
                              child: widget.child,
                            )
                          : widget.child,
                    ),
                    if (showGrain && !widget.mediaFrame) grain,
                    if (details.sticker != BentoCardSticker.none)
                      _CardArtisanalSticker(
                        sticker: details.sticker,
                        theme: widget.theme,
                      ),
                    if (design == BentoCardDesign.doubleFrame &&
                        details.border != BentoCardBorder.hidden)
                      Positioned.fill(
                        left: 3,
                        top: 3,
                        right: 3,
                        bottom: 3,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                  color: detailInk.withValues(alpha: .32)),
                              borderRadius: BorderRadius.circular(
                                  math.max(0, effectiveRadius - 3)),
                            ),
                          ),
                        ),
                      ),
                    if (node?.isFavorite == true)
                      Positioned(
                        top: 9,
                        left: 9,
                        child: IgnorePointer(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: widget.theme.terracotta.withValues(
                                alpha: 0.92,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.14),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.favorite_rounded,
                              size: 12,
                              color: Color(0xFFFAF7F2),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotebookRuledPainter extends CustomPainter {
  const _NotebookRuledPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.9;

    for (var y = 26.0; y < size.height - 12; y += 22.0) {
      canvas.drawLine(Offset(14, y), Offset(size.width - 14, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NotebookRuledPainter oldDelegate) {
    return oldDelegate.lineColor != lineColor;
  }
}

class _DottedPaperPainter extends CustomPainter {
  const _DottedPaperPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 12.0; y <= size.height - 8; y += 13) {
      for (var x = 12.0; x <= size.width - 8; x += 13) {
        canvas.drawCircle(Offset(x, y), .75, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DottedPaperPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PaperGrainPainter extends CustomPainter {
  const _PaperGrainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final speckPaint = Paint()
      ..color = const Color(0xFF382923).withValues(alpha: 0.03)
      ..style = PaintingStyle.fill;

    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..style = PaintingStyle.fill;

    const count = 24;
    for (var i = 0; i < count; i++) {
      final rx = _pseudoRandom(i * 17 + 3);
      final ry = _pseudoRandom(i * 31 + 7);
      final offset = Offset(rx * size.width, ry * size.height);
      canvas.drawCircle(
        offset,
        0.9,
        i.isEven ? speckPaint : highlightPaint,
      );
    }
  }

  double _pseudoRandom(int seed) {
    final x = math.sin(seed * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  bool shouldRepaint(covariant _PaperGrainPainter oldDelegate) => false;
}

class _CardArtisanalSticker extends StatelessWidget {
  const _CardArtisanalSticker({
    required this.sticker,
    required this.theme,
  });

  final BentoCardSticker sticker;
  final RochyThemeData theme;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: switch (sticker) {
        BentoCardSticker.none => const SizedBox.shrink(),
        BentoCardSticker.washiTape => Align(
            alignment: Alignment.topCenter,
            child: Transform.rotate(
              angle: -0.04,
              child: Container(
                width: 56,
                height: 14,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: theme.sandSurface.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: theme.inkSecondary.withValues(alpha: 0.16),
                    width: 0.6,
                  ),
                ),
              ),
            ),
          ),
        BentoCardSticker.waxSeal => Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: theme.terracotta.withValues(alpha: 0.90),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFFAF7F2).withValues(alpha: 0.45),
                  width: 1.1,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: theme.terracotta.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.favorite_rounded,
                size: 11,
                color: Color(0xFFFAF7F2),
              ),
            ),
          ),
        BentoCardSticker.driedFlower => Positioned(
            top: 7,
            right: 8,
            child: Transform.rotate(
              angle: 0.18,
              child: Icon(
                Icons.local_florist_rounded,
                size: 18,
                color: theme.terracotta.withValues(alpha: 0.62),
              ),
            ),
          ),
        BentoCardSticker.postageStamp => Positioned(
            top: 7,
            right: 7,
            child: Transform.rotate(
              angle: 0.08,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.ivorySurface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: theme.brandAccent.withValues(alpha: 0.45),
                    width: 1.0,
                  ),
                ),
                child: Text(
                  'US',
                  style: RochyTypography.metadata(
                    theme.brandAccent,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
      },
    );
  }
}
