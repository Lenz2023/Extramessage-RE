import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/models/signal_trace_models.dart';
import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/services/story_linter.dart';
import 'package:yishijie_comm/services/story_node_executor.dart';
import 'package:yishijie_comm/story/capabilities/story_effects.dart';

class _FakeBridge implements StoryRuntimeBridge {
  @override
  final Map<String, dynamic> storyVariables = {};
  @override
  final Map<String, dynamic> globalVariables = {};
  final List<String> logs = [];

  @override
  dynamic readVariable(String name) =>
      name.startsWith('global.') ? globalVariables[name] : storyVariables[name];

  @override
  Future<void> writeVariable(String name, dynamic value) async {
    if (name.startsWith('global.')) {
      globalVariables[name] = value;
    } else {
      storyVariables[name] = value;
    }
  }

  @override
  Future<void> recordSignalTrace({
    required String nodeId,
    required String traceId,
    required String title,
    required String category,
    required String mode,
    required String text,
    required String asset,
  }) async {
    logs.add('trace:$mode:$traceId:$title');
  }

  @override
  Future<void> controlAudio(String actionType, String param) async {
    logs.add('audio:$actionType:$param');
  }

  @override
  void emitSystemBanner(String text) => logs.add('banner:$text');

  @override
  void emitSystemMessage(String nodeId, String text) =>
      logs.add('msg:$nodeId:$text');

  @override
  Future<EffectResult> invokeStoryEffect(String id) async {
    logs.add(id == StoryEffects.pulse ? 'vibrate' : id);
    return EffectResult.done;
  }

  @override
  Future<void> triggerSignalGlitchDrop() async => logs.add('signal_drop');

  @override
  Future<void> triggerSystemNotification(String title, String body) async {
    logs.add('notify:$title:$body');
  }
}

