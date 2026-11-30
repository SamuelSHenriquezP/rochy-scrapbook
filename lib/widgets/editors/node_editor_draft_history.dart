class NodeEditorDraftHistory<T> {
  NodeEditorDraftHistory(this.current, this._same);

  final bool Function(T previous, T next) _same;
  final _past = <T>[];
  final _future = <T>[];
  T current;
  Object? _group;

  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;

  void record(T next, {Object? group}) {
    if (_same(current, next)) return;
    if (group == null || !identical(_group, group)) {
      _past.add(current);
      if (_past.length > 32) _past.removeAt(0);
    } else if (_past.isNotEmpty && _same(_past.last, next)) {
      _past.removeLast();
      group = null;
    }
    current = next;
    _group = group;
    _future.clear();
  }

  void endGroup() => _group = null;

  T? undo() {
    if (!canUndo) return null;
    endGroup();
    _future.add(current);
    return current = _past.removeLast();
  }

  T? redo() {
    if (!canRedo) return null;
    endGroup();
    _past.add(current);
    return current = _future.removeLast();
  }
}

bool sameEditorValue(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameEditorValue(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !sameEditorValue(a[key], b[key])) return false;
    }
    return true;
  }
  return a == b;
}
