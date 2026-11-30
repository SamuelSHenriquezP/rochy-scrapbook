import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../editorial_image.dart';
import 'bento_card_shell.dart';

/// Tarjeta mini-álbum con collage o carrusel.
/// o modo deslizable con visor ampliado al tocar.
class PhotoStripCardWidget extends ConsumerStatefulWidget {
  const PhotoStripCardWidget({
    super.key,
    required this.node,
    required this.payload,
    required this.theme,
    required this.relationHighlight,
    this.showPaperGrain = true,
    this.editTile,
    this.onPreviewPageChanged,
  });

  final BentoNode node;
  final PhotoStripPayload payload;
  final RochyThemeData theme;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;
  final Widget Function(int index, Widget photo)? editTile;
  final ValueChanged<int>? onPreviewPageChanged;

  @override
  ConsumerState<PhotoStripCardWidget> createState() =>
      _PhotoStripCardWidgetState();
}

class _PhotoStripCardWidgetState extends ConsumerState<PhotoStripCardWidget> {
  final PageController _pageCtrl = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _openGalleryModal(PhotoStripPayload payload) {
    HapticFeedback.lightImpact();
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (dialogContext) => _PhotoStripModal(
        payload: payload,
        images: payload.imageUrls,
        initialIndex: _pageIndex.clamp(0, payload.imageUrls.length - 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.theme.resolveNodeBackground(widget.node);
    final primaryInk = widget.theme.resolveNodePrimaryInk(widget.node);
    final secondaryInk = widget.theme.resolveNodeSecondaryInk(widget.node);
    final payload = widget.payload.withAvailablePhotos;
    final images = payload.imageUrls;
    final background = payload.photoBackgroundHex == null
        ? null
        : Color(payload.photoBackgroundHex!);
    Widget tile(int index) {
      final photo = PhotoStripTile(
          source: images[index],
          frame: payload.frameAt(index),
          backgroundColor: background);
      return widget.editTile?.call(index, photo) ?? photo;
    }

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(11),
      onTap: images.isEmpty || widget.editTile != null
          ? null
          : () => _openGalleryModal(payload),
      onLongPress: widget.editTile != null
          ? null
          : () => ref
              .read(bentoCanvasProvider.notifier)
              .toggleNodeFocus(widget.node.id),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 120;
          final isCarousel = widget.payload.layoutMode == 'carousel';
          final margin = math.min(payload.photoMargin.toDouble(),
              constraints.biggest.shortestSide * .15);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (!compact || images.isEmpty) ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: BentoAlignedText(
                        widget.payload.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        node: widget.node,
                        style: RochyTypography.resolveCardTitle(
                          widget.node.fontStyle,
                          primaryInk,
                          fontSize: 15 * widget.node.titleScale,
                          fontWeight: widget.node.isTitleBold
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (images.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: primaryInk.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${images.length}',
                          style: RochyTypography.metadata(
                            primaryInk,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: background ?? Colors.transparent,
                    child: Padding(
                      padding: EdgeInsets.all(margin),
                      child: images.isEmpty
                          ? Container(
                              color: primaryInk.withValues(alpha: 0.06),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.photo_library_outlined,
                                    color: secondaryInk,
                                    size: 24,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Añade fotos',
                                    style: RochyTypography.metadata(
                                      secondaryInk,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : isCarousel
                              ? Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    PageView.builder(
                                      controller: _pageCtrl,
                                      itemCount: images.length,
                                      onPageChanged: (i) {
                                        setState(() => _pageIndex = i);
                                        widget.onPreviewPageChanged?.call(i);
                                      },
                                      itemBuilder: (context, idx) => tile(idx),
                                    ),
                                    if (widget.editTile != null &&
                                        _pageIndex > 0)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: IconButton.filled(
                                          tooltip:
                                              'Foto anterior en la vista previa',
                                          onPressed: () =>
                                              _pageCtrl.previousPage(
                                            duration: const Duration(
                                                milliseconds: 180),
                                            curve: Curves.easeOut,
                                          ),
                                          icon: const Icon(Icons.chevron_left),
                                        ),
                                      ),
                                    if (widget.editTile != null &&
                                        _pageIndex < images.length - 1)
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: IconButton.filled(
                                          tooltip:
                                              'Foto siguiente en la vista previa',
                                          onPressed: () => _pageCtrl.nextPage(
                                            duration: const Duration(
                                                milliseconds: 180),
                                            curve: Curves.easeOut,
                                          ),
                                          icon: const Icon(Icons.chevron_right),
                                        ),
                                      ),
                                    if (images.length > 1)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 7,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: List<Widget>.generate(
                                                images.length, (i) {
                                              final active = i == _pageIndex;
                                              return AnimatedContainer(
                                                duration: const Duration(
                                                    milliseconds: 200),
                                                width: active ? 14 : 6,
                                                height: 6,
                                                margin:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 2.5),
                                                decoration: BoxDecoration(
                                                  color: active
                                                      ? Colors.white
                                                      : Colors.white.withValues(
                                                          alpha: 0.45),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                ),
                                              );
                                            }),
                                          ),
                                        ),
                                      ),
                                  ],
                                )
                              : _PhotoCollageGrid(
                                  payload: payload,
                                  wide: constraints.maxWidth > 220,
                                  tile: tile,
                                ),
                    ),
                  ),
                ),
              ),
              if (!compact && widget.payload.caption.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  widget.payload.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.metadata(secondaryInk, fontSize: 10.5),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class PhotoStripTile extends StatelessWidget {
  const PhotoStripTile(
      {super.key,
      required this.source,
      required this.frame,
      this.backgroundColor});
  final String source;
  final PhotoStripFrame frame;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: backgroundColor ??
              Theme.of(context).colorScheme.surfaceContainerHighest,
          child: SizedBox.expand(
            child: EditorialImage(
              imageUrl: source,
              fallbackScene: EditorialFallbackScene.cafeSunlit,
              frame: frame,
            ),
          ),
        ),
      );
}

