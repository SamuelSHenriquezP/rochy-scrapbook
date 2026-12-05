import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';

/// Sincroniza un resumen vivo del cuaderno con el Widget de pantalla de inicio en Android.
class RochyHomeWidgetService {
  static const MethodChannel _channel =
      MethodChannel('com.rochy.rochy/home_widget');

  static Future<void> syncFromCanvas(BentoCanvasState canvas) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final snapshot = _buildSnapshot(canvas);
      await _channel.invokeMethod<void>('updateHomeWidget', snapshot);
    } catch (_) {
      // Silencioso en plataformas o entornos donde el widget no está registrado.
    }
  }

  static Map<String, String> _buildSnapshot(BentoCanvasState canvas) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final coupleTitle = '${canvas.partnerAName} & ${canvas.partnerBName}';

    // 1. Buscar la cuenta regresiva más cercana futura (o más reciente)
    CountdownPayload? bestCountdown;
    int? bestDays;
    String? bestNotebook;
    for (final book in canvas.visibleNotebooks) {
      for (final node in book.nodes) {
        if (canvas.isHiddenSurpriseForViewer(node)) continue;
        final payload = node.payload;
        if (payload is CountdownPayload) {
          final target = payload.repeatYearly
              ? payload.occurrenceIn(now.year)
              : DateTime(
                  payload.targetDate.year,
                  payload.targetDate.month,
                  payload.targetDate.day,
                );
          var diff = target.difference(today).inDays;
          if (payload.repeatYearly && diff < 0) {
            diff = payload.occurrenceIn(now.year + 1).difference(today).inDays;
          }
          if (diff >= 0 && (bestDays == null || diff < bestDays)) {
            bestDays = diff;
            bestCountdown = payload;
            bestNotebook = book.entity.name;
          }
        }
      }
    }

    if (bestCountdown != null && bestDays != null) {
      final badge = bestDays == 0
          ? '¡HOY!'
          : bestDays == 1
              ? 'Mañana'
              : 'Faltan $bestDays días';
      return <String, String>{
        'eyebrow': bestNotebook ?? coupleTitle,
        'title': bestCountdown.title,
        'body': bestCountdown.subtitle.isNotEmpty
            ? bestCountdown.subtitle
            : 'Fecha especial en US',
        'badge': badge,
      };
    }

    // 2. Si no hay cuenta regresiva, buscar pregunta de pareja o última frase/carta
    for (final book in canvas.visibleNotebooks) {
      for (final node in book.nodes.reversed) {
        if (canvas.isHiddenSurpriseForViewer(node)) continue;
        final payload = node.payload;
        if (payload is CoupleQuestionPayload && payload.question.isNotEmpty) {
          return <String, String>{
            'eyebrow': coupleTitle,
            'title': payload.question,
            'body': 'Toca para abrir y responder juntos',
            'badge': 'Pregunta',
          };
        }
        if (payload is QuotePayload && payload.quoteText.isNotEmpty) {
          return <String, String>{
            'eyebrow': book.entity.name,
            'title': '“${payload.quoteText}”',
            'body': payload.contextLabel.isNotEmpty
                ? payload.contextLabel
                : coupleTitle,
            'badge': 'Recuerdo',
          };
        }
      }
    }

    final totalNodes =
        canvas.visibleNotebooks.fold<int>(0, (sum, b) => sum + b.nodes.length);
    return <String, String>{
      'eyebrow': coupleTitle,
      'title': canvas.entity.name,
      'body': totalNodes > 0
          ? '$totalNodes recuerdos guardados en sus cuadernos'
          : 'Toca para abrir tu cuaderno en US',
      'badge': 'US',
    };
  }
}
