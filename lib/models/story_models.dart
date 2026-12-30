import '../story/graph/traversal.dart';

class ChapterMeta {
  final String id;
  final String title;
  final String subtitle;
  final int order;
  final bool isExtra;
  final String cover;
  final String storyFile;
  final int daysCount;
  final int nodeCount;
  final int choiceCount;
  final int waitCount;
  final int beCount;

  const ChapterMeta({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.order,
    required this.isExtra,
    required this.cover,
    required this.storyFile,
    required this.daysCount,
    required this.nodeCount,
    required this.choiceCount,
    required this.waitCount,
    required this.beCount,
  });

  factory ChapterMeta.fromJson(Map<String, dynamic> json) {
    final stats = (json['stats'] as Map<String, dynamic>?) ?? const {};
    return ChapterMeta(
      id: json['id'] as String,
      title: json['title'] as String,
      subtitle: (json['subtitle'] as String?) ?? '',
      order: (json['order'] as int?) ?? 0,
      isExtra: (json['isExtra'] as bool?) ?? false,
      cover: (json['cover'] as String?) ?? '',
      storyFile: json['storyFile'] as String,
      daysCount: (json['daysCount'] as int?) ?? 0,
      nodeCount: (stats['nodes'] as int?) ?? 0,
      choiceCount: (stats['choices'] as int?) ?? 0,
      waitCount: (stats['waits'] as int?) ?? 0,
      beCount: (stats['beEndings'] as int?) ?? 0,
    );
  }

  String get fullTitle => subtitle.isEmpty ? title : '$title · $subtitle';
}

class DayMarker {
  final int day;
  final String label;
  final String nodeId;

  const DayMarker({
    required this.day,
    required this.label,
    required this.nodeId,
  });

  factory DayMarker.fromJson(Map<String, dynamic> json) => DayMarker(
    day: (json['day'] as int?) ?? 1,
    label: (json['label'] as String?) ?? 'Day1',
    nodeId: json['nodeId'] as String,
  );
}

class ChoiceOption {
  final String text;
  final String? next;

  /// A fixed action received from a story website link. Empty for chat input.
  final String externalAction;
  final bool externalOnce;

  /// Optional sticker asset: when set, the player's reply is sent as a sticker.
  final String sticker;

  const ChoiceOption({
    required this.text,
    this.next,
    this.sticker = '',
    this.externalAction = '',
    this.externalOnce = false,
  });

  factory ChoiceOption.fromJson(Map<String, dynamic> json) => ChoiceOption(
    text: (json['text'] as String?) ?? '',
    next: json['next'] as String?,
    sticker: (json['sticker'] as String?) ?? '',
    externalAction: (json['externalAction'] as String?) ?? '',
    externalOnce: json['externalOnce'] == true,
  );
}

class StoryNode {
  final String id;
  final String type;
  final String? next;
  final String side;
  final String speaker;
  final String speakerDisplay;
  final String text;
  final int durationSec;
  final String label;
  final String imageId;
  final String asset;
  final bool showInChat;
  final bool unlockGallery;
  final String term;
  final String endingType;
  final String title;
  final List<ChoiceOption> options;
  final int sourceLine;
  // Extended blueprint fields (optional, 100% backwards-compatible)
  final int timeoutSec;
  final String? timeoutNext;
  final String varName;
  final String varOp;
  final dynamic varValue;
  final String? trueNext;
  final String? falseNext;
  final String actionType;
  final String actionParam;
  // Signal Trace / Memory Echo fields (optional, 100% backwards-compatible)
  final String traceId;
  final String traceTitle;
  final String traceCategory; // 'clue' | 'choice' | 'memory'
  final String traceMode; // 'record' | 'echo'
  // Rich presentation fields (optional, 100% backwards-compatible)
  final String mediaType; // 'image' | 'sticker'
  final String effect; // e.g. 'glitch_vanish'
  final String fallbackText; // e.g. '消息未送达'
  final String comment;

  const StoryNode({
    required this.id,
    required this.type,
    this.next,
    this.side = 'left',
    this.speaker = '',
    this.speakerDisplay = '',
    this.text = '',
    this.durationSec = 0,
    this.label = '',
    this.imageId = '',
    this.asset = '',
    this.showInChat = false,
    this.unlockGallery = false,
    this.term = '',
    this.endingType = '',
    this.title = '',
    this.options = const [],
    this.sourceLine = 0,
    this.timeoutSec = 0,
    this.timeoutNext,
    this.varName = '',
    this.varOp = '',
    this.varValue,
    this.trueNext,
    this.falseNext,
    this.actionType = '',
    this.actionParam = '',
    this.traceId = '',
    this.traceTitle = '',
    this.traceCategory = 'clue',
    this.traceMode = 'record',
    this.mediaType = '',
    this.effect = '',
    this.fallbackText = '',
    this.comment = '',
  });

