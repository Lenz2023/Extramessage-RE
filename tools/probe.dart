import 'dart:convert';
import 'dart:io';

import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/story_node_executor.dart';
import 'package:yishijie_comm/story/capabilities/story_effects.dart';

// Only the real executor's read-only conditions and isolated effects are probed.
class Probe implements StoryRuntimeBridge {
  final Map vars;
  final events = <String>[];
  Probe(this.vars);
  @override
  dynamic readVariable(String key) => vars[key];
  @override
  Future<EffectResult> invokeStoryEffect(String id) async {
    events.add(id == StoryEffects.pulse ? 'pulse' : id);
    return EffectResult.done;
  }

  @override
  Future<void> triggerSignalGlitchDrop() async => events.add('decrement');
  @override
  void emitSystemMessage(String id, String text) => events.add(text);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Map> run(Map c, Map row) async {
  final Map<String, dynamic> n = row['data'];
  final targets = row['targets'] as List;
  final type = n['type'];
  if (type == 'choice') {
    return {
      'edges': [
        for (final o in n['options']) o['next'],
        if (n['timeoutNext'] != null) n['timeoutNext'],
      ],
    };
  }
  if (type == 'condition' || type == 'system_action') {
    final bridge = Probe(row['vars'] ?? {});
    final next = await StoryNodeExecutor.execute(
      StoryNode.fromJson('fixture', n),
      bridge,
    );
    return {
      'edges': type == 'condition'
          ? [n['trueNext'], n['falseNext']]
          : [n['next']],
      'next': next,
      'events': bridge.events,
    };
  }
  if (type != c['nodeType'] || n.keys.any((k) => !c['fields'].contains(k))) {
    throw 'field';
  }
  if (n['capability'] is! String) throw 'unknown';
  final spec = c['capabilities'][n['capability']];
  if (spec == null) throw 'unknown';
  if (spec['status'] == 'legacyOnly') throw 'legacyOnly';
  final t = n['timeoutMs'];
  if (spec['mode'] == 'await'
      ? !(t is num &&
            t >= c['timeoutRangeMs'][0] &&
            t <= c['timeoutRangeMs'][1] &&
            t == t.toInt())
      : n.containsKey('timeoutMs')) {
    throw 'timeout';
  }
  final p = n['params'];
  final Map defs = spec['params'];
  if (p is! Map || p.keys.any((k) => !defs.containsKey(k))) throw 'parameter';
  for (final e in defs.entries) {
    final v = p.containsKey(e.key) ? p[e.key] : e.value['default'];
    if (e.value['kind'] == 'bool'
        ? v is! bool
        : v is! String || !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(v)) {
      throw 'parameter';
    }
  }
  final allowed = List.of(spec['results']);
  final Map guards = spec['requiresTrue'] ?? {};
  allowed.removeWhere((k) => guards.containsKey(k) && p[guards[k]] != true);
  final routes = n['routes'];
  if (routes is! Map ||
      routes.isEmpty ||
      routes.keys.any((k) => !allowed.contains(k))) {
    throw 'route';
  }
  final edges = [
    for (final key in allowed)
      if (routes.containsKey(key)) routes[key],
    n['fallback'],
  ];
  if (edges.any((v) => v is! String || !targets.contains(v))) throw 'target';
  final status = row['result'];
  if (!allowed.contains(status)) throw 'result';
  return {'edges': edges, 'next': routes[status] ?? n['fallback']};
}

Future<void> main(List<String> args) async {
  final data = jsonDecode(await File(args.first).readAsString());
  final out = [];
  for (final row in data['rows']) {
    try {
      out.add(await run(data['catalog'], row));
    } on String catch (e) {
      out.add({'error': e});
    }
  }
  stdout.writeln(jsonEncode(out));
}
