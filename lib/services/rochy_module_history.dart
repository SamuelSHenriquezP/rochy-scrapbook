import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bento_node.dart';
import 'browser_snapshot_store.dart';

final rochyModuleHistoryProvider = Provider((ref) => RochyModuleHistory());

class RochyModuleHistory {
  Future<void> _pending = Future.value();

  Future<List<BentoNode>> _read(String key) async {
    final raw = kIsWeb
        ? await readBrowserSnapshot(key)
        : (await SharedPreferences.getInstance()).getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((data) =>
            BentoNode.fromJson(Map<String, dynamic>.from(data as Map)))
        .toList();
  }

  Future<List<BentoNode>> items(String key) async {
    await _pending;
    return _read(key);
  }

  void record(String key, BentoNode node) {
    _update(key, (items) {
      items.insert(0, node);
      if (items.length > 20) items.removeLast();
    });
  }

  void remove(String key, String nodeId) {
    _update(key, (items) => items.removeWhere((node) => node.id == nodeId));
  }

  void _update(String key, void Function(List<BentoNode>) change) {
    _pending = _pending.then((_) async {
      final nodes = await _read(key);
      change(nodes);
      final raw = jsonEncode(nodes.map((node) => node.toJson()).toList());
      if (kIsWeb) {
        await writeBrowserSnapshot(key, raw);
      } else if (!await (await SharedPreferences.getInstance())
          .setString(key, raw)) {
        throw StateError('No se pudo guardar el historial de módulos.');
      }
    }).catchError((Object error) {
      debugPrint('Rochy: no se pudo guardar el historial de módulos.');
    });
  }
}
