List<String> rawTargets(Map<String, dynamic> node) {
  final res = <String>[];
  void addIf(dynamic v) {
    if (v is String && v.isNotEmpty) res.add(v);
  }

  addIf(node['next']);
  addIf(node['trueNext']);
  addIf(node['falseNext']);
  addIf(node['timeoutNext']);
  final opts = node['options'] as List<dynamic>?;
  if (opts != null) {
    for (final o in opts) {
      if (o is Map<String, dynamic>) addIf(o['next']);
    }
  }
  return res;
}

/// Walk backwards from all successful exits. Cycles without an exit stay out.
Set<String> reverseReachable<T>(
  Map<String, T> nodes, {
  required Iterable<String?> Function(T) targets,
  required bool Function(T) isSuccess,
}) {
  final parents = <String, List<String>>{};
  final queue = <String>[];
  for (final entry in nodes.entries) {
    if (isSuccess(entry.value)) queue.add(entry.key);
    for (final id in targets(entry.value)) {
      if (id != null && id.isNotEmpty) (parents[id] ??= []).add(entry.key);
    }
  }
  final seen = queue.toSet();
  for (int i = 0; i < queue.length; i++) {
    for (final id in parents[queue[i]] ?? const <String>[]) {
      if (seen.add(id)) queue.add(id);
    }
  }
  return seen;
}
