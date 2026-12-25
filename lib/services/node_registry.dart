import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../story/graph/traversal.dart';

enum NodeCategory { dialogue, action, logic }

class NodeTypeSpec {
  final String type;
  final String label;
  final String shortLabel;
  final NodeCategory category;
  final IconData icon;
  final Color color;

  const NodeTypeSpec({
    required this.type,
    required this.label,
    required this.shortLabel,
    required this.category,
    required this.icon,
    required this.color,
  });
}

/// Decoupled single source of truth for all blueprint story node types.
/// Adding a new node type here automatically registers its palette button,
/// canvas styling, default JSON template, and outgoing edge traversal.
class NodeRegistry {
  static const List<NodeTypeSpec> all = [
    NodeTypeSpec(
      type: 'message',
      label: '对话消息',
      shortLabel: '对话',
      category: NodeCategory.dialogue,
      icon: Icons.chat_bubble_outline_rounded,
      color: AppTheme.accentCyan,
    ),
    NodeTypeSpec(
      type: 'choice',
      label: '选择分叉 / 追逐限时',
      shortLabel: '分叉',
      category: NodeCategory.dialogue,
      icon: Icons.call_split_rounded,
      color: AppTheme.accentBlue,
    ),
    NodeTypeSpec(
      type: 'wait',
      label: '离线等待',
      shortLabel: '等待',
      category: NodeCategory.dialogue,
      icon: Icons.hourglass_bottom_rounded,
      color: Colors.amberAccent,
    ),
    NodeTypeSpec(
      type: 'media',
      label: 'CG / 图片',
      shortLabel: 'CG',
      category: NodeCategory.action,
      icon: Icons.photo_outlined,
      color: Color(0xFFBA68C8),
    ),
    NodeTypeSpec(
      type: 'audio',
      label: 'BGM / 音效控制',
      shortLabel: 'BGM',
      category: NodeCategory.action,
      icon: Icons.music_note_rounded,
      color: Color(0xFF4DD0E1),
    ),
    NodeTypeSpec(
      type: 'moment',
      label: '发布动态',
      shortLabel: '动态',
      category: NodeCategory.action,
      icon: Icons.auto_awesome_outlined,
      color: Color(0xFFFFB74D),
    ),
    NodeTypeSpec(
      type: 'dictionary',
      label: '词典词条解锁',
      shortLabel: '词典',
      category: NodeCategory.action,
      icon: Icons.bookmark_add_outlined,
      color: Color(0xFF4FC3F7),
    ),
    NodeTypeSpec(
      type: 'system_action',
      label: '系统提示 / 系统API',
      shortLabel: '系统API',
      category: NodeCategory.action,
      icon: Icons.notifications_active_outlined,
      color: Color(0xFFFF8A65),
    ),
    NodeTypeSpec(
      type: 'set_var',
      label: '变量操作',
      shortLabel: '变量',
      category: NodeCategory.logic,
      icon: Icons.data_object_rounded,
      color: Color(0xFF81C784),
    ),
    NodeTypeSpec(
      type: 'condition',
      label: '条件分支判断',
      shortLabel: '条件',
      category: NodeCategory.logic,
      icon: Icons.rule_rounded,
      color: Color(0xFF64B5F6),
    ),
    NodeTypeSpec(
      type: 'trace',
      label: '信号档案 / 跨章照应',
      shortLabel: '档案',
      category: NodeCategory.logic,
      icon: Icons.hub_outlined,
      color: Color(0xFF26A69A),
    ),
    NodeTypeSpec(
      type: 'ending',
      label: '结局节点',
      shortLabel: '结局',
      category: NodeCategory.logic,
      icon: Icons.flag_rounded,
      color: AppTheme.dangerRed,
    ),
  ];

  static final Map<String, NodeTypeSpec> _byType = {
    for (final s in all) s.type: s,
  };

  static NodeTypeSpec specOf(String type) {
    return _byType[type] ??
        NodeTypeSpec(
          type: type,
          label: type,
          shortLabel: type,
          category: NodeCategory.dialogue,
          icon: Icons.circle_outlined,
          color: AppTheme.textSecondary,
        );
  }

