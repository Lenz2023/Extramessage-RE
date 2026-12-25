import '../models/story_models.dart';
import '../story/capabilities/story_effects.dart';

/// Decoupled bridge interface so story action nodes can invoke system/game APIs
/// without tightly coupling node execution logic to GameController internals.
abstract class StoryRuntimeBridge {
  Map<String, dynamic> get storyVariables;
  Map<String, dynamic> get globalVariables;
  dynamic readVariable(String name);
  Future<void> writeVariable(String name, dynamic value);
  void emitSystemMessage(String nodeId, String text);
  void emitSystemBanner(String text);
  Future<void> triggerSystemNotification(String title, String body);
  Future<EffectResult> invokeStoryEffect(String id);
  Future<void> triggerSignalGlitchDrop();
  Future<void> controlAudio(String actionType, String param);
  Future<void> recordSignalTrace({
    required String nodeId,
    required String traceId,
    required String title,
    required String category,
    required String mode,
    required String text,
    required String asset,
  });
}

/// Pure, modular executor for extended blueprint nodes:
/// `set_var`, `condition`, `system_action`, `audio`, and `trace`.
class StoryNodeExecutor {
  static bool handles(String type) {
    return type == 'set_var' ||
        type == 'condition' ||
        type == 'system_action' ||
        type == 'audio' ||
        type == 'trace';
  }

  /// Executes the node and returns the next node ID to transition to.
  static Future<String?> execute(
    StoryNode node,
    StoryRuntimeBridge bridge, {
    bool Function()? isCurrent,
  }) async {
    switch (node.type) {
      case 'set_var':
        await _applyVarOp(bridge, node.varName, node.varOp, node.varValue);
        return node.next;

      case 'condition':
        final matched = _evalCondition(
          bridge,
          node.varName,
          node.varOp,
          node.varValue,
        );
        return matched ? node.trueNext : node.falseNext;

      case 'trace':
        if (node.varName.isNotEmpty) {
          await _applyVarOp(
            bridge,
            node.varName,
            node.varOp.isEmpty ? 'set' : node.varOp,
            node.varValue ?? true,
          );
        }
        if (isCurrent?.call() == false) return null;
        await bridge.recordSignalTrace(
          nodeId: node.id,
          traceId: node.traceId.isNotEmpty ? node.traceId : node.id,
          title: node.traceTitle.isNotEmpty ? node.traceTitle : '终端记录',
          category: node.traceCategory.isNotEmpty ? node.traceCategory : 'clue',
          mode: node.traceMode.isNotEmpty ? node.traceMode : 'record',
          text: node.text,
          asset: node.asset,
        );
        return node.next;

      case 'system_action':
        final act = node.actionType;
        final param = node.actionParam.isNotEmpty
            ? node.actionParam
            : node.text;
        final effect = StoryEffects.aliases[act];
        if (effect != null) {
          final result = await bridge.invokeStoryEffect(effect);
          if (result == EffectResult.cancelled || isCurrent?.call() == false) {
            return null;
          }
          // Existing pulse captions are dialogue even when haptics are off.
          if (act == 'vibrate' && param.isNotEmpty) {
            bridge.emitSystemMessage(node.id, param);
          }
        } else if (act == 'notify') {
          await bridge.triggerSystemNotification('异次元通讯', param);
          if (isCurrent?.call() == false) return null;
          if (node.text.isNotEmpty) {
            bridge.emitSystemMessage(node.id, node.text);
          }
        } else if (act == 'signal_drop') {
          await bridge.triggerSignalGlitchDrop();
        } else {
          // 'toast' or default system status prompt
          if (param.isNotEmpty) {
            bridge.emitSystemBanner(param);
            bridge.emitSystemMessage(node.id, param);
          }
        }
        return node.next;

      case 'audio':
        await bridge.controlAudio(node.actionType, node.actionParam);
        return node.next;

      default:
        return node.next;
    }
  }

  static Future<void> _applyVarOp(
    StoryRuntimeBridge bridge,
    String name,
    String op,
    dynamic value,
  ) async {
    if (name.isEmpty) return;
    if (op == 'add') {
      final rawCur = bridge.readVariable(name);
      final cur = (rawCur is num) ? rawCur : 0;
      final delta = (value is num) ? value : (num.tryParse('$value') ?? 1);
      await bridge.writeVariable(name, cur + delta);
    } else if (op == 'sub') {
      final rawCur = bridge.readVariable(name);
      final cur = (rawCur is num) ? rawCur : 0;
      final delta = (value is num) ? value : (num.tryParse('$value') ?? 1);
      await bridge.writeVariable(name, cur - delta);
    } else {
      await bridge.writeVariable(name, _coerceLiteral(value));
    }
  }

  static bool _evalCondition(
    StoryRuntimeBridge bridge,
    String name,
    String op,
    dynamic expected,
  ) {
    if (name.isEmpty) return false;
    final actual = bridge.readVariable(name);
    final target = _coerceLiteral(expected);
    switch (op) {
      case 'exists':
        return actual != null && actual != false;
      case '!=':
        return actual != target;
      case '>=':
        return (actual is num && target is num) && actual >= target;
      case '<=':
        return (actual is num && target is num) && actual <= target;
      case '>':
        return (actual is num && target is num) && actual > target;
      case '<':
        return (actual is num && target is num) && actual < target;
      case '==':
      default:
        return actual == target;
    }
  }

  static dynamic _coerceLiteral(dynamic raw) {
    if (raw is bool || raw is num) return raw;
    final s = '$raw'.trim().toLowerCase();
    if (s == 'true') return true;
    if (s == 'false') return false;
    final n = num.tryParse(s);
    if (n != null) return n;
    return raw;
  }
}
