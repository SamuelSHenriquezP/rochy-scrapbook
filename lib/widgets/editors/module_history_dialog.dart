import 'package:flutter/material.dart';

import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';

Future<BentoNode?> showModuleHistory(
  BuildContext context,
  BentoCanvasNotifier notifier, {
  BentoNode? module,
}) {
  final versions = notifier.moduleHistory(module?.id);
  return showDialog<BentoNode>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
          module == null ? 'Papelera del cuaderno' : 'Historial del módulo'),
      content: SizedBox(
        width: 380,
        height: 250,
        child: FutureBuilder(
          future: versions,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                  child: Text('No se pudo abrir el historial.'));
            }
            final items = snapshot.data;
            if (items == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (items.isEmpty) {
              return Center(
                  child: Text(module == null
                      ? 'La papelera está vacía.'
                      : 'Todavía no hay versiones anteriores.'));
            }
            final locale = MaterialLocalizations.of(context);
            return ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final node = items[index];
                final time = node.effectiveUpdatedAt.toLocal();
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(node.displayTitle,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      '${locale.formatShortDate(time)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(time))}'),
                  trailing: IconButton(
                    tooltip: 'Restaurar',
                    icon: const Icon(Icons.restore_rounded),
                    onPressed: () => Navigator.of(context).pop(node),
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    ),
  );
}
