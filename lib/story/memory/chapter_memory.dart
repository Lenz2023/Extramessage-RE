import '../../models/chat_models.dart';
import '../../models/signal_trace_models.dart';

StoryChoiceCheckpoint captureMemory({
  required String chapterId,
  required Map<String, dynamic> variables,
  required Map<String, dynamic> globals,
  required Set<String> keys,
  required List<SignalTraceRecord> traces,
}) => StoryChoiceCheckpoint(
  storyVariables: Map.of(variables),
  chapterGlobals: {
    for (final key in keys)
      if (globals.containsKey(key)) key: globals[key],
  },
  traces: traces
      .where(
        (trace) => trace.entries.any((entry) => entry.chapterId == chapterId),
      )
      .toList(),
);

/// Only replace entries from this chapter. Null means no write is necessary.
List<SignalTraceRecord>? restoreTraces(
  String chapterId,
  List<SignalTraceRecord> traces,
  StoryChoiceCheckpoint? checkpoint,
) {
  final previous = {
    for (final trace in checkpoint?.traces ?? const <SignalTraceRecord>[])
      trace.id: trace,
  };
  final restored = <SignalTraceRecord>[];
  var tracesChanged = false;
  for (final current in traces) {
    final before = previous.remove(current.id);
    final otherEntries = current.entries
        .where((entry) => entry.chapterId != chapterId)
        .toList();
    if (before == null && otherEntries.length == current.entries.length) {
      restored.add(current);
      continue;
    }
    tracesChanged = true;
    final entries = [
      ...otherEntries,
      ...?before?.entries.where((entry) => entry.chapterId == chapterId),
    ]..sort((left, right) => left.timestampMs.compareTo(right.timestampMs));
    if (entries.isEmpty) continue;
    restored.add(
      (before ?? current).copyWith(
        entries: entries,
        status: entries.length > 1 || before?.isLinked == true
            ? 'linked'
            : 'pending',
        updatedAtMs: entries.last.timestampMs,
      ),
    );
  }
  if (previous.isNotEmpty) {
    restored.addAll(previous.values);
    tracesChanged = true;
  }
  if (tracesChanged) {
    restored.sort(
      (left, right) => right.updatedAtMs.compareTo(left.updatedAtMs),
    );
    return restored;
  }
  return null;
}