class _PhotoCollageGrid extends StatelessWidget {
  const _PhotoCollageGrid(
      {required this.tile, required this.payload, required this.wide});
  final Widget Function(int) tile;
  final PhotoStripPayload payload;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final count = payload.imageUrls.length;
    Widget line(Axis direction, List<Widget> children) =>
        LayoutBuilder(builder: (context, bounds) {
          final extent =
              direction == Axis.vertical ? bounds.maxHeight : bounds.maxWidth;
          return Flex(
            direction: direction,
            spacing: math.min(
                payload.photoGap.toDouble(), extent / (children.length * 2)),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children.map((child) => Expanded(child: child)).toList(),
          );
        });
    Widget tiles(Axis direction, Iterable<int> indices) =>
        line(direction, indices.map(tile).toList());
    Widget grouped(Axis direction, List<int> group, int perLine) {
      final cross =
          direction == Axis.vertical ? Axis.horizontal : Axis.vertical;
      return line(direction, [
        for (var start = 0; start < group.length; start += perLine)
          tiles(cross, group.skip(start).take(perLine)),
      ]);
    }

    final indices = List.generate(count, (i) => i);
    if (count == 1) return tile(0);
    if (payload.layoutMode == 'collage' && payload.collageRows.isNotEmpty) {
      final rows = <Widget>[];
      var first = 0;
      for (final size
          in payload.resolveCollageRows(defaultColumns: wide ? 3 : 2)) {
        rows.add(tiles(Axis.horizontal, indices.getRange(first, first + size)));
        first += size;
      }
      return line(Axis.vertical, rows);
    }
    if (payload.layoutMode == 'collage' &&
        payload.collageColumns >= 2 &&
        payload.collageColumns <= 4) {
      return grouped(Axis.vertical, indices, payload.collageColumns);
    }
    switch (payload.layoutMode) {
      case 'rows':
        return count > 4
            ? grouped(Axis.vertical, indices, 2)
            : tiles(Axis.vertical, indices);
      case 'columns':
        return count > 4
            ? grouped(Axis.horizontal, indices, 2)
            : tiles(Axis.horizontal, indices);
      case 'feature':
        final direction = wide ? Axis.horizontal : Axis.vertical;
        final cross = wide ? Axis.vertical : Axis.horizontal;
        final rest = indices.sublist(1);
        return line(direction, [
          tile(0),
          count > 4
              ? grouped(Axis.vertical, rest, wide ? 2 : 3)
              : tiles(cross, rest),
        ]);
    }
    if (count == 2) {
      return tiles(wide ? Axis.horizontal : Axis.vertical, indices);
    }
    if (count == 3) {
      return line(Axis.horizontal, [
        tile(0),
        tiles(Axis.vertical, [1, 2])
      ]);
    }
    return grouped(Axis.vertical, indices, wide && count > 4 ? 3 : 2);
  }
}

class _PhotoStripModal extends StatefulWidget {
  const _PhotoStripModal({
    required this.payload,
    required this.images,
    required this.initialIndex,
  });

  final PhotoStripPayload payload;
  final List<String> images;
  final int initialIndex;

  @override
  State<_PhotoStripModal> createState() => _PhotoStripModalState();
}

class _PhotoStripModalState extends State<_PhotoStripModal> {
  late final PageController _ctrl;
  late int _current;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex.clamp(0, widget.images.length - 1);
    _ctrl = PageController(initialPage: _current);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      constraints: const BoxConstraints(maxWidth: 700),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1F1713),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                height:
                    (MediaQuery.sizeOf(context).height * .57).clamp(150, 540),
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    PageView.builder(
                      controller: _ctrl,
                      itemCount: widget.images.length,
                      onPageChanged: (i) => setState(() => _current = i),
                      itemBuilder: (context, i) => EditorialImage(
                        imageUrl: widget.images[i],
                        fallbackScene: EditorialFallbackScene.cafeSunlit,
                        fit: BoxFit.contain,
                      ),
                    ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.5),
                          foregroundColor: const Color(0xFFFAF7F2),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ),
                    if (_current > 0)
                      Positioned(
                        left: 8,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: IconButton.filled(
                            tooltip: 'Foto anterior',
                            onPressed: () => _ctrl.previousPage(
                                duration: const Duration(milliseconds: 230),
                                curve: Curves.easeOut),
                            icon: const Icon(Icons.chevron_left),
                          ),
                        ),
                      ),
                    if (_current + 1 < widget.images.length)
                      Positioned(
                        right: 8,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: IconButton.filled(
                            tooltip: 'Foto siguiente',
                            onPressed: () => _ctrl.nextPage(
                                duration: const Duration(milliseconds: 230),
                                curve: Curves.easeOut),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 14,
                      left: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.52),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_current + 1} / ${widget.images.length}',
                          style: RochyTypography.metadata(
                            const Color(0xFFFAF7F2),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.payload.title,
                      style: RochyTypography.cardSerifTitle(
                        const Color(0xFFFAF7F2),
                        fontSize: 18,
                      ),
                    ),
                    if (widget.payload.caption.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        widget.payload.caption,
                        style: RochyTypography.sansBody(
                          const Color(0xFFD8C8BE),
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (widget.payload.captionAt(_current).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(widget.payload.captionAt(_current),
                          style: const TextStyle(color: Color(0xFFEEE1D8))),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