void main() {
  test('StoryGraph parses nodes and choices cleanly', () {
    final graph = StoryGraph.fromJson({
      'id': 'extra_01',
      'title': '番外一',
      'subtitle': '你来我家吃蛋糕吗',
      'isExtra': true,
      'entryNode': 'n_0001',
      'days': const [],
      'nodes': {
        'n_0001': {
          'type': 'message',
          'side': 'left',
          'speaker': 'miko',
          'speakerDisplay': 'Miko',
          'text': '莫西莫西～',
          'next': 'n_0002',
          'sourceLine': 1,
        },
        'n_0002': {
          'type': 'choice',
          'options': [
            {'text': '在的', 'next': null},
            {'text': '你谁？', 'next': null},
          ],
          'sourceLine': 2,
        },
      },
    });

    expect(graph.entryNode, 'n_0001');
    expect(graph.nodes['n_0001']?.text, '莫西莫西～');
    expect(graph.nodes['n_0002']?.options.length, 2);
  });

  test('StoryGraph distinguishes survivable decisive forks from doomed BE choices', () {
    final graph = StoryGraph.fromJson({
      'id': 'test_be',
      'title': '测试章',
      'subtitle': '',
      'isExtra': false,
      'entryNode': 'fork',
      'days': const [],
      'nodes': {
        'fork': {
          'type': 'choice',
          'options': [
            {'text': '存活选项', 'next': 'good_end'},
            {'text': '必死选项', 'next': 'doomed_choice'},
          ],
          'sourceLine': 1,
        },
        'good_end': {
          'type': 'message',
          'side': 'left',
          'speaker': 'miko',
          'text': '通关了！',
          'next': null,
          'sourceLine': 2,
        },
        'doomed_choice': {
          'type': 'choice',
          'options': [
            {'text': '喂喂！', 'next': 'be_1'},
            {'text': '你还在么？', 'next': 'be_1'},
          ],
          'sourceLine': 3,
        },
        'be_1': {
          'type': 'ending',
          'endingType': 'BE',
          'title': '失联结局 (BE)',
          'next': null,
          'sourceLine': 4,
        },
      },
    });

    expect(graph.isNodeSurvivable('fork'), isTrue);
    expect(graph.isNodeSurvivable('good_end'), isTrue);
    expect(graph.isNodeSurvivable('doomed_choice'), isFalse);
    expect(graph.isNodeSurvivable('be_1'), isFalse);
  });

  test('StoryNodeExecutor handles set_var, condition, system_action, and audio',
      () async {
    final bridge = _FakeBridge();

    final setKey = StoryNode.fromJson('n1', {
      'type': 'set_var',
      'varName': 'has_key',
      'varOp': 'set',
      'varValue': 'true',
      'next': 'n2',
    });
    expect(await StoryNodeExecutor.execute(setKey, bridge), 'n2');
    expect(bridge.storyVariables['has_key'], isTrue);

    final cond = StoryNode.fromJson('n2', {
      'type': 'condition',
      'varName': 'has_key',
      'varOp': '==',
      'varValue': 'true',
      'trueNext': 'n_open_door',
      'falseNext': 'n_locked',
    });
    expect(await StoryNodeExecutor.execute(cond, bridge), 'n_open_door');

    final notify = StoryNode.fromJson('n3', {
      'type': 'system_action',
      'actionType': 'notify',
      'actionParam': '检测到新信号',
      'next': 'n4',
    });
    expect(await StoryNodeExecutor.execute(notify, bridge), 'n4');
    expect(bridge.logs, contains('notify:异次元通讯:检测到新信号'));

    final traceNode = StoryNode.fromJson('n4', {
      'type': 'trace',
      'traceId': 'clue_tattoo',
      'traceTitle': '蒙德里安文身',
      'traceCategory': 'clue',
      'traceMode': 'record',
      'text': '初见线索',
      'varName': 'global.saw_tattoo',
      'varValue': true,
      'next': 'n5',
    });
    expect(await StoryNodeExecutor.execute(traceNode, bridge), 'n5');
    expect(bridge.globalVariables['global.saw_tattoo'], isTrue);
    expect(bridge.logs, contains('trace:record:clue_tattoo:蒙德里安文身'));
  });

  test('StorageService exportSaveCode and importSaveCode round-trip & validate checksum',
      () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();

    await storage.setActiveChapterId('chapter_02');
    await storage.saveSignalBars(3);
    await storage.saveGlobalVariables({'global.cake_promise': true});
    await storage.saveSignalTraces([
      const SignalTraceRecord(
        id: 'clue_test',
        title: '红丝绒蛋糕约定',
        category: 'memory',
        status: 'linked',
        entries: [
          SignalTraceEcho(
            chapterId: 'chapter_01',
            chapterTitle: '第一章',
            text: '她说改天有空要请我吃红丝绒蛋糕。',
            timestampMs: 1000,
          ),
        ],
        updatedAtMs: 1000,
      ),
    ]);

    final code = storage.exportSaveCode();
    expect(code.startsWith('YSJ1.'), isTrue);

    // Corrupted code must be rejected
    expect(
      () => storage.importSaveCode('${code.substring(0, code.length - 2)}XX'),
      throwsA(isA<FormatException>()),
    );

    // Clear and restore into fresh mock storage
    SharedPreferences.setMockInitialValues({});
    final restored = StorageService();
    await restored.init();
    await restored.importSaveCode(code);

    expect(restored.getActiveChapterId(), 'chapter_02');
    expect(restored.loadSignalBars(), 3);
    expect(restored.loadGlobalVariables()['global.cake_promise'], isTrue);
    expect(restored.loadSignalTraces().single.title, '红丝绒蛋糕约定');
  });

  test('StoryLinter detects broken links, orphan nodes, and missing custom images', () {
    final graph = <String, dynamic>{
      'entryNode': 'n_0001',
      'nodes': {
        'n_0001': {'type': 'message', 'text': 'hello', 'next': 'n_0002'},
        'n_0002': {'type': 'media', 'imageId': 'custom_img:missing_pic', 'next': 'n_9999'},
        'n_0003': {'type': 'message', 'text': 'orphan node', 'next': null},
      },
    };
    final issues = StoryLinter.lint(graph, customImageIds: {'valid_pic'});
    expect(issues.any((i) => i.severity == LintSeverity.error && i.nodeId == 'n_0002'), isTrue);
    expect(issues.any((i) => i.title.contains('自定义图片素材缺失') && i.nodeId == 'n_0002'), isTrue);
    expect(issues.any((i) => i.title.contains('孤立节点') && i.nodeId == 'n_0003'), isTrue);

    final cleanGraph = <String, dynamic>{
      'entryNode': 'n_0001',
      'nodes': {
        'n_0001': {'type': 'message', 'text': 'hi', 'next': 'n_0002'},
        'n_0002': {'type': 'media', 'imageId': 'custom_img:valid_pic', 'next': 'n_0003'},
        'n_0003': {
          'type': 'media',
          'mediaType': 'sticker',
          'asset': 'assets/photo/sticker_cat_disgust.webp',
          'next': null,
        },
      },
    };
    expect(StoryLinter.lint(cleanGraph, customImageIds: {'valid_pic'}), isEmpty);
  });
}
