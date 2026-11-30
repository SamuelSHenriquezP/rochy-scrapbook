import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../models/bento_node.dart';

class PhotoStripPreviewTile extends StatefulWidget {
  const PhotoStripPreviewTile({
    super.key,
    required this.index,
    required this.photo,
    required this.frame,
    required this.selected,
    required this.accent,
    required this.onSelect,
    required this.onFrameChanged,
    this.onMove,
    this.onFrameStart,
    this.onFrameEnd,
  });

  final int index;
  final Widget photo;
  final PhotoStripFrame frame;
  final bool selected;
  final Color accent;
  final VoidCallback onSelect;
  final ValueChanged<PhotoStripFrame> onFrameChanged;
  final ReorderCallback? onMove;
  final VoidCallback? onFrameStart;
  final VoidCallback? onFrameEnd;

  @override
  State<PhotoStripPreviewTile> createState() => _PhotoStripPreviewTileState();
}

class _PhotoStripPreviewTileState extends State<PhotoStripPreviewTile> {
  late Offset _previousFocalPoint;
  late double _initialZoom;

  @override
  Widget build(BuildContext context) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) =>
          widget.onMove != null && details.data != widget.index,
      onAcceptWithDetails: (details) =>
          widget.onMove?.call(details.data, widget.index),
      builder: (context, candidates, rejected) => LayoutBuilder(
        builder: (context, bounds) {
          final highlighted = widget.selected || candidates.isNotEmpty;
          final handleSize = bounds.biggest.shortestSide.clamp(0.0, 32.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                selected: widget.selected,
                label: 'Encuadrar foto ${widget.index + 1}',
                button: true,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    // A photo that is being framed should respond before the
                    // surrounding editor starts scrolling.
                    gestureSettings: widget.selected
                        ? const DeviceGestureSettings(touchSlop: 4)
                        : MediaQuery.gestureSettingsOf(context),
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onSelect,
                    onScaleStart: widget.selected
                        ? (details) {
                            _previousFocalPoint = details.localFocalPoint;
                            _initialZoom = widget.frame.zoom;
                            widget.onFrameStart?.call();
                          }
                        : null,
                    onScaleUpdate: widget.selected
                        ? (details) {
                            final delta =
                                details.localFocalPoint - _previousFocalPoint;
                            _previousFocalPoint = details.localFocalPoint;
                            if (bounds.maxWidth == 0 || bounds.maxHeight == 0) {
                              return;
                            }
                            final frame = widget.frame;
                            widget.onFrameChanged(frame.copyWith(
                              x: (frame.x + 2 * delta.dx / bounds.maxWidth)
                                  .clamp(-1.0, 1.0),
                              y: (frame.y + 2 * delta.dy / bounds.maxHeight)
                                  .clamp(-1.0, 1.0),
                              zoom:
                                  (_initialZoom * details.scale).clamp(.5, 3.0),
                            ));
                          }
                        : null,
                    onScaleEnd: widget.selected
                        ? (_) => widget.onFrameEnd?.call()
                        : null,
                    child: widget.photo,
                  ),
                ),
              ),
              if (highlighted)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: widget.accent, width: 3),
                    ),
                  ),
                ),
              if (widget.onMove != null && handleSize >= 16)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Draggable<int>(
                    data: widget.index,
                    maxSimultaneousDrags: 1,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    feedbackOffset: const Offset(-2, -2),
                    feedback: Material(
                      color: widget.accent,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Foto ${widget.index + 1}',
                          style: TextStyle(
                            color: widget.accent.computeLuminance() > .45
                                ? Colors.black
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    child: Tooltip(
                      message: 'Mover foto ${widget.index + 1}',
                      child: SizedBox.square(
                        dimension: handleSize,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.only(
                              topRight: Radius.circular(8),
                              bottomLeft: Radius.circular(8),
                            ),
                          ),
                          child: Icon(Icons.drag_indicator,
                              size: handleSize * .65, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