  factory StoryNode.fromJson(String id, Map<String, dynamic> json) {
    final rawOpts = (json['options'] as List<dynamic>?) ?? const [];
    return StoryNode(
      id: id,
      type: json['type'] as String,
      next: json['next'] as String?,
      side: (json['side'] as String?) ?? 'left',
      speaker: (json['speaker'] as String?) ?? '',
      speakerDisplay: (json['speakerDisplay'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      label: (json['label'] as String?) ?? '',
      imageId: (json['imageId'] as String?) ?? '',
      asset: (json['asset'] as String?) ?? '',
      showInChat: (json['showInChat'] as bool?) ?? false,
      unlockGallery: (json['unlockGallery'] as bool?) ?? false,
      term: (json['term'] as String?) ?? '',
      endingType: (json['endingType'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      options: rawOpts
          .map((e) => ChoiceOption.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      sourceLine: (json['sourceLine'] as num?)?.toInt() ?? 0,
      timeoutSec: (json['timeoutSec'] as num?)?.toInt() ?? 0,
      timeoutNext: json['timeoutNext'] as String?,
      varName: (json['varName'] as String?) ?? '',
      varOp: (json['varOp'] as String?) ?? '',
      varValue: json['varValue'],
      trueNext: json['trueNext'] as String?,
      falseNext: json['falseNext'] as String?,
      actionType: (json['actionType'] as String?) ?? '',
      actionParam: (json['actionParam'] as String?) ?? '',
      traceId: (json['traceId'] as String?) ?? '',
      traceTitle: (json['traceTitle'] as String?) ?? '',
      traceCategory: (json['traceCategory'] as String?) ?? 'clue',
      traceMode: (json['traceMode'] as String?) ?? 'record',
      mediaType: (json['mediaType'] as String?) ?? '',
      effect: (json['effect'] as String?) ?? '',
      fallbackText: (json['fallbackText'] as String?) ?? '',
      comment: (json['comment'] as String?) ?? '',
    );
  }
}

class StoryGraph {
  final String id;
  final String title;
  final String subtitle;
  final bool isExtra;
  final String entryNode;
  final List<DayMarker> days;
  final Map<String, StoryNode> nodes;

  static final Expando<Set<String>> _survivableCache = Expando<Set<String>>();

  const StoryGraph({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isExtra,
    required this.entryNode,
    required this.days,
    required this.nodes,
  });

  /// All node IDs that can still reach a non-BE chapter completion.
  Set<String> get survivableNodeIds {
    final cached = _survivableCache[this];
    if (cached != null) return cached;

    final surv = reverseReachable<StoryNode>(
      nodes,
      targets: (node) => switch (node.type) {
        'ending' => const <String?>[],
        'choice' => [
          for (final option in node.options) option.next,
          node.timeoutNext,
        ],
        'condition' => [node.trueNext, node.falseNext],
        _ => [node.next],
      },
      isSuccess: (node) =>
          !const {'ending', 'choice', 'condition'}.contains(node.type) &&
          (node.next == null || node.next!.isEmpty),
    );
    _survivableCache[this] = surv;
    return surv;
  }

  bool isNodeSurvivable(String? nodeId) =>
      nodeId != null && survivableNodeIds.contains(nodeId);

  /// Finds the DayMarker covering [nodeId] (by sourceLine), or null if none.
  DayMarker? dayForNode(String? nodeId) {
    if (days.isEmpty) return null;
    if (nodeId == null) return days.first;
    final targetLine = nodes[nodeId]?.sourceLine ?? 0;
    if (targetLine <= 0) return days.first;
    DayMarker best = days.first;
    int bestLine = nodes[best.nodeId]?.sourceLine ?? 0;
    for (final d in days) {
      final dLine = nodes[d.nodeId]?.sourceLine ?? 0;
      if (dLine <= targetLine && dLine >= bestLine) {
        best = d;
        bestLine = dLine;
      }
    }
    return best;
  }

  factory StoryGraph.fromJson(Map<String, dynamic> json) {
    final rawNodes = (json['nodes'] as Map<String, dynamic>?) ?? const {};
    final parsedNodes = <String, StoryNode>{};
    for (final entry in rawNodes.entries) {
      parsedNodes[entry.key] = StoryNode.fromJson(
        entry.key,
        entry.value as Map<String, dynamic>,
      );
    }
    final rawDays = (json['days'] as List<dynamic>?) ?? const [];
    return StoryGraph(
      id: json['id'] as String,
      title: json['title'] as String,
      subtitle: (json['subtitle'] as String?) ?? '',
      isExtra: (json['isExtra'] as bool?) ?? false,
      entryNode: json['entryNode'] as String,
      days: rawDays
          .map((e) => DayMarker.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      nodes: parsedNodes,
    );
  }
}

class DictionaryEntry {
  final String id;
  final String term;
  final String chapterId;
  final String chapterName;
  final String definition;

  const DictionaryEntry({
    required this.id,
    required this.term,
    required this.chapterId,
    required this.chapterName,
    required this.definition,
  });

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) =>
      DictionaryEntry(
        id: (json['id'] as String?) ?? '',
        term: (json['term'] as String?) ?? '',
        chapterId: (json['chapterId'] as String?) ?? '',
        chapterName: (json['chapterName'] as String?) ?? '',
        definition: (json['definition'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'term': term,
    'chapterId': chapterId,
    'chapterName': chapterName,
    'definition': definition,
  };
}

class GalleryItem {
  final String id;
  final String category;
  final String? chapterId;
  final String asset;

  const GalleryItem({
    required this.id,
    required this.category,
    this.chapterId,
    required this.asset,
  });

  factory GalleryItem.fromJson(Map<String, dynamic> json) => GalleryItem(
    id: json['id'] as String,
    category: (json['category'] as String?) ?? 'story',
    chapterId: json['chapterId'] as String?,
    asset: json['asset'] as String,
  );
}
