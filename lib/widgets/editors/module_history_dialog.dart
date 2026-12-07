import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';

Future<BentoNode?> showModuleHistory(
  BuildContext context,
  BentoCanvasNotifier notifier, {
  BentoNode? module,
}) {
  final versions = notifier.moduleHistory(module?.id);
  return showModalBottomSheet<BentoNode>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ModuleHistorySheet(
      versionsFuture: versions,
      isTrash: module == null,
      moduleTitle: module?.displayTitle,
    ),
  );
}

class _ModuleHistorySheet extends ConsumerWidget {
  const _ModuleHistorySheet({
    required this.versionsFuture,
    required this.isTrash,
    this.moduleTitle,
  });

  final Future<List<BentoNode>> versionsFuture;
  final bool isTrash;
  final String? moduleTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(activeRochyThemeProvider);
    final locale = MaterialLocalizations.of(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.inkSecondary.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: theme.brandAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isTrash
                      ? Icons.delete_outline_rounded
                      : Icons.history_rounded,
                  size: 19,
                  color: theme.brandAccent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isTrash
                          ? 'Papelera del cuaderno'
                          : 'Historial de cambios',
                      style: RochyTypography.brandTitle(theme.brandAccent)
                          .copyWith(fontSize: 20),
                    ),
                    Text(
                      isTrash
                          ? 'Recupera módulos borrados en este teléfono'
                          : (moduleTitle ?? 'Versiones guardadas anteriores'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RochyTypography.metadata(
                        theme.inkSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: theme.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Flexible(
            child: FutureBuilder<List<BentoNode>>(
              future: versionsFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No se pudo abrir el historial.',
                        style: RochyTypography.sansBody(
                          theme.inkSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  );
                }
                final items = snapshot.data;
                if (items == null) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: theme.brandAccent,
                        strokeWidth: 2.2,
                      ),
                    ),
                  );
                }
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            isTrash
                                ? Icons.auto_awesome_rounded
                                : Icons.history_toggle_off_rounded,
                            size: 32,
                            color: theme.inkSecondary.withValues(alpha: 0.55),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isTrash
                                ? 'La papelera está vacía.'
                                : 'Todavía no hay versiones anteriores.',
                            style: RochyTypography.sansBody(
                              theme.inkSecondary,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final node = items[index];
                    final time = node.effectiveUpdatedAt.toLocal();
                    final stamp =
                        '${locale.formatShortDate(time)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(time))}';
                    return Container(
                      padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                      decoration: BoxDecoration(
                        color: theme.ivorySurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: theme.borderTint),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  node.displayTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.sansTitle(
                                    theme.inkPrimary,
                                    fontSize: 13.8,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '$stamp · ${node.type.displayName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.metadata(
                                    theme.inkSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  theme.brandAccent.withValues(alpha: 0.13),
                              foregroundColor: theme.brandAccent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              visualDensity: VisualDensity.compact,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              Navigator.of(context).pop(node);
                            },
                            icon: const Icon(Icons.restore_rounded, size: 15),
                            label: const Text(
                              'Restaurar',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
