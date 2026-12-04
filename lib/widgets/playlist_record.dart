import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'editorial_image.dart';

class PlaylistRecord extends StatefulWidget {
  const PlaylistRecord({
    super.key,
    required this.size,
    required this.accent,
    this.coverImageUrl = '',
    this.spinning = false,
  });

  final double size;
  final Color accent;
  final String coverImageUrl;
  final bool spinning;

  @override
  State<PlaylistRecord> createState() => _PlaylistRecordState();
}

class _PlaylistRecordState extends State<PlaylistRecord>
    with SingleTickerProviderStateMixin {
  late final _rotation =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));

  void _updateRotation() {
    if (widget.spinning && !MediaQuery.disableAnimationsOf(context)) {
      if (!_rotation.isAnimating) _rotation.repeat();
    } else {
      _rotation.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateRotation();
  }

  @override
  void didUpdateWidget(covariant PlaylistRecord oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spinning != widget.spinning) _updateRotation();
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final labelSize = size * .64;
    return SizedBox.square(
      dimension: size,
      child: RotationTransition(
        turns: _rotation,
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: Color(0x38000000),
                    blurRadius: 10,
                    offset: Offset(0, 4)),
              ],
            ),
            child: CustomPaint(
              painter: const _Grooves(),
              child: Center(
                child: ClipOval(
                  child: SizedBox.square(
                    dimension: labelSize,
                    child: widget.coverImageUrl.isEmpty
                        ? ColoredBox(
                            color: Color.alphaBlend(
                                widget.accent.withValues(alpha: .70),
                                const Color(0xFF3E2924)),
                            child: Icon(Icons.music_note_rounded,
                                color: Colors.white, size: size * .27),
                          )
                        : EditorialImage(
                            imageUrl: widget.coverImageUrl,
                            fallbackScene: EditorialFallbackScene.vinylWarm,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Grooves extends CustomPainter {
  const _Grooves();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const SweepGradient(colors: [
          Color(0xFF181718),
          Color(0xFF333033),
          Color(0xFF151416),
          Color(0xFF353235),
          Color(0xFF181718),
        ], endAngle: 2 * math.pi)
            .createShader(Offset.zero & size),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..color = const Color(0x35FFFFFF);
    for (final fraction in [.70, .77, .84, .91, .98]) {
      canvas.drawCircle(center, radius * fraction, groove);
    }
  }

  @override
  bool shouldRepaint(_Grooves oldDelegate) => false;
}

Widget playlistTrackTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: animation.drive(
        Tween(begin: const Offset(0, .08), end: Offset.zero),
      ),
      child: child,
    ),
  );
}
