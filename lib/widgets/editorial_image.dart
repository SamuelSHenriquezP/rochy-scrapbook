import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../services/rochy_account_service.dart';
import '../services/rochy_cloud_sync_service.dart';
import '../services/rochy_protected_media.dart';

/// Variante artística offline-first cuando no hay red disponible o la imagen carga.
enum EditorialFallbackScene {
  cafeSunlit,
  handsSunday,
  vinylWarm,
  cinemaReel,
}

/// Imagen editorial inteligente: soporta archivos locales de galería, URLs de red
/// con fade-in suave y respaldo ilustrado offline-first.
class EditorialImage extends ConsumerWidget {
  const EditorialImage({
    super.key,
    required this.imageUrl,
    required this.fallbackScene,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.frame,
  });

  final String imageUrl;
  final EditorialFallbackScene fallbackScene;
  final BoxFit fit;
  final Alignment alignment;
  final PhotoStripFrame? frame;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentFrame = frame;
    if (currentFrame == null) {
      return _buildImage(fit, alignment);
    }
    return MediaFrameViewport(
      frame: currentFrame,
      builder: (frameFit, frameAlignment) => currentFrame.isDefault
          ? _buildImage(fit, alignment)
          : _buildImage(frameFit, frameAlignment),
    );
  }

  Widget _buildImage(BoxFit fit, Alignment alignment) {
    if (imageUrl.startsWith(RochyCloudSyncService.pendingMediaPrefix)) {
      return const _UnavailableImage(message: 'Foto pendiente de sincronizar');
    }
    if (RochyProtectedMedia.isProtected(imageUrl)) {
      return _ProtectedEditorialImage(
          source: imageUrl, fit: fit, alignment: alignment);
    }
    if (imageUrl.isEmpty) {
      return _OfflineSceneCanvas(scene: fallbackScene);
    }

    if (imageUrl.startsWith('assets/')) {
      return Image.asset(imageUrl,
          fit: fit,
          alignment: alignment,
          errorBuilder: (_, __, ___) => const _UnavailableImage());
    }

    if (imageUrl.startsWith('data:')) {
      return _InlineEditorialImage(
          source: imageUrl, fit: fit, alignment: alignment);
    }
    final isRemote =
        imageUrl.startsWith('http://') || imageUrl.startsWith('https://');

    if (!isRemote && !kIsWeb) {
      final file = File(imageUrl);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: fit,
          alignment: alignment,
          errorBuilder: (context, error, stackTrace) {
            return const _UnavailableImage();
          },
        );
      }
      return const _UnavailableImage();
    }

    return Image.network(
      imageUrl,
      fit: fit,
      alignment: alignment,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          child: frame != null
              ? child
              : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return const _UnavailableImage();
      },
    );
  }
}

class _InlineEditorialImage extends StatefulWidget {
  const _InlineEditorialImage({
    required this.source,
    required this.fit,
    required this.alignment,
  });

  final String source;
  final BoxFit fit;
  final Alignment alignment;

  @override
  State<_InlineEditorialImage> createState() => _InlineEditorialImageState();
}

class _InlineEditorialImageState extends State<_InlineEditorialImage> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _readSource();
  }

  @override
  void didUpdateWidget(covariant _InlineEditorialImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _readSource();
  }

  void _readSource() {
    try {
      _bytes = Uri.parse(widget.source).data?.contentAsBytes();
    } on FormatException {
      _bytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null || bytes.isEmpty) return const _UnavailableImage();
    return Image.memory(bytes,
        fit: widget.fit,
        alignment: widget.alignment,
        errorBuilder: (_, __, ___) => const _UnavailableImage());
  }
}

/// The image and the video use the same fit, zoom and position as the editor.
class MediaFrameViewport extends StatelessWidget {
  const MediaFrameViewport(
      {super.key, required this.frame, required this.builder});

  final PhotoStripFrame frame;
  final Widget Function(BoxFit fit, Alignment alignment) builder;

  @override
  Widget build(BuildContext context) {
    final child = builder(frame.contain ? BoxFit.contain : BoxFit.cover,
        Alignment(-frame.x, -frame.y));
    return LayoutBuilder(builder: (context, bounds) {
      final margin = (frame.zoom - 1).abs() / 2;
      return ClipRect(
        child: Transform.translate(
          offset: Offset(
            bounds.hasBoundedWidth ? frame.x * margin * bounds.maxWidth : 0,
            bounds.hasBoundedHeight ? frame.y * margin * bounds.maxHeight : 0,
          ),
          child: Transform.scale(scale: frame.zoom, child: child),
        ),
      );
    });
  }
}

class _ProtectedEditorialImage extends ConsumerStatefulWidget {
  const _ProtectedEditorialImage(
      {required this.source, required this.fit, required this.alignment});
  final String source;
  final BoxFit fit;
  final Alignment alignment;
  @override
  ConsumerState<_ProtectedEditorialImage> createState() =>
      _ProtectedEditorialImageState();
}

