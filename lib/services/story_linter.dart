import '../story/graph/traversal.dart';

enum LintSeverity { error, warning }

class StoryLintIssue {
  const StoryLintIssue({
    required this.nodeId,
    required this.severity,
    required this.title,
    required this.detail,
  });

  final String nodeId;
  final LintSeverity severity;
  final String title;
  final String detail;
}

class StoryLinter {
  static List<StoryLintIssue> lint(
    Map<String, dynamic> rawJson, {
    Set<String> customImageIds = const {},
  }) {
    final issues = <StoryLintIssue>[];
    final nodes = (rawJson['nodes'] as Map<String, dynamic>?) ?? const {};
    final entry = (rawJson['entryNode'] as String?) ?? 'n_0001';

    if (nodes.isEmpty) {
      issues.add(const StoryLintIssue(
        nodeId: '',
        severity: LintSeverity.error,
        title: '章节没有任何节点',
        detail: '当前章节节点列表为空，无法运行。',
      ));
      return issues;
    }

    if (!nodes.containsKey(entry)) {
      issues.add(StoryLintIssue(
        nodeId: nodes.keys.first,
        severity: LintSeverity.error,
        title: '入口节点不存在',
        detail: 'entryNode "$entry" 在节点表中找不到。',
      ));
    }

    // BFS 计算可达节点
    final reachable = <String>{};
    final queue = <String>[if (nodes.containsKey(entry)) entry];
    while (queue.isNotEmpty) {
      final curr = queue.removeAt(0);
      if (!reachable.add(curr)) continue;
      final node = nodes[curr];
      if (node is! Map<String, dynamic>) continue;
      for (final target in rawTargets(node)) {
        if (nodes.containsKey(target) && !reachable.contains(target)) {
          queue.add(target);
        }
      }
    }

    for (final mapEntry in nodes.entries) {
      final id = mapEntry.key;
      final node = mapEntry.value;
      if (node is! Map<String, dynamic>) continue;

      final type = (node['type'] as String?) ?? 'message';

      // 1. 断链检查
      void checkTarget(String? target, String portLabel) {
        if (target == null || target.trim().isEmpty) return;
        if (!nodes.containsKey(target.trim())) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.error,
            title: '悬空跳转 ($portLabel)',
            detail: '节点 $id 的 $portLabel 指向了不存在的节点 "$target"。',
          ));
        }
      }

      checkTarget(node['next'] as String?, 'next');
      checkTarget(node['timeoutNext'] as String?, '超时分支');
      checkTarget(node['trueNext'] as String?, 'True 分支');
      checkTarget(node['falseNext'] as String?, 'False 分支');

      if (type == 'choice') {
        final opts = (node['options'] as List<dynamic>?) ?? const [];
        if (opts.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.error,
            title: '选项节点缺少选项',
            detail: '节点 $id 为选项类型，但没有任何可选项。',
          ));
        } else {
          for (var i = 0; i < opts.length; i++) {
            final opt = opts[i];
            if (opt is! Map<String, dynamic>) continue;
            final optText = (opt['text'] as String?)?.trim() ?? '';
            if (optText.isEmpty) {
              issues.add(StoryLintIssue(
                nodeId: id,
                severity: LintSeverity.warning,
                title: '选项文案为空',
                detail: '节点 $id 的第 ${i + 1} 个选项没有填写文本。',
              ));
            }
            checkTarget(opt['next'] as String?, '选项 ${i + 1}');
          }
        }
        final timeoutSec = (node['timeoutSec'] as num?)?.toInt() ?? 0;
        final timeoutNext = (node['timeoutNext'] as String?)?.trim() ?? '';
        if (timeoutSec > 0 && timeoutNext.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '限时选项未配置超时分支',
            detail: '节点 $id 设置了 ${timeoutSec}s 倒计时，但未填写 timeoutNext。',
          ));
        }
      } else if (type == 'message') {
        final text = (node['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '对话内容为空',
            detail: '节点 $id 是对话节点，但内容为空。',
          ));
        }
      } else if (type == 'media') {
        final img = (node['imageId'] as String?)?.trim() ?? '';
        final asset = (node['asset'] as String?)?.trim() ?? '';
        final effectiveSrc = img.isNotEmpty ? img : asset;
        if (effectiveSrc.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '未指定图片素材',
            detail: '节点 $id 为发图/表情包节点，但未填写图片 ID 或素材路径。',
          ));
        } else if (effectiveSrc.startsWith('custom_img:')) {
          final customId = effectiveSrc.substring('custom_img:'.length);
          if (!customImageIds.contains(customId)) {
            issues.add(StoryLintIssue(
              nodeId: id,
              severity: LintSeverity.warning,
              title: '自定义图片素材缺失',
              detail: '节点 $id 引用的 "$effectiveSrc" 不在当前素材库中。',
            ));
          }
        }
      } else if (type == 'moment') {
        final text = (node['text'] as String?)?.trim() ?? '';
        final img = (node['imageId'] as String?)?.trim() ?? '';
        if (text.isEmpty && img.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '动态内容与配图均为空',
            detail: '节点 $id 为动态节点，建议至少填写文案或配图。',
          ));
        } else if (img.startsWith('custom_img:')) {
          final customId = img.substring('custom_img:'.length);
          if (!customImageIds.contains(customId)) {
            issues.add(StoryLintIssue(
              nodeId: id,
              severity: LintSeverity.warning,
              title: '动态配图素材缺失',
              detail: '节点 $id 引用的 "$img" 不在当前素材库中。',
            ));
          }
        }
      } else if (type == 'condition') {
        final varName = (node['varName'] as String?)?.trim() ?? '';
        if (varName.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.error,
            title: '条件判断缺少变量名',
            detail: '节点 $id 未填写判断变量名 (varName)。',
          ));
        }
        final t = (node['trueNext'] as String?)?.trim() ?? '';
        final f = (node['falseNext'] as String?)?.trim() ?? '';
        if (t.isEmpty && f.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '条件节点两个分支均为空',
            detail: '节点 $id 的 True / False 分支均未连接下一节点。',
          ));
        }
      } else if (type == 'set_var') {
        final varName = (node['varName'] as String?)?.trim() ?? '';
        if (varName.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.error,
            title: '变量赋值缺少变量名',
            detail: '节点 $id 未填写变量名 (varName)。',
          ));
        }
      } else if (type == 'trace') {
        final traceId = (node['traceId'] as String?)?.trim() ?? '';
        final traceTitle = (node['traceTitle'] as String?)?.trim() ?? '';
        if (traceId.isEmpty || traceTitle.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '信号档案信息不完整',
            detail: '节点 $id 建议同时填写档案 ID 与标题。',
          ));
        }
      } else if (type == 'dictionary') {
        final term = (node['term'] as String?)?.trim() ?? '';
        if (term.isEmpty) {
          issues.add(StoryLintIssue(
            nodeId: id,
            severity: LintSeverity.warning,
            title: '词典节点未填写词条名',
            detail: '节点 $id 为词典解锁节点，但未填写 term 词条名。',
          ));
        }
      }

      // 2. 孤立节点检查
      if (nodes.containsKey(entry) && !reachable.contains(id)) {
        issues.add(StoryLintIssue(
          nodeId: id,
          severity: LintSeverity.warning,
          title: '孤立节点（无法从起点到达）',
          detail: '从入口节点 $entry 出发无法走到 $id，请检查是否漏连线。',
        ));
      }
    }

    issues.sort((a, b) {
      if (a.severity != b.severity) {
        return a.severity == LintSeverity.error ? -1 : 1;
      }
      return a.nodeId.compareTo(b.nodeId);
    });
    return issues;
  }
}