  static Map<String, dynamic> createDefaultJson(
    String type,
    String nodeId,
    int sourceLine,
  ) {
    final base = <String, dynamic>{
      'type': type,
      'sourceLine': sourceLine,
    };
    switch (type) {
      case 'message':
        return {
          ...base,
          'side': 'left',
          'speaker': 'miko',
          'speakerDisplay': 'Miko',
          'text': '新对话节点 $nodeId',
          'next': null,
        };
      case 'choice':
        return {
          ...base,
          'timeoutSec': 0,
          'timeoutNext': null,
          'options': <Map<String, dynamic>>[
            {'text': '选项 1', 'next': null},
            {'text': '选项 2', 'next': null},
          ],
        };
      case 'wait':
        return {
          ...base,
          'durationSec': 15,
          'label': '等待 15 秒',
          'next': null,
        };
      case 'media':
        return {
          ...base,
          'imageId': 'S1-01',
          'asset': 'assets/photo/S1-01.webp',
          'showInChat': true,
          'unlockGallery': true,
          'next': null,
        };
      case 'audio':
        return {
          ...base,
          'actionType': 'bgm_play',
          'actionParam': 'bgm',
          'next': null,
        };
      case 'moment':
        return {
          ...base,
          'text': 'Miko 发布了一条新动态～',
          'imageId': '',
          'asset': '',
          'next': null,
        };
      case 'dictionary':
        return {
          ...base,
          'term': '软件',
          'next': null,
        };
      case 'system_action':
        return {
          ...base,
          'actionType': 'notify',
          'actionParam': '检测到新的跨次元信号',
          'text': '系统提示：信号波动中',
          'next': null,
        };
      case 'set_var':
        return {
          ...base,
          'varName': 'has_key',
          'varOp': 'set',
          'varValue': true,
          'next': null,
        };
      case 'condition':
        return {
          ...base,
          'varName': 'has_key',
          'varOp': '==',
          'varValue': true,
          'trueNext': null,
          'falseNext': null,
        };
      case 'trace':
        return {
          ...base,
          'traceId': 'clue_sample',
          'traceTitle': '异常标记 · 蒙德里安文身',
          'traceCategory': 'clue',
          'traceMode': 'record',
          'text': '在垃圾箱偷拍到的方正色块文身，含义尚不明确。',
          'asset': '',
          'varName': '',
          'varValue': true,
          'next': null,
        };
      case 'ending':
        return {
          ...base,
          'endingType': 'BE',
          'title': '失联结局 (BE)',
          'next': null,
        };
      default:
        return {...base, 'next': null};
    }
  }

  static List<String> outgoingTargets(Map<String,dynamic> node) => rawTargets(node);

  static String summarizeNode(Map<String, dynamic> node) {
    final type = (node['type'] as String?) ?? 'message';
    switch (type) {
      case 'message':
        return (node['text'] as String?) ?? '';
      case 'wait':
        return '离线等待 ${node['durationSec'] ?? 0} 秒后上线';
      case 'media':
        return (node['mediaType'] as String?) == 'sticker'
            ? '发送表情包：${node['asset'] ?? node['imageId'] ?? ''}'
            : '发送并解锁 CG：${node['imageId'] ?? 'S1-01'}';
      case 'dictionary':
        return '解锁词典：${node['term'] ?? ''}';
      case 'audio':
        final act = (node['actionType'] as String?) ?? 'bgm_play';
        final param = (node['actionParam'] as String?) ?? '';
        return act == 'bgm_stop'
            ? '停止背景音乐'
            : (act == 'sfx' ? '播放音效：$param' : '切换 BGM：$param');
      case 'moment':
        return '动态：${node['text'] ?? ''}';
      case 'system_action':
        final act = (node['actionType'] as String?) ?? 'notify';
        final param = (node['actionParam'] as String?) ?? (node['text'] as String?) ?? '';
        return '[$act] $param';
      case 'set_var':
        return '${node['varName'] ?? 'var'} ${node['varOp'] ?? 'set'} ${node['varValue']}';
      case 'condition':
        return '若 ${node['varName'] ?? 'var'} ${node['varOp'] ?? '=='} ${node['varValue']}';
      case 'trace':
        final mode = (node['traceMode'] as String?) == 'echo' ? '跨章照应' : '归档线索';
        return '[$mode] ${node['traceTitle'] ?? node['traceId'] ?? '信号档案'}';
      case 'ending':
        return '${node['endingType'] ?? 'BE'} · ${node['title'] ?? '结局'}';
      default:
        return type;
    }
  }
}