class _ProtectedEditorialImageState
    extends ConsumerState<_ProtectedEditorialImage> {
  Future<Uint8List>? _bytes;
  String? _identity;
  String? _source;
  @override
  Widget build(BuildContext context) {
    final account = ref.watch(rochyAccountProvider);
    final config =
        ref.watch(bentoCanvasProvider.select((state) => state.cloudConfig));
    final identity =
        '${account.uid}:${account.authorId}:${config.projectId}:${config.storageBucket}';
    if (_bytes == null || _identity != identity || _source != widget.source) {
      _identity = identity;
      _source = widget.source;
      _bytes =
          ref.read(rochyProtectedMediaProvider).bytes(widget.source, config);
    }
    return FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _UnavailableImage(
              message: 'Reintentar imagen',
              retry: () => setState(() => _bytes = null),
            );
          }
          if (snapshot.connectionState != ConnectionState.done ||
              !snapshot.hasData) {
            return const Center(
                child: CircularProgressIndicator(strokeWidth: 2));
          }
          return Image.memory(snapshot.data!,
              fit: widget.fit,
              alignment: widget.alignment,
              errorBuilder: (_, __, ___) => const _UnavailableImage());
        });
  }
}

class _UnavailableImage extends StatelessWidget {
  const _UnavailableImage({
    this.message = 'Imagen no disponible',
    this.retry,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
      onTap: retry,
      child: ColoredBox(
        color: const Color(0xFFEFE8DF),
        child: Center(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      retry == null
                          ? Icons.broken_image_outlined
                          : Icons.refresh,
                      color: const Color(0xFF705E54)),
                  const SizedBox(height: 6),
                  Text(message,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF705E54))),
                ]))),
      ));

  final String message;
  final VoidCallback? retry;
}

class _OfflineSceneCanvas extends StatelessWidget {
  const _OfflineSceneCanvas({required this.scene});

  final EditorialFallbackScene scene;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _EditorialScenePainter(scene: scene),
      child: const SizedBox.expand(),
    );
  }
}

class _EditorialScenePainter extends CustomPainter {
  const _EditorialScenePainter({required this.scene});

  final EditorialFallbackScene scene;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final Gradient bgGradient = switch (scene) {
      EditorialFallbackScene.cafeSunlit => const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFFE7C7A5),
            Color(0xFFC58A63),
            Color(0xFF6B3D22),
          ],
        ),
      EditorialFallbackScene.handsSunday => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFFDCC7B4),
            Color(0xFFB58A6C),
            Color(0xFF5D4638),
          ],
        ),
      EditorialFallbackScene.vinylWarm => const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF8B654E),
            Color(0xFF3E2920),
          ],
        ),
      EditorialFallbackScene.cinemaReel => const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF4B382F),
            Color(0xFF8F4E37),
            Color(0xFF281D18),
          ],
        ),
    };

    canvas.drawRect(rect, Paint()..shader = bgGradient.createShader(rect));

    final sunPaint = Paint()
      ..color = const Color(0xFFFFF5E6).withValues(alpha: 0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26);

    canvas.drawCircle(
      Offset(size.width * 0.72, size.height * 0.26),
      size.shortestSide * 0.32,
      sunPaint,
    );

    final silhouettePaint = Paint()
      ..color = const Color(0xFF2D1E17).withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;

    switch (scene) {
      case EditorialFallbackScene.cafeSunlit:
        final cupCenter = Offset(size.width * 0.5, size.height * 0.58);
        final cupRect = RRect.fromRectAndCorners(
          Rect.fromCenter(
            center: cupCenter,
            width: size.width * 0.22,
            height: size.height * 0.26,
          ),
          bottomLeft: const Radius.circular(24),
          bottomRight: const Radius.circular(24),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        canvas.drawRRect(cupRect, silhouettePaint);
      case EditorialFallbackScene.handsSunday:
        final horizonY = size.height * 0.66;
        final hillPath = Path()
          ..moveTo(0, horizonY)
          ..quadraticBezierTo(
            size.width * 0.5,
            horizonY - size.height * 0.12,
            size.width,
            horizonY + 8,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(hillPath, silhouettePaint);
      case EditorialFallbackScene.vinylWarm:
        final center = Offset(size.width * 0.5, size.height * 0.5);
        canvas.drawCircle(center, size.shortestSide * 0.34, silhouettePaint);
        canvas.drawCircle(
          center,
          size.shortestSide * 0.11,
          Paint()..color = const Color(0xFFD99B72).withValues(alpha: 0.8),
        );
      case EditorialFallbackScene.cinemaReel:
        // Perforaciones sutiles estilo película Super-8 en los bordes
        final sprocketPaint = Paint()
          ..color = const Color(0xFFFAF7F2).withValues(alpha: 0.18);
        for (var y = 14.0; y < size.height - 10; y += 22) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(8, y, 6, 10),
              const Radius.circular(2),
            ),
            sprocketPaint,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(size.width - 14, y, 6, 10),
              const Radius.circular(2),
            ),
            sprocketPaint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _EditorialScenePainter oldDelegate) {
    return oldDelegate.scene != scene;
  }
}
