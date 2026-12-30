import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../models/story_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';

enum _BlockKind { day, choice, condition, be, te, ne, seq }

enum _EdgeKind { normal, choice, condTrue, condFalse, timeout, be }

enum _NodeCategoryFilter { all, be, cg, choice, condition }

class _RawEdge {
  final String to;
  final _EdgeKind kind;
  final String label;
  final int? optIndex;

  const _RawEdge({
    required this.to,
    required this.kind,
    this.label = '',
    this.optIndex,
  });
}

class _DagEdge {
  final String fromBlock;
  final String toBlock;
  final String toNodeId;
  final _EdgeKind kind;
  final String label;
  final int? optIndex;
  final bool isBackEdge;

  const _DagEdge({
    required this.fromBlock,
    required this.toBlock,
    required this.toNodeId,
    required this.kind,
    required this.label,
    this.optIndex,
    this.isBackEdge = false,
  });

  _DagEdge copyWith({bool? isBackEdge, _EdgeKind? kind}) => _DagEdge(
    fromBlock: fromBlock,
    toBlock: toBlock,
    toNodeId: toNodeId,
    kind: kind ?? this.kind,
    label: label,
    optIndex: optIndex,
    isBackEdge: isBackEdge ?? this.isBackEdge,
  );
}

class _LaidOutEdge {
  final _DagEdge edge;
  final Path path;
  final Path? dashedPath;
  final Path arrowPath;
  final Rect bounds;
  final Offset? pillCenter;

  const _LaidOutEdge({
    required this.edge,
    required this.path,
    required this.dashedPath,
    required this.arrowPath,
    required this.bounds,
    required this.pillCenter,
  });
}

class _PreviewLine {
  final String tag;
  final Color tagColor;
  final String text;

  const _PreviewLine({
    required this.tag,
    required this.tagColor,
    required this.text,
  });
}

class _DagBlock {
  final String id;
  final String entryId;
  final String exitId;
  final _BlockKind kind;
  final int dayIndex;
  final String dayLabel;
  final List<String> nodeIds;
  final int rawInDeg;
  final List<String> preds;
  final List<_DagEdge> edgesOut;
  final List<String> cgTags;
  final bool hasMoment;
  final bool hasBeOutcome;
  final String headerTitle;
  final List<_PreviewLine> previewLines;
  final String searchBlob;

  const _DagBlock({
    required this.id,
    required this.entryId,
    required this.exitId,
    required this.kind,
    required this.dayIndex,
    required this.dayLabel,
    required this.nodeIds,
    required this.rawInDeg,
    required this.preds,
    required this.edgesOut,
    required this.cgTags,
    required this.hasMoment,
    required this.hasBeOutcome,
    required this.headerTitle,
    required this.previewLines,
    required this.searchBlob,
  });

  bool get isMergePoint => preds.length > 1 || rawInDeg > 1;
  bool get hasCg => cgTags.isNotEmpty;
}

class _DayInfo {
  final int index;
  final String label;
  final String startNodeId;
  final int blockCount;
  final int choiceCount;
  final int beCount;
  final int cgCount;

  const _DayInfo({
    required this.index,
    required this.label,
    required this.startNodeId,
    required this.blockCount,
    required this.choiceCount,
    required this.beCount,
    required this.cgCount,
  });
}

class _StoryDagData {
  final List<_DayInfo> days;
  final List<_DagBlock> blocks;
  final Map<String, _DagBlock> blockById;
  final Map<String, String> nodeToBlock;
  final Map<String, String?> parentMap;
  final int totalChoices;
  final int totalBes;
  final int totalCgs;
  final int totalConditions;

  const _StoryDagData({
    required this.days,
    required this.blocks,
    required this.blockById,
    required this.nodeToBlock,
    required this.parentMap,
    required this.totalChoices,
    required this.totalBes,
    required this.totalCgs,
    required this.totalConditions,
  });

  /// Lazily build up to 2 preceding dialogue lines only when jumping to a block.
  List<ChatMessage> buildContextPreview(StoryGraph story, String entryId) {
    final nodes = story.nodes;
    final msgs = <ChatMessage>[];
    var cur = parentMap[entryId];
    int steps = 0;
    while (cur != null && msgs.length < 2 && steps < 12) {
      final n = nodes[cur];
      if (n != null &&
          n.type == 'message' &&
          n.side != 'system' &&
          n.text.isNotEmpty) {
        msgs.add(
          ChatMessage(
            id: 'ctx_${n.id}',
            kind: n.side == 'right'
                ? ChatMessageKind.right
                : ChatMessageKind.left,
            speaker: n.speaker,
            speakerDisplay: n.speakerDisplay,
            text: n.text,
            timestampMs: 0,
          ),
        );
      }
      cur = parentMap[cur];
      steps++;
    }
    return msgs.reversed.toList(growable: false);
  }
}

class _LaidOutGraph {
  final List<_DagBlock> blocks;
  final List<_DagBlock> blocksByTop;
  final List<double> blockTops;
  final double maxBlockHeight;
  final Map<String, Rect> rects;
  final List<_LaidOutEdge> edges;
  final List<_LaidOutEdge> labeledEdges;
  final Size canvasSize;

  const _LaidOutGraph({
    required this.blocks,
    required this.blocksByTop,
    required this.blockTops,
    required this.maxBlockHeight,
    required this.rects,
    required this.edges,
    required this.labeledEdges,
    required this.canvasSize,
  });
}

class _CachedStoryTree {
  final StoryGraph story;
  final _StoryDagData dag;
  final Map<int, _LaidOutGraph> layoutsByDay = {};

  _CachedStoryTree({required this.story, required this.dag});

  _LaidOutGraph layoutForDay(int dayFilter) {
    return layoutsByDay.putIfAbsent(
      dayFilter,
      () => _DagLayouter.layout(dag, dayFilter),
    );
  }
}

class _StoryDagBuilder {
  final StoryGraph story;

  _StoryDagBuilder(this.story);

  static const _standaloneTypes = {'choice', 'condition', 'ending', 'day_marker'};

  List<_RawEdge> _outEdges(StoryNode node) {
    final nodes = story.nodes;
    final out = <_RawEdge>[];
    if (node.type == 'choice') {
      for (int i = 0; i < node.options.length; i++) {
        final opt = node.options[i];
        final to = opt.next;
        if (to != null && to.isNotEmpty && nodes.containsKey(to)) {
          final short = opt.text.length > 14
              ? '${opt.text.substring(0, 14)}…'
              : opt.text;
          out.add(
            _RawEdge(
              to: to,
              kind: _EdgeKind.choice,
              label: '${i + 1}. $short',
              optIndex: i,
            ),
          );
        }
      }
      final tNext = node.timeoutNext;
      if (tNext != null && tNext.isNotEmpty && nodes.containsKey(tNext)) {
        out.add(
          _RawEdge(
            to: tNext,
            kind: _EdgeKind.timeout,
            label: '⏱ 超时 ${node.timeoutSec}s',
          ),
        );
      }
    } else if (node.type == 'condition') {
      if (node.trueNext != null &&
          node.trueNext!.isNotEmpty &&
          nodes.containsKey(node.trueNext)) {
        out.add(
          _RawEdge(to: node.trueNext!, kind: _EdgeKind.condTrue, label: '成立'),
        );
      }
      if (node.falseNext != null &&
          node.falseNext!.isNotEmpty &&
          nodes.containsKey(node.falseNext)) {
        out.add(
          _RawEdge(
            to: node.falseNext!,
            kind: _EdgeKind.condFalse,
            label: '不成立',
          ),
        );
      }
    } else if (node.next != null &&
        node.next!.isNotEmpty &&
        nodes.containsKey(node.next)) {
      out.add(_RawEdge(to: node.next!, kind: _EdgeKind.normal));
    }
    return out;
  }

  bool _isTerminalNonEnding(StoryNode node) {
    return (node.next == null || node.next!.isEmpty) &&
        node.type != 'choice' &&
        node.type != 'condition' &&
        node.type != 'ending';
  }

  _StoryDagData build() {
    final nodes = story.nodes;
    final entry = story.entryNode;
    final dayStarts = story.days.isNotEmpty
        ? story.days
              .map((d) => (label: d.label, nodeId: d.nodeId))
              .toList(growable: false)
        : [(label: story.title, nodeId: entry)];
    final dayStartToIdx = <String, int>{
      for (int i = 0; i < dayStarts.length; i++) dayStarts[i].nodeId: i,
    };

    // 1. BFS reachability, day assignment, and shortest-path parent
    final reachable = <String>{};
    final reachableOrder = <String>[];
    final nodeDayIdx = <String, int>{};
    final parentMap = <String, String?>{entry: null};
    final outCache = <String, List<_RawEdge>>{};
    final q = Queue<({String id, int dayIdx})>();
    if (nodes.containsKey(entry)) {
      q.add((id: entry, dayIdx: dayStartToIdx[entry] ?? 0));
    }
    while (q.isNotEmpty) {
      final cur = q.removeFirst();
      final node = nodes[cur.id];
      if (node == null) continue;
      final dIdx = dayStartToIdx[cur.id] ?? cur.dayIdx;
      nodeDayIdx.putIfAbsent(cur.id, () => dIdx);
      if (!reachable.add(cur.id)) continue;
      reachableOrder.add(cur.id);
      final outs = _outEdges(node);
      outCache[cur.id] = outs;
      for (final e in outs) {
        if (!reachable.contains(e.to)) {
          parentMap.putIfAbsent(e.to, () => cur.id);
          q.add((id: e.to, dayIdx: dIdx));
        }
      }
    }

    // 2. Compute in-degree on reachable subgraph
    final inDeg = <String, int>{for (final id in reachable) id: 0};
    for (final id in reachableOrder) {
      final outs = outCache[id] ?? const <_RawEdge>[];
      if (outs.length == 1) {
        final t = outs[0].to;
        if (reachable.contains(t)) {
          inDeg[t] = (inDeg[t] ?? 0) + 1;
        }
      } else if (outs.length > 1) {
        final seenTargets = <String>{};
        for (final e in outs) {
          if (reachable.contains(e.to) && seenTargets.add(e.to)) {
            inDeg[e.to] = (inDeg[e.to] ?? 0) + 1;
          }
        }
      }
    }

    // 3. Identify basic-block start nodes (mirroring review_tool/graph.html)
    final blockStarts = <String>{if (reachable.contains(entry)) entry};
    for (final id in reachableOrder) {
      final n = nodes[id]!;
      final outs = outCache[id] ?? const <_RawEdge>[];
      if ((inDeg[id] ?? 0) > 1 ||
          _standaloneTypes.contains(n.type) ||
          _isTerminalNonEnding(n) ||
          dayStartToIdx.containsKey(id)) {
        blockStarts.add(id);
      }
      if (_standaloneTypes.contains(n.type) || outs.length != 1) {
        for (final e in outs) {
          blockStarts.add(e.to);
        }
      }
    }

    // 4. Chain linear nodes into basic blocks (max 14 nodes per block)
    final rawBlocks = <({
      String id,
      List<String> chain,
      _BlockKind kind,
      int dayIdx,
      List<_RawEdge> rawOut,
    })>[];
    final nodeToBlock = <String, String>{};
    final processedStarts = <String>{};

    for (int i = 0; i < reachableOrder.length; i++) {
      final startId = reachableOrder[i];
      if (!blockStarts.contains(startId) || !processedStarts.add(startId)) {
        continue;
      }
      final n0 = nodes[startId]!;
      final dIdx = nodeDayIdx[startId] ?? 0;
      final chain = <String>[startId];
      var cur = startId;

      if (!_standaloneTypes.contains(n0.type) && !_isTerminalNonEnding(n0)) {
        while (true) {
          final outs = outCache[cur] ?? const <_RawEdge>[];
          if (outs.length != 1) break;
          final nxt = outs[0].to;
          if (!reachable.contains(nxt) ||
              blockStarts.contains(nxt) ||
              (nodeDayIdx[nxt] ?? dIdx) != dIdx ||
              chain.contains(nxt)) {
            break;
          }
          chain.add(nxt);
          cur = nxt;
          if (chain.length >= 14) {
            final afterOuts = outCache[cur] ?? const <_RawEdge>[];
            if (afterOuts.length == 1) {
              blockStarts.add(afterOuts[0].to);
            }
            break;
          }
        }
      }

      final lastId = chain.last;
      final lastNode = nodes[lastId]!;
      var kind = _BlockKind.seq;
      if (n0.type == 'choice') {
        kind = _BlockKind.choice;
      } else if (n0.type == 'condition') {
        kind = _BlockKind.condition;
      } else if (n0.type == 'day_marker') {
        kind = _BlockKind.day;
      } else if (n0.type == 'ending') {
        kind = _BlockKind.be;
      } else if (_isTerminalNonEnding(lastNode)) {
        kind = _BlockKind.te;
      }
      for (final cid in chain) {
        final txt = nodes[cid]?.text ?? '';
        if (txt.contains('挂彩惨胜 (NE)')) {
          kind = _BlockKind.ne;
        } else if (txt.contains('完美脱身 (TE)')) {
          kind = _BlockKind.te;
        }
      }

      rawBlocks.add((
        id: startId,
        chain: chain,
        kind: kind,
        dayIdx: dIdx,
        rawOut: outCache[lastId] ?? const <_RawEdge>[],
      ));
      for (final cid in chain) {
        nodeToBlock[cid] = startId;
      }
    }

    final kindById = <String, _BlockKind>{
      for (final b in rawBlocks) b.id: b.kind,
    };
    final predsById = <String, List<String>>{
      for (final b in rawBlocks) b.id: <String>[],
    };
    final predSetsById = <String, Set<String>>{
      for (final b in rawBlocks) b.id: <String>{},
    };
    final edgesById = <String, List<_DagEdge>>{};

    for (final rb in rawBlocks) {
      final mapped = <_DagEdge>[];
      for (final e in rb.rawOut) {
        final toBlk = nodeToBlock[e.to];
        if (toBlk == null || !kindById.containsKey(toBlk)) continue;
        final edgeKind =
            kindById[toBlk] == _BlockKind.be ? _EdgeKind.be : e.kind;
        mapped.add(
          _DagEdge(
            fromBlock: rb.id,
            toBlock: toBlk,
            toNodeId: e.to,
            kind: edgeKind,
            label: e.label,
            optIndex: e.optIndex,
          ),
        );
        if (predSetsById[toBlk]!.add(rb.id)) {
          predsById[toBlk]!.add(rb.id);
        }
      }
      edgesById[rb.id] = mapped;
    }

    final blocks = <_DagBlock>[];
    final blockById = <String, _DagBlock>{};
    final dayBlockCounts = List<int>.filled(dayStarts.length, 0);
    final dayChoiceCounts = List<int>.filled(dayStarts.length, 0);
    final dayBeCounts = List<int>.filled(dayStarts.length, 0);
    final dayCgCounts = List<int>.filled(dayStarts.length, 0);
    int totalChoices = 0;
    int totalBes = 0;
    int totalCgs = 0;
    int totalConditions = 0;

    for (final rb in rawBlocks) {
      final n0 = nodes[rb.id]!;
      final dIdx = rb.dayIdx.clamp(0, dayStarts.length - 1);
      final dayLabel = dayStarts[dIdx].label;
      final outs = edgesById[rb.id] ?? const <_DagEdge>[];

      final cgTags = <String>[];
      bool hasMoment = false;
      final searchBuf = StringBuffer()
        ..write(rb.id)
        ..write(' ')
        ..write(rb.chain.last)
        ..write(' ')
        ..write(dayLabel);
      final previews = <_PreviewLine>[];

      for (final cid in rb.chain) {
        final n = nodes[cid]!;
        searchBuf
          ..write(' ')
          ..write(cid);
        if (n.text.isNotEmpty) {
          searchBuf
            ..write(' ')
            ..write(n.text);
        }
        if (n.title.isNotEmpty) {
          searchBuf
            ..write(' ')
            ..write(n.title);
        }
        if (n.comment.isNotEmpty) {
          searchBuf
            ..write(' ')
            ..write(n.comment);
        }
        if (n.imageId.isNotEmpty) {
          searchBuf
            ..write(' ')
            ..write(n.imageId);
        }
        if ((n.type == 'media' || n.type == 'moment') &&
            n.imageId.isNotEmpty &&
            !cgTags.contains(n.imageId)) {
          cgTags.add(n.imageId);
        }
        if (n.type == 'moment') hasMoment = true;
      }

      String headerTitle = rb.id;
      if (rb.kind == _BlockKind.day) {
        headerTitle = n0.label.isNotEmpty ? n0.label : dayLabel;
      } else if (rb.kind == _BlockKind.choice) {
        headerTitle = '玩家选项 (${n0.options.length})';
        for (int i = 0; i < n0.options.length; i++) {
          final opt = n0.options[i];
          searchBuf
            ..write(' ')
            ..write(opt.text);
          previews.add(
            _PreviewLine(
              tag: '${i + 1}',
              tagColor: const Color(0xFF3B82F6),
              text: opt.text,
            ),
          );
        }
        if (n0.timeoutNext != null && n0.timeoutNext!.isNotEmpty) {
          previews.add(
            _PreviewLine(
              tag: '⏱',
              tagColor: const Color(0xFFF97316),
              text: '超时 ${n0.timeoutSec}s → ${n0.timeoutNext}',
            ),
          );
        }
      } else if (rb.kind == _BlockKind.condition) {
        headerTitle = '条件判断';
        final expr = '${n0.varName} ${n0.varOp} ${n0.varValue}';
        searchBuf
          ..write(' ')
          ..write(expr);
        previews.add(
          _PreviewLine(
            tag: '◇',
            tagColor: const Color(0xFF06B6D4),
            text: n0.comment.isNotEmpty ? n0.comment : expr,
          ),
        );
      } else if (rb.kind == _BlockKind.be) {
        headerTitle = n0.title.isNotEmpty ? n0.title : 'Bad Ending';
        previews.add(
          _PreviewLine(
            tag: 'BE',
            tagColor: const Color(0xFFEF4444),
            text: headerTitle,
          ),
        );
      } else {
        for (final cid in rb.chain) {
          final n = nodes[cid]!;
          if (n.type == 'media' || n.type == 'moment') {
            previews.add(
              _PreviewLine(
                tag: n.type == 'moment' ? '动态' : 'CG',
                tagColor: const Color(0xFF22D3EE),
                text:
                    '${n.imageId.isNotEmpty ? n.imageId : n.asset}${n.text.isNotEmpty ? ' · ${n.text}' : ''}',
              ),
            );
          } else if (n.type == 'message' && n.text.isNotEmpty) {
            final isSys = n.side == 'system' || n.speaker == 'system';
            final isPlayer = n.side == 'right' || n.speaker == 'player';
            previews.add(
              _PreviewLine(
                tag: isSys
                    ? '系统'
                    : (isPlayer
                          ? '我'
                          : (n.speakerDisplay.isNotEmpty
                                ? n.speakerDisplay
                                : 'Miko')),
                tagColor: isSys
                    ? const Color(0xFF94A3B8)
                    : (isPlayer
                          ? const Color(0xFF34D399)
                          : const Color(0xFF60A5FA)),
                text: n.text,
              ),
            );
          } else if (n.type == 'trace' && n.traceTitle.isNotEmpty) {
            previews.add(
              _PreviewLine(
                tag: '线索',
                tagColor: const Color(0xFFF59E0B),
                text: n.traceTitle,
              ),
            );
          } else if (n.type == 'wait') {
            previews.add(
              _PreviewLine(
                tag: '等待',
                tagColor: const Color(0xFF94A3B8),
                text: n.label.isNotEmpty ? n.label : '${n.durationSec}s',
              ),
            );
          }
        }
        if (previews.length > 3) {
          _PreviewLine? firstCg;
          for (final p in previews) {
            if (p.tag == 'CG' || p.tag == '动态') {
              firstCg = p;
              break;
            }
          }
          final compact = <_PreviewLine>[
            previews.first,
            if (firstCg != null && firstCg != previews.first) firstCg,
            if (previews.last != previews.first &&
                (firstCg == null || previews.last != firstCg))
              previews.last,
          ];
          previews
            ..clear()
            ..addAll(compact.take(3));
        }
        if (previews.isEmpty) {
          previews.add(
            _PreviewLine(
              tag: n0.type,
              tagColor: const Color(0xFF94A3B8),
              text: rb.chain.length > 1 ? '${rb.chain.length} 个内部节点' : rb.id,
            ),
          );
        }
        headerTitle = rb.chain.length > 1
            ? '${rb.id} → ${rb.chain.last}'
            : rb.id;
      }

      final hasBeOutcome =
          rb.kind == _BlockKind.be || outs.any((e) => e.kind == _EdgeKind.be);

      dayBlockCounts[dIdx]++;
      if (rb.kind == _BlockKind.choice) {
        dayChoiceCounts[dIdx]++;
        totalChoices++;
      }
      if (rb.kind == _BlockKind.condition) {
        totalConditions++;
      }
      if (rb.kind == _BlockKind.be) {
        dayBeCounts[dIdx]++;
        totalBes++;
      }
      if (cgTags.isNotEmpty) {
        dayCgCounts[dIdx]++;
        totalCgs++;
      }

      final blk = _DagBlock(
        id: rb.id,
        entryId: rb.id,
        exitId: rb.chain.last,
        kind: rb.kind,
        dayIndex: dIdx,
        dayLabel: dayLabel,
        nodeIds: rb.chain,
        rawInDeg: inDeg[rb.id] ?? 0,
        preds: predsById[rb.id] ?? const [],
        edgesOut: outs,
        cgTags: cgTags,
        hasMoment: hasMoment,
        hasBeOutcome: hasBeOutcome,
        headerTitle: headerTitle,
        previewLines: previews,
        searchBlob: searchBuf.toString().toLowerCase(),
      );
      blocks.add(blk);
      blockById[blk.id] = blk;
    }

    final days = List.generate(
      dayStarts.length,
      (i) => _DayInfo(
        index: i,
        label: dayStarts[i].label,
        startNodeId: dayStarts[i].nodeId,
        blockCount: dayBlockCounts[i],
        choiceCount: dayChoiceCounts[i],
        beCount: dayBeCounts[i],
        cgCount: dayCgCounts[i],
      ),
    );

    return _StoryDagData(
      days: days,
      blocks: blocks,
      blockById: blockById,
      nodeToBlock: nodeToBlock,
      parentMap: parentMap,
      totalChoices: totalChoices,
      totalBes: totalBes,
      totalCgs: totalCgs,
      totalConditions: totalConditions,
    );
  }
}

/// Sugiyama layered DAG layout matching review_tool/graph.html, with precomputed
/// edge curves, analytical dashed paths, arrowheads, and bounding boxes for
/// O(visible) rendering.
class _DagLayouter {
  static const double _hGap = 40;
  static const double _vGap = 62;

  static Size _cardSize(_DagBlock blk) {
    final double w =
        (blk.kind == _BlockKind.choice || blk.kind == _BlockKind.condition)
            ? 266
            : 244;
    if (blk.kind == _BlockKind.day) return Size(w, 64);
    if (blk.kind == _BlockKind.be) return Size(w, 74);
    if (blk.kind == _BlockKind.condition) return Size(w, 98);
    if (blk.kind == _BlockKind.choice) {
      final rows = blk.previewLines.length.clamp(1, 5);
      return Size(w, 42 + rows * 28.0 + 12);
    }
    final rows = blk.previewLines.length.clamp(1, 3);
    return Size(w, 40 + rows * 24.0 + 14);
  }

  /// Fast analytical dashed path for a cubic Bézier curve (avoids expensive
  /// `Path.computeMetrics()` + `extractPath()` tessellation).
  static Path _buildDashedCubic(
    Offset p0,
    Offset c1,
    Offset c2,
    Offset p3,
  ) {
    const double dashLen = 6.0;
    const double gapLen = 4.0;
    final approxLen =
        (c1 - p0).distance + (c2 - c1).distance + (p3 - c2).distance;
    final samples = (approxLen / 4.5).round().clamp(12, 56);

    final out = Path();
    var prev = p0;
    bool drawing = true;
    double phase = 0.0;

    for (int i = 1; i <= samples; i++) {
      final t = i / samples;
      final mt = 1.0 - t;
      final mt2 = mt * mt;
      final t2 = t * t;
      final x =
          mt2 * mt * p0.dx +
          3 * mt2 * t * c1.dx +
          3 * mt * t2 * c2.dx +
          t2 * t * p3.dx;
      final y =
          mt2 * mt * p0.dy +
          3 * mt2 * t * c1.dy +
          3 * mt * t2 * c2.dy +
          t2 * t * p3.dy;
      final cur = Offset(x, y);

      var segStart = prev;
      var rem = (cur - prev).distance;
      if (rem > 0.001) {
        final ux = (cur.dx - prev.dx) / rem;
        final uy = (cur.dy - prev.dy) / rem;
        while (rem > 0.001) {
          final limit = drawing ? dashLen : gapLen;
          final need = limit - phase;
          final step = math.min(rem, need);
          final segEnd = Offset(
            segStart.dx + ux * step,
            segStart.dy + uy * step,
          );
          if (drawing) {
            out
              ..moveTo(segStart.dx, segStart.dy)
              ..lineTo(segEnd.dx, segEnd.dy);
          }
          segStart = segEnd;
          rem -= step;
          phase += step;
          if (phase >= limit - 0.001) {
            drawing = !drawing;
            phase = 0.0;
          }
        }
      }
      prev = cur;
    }
    return out;
  }

  static _LaidOutGraph layout(_StoryDagData data, int dayFilter) {
    final visible = dayFilter < 0
        ? data.blocks
        : data.blocks
              .where((b) => b.dayIndex == dayFilter)
              .toList(growable: false);
    if (visible.isEmpty) {
      return const _LaidOutGraph(
        blocks: [],
        blocksByTop: [],
        blockTops: [],
        maxBlockHeight: 0,
        rects: {},
        edges: [],
        labeledEdges: [],
        canvasSize: Size(800, 600),
      );
    }

    final visSet = {for (final b in visible) b.id};
    final adj = <String, List<String>>{for (final b in visible) b.id: []};
    final adjSet = <String, Set<String>>{for (final b in visible) b.id: {}};
    final rev = <String, List<String>>{for (final b in visible) b.id: []};
    final backEdges = <String>{};
    final color = <String, int>{}; // 0 unvisited, 1 visiting, 2 done

    void dfs(String u) {
      color[u] = 1;
      final blk = data.blockById[u];
      if (blk != null) {
        for (final e in blk.edgesOut) {
          final v = e.toBlock;
          if (!visSet.contains(v)) continue;
          if (color[v] == 1) {
            backEdges.add('$u->$v');
          } else {
            if (adjSet[u]!.add(v)) {
              adj[u]!.add(v);
              rev[v]!.add(u);
            }
            if ((color[v] ?? 0) == 0) dfs(v);
          }
        }
      }
      color[u] = 2;
    }

    for (final b in visible) {
      bool hasVisPred = false;
      for (final p in b.preds) {
        if (visSet.contains(p)) {
          hasVisPred = true;
          break;
        }
      }
      if (!hasVisPred && (color[b.id] ?? 0) == 0) {
        dfs(b.id);
      }
    }
    for (final b in visible) {
      if ((color[b.id] ?? 0) == 0) dfs(b.id);
    }

    // Longest-path layering
    final rank = <String, int>{for (final b in visible) b.id: 0};
    final indegDag = <String, int>{
      for (final b in visible) b.id: rev[b.id]!.length,
    };
    final topoQ = Queue<String>();
    for (final b in visible) {
      if (indegDag[b.id] == 0) topoQ.add(b.id);
    }
    while (topoQ.isNotEmpty) {
      final u = topoQ.removeFirst();
      final ru = rank[u]!;
      for (final v in adj[u]!) {
        if (ru + 1 > rank[v]!) rank[v] = ru + 1;
        final nextIn = indegDag[v]! - 1;
        indegDag[v] = nextIn;
        if (nextIn == 0) topoQ.add(v);
      }
    }

    int maxRank = 0;
    final layers = <int, List<String>>{};
    for (final b in visible) {
      final r = rank[b.id] ?? 0;
      if (r > maxRank) maxRank = r;
      (layers[r] ??= []).add(b.id);
    }

    // 4-pass barycenter crossing reduction (precomputed scores per layer)
    final posInLayer = <String, int>{};
    void updatePos(int r) {
      final arr = layers[r];
      if (arr == null) return;
      for (int i = 0; i < arr.length; i++) {
        posInLayer[arr[i]] = i;
      }
    }

    for (int r = 0; r <= maxRank; r++) {
      updatePos(r);
    }
    final scores = <String, double>{};
    for (int iter = 0; iter < 4; iter++) {
      for (int r = 1; r <= maxRank; r++) {
        final arr = layers[r];
        if (arr == null || arr.length <= 1) continue;
        for (final id in arr) {
          final ps = rev[id]!;
          if (ps.isEmpty) {
            scores[id] = (posInLayer[id] ?? 0).toDouble();
          } else {
            double sum = 0;
            for (final p in ps) {
              sum += posInLayer[p] ?? 0;
            }
            scores[id] = sum / ps.length;
          }
        }
        arr.sort((a, b) => scores[a]!.compareTo(scores[b]!));
        updatePos(r);
      }
      for (int r = maxRank - 1; r >= 0; r--) {
        final arr = layers[r];
        if (arr == null || arr.length <= 1) continue;
        for (final id in arr) {
          final cs = adj[id]!;
          if (cs.isEmpty) {
            scores[id] = (posInLayer[id] ?? 0).toDouble();
          } else {
            double sum = 0;
            for (final c in cs) {
              sum += posInLayer[c] ?? 0;
            }
            scores[id] = sum / cs.length;
          }
        }
        arr.sort((a, b) => scores[a]!.compareTo(scores[b]!));
        updatePos(r);
      }
    }

    // Symmetric coordinate placement
    final dims = <String, Size>{
      for (final b in visible) b.id: _cardSize(b),
    };
    final rects = <String, Rect>{};
    const double spineX = 680;
    double curY = 48;

    for (int r = 0; r <= maxRank; r++) {
      final arr = layers[r];
      if (arr == null || arr.isEmpty) continue;
      double totalW = _hGap * (arr.length - 1);
      double sumCx = 0;
      for (final id in arr) {
        totalW += dims[id]!.width;
        final ps = rev[id]!;
        double pSum = 0;
        int pCount = 0;
        for (final p in ps) {
          final pr = rects[p];
          if (pr != null) {
            pSum += pr.center.dx;
            pCount++;
          }
        }
        sumCx += pCount == 0 ? spineX : (pSum / pCount);
      }
      final groupCenter = sumCx / arr.length;
      double cursorX = groupCenter - totalW / 2;
      double maxH = 0;
      for (final id in arr) {
        final sz = dims[id]!;
        if (sz.height > maxH) maxH = sz.height;
        rects[id] = Rect.fromLTWH(cursorX, curY, sz.width, sz.height);
        cursorX += sz.width + _hGap;
      }
      curY += maxH + _vGap;
    }

    double minX = double.infinity;
    double maxX = double.negativeInfinity;
    for (final rect in rects.values) {
      if (rect.left < minX) minX = rect.left;
      if (rect.right > maxX) maxX = rect.right;
    }
    final shiftX = minX < 64 ? (64 - minX) : 0.0;
    if (shiftX > 0) {
      for (final key in rects.keys.toList(growable: false)) {
        rects[key] = rects[key]!.shift(Offset(shiftX, 0));
      }
      maxX += shiftX;
    }

    // Precompute every edge's Bézier curve, optional dashed curve, arrowhead,
    // bounding box, and semantic pill anchor once per layout.
    final laidOutEdges = <_LaidOutEdge>[];
    final labeledEdges = <_LaidOutEdge>[];
    for (final blk in visible) {
      final src = rects[blk.id];
      if (src == null) continue;
      final visOuts = <_DagEdge>[];
      for (final e in blk.edgesOut) {
        final dst = rects[e.toBlock];
        if (dst == null) continue;
        final isBack =
            backEdges.contains('${blk.id}->${e.toBlock}') ||
            dst.top <= src.top;
        visOuts.add(e.copyWith(isBackEdge: isBack));
      }
      final totalOut = visOuts.length;
      if (totalOut == 0) continue;
      final spread = math.min(src.width * 0.68, totalOut * 54.0);

      for (int idx = 0; idx < totalOut; idx++) {
        final e = visOuts[idx];
        final dst = rects[e.toBlock]!;
        final offsetX = totalOut > 1
            ? (-spread / 2 + (spread / (totalOut - 1)) * idx)
            : 0.0;
        final p1 = Offset(src.center.dx + offsetX, src.bottom);
        final p2 = Offset(dst.center.dx, dst.top);

        final Offset c1;
        final Offset c2;
        final Offset? pillCenter;
        if (!e.isBackEdge) {
          final dy = math.max(32.0, (p2.dy - p1.dy) * 0.48);
          c1 = Offset(p1.dx, p1.dy + dy);
          c2 = Offset(p2.dx, p2.dy - dy);
          pillCenter = e.label.isNotEmpty
              ? Offset(
                  0.5 * p1.dx + 0.5 * p2.dx,
                  p1.dy + math.min(28.0, (p2.dy - p1.dy) * 0.42),
                )
              : null;
        } else {
          final loopX = math.max(src.right, dst.right) + 64;
          c1 = Offset(loopX, p1.dy + 36);
          c2 = Offset(loopX, p2.dy - 36);
          pillCenter = e.label.isNotEmpty
              ? Offset(
                  math.max(src.right, dst.right) + 52,
                  (p1.dy + p2.dy) / 2,
                )
              : null;
        }

        final path = Path()
          ..moveTo(p1.dx, p1.dy)
          ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);

        final dashed =
            e.isBackEdge ||
            e.kind == _EdgeKind.condFalse ||
            e.kind == _EdgeKind.timeout;
        final dashedPath = dashed ? _buildDashedCubic(p1, c1, c2, p2) : null;

        final angle = math.atan2(p2.dy - c2.dy, p2.dx - c2.dx);
        const double headLen = 8.0;
        final arrowPath = Path()
          ..moveTo(p2.dx, p2.dy)
          ..lineTo(
            p2.dx - headLen * math.cos(angle - 0.45),
            p2.dy - headLen * math.sin(angle - 0.45),
          )
          ..lineTo(
            p2.dx - headLen * math.cos(angle + 0.45),
            p2.dy - headLen * math.sin(angle + 0.45),
          )
          ..close();

        // Convex hull of cubic Bézier control points strictly bounds the curve.
        final bLeft =
            math.min(math.min(p1.dx, p2.dx), math.min(c1.dx, c2.dx)) - 14;
        final bRight =
            math.max(math.max(p1.dx, p2.dx), math.max(c1.dx, c2.dx)) + 14;
        final bTop =
            math.min(math.min(p1.dy, p2.dy), math.min(c1.dy, c2.dy)) - 14;
        final bBottom =
            math.max(math.max(p1.dy, p2.dy), math.max(c1.dy, c2.dy)) + 14;

        final laid = _LaidOutEdge(
          edge: e,
          path: path,
          dashedPath: dashedPath,
          arrowPath: arrowPath,
          bounds: Rect.fromLTRB(bLeft, bTop, bRight, bBottom),
          pillCenter: pillCenter,
        );
        laidOutEdges.add(laid);
        if (pillCenter != null) {
          labeledEdges.add(laid);
        }
      }
    }

    final blocksByTop = List<_DagBlock>.from(visible)
      ..sort((a, b) {
        final ra = rects[a.id];
        final rb = rects[b.id];
        return (ra?.top ?? 0).compareTo(rb?.top ?? 0);
      });
    final blockTops = List<double>.filled(blocksByTop.length, 0);
    double maxBlockHeight = 0;
    for (int i = 0; i < blocksByTop.length; i++) {
      final r = rects[blocksByTop[i].id];
      if (r != null) {
        blockTops[i] = r.top;
        if (r.height > maxBlockHeight) maxBlockHeight = r.height;
      }
    }

    return _LaidOutGraph(
      blocks: visible,
      blocksByTop: blocksByTop,
      blockTops: blockTops,
      maxBlockHeight: maxBlockHeight,
      rects: rects,
      edges: laidOutEdges,
      labeledEdges: labeledEdges,
      canvasSize: Size(math.max(900, maxX + 140), math.max(700, curY + 140)),
    );
  }
}

class StoryTreePage extends StatefulWidget {
  const StoryTreePage({super.key});

  @override
  State<StoryTreePage> createState() => _StoryTreePageState();
}

class _StoryTreePageState extends State<StoryTreePage> {
  static _CachedStoryTree? _storyCache;

  StoryGraph? _activeStory;
  _CachedStoryTree? _cached;
  _StoryDagData? _dag;
  _LaidOutGraph? _layout;
  bool _building = false;
  int _selectedDayIndex = 0; // -1 = all days
  _NodeCategoryFilter _categoryFilter = _NodeCategoryFilter.all;
  String _searchQuery = '';
  String? _selectedBlockId;
  int _matchCursor = 0;
  bool _initialCentered = false;
  String? _lastTapBlockId;
  int _lastTapMs = 0;

  final TextEditingController _searchController = TextEditingController();
  final TransformationController _transformController =
      TransformationController();
  Size _viewportSize = const Size(400, 640);

  @override
  void dispose() {
    _searchController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  void _syncStory(StoryGraph? story, String? currentNodeId) {
    if (story == null) {
      _activeStory = null;
      _cached = null;
      _dag = null;
      _layout = null;
      _building = false;
      return;
    }
    if (identical(_activeStory, story) && (_dag != null || _building)) {
      return;
    }
    _activeStory = story;
    _categoryFilter = _NodeCategoryFilter.all;
    _searchQuery = '';
    _searchController.clear();
    _matchCursor = 0;
    _initialCentered = false;

    // Fast path: reuse cached DAG & layouts immediately on Frame 1 (0ms).
    final existing = _storyCache;
    if (existing != null && identical(existing.story, story)) {
      _applyBuiltCache(existing, currentNodeId);
      return;
    }

    // Cold build: defer until right after Frame 1 so Navigator.push slide
    // transition starts smoothly without a Frame-1 stall.
    _cached = null;
    _dag = null;
    _layout = null;
    _building = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_activeStory, story)) return;
      final dag = _StoryDagBuilder(story).build();
      final built = _CachedStoryTree(story: story, dag: dag);
      _storyCache = built;
      setState(() {
        _building = false;
        _applyBuiltCache(built, currentNodeId);
      });
    });
  }

  void _applyBuiltCache(_CachedStoryTree cache, String? currentNodeId) {
    final dag = cache.dag;
    _cached = cache;
    _dag = dag;

    int defaultDay = dag.days.length > 1 ? 0 : -1;
    String? curBlkId;
    if (currentNodeId != null) {
      curBlkId = dag.nodeToBlock[currentNodeId];
      if (curBlkId != null) {
        final blk = dag.blockById[curBlkId];
        if (blk != null && dag.days.length > 1) {
          defaultDay = blk.dayIndex;
        }
      }
    }
    _selectedDayIndex = defaultDay;
    _selectedBlockId = curBlkId;
    _layout = cache.layoutForDay(_selectedDayIndex);
  }

  void _setDayFilter(int dayIdx) {
    final cache = _cached;
    if (cache == null) return;
    setState(() {
      _selectedDayIndex = dayIdx;
      _layout = cache.layoutForDay(dayIdx);
      _matchCursor = 0;
      if (_selectedBlockId != null &&
          !(_layout?.rects.containsKey(_selectedBlockId) ?? false)) {
        _selectedBlockId = null;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitTop());
  }

  bool _matchesBlock(_DagBlock blk) {
    final hasFilter = _categoryFilter != _NodeCategoryFilter.all;
    if (hasFilter) {
      final ok = switch (_categoryFilter) {
        _NodeCategoryFilter.all => true,
        _NodeCategoryFilter.be => blk.hasBeOutcome,
        _NodeCategoryFilter.cg => blk.hasCg,
        _NodeCategoryFilter.choice => blk.kind == _BlockKind.choice,
        _NodeCategoryFilter.condition => blk.kind == _BlockKind.condition,
      };
      if (!ok) return false;
    }
    if (_searchQuery.isNotEmpty) {
      return blk.searchBlob.contains(_searchQuery.toLowerCase());
    }
    return true;
  }

  bool get _hasActiveHighlightFilter =>
      _categoryFilter != _NodeCategoryFilter.all || _searchQuery.isNotEmpty;

  List<_DagBlock> _matchingBlocks() {
    final layout = _layout;
    if (layout == null || !_hasActiveHighlightFilter) return const [];
    return layout.blocks.where(_matchesBlock).toList(growable: false);
  }

  double get _currentScale =>
      _transformController.value.storage[0].abs().clamp(0.2, 2.5);

  void _setCamera({
    required double tx,
    required double ty,
    required double scale,
  }) {
    final s = scale.clamp(0.25, 2.0);
    final matrix = Matrix4.translationValues(tx, ty, 0)
      ..multiply(Matrix4.diagonal3Values(s, s, s));
    _transformController.value = matrix;
  }

  void _focusOnBlock(String blockId, {double? targetScale}) {
    final layout = _layout;
    if (layout == null) return;
    final rect = layout.rects[blockId];
    if (rect == null) return;
    final s = (targetScale ?? _currentScale.clamp(0.62, 1.05)).clamp(0.3, 1.8);
    final tx = _viewportSize.width / 2 - rect.center.dx * s;
    final ty = _viewportSize.height * 0.34 - rect.center.dy * s;
    _setCamera(tx: tx, ty: ty, scale: s);
  }

  void _fitTop() {
    final layout = _layout;
    if (layout == null || layout.blocks.isEmpty) return;
    final first = layout.blocks.first;
    final rect = layout.rects[first.id];
    if (rect == null) return;
    final double s = (_viewportSize.width < 520) ? 0.68 : 0.82;
    final tx = _viewportSize.width / 2 - rect.center.dx * s;
    final ty = 28 - rect.top * s;
    _setCamera(tx: tx, ty: ty, scale: s);
  }

  void _zoomBy(double factor) {
    final oldScale = _currentScale;
    final newScale = (oldScale * factor).clamp(0.25, 2.0);
    final m = _transformController.value;
    final oldTx = m.storage[12];
    final oldTy = m.storage[13];
    final cx = _viewportSize.width / 2;
    final cy = _viewportSize.height / 2;
    final newTx = cx - (cx - oldTx) * (newScale / oldScale);
    final newTy = cy - (cy - oldTy) * (newScale / oldScale);
    _setCamera(tx: newTx, ty: newTy, scale: newScale);
  }

  void _locateCurrent(String? currentNodeId) {
    final dag = _dag;
    final cache = _cached;
    if (dag == null || cache == null || currentNodeId == null) return;
    final blkId = dag.nodeToBlock[currentNodeId];
    if (blkId == null) return;
    final blk = dag.blockById[blkId];
    if (blk == null) return;
    if (_selectedDayIndex >= 0 && blk.dayIndex != _selectedDayIndex) {
      setState(() {
        _selectedDayIndex = blk.dayIndex;
        _layout = cache.layoutForDay(blk.dayIndex);
        _selectedBlockId = blkId;
      });
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusOnBlock(blkId, targetScale: 0.78),
      );
    } else {
      setState(() => _selectedBlockId = blkId);
      _focusOnBlock(blkId, targetScale: 0.78);
    }
  }

  void _stepMatch(List<_DagBlock> matches, int delta) {
    if (matches.isEmpty) return;
    final next = (_matchCursor + delta) % matches.length;
    final safeIdx = next < 0 ? next + matches.length : next;
    final target = matches[safeIdx];
    setState(() {
      _matchCursor = safeIdx;
      _selectedBlockId = target.id;
    });
    _focusOnBlock(target.id, targetScale: 0.8);
  }

  void _handleBlockTap(StoryGraph story, _DagBlock blk) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final isDouble = _lastTapBlockId == blk.id && (now - _lastTapMs) <= 320;
    _lastTapBlockId = blk.id;
    _lastTapMs = now;
    if (isDouble) {
      _jumpToBlock(context.read<GameController>(), story, blk);
      return;
    }
    if (_selectedBlockId != blk.id) {
      setState(() => _selectedBlockId = blk.id);
    }
  }

  Future<void> _jumpToBlock(
    GameController game,
    StoryGraph story,
    _DagBlock blk,
  ) async {
    final dag = _dag;
    final label = blk.kind == _BlockKind.day
        ? blk.headerTitle
        : blk.hasCg
        ? 'CG ${blk.cgTags.join('/')}'
        : blk.entryId;
    await game.jumpToNode(
      blk.entryId,
      label: label,
      previewMessages: dag?.buildContextPreview(story, blk.entryId) ?? const [],
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _jumpToChoiceOption(
    GameController game,
    StoryGraph story,
    _DagBlock blk,
    ChoiceOption opt,
  ) async {
    final target = opt.next;
    if (target == null || target.isEmpty) return;
    final dag = _dag;
    final short = opt.text.length > 14
        ? '${opt.text.substring(0, 14)}…'
        : opt.text;
    await game.jumpToNode(
      target,
      label: '「$short」',
      chosenOptionText: opt.text,
      previewMessages: dag?.buildContextPreview(story, blk.entryId) ?? const [],
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _jumpToExactNode(
    GameController game,
    StoryGraph story,
    _DagBlock blk,
    String nodeId,
  ) async {
    final dag = _dag;
    await game.jumpToNode(
      nodeId,
      label: nodeId,
      previewMessages: nodeId == blk.entryId
          ? (dag?.buildContextPreview(story, blk.entryId) ?? const [])
          : const [],
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  void _openBlockNodesSheet(
    BuildContext context,
    GameController game,
    StoryGraph story,
    _DagBlock blk,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF131924),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        minChildSize: 0.38,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '块内节点 (${blk.nodeIds.length}) · 点任意行直接跳转',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(12),
                itemCount: blk.nodeIds.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final nid = blk.nodeIds[i];
                  final n = story.nodes[nid];
                  if (n == null) return const SizedBox.shrink();
                  final desc = switch (n.type) {
                    'message' => n.text,
                    'media' => '🖼 [CG] ${n.imageId} ${n.asset}',
                    'moment' => '⭐ [动态] ${n.imageId} ${n.text}',
                    'wait' => '⏳ 等待 ${n.label}',
                    'trace' => '📌 信号档案：${n.traceTitle}',
                    'set_var' => '🔧 ${n.varName} ${n.varOp} ${n.varValue}',
                    'choice' =>
                      '⚡ 选项：${n.options.map((o) => o.text).join(' / ')}',
                    'condition' =>
                      '◇ ${n.varName} ${n.varOp} ${n.varValue} ${n.comment}',
                    'ending' => '💀 ${n.title}',
                    _ => n.text.isNotEmpty ? n.text : n.type,
                  };
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Navigator.pop(ctx);
                      _jumpToExactNode(game, story, blk, nid);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1420),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (n.type == 'media' || n.type == 'moment')
                              ? const Color(0xFF22D3EE).withValues(alpha: 0.5)
                              : const Color(0xFF283347),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              nid,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                color: Color(0xFF93C5FD),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              desc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.play_arrow_rounded,
                            size: 18,
                            color: Color(0xFF60A5FA),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleCategoryFilter(_NodeCategoryFilter target) {
    setState(() {
      _categoryFilter = _categoryFilter == target
          ? _NodeCategoryFilter.all
          : target;
      _matchCursor = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final m = _matchingBlocks();
      if (m.isNotEmpty) {
        setState(() => _selectedBlockId = m[0].id);
        _focusOnBlock(m[0].id, targetScale: 0.8);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final slice = context.select<
      GameController,
      ({StoryGraph? story, String? currentNodeId, String chapterTitle})
    >(
      (g) => (
        story: g.story,
        currentNodeId: g.currentNodeId,
        chapterTitle: g.activeChapter?.fullTitle ?? '',
      ),
    );
    final story = slice.story;
    final currentNodeId = slice.currentNodeId;
    _syncStory(story, currentNodeId);

    final dag = _dag;
    final layout = _layout;
    final currentBlockId = (dag != null && currentNodeId != null)
        ? dag.nodeToBlock[currentNodeId]
        : null;
    final selectedBlock = (dag != null && _selectedBlockId != null)
        ? dag.blockById[_selectedBlockId]
        : null;
    final matches = _matchingBlocks();
    final matchIds = _hasActiveHighlightFilter
        ? {for (final m in matches) m.id}
        : null;
    final safeCursor = matches.isEmpty
        ? 0
        : _matchCursor.clamp(0, matches.length - 1);

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF131924),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('对话分支流程图'),
            Text(
              '${slice.chapterTitle} · '
              '${dag?.totalChoices ?? 0} 选项 / ${dag?.totalCgs ?? 0} CG / ${dag?.totalBes ?? 0} BE',
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          if (currentBlockId != null)
            TextButton.icon(
              onPressed: () => _locateCurrent(currentNodeId),
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('定位', style: TextStyle(fontSize: 12.5)),
            ),
          IconButton(
            tooltip: '回到顶部居中',
            icon: const Icon(Icons.center_focus_strong_rounded, size: 20),
            onPressed: _fitTop,
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.6),
          child: Divider(height: 0.6),
        ),
      ),
      body: story == null
          ? const Center(child: Text('当前未加载章节剧本'))
          : (_building || dag == null || layout == null)
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  SizedBox(height: 12),
                  Text(
                    '正在生成分支流程图...',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                // Top search & Day / BE / CG classification bar
                Container(
                  color: const Color(0xFF131924),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _searchController,
                        onChanged: (v) {
                          setState(() {
                            _searchQuery = v.trim();
                            _matchCursor = 0;
                          });
                        },
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: '搜索台词、选项、节点ID或 CG (如 S2-NEW-02)...',
                          hintStyle: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: AppTheme.textSecondary,
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 17,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _searchQuery = '';
                                      _matchCursor = 0;
                                    });
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFF0B0F17),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFF283347),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFF283347),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (dag.days.length > 1) ...[
                              _FilterPill(
                                label: '全部 (${dag.blocks.length})',
                                selected: _selectedDayIndex == -1,
                                onTap: () => _setDayFilter(-1),
                              ),
                              for (final d in dag.days)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: _FilterPill(
                                    label: d.label,
                                    selected: _selectedDayIndex == d.index,
                                    onTap: () => _setDayFilter(d.index),
                                  ),
                                ),
                              const SizedBox(width: 10),
                            ],
                            _FilterPill(
                              label: '仅 BE (${dag.totalBes})',
                              accent: const Color(0xFFEF4444),
                              selected:
                                  _categoryFilter == _NodeCategoryFilter.be,
                              onTap: () =>
                                  _toggleCategoryFilter(_NodeCategoryFilter.be),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: '仅 CG (${dag.totalCgs})',
                              accent: const Color(0xFF22D3EE),
                              selected:
                                  _categoryFilter == _NodeCategoryFilter.cg,
                              onTap: () =>
                                  _toggleCategoryFilter(_NodeCategoryFilter.cg),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: '仅选项 (${dag.totalChoices})',
                              accent: const Color(0xFF3B82F6),
                              selected:
                                  _categoryFilter == _NodeCategoryFilter.choice,
                              onTap: () => _toggleCategoryFilter(
                                _NodeCategoryFilter.choice,
                              ),
                            ),
                            if (dag.totalConditions > 0) ...[
                              const SizedBox(width: 6),
                              _FilterPill(
                                label: '条件 (${dag.totalConditions})',
                                accent: const Color(0xFF06B6D4),
                                selected:
                                    _categoryFilter ==
                                    _NodeCategoryFilter.condition,
                                onTap: () => _toggleCategoryFilter(
                                  _NodeCategoryFilter.condition,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_hasActiveHighlightFilter)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    color: const Color(0xFF0E1624),
                    child: Row(
                      children: [
                        Icon(
                          matches.isEmpty
                              ? Icons.info_outline_rounded
                              : Icons.filter_alt_rounded,
                          size: 15,
                          color: const Color(0xFF38BDF8),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            matches.isEmpty
                                ? '当前天数下无匹配节点（可切换顶部“全部”查看全章）'
                                : '匹配 ${safeCursor + 1}/${matches.length} · ${matches[safeCursor].hasCg ? 'CG ${matches[safeCursor].cgTags.join('/')}' : matches[safeCursor].headerTitle}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFBAE6FD),
                            ),
                          ),
                        ),
                        if (matches.length > 1) ...[
                          InkWell(
                            onTap: () => _stepMatch(matches, -1),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Icon(
                                Icons.chevron_left_rounded,
                                size: 19,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _stepMatch(matches, 1),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 19,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const Divider(height: 0.6, color: Color(0xFF243044)),
                // Interactive 2D branching tree canvas (virtualized viewport)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final newSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      if (_viewportSize != newSize) {
                        _viewportSize = newSize;
                      }
                      if (!_initialCentered && layout.blocks.isNotEmpty) {
                        _initialCentered = true;
                        final targetBlk = currentBlockId;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          final curLayout = _layout;
                          if (curLayout == null || curLayout.blocks.isEmpty) {
                            return;
                          }
                          if (targetBlk != null &&
                              curLayout.rects.containsKey(targetBlk)) {
                            _focusOnBlock(targetBlk, targetScale: 0.74);
                          } else {
                            _fitTop();
                          }
                        });
                      }

                      return Stack(
                        children: [
                          // Screen-space dot grid (~400 points via drawPoints)
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _ViewportDotGridPainter(
                                  transformController: _transformController,
                                ),
                              ),
                            ),
                          ),
                          // Screen-space edges layer (draws only visible edges
                          // at 120fps without allocating a giant world-space
                          // RepaintBoundary or triggering setState on pan/zoom)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: _ViewportDagEdgesPainter(
                                    edges: layout.edges,
                                    transformController: _transformController,
                                    selectedBlockId: _selectedBlockId,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: InteractiveViewer(
                              transformationController: _transformController,
                              constrained: false,
                              boundaryMargin: const EdgeInsets.all(600),
                              minScale: 0.25,
                              maxScale: 2.0,
                              child: _VirtualizedDagStage(
                                layout: layout,
                                viewportSize: newSize,
                                transformController: _transformController,
                                selectedBlockId: _selectedBlockId,
                                currentBlockId: currentBlockId,
                                matchedBlockIds: matchIds,
                                onTapBlock: (blk) =>
                                    _handleBlockTap(story, blk),
                              ),
                            ),
                          ),
                          // Compact legend top-left
                          Positioned(
                            left: 10,
                            top: 10,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF131924,
                                  ).withValues(alpha: 0.88),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFF283347),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _LegendDot(
                                      color: Color(0xFF3B82F6),
                                      label: '选项',
                                    ),
                                    SizedBox(width: 7),
                                    _LegendDot(
                                      color: Color(0xFF06B6D4),
                                      label: '条件/CG',
                                    ),
                                    SizedBox(width: 7),
                                    _LegendDot(
                                      color: Color(0xFFEF4444),
                                      label: 'BE',
                                    ),
                                    SizedBox(width: 7),
                                    _LegendDot(
                                      color: Color(0xFFA855F7),
                                      label: '汇合',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Floating zoom controls bottom-right
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF131924,
                                ).withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFF283347),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.remove_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => _zoomBy(0.82),
                                  ),
                                  ValueListenableBuilder<Matrix4>(
                                    valueListenable: _transformController,
                                    builder: (_, m, _) {
                                      final pct =
                                          (m.storage[0].abs() * 100).round();
                                      return Text(
                                        '$pct%',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFFCBD5E1),
                                        ),
                                      );
                                    },
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => _zoomBy(1.22),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                // Bottom docked jump & node detail panel
                if (selectedBlock != null)
                  _SelectedBlockDock(
                    block: selectedBlock,
                    story: story,
                    onClose: () => setState(() => _selectedBlockId = null),
                    onJumpBlock: () => _jumpToBlock(
                      context.read<GameController>(),
                      story,
                      selectedBlock,
                    ),
                    onJumpOption: (opt) => _jumpToChoiceOption(
                      context.read<GameController>(),
                      story,
                      selectedBlock,
                      opt,
                    ),
                    onOpenNodeList: () => _openBlockNodesSheet(
                      context,
                      context.read<GameController>(),
                      story,
                      selectedBlock,
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    color: const Color(0xFF101520),
                    child: const Text(
                      '单指拖动画布 · 双指缩放 · 点任意节点查看并跳转（双击直接跳转）',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Renders only the nodes, edges, and semantic pills intersecting the current
/// viewport (plus an overscan hysteresis window), keeping widget counts ~15-30
/// instead of hundreds regardless of chapter size.
class _VirtualizedDagStage extends StatefulWidget {
  final _LaidOutGraph layout;
  final Size viewportSize;
  final TransformationController transformController;
  final String? selectedBlockId;
  final String? currentBlockId;
  final Set<String>? matchedBlockIds;
  final ValueChanged<_DagBlock> onTapBlock;

  const _VirtualizedDagStage({
    required this.layout,
    required this.viewportSize,
    required this.transformController,
    required this.selectedBlockId,
    required this.currentBlockId,
    required this.matchedBlockIds,
    required this.onTapBlock,
  });

  @override
  State<_VirtualizedDagStage> createState() => _VirtualizedDagStageState();
}

class _VirtualizedDagStageState extends State<_VirtualizedDagStage> {
  Rect _windowRect = Rect.zero;
  double _windowPadX = 0;
  double _windowPadY = 0;
  bool _showPills = true;
  List<_DagBlock> _visibleBlocks = const [];
  List<_LaidOutEdge> _visiblePills = const [];

  @override
  void initState() {
    super.initState();
    widget.transformController.addListener(_onCameraChanged);
    _recomputeWindow(force: true);
  }

  @override
  void didUpdateWidget(covariant _VirtualizedDagStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transformController != widget.transformController) {
      oldWidget.transformController.removeListener(_onCameraChanged);
      widget.transformController.addListener(_onCameraChanged);
    }
    if (!identical(oldWidget.layout, widget.layout) ||
        oldWidget.viewportSize != widget.viewportSize) {
      _recomputeWindow(force: true);
    }
  }

  @override
  void dispose() {
    widget.transformController.removeListener(_onCameraChanged);
    super.dispose();
  }

  (Rect visible, double scale, Size vp) _currentVisibleWorldRect() {
    final m = widget.transformController.value;
    final s = m.storage[0].abs().clamp(0.15, 4.0);
    final tx = m.storage[12];
    final ty = m.storage[13];
    final w = widget.viewportSize.width > 0 ? widget.viewportSize.width : 400.0;
    final h =
        widget.viewportSize.height > 0 ? widget.viewportSize.height : 640.0;
    return (
      Rect.fromLTRB(-tx / s, -ty / s, (w - tx) / s, (h - ty) / s),
      s,
      Size(w, h),
    );
  }

  void _onCameraChanged() {
    if (!mounted) return;
    if (_recomputeWindow(force: false)) {
      setState(() {});
    }
  }

  static int _lowerBound(List<double> sorted, double target) {
    int lo = 0;
    int hi = sorted.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sorted[mid] < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  bool _recomputeWindow({required bool force}) {
    final (vis, scale, vp) = _currentVisibleWorldRect();
    final wantPills = scale >= 0.44;
    if (!force && wantPills == _showPills && _windowRect.width > 0) {
      // Trigger early prefetch well before the visible viewport nears the
      // cached window edge, so fast flings or zoom-outs never expose blank
      // areas while still avoiding per-frame rebuilds during small pans.
      final marginX = (_windowPadX * 0.45).clamp(120.0, 900.0);
      final marginY = (_windowPadY * 0.45).clamp(160.0, 1100.0);
      if (vis.left >= _windowRect.left + marginX &&
          vis.right <= _windowRect.right - marginX &&
          vis.top >= _windowRect.top + marginY &&
          vis.bottom <= _windowRect.bottom - marginY) {
        return false;
      }
    }

    // Scale-aware overscan: keeps nearly a full extra screen preloaded above
    // and below even when zoomed out to 25%-45%.
    final padX = (vp.width * 0.60 / scale).clamp(320.0, 2200.0);
    final padY = (vp.height * 0.85 / scale).clamp(420.0, 3000.0);
    final nextWin = Rect.fromLTRB(
      vis.left - padX,
      vis.top - padY,
      vis.right + padX,
      vis.bottom + padY,
    );
    _windowRect = nextWin;
    _windowPadX = padX;
    _windowPadY = padY;
    _showPills = wantPills;

    final layout = widget.layout;
    final rects = layout.rects;
    final sorted = layout.blocksByTop;
    final tops = layout.blockTops;
    final blocks = <_DagBlock>[];
    if (sorted.isNotEmpty) {
      final minTop = nextWin.top - layout.maxBlockHeight;
      final maxTop = nextWin.bottom;
      final startIdx = _lowerBound(tops, minTop);
      for (int i = startIdx; i < sorted.length; i++) {
        if (tops[i] > maxTop) break;
        final blk = sorted[i];
        final r = rects[blk.id];
        if (r != null &&
            r.bottom >= nextWin.top &&
            r.right >= nextWin.left &&
            r.left <= nextWin.right) {
          blocks.add(blk);
        }
      }
    }

    final pills = <_LaidOutEdge>[];
    if (wantPills) {
      for (final e in layout.labeledEdges) {
        final c = e.pillCenter;
        if (c != null && nextWin.contains(c)) {
          pills.add(e);
        }
      }
    }

    _visibleBlocks = blocks;
    _visiblePills = pills;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final matchIds = widget.matchedBlockIds;
    return SizedBox(
      width: layout.canvasSize.width,
      height: layout.canvasSize.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final laid in _visiblePills) _buildEdgePill(laid),
          for (final blk in _visibleBlocks)
            if (layout.rects[blk.id] case final rect?)
              Positioned(
                key: ValueKey<String>(blk.id),
                left: rect.left,
                top: rect.top,
                width: rect.width,
                height: rect.height,
                child: RepaintBoundary(
                  child: _DagNodeCard(
                    block: blk,
                    isSelected: blk.id == widget.selectedBlockId,
                    isCurrent: blk.id == widget.currentBlockId,
                    dimmed: matchIds != null && !matchIds.contains(blk.id),
                    onTap: () => widget.onTapBlock(blk),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildEdgePill(_LaidOutEdge laid) {
    final e = laid.edge;
    final c = laid.pillCenter!;
    final (borderColor, textColor) = switch (e.kind) {
      _EdgeKind.choice => (const Color(0xFF3B82F6), const Color(0xFFBFDBFE)),
      _EdgeKind.condTrue => (const Color(0xFF22C55E), const Color(0xFF86EFAC)),
      _EdgeKind.condFalse => (const Color(0xFFF59E0B), const Color(0xFFFCD34D)),
      _EdgeKind.timeout => (const Color(0xFFF97316), const Color(0xFFFDBA74)),
      _EdgeKind.be => (const Color(0xFFEF4444), const Color(0xFFFCA5A5)),
      _EdgeKind.normal => (const Color(0xFF475569), const Color(0xFFCBD5E1)),
    };

    return Positioned(
      left: c.dx - 66,
      top: c.dy - 10,
      width: 132,
      child: IgnorePointer(
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xF00F172A),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor, width: 0.9),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              child: Text(
                e.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: textColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the subtle review-tool dot grid in viewport coordinates using a single
/// `drawPoints` batch (~300-600 points total, <0.1ms regardless of graph size).
class _ViewportDotGridPainter extends CustomPainter {
  final TransformationController transformController;

  _ViewportDotGridPainter({required this.transformController})
    : super(repaint: transformController);

  @override
  void paint(Canvas canvas, Size size) {
    final m = transformController.value;
    final scale = m.storage[0].abs().clamp(0.25, 2.0);
    final tx = m.storage[12];
    final ty = m.storage[13];

    double step = 24.0 * scale;
    while (step < 14.0) {
      step *= 2.0;
    }

    double startX = (tx + 12.0 * scale) % step;
    if (startX < 0) startX += step;
    double startY = (ty + 12.0 * scale) % step;
    if (startY < 0) startY += step;

    final pts = <Offset>[];
    for (double y = startY; y < size.height; y += step) {
      for (double x = startX; x < size.width; x += step) {
        pts.add(Offset(x, y));
      }
    }
    if (pts.isEmpty) return;

    final paint = Paint()
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.16)
      ..strokeWidth = (2.0 * scale).clamp(1.4, 2.8)
      ..strokeCap = StrokeCap.round;
    canvas.drawPoints(ui.PointMode.points, pts, paint);
  }

  @override
  bool shouldRepaint(covariant _ViewportDotGridPainter old) =>
      old.transformController != transformController;
}

class _ViewportDagEdgesPainter extends CustomPainter {
  final List<_LaidOutEdge> edges;
  final TransformationController transformController;
  final String? selectedBlockId;

  _ViewportDagEdgesPainter({
    required this.edges,
    required this.transformController,
    required this.selectedBlockId,
  }) : super(repaint: transformController);

  static Color _baseColor(_DagEdge e) {
    if (e.isBackEdge) return const Color(0xFFA855F7);
    return switch (e.kind) {
      _EdgeKind.choice => const Color(0xFF3B82F6),
      _EdgeKind.condTrue => const Color(0xFF22C55E),
      _EdgeKind.condFalse => const Color(0xFFF59E0B),
      _EdgeKind.timeout => const Color(0xFFF97316),
      _EdgeKind.be => const Color(0xFFEF4444),
      _EdgeKind.normal => const Color(0xFF475569),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (edges.isEmpty) return;
    final m = transformController.value;
    final s = m.storage[0].abs().clamp(0.15, 4.0);
    final tx = m.storage[12];
    final ty = m.storage[13];
    final pad = 48.0 / s;
    final vis = Rect.fromLTRB(
      -tx / s - pad,
      -ty / s - pad,
      (size.width - tx) / s + pad,
      (size.height - ty) / s + pad,
    );

    canvas.save();
    canvas.transform(m.storage);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()..style = PaintingStyle.fill;

    // Pass 0: non-highlighted edges; Pass 1: highlighted edges on top
    for (int pass = 0; pass < 2; pass++) {
      final wantHighlight = pass == 1;
      for (final laid in edges) {
        if (!laid.bounds.overlaps(vis)) continue;
        final e = laid.edge;
        final isOutSel =
            selectedBlockId != null && e.fromBlock == selectedBlockId;
        final isInSel =
            selectedBlockId != null && e.toBlock == selectedBlockId;
        final isHighlighted = isOutSel || isInSel;
        if (isHighlighted != wantHighlight) continue;

        final color = isOutSel
            ? const Color(0xFF38BDF8)
            : (isInSel ? const Color(0xFFC084FC) : _baseColor(e));
        strokePaint
          ..color = color
          ..strokeWidth = isHighlighted ? 3.0 : 1.8;
        fillPaint.color = color;

        canvas.drawPath(laid.dashedPath ?? laid.path, strokePaint);
        canvas.drawPath(laid.arrowPath, fillPaint);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ViewportDagEdgesPainter old) =>
      !identical(old.edges, edges) ||
      old.transformController != transformController ||
      old.selectedBlockId != selectedBlockId;
}

class _DagNodeCard extends StatelessWidget {
  final _DagBlock block;
  final bool isSelected;
  final bool isCurrent;
  final bool dimmed;
  final VoidCallback onTap;

  const _DagNodeCard({
    required this.block,
    required this.isSelected,
    required this.isCurrent,
    required this.dimmed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, border, badgeText, badgeColor) = switch (block.kind) {
      _BlockKind.day => (
        const Color(0xFF231D0F),
        const Color(0xFFEAB308),
        '📅 ${block.dayLabel}',
        const Color(0xFFFDE047),
      ),
      _BlockKind.choice => (
        const Color(0xFF132038),
        const Color(0xFF3B82F6),
        '⚡ 选项',
        const Color(0xFF60A5FA),
      ),
      _BlockKind.condition => (
        const Color(0xFF0E2530),
        const Color(0xFF06B6D4),
        '◇ 条件',
        const Color(0xFF22D3EE),
      ),
      _BlockKind.be => (
        const Color(0xFF2A1218),
        const Color(0xFFEF4444),
        '💀 BE',
        const Color(0xFFF87171),
      ),
      _BlockKind.te => (
        const Color(0xFF0F291E),
        const Color(0xFF22C55E),
        '🏆 TE',
        const Color(0xFF4ADE80),
      ),
      _BlockKind.ne => (
        const Color(0xFF291F10),
        const Color(0xFFF59E0B),
        '🩹 NE',
        const Color(0xFFFBBF24),
      ),
      _BlockKind.seq => block.hasCg
          ? (
              const Color(0xFF0F232A),
              const Color(0xFF22D3EE),
              '🖼 CG',
              const Color(0xFF22D3EE),
            )
          : (
              const Color(0xFF141B27),
              const Color(0xFF2C384E),
              '${block.nodeIds.length}句',
              const Color(0xFF94A3B8),
            ),
    };

    final activeBorder = isSelected
        ? const Color(0xFF38BDF8)
        : (isCurrent ? const Color(0xFF22C55E) : border);

    Widget card = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: activeBorder,
            width: (isSelected || isCurrent) ? 2.2 : 1.25,
          ),
          // Only pay Gaussian shadow cost on the 1-2 highlighted cards.
          boxShadow: (isSelected || isCurrent)
              ? [
                  BoxShadow(
                    color: (isSelected
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF22C55E))
                        .withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(1.2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Card header strip (no ClipRRect needed)
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0x3D000000),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(8.5)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ),
                      if (block.isMergePoint) ...[
                        const SizedBox(width: 4),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0x33A855F7),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            child: Text(
                              '⛙ 汇合',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: Color(0xFFD8B4FE),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (block.hasCg && block.kind != _BlockKind.seq) ...[
                        const SizedBox(width: 4),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0x2E22D3EE),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            child: Text(
                              block.cgTags.first,
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: Color(0xFF67E8F9),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          block.hasCg && block.kind == _BlockKind.seq
                              ? block.cgTags.join(' · ')
                              : block.entryId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                      if (isCurrent)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xFF22C55E),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            child: Text(
                              '当前',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: block.kind == _BlockKind.day
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            block.headerTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFDE047),
                            ),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final line in block.previewLines)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 1.4,
                                ),
                                child: Row(
                                  children: [
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: line.tagColor.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        child: Text(
                                          line.tag,
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: line.tagColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        line.text,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFFE2E8F0),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (dimmed) {
      card = Opacity(opacity: 0.24, child: card);
    }
    return card;
  }
}

class _SelectedBlockDock extends StatelessWidget {
  final _DagBlock block;
  final StoryGraph story;
  final VoidCallback onClose;
  final VoidCallback onJumpBlock;
  final ValueChanged<ChoiceOption> onJumpOption;
  final VoidCallback onOpenNodeList;

  const _SelectedBlockDock({
    required this.block,
    required this.story,
    required this.onClose,
    required this.onJumpBlock,
    required this.onJumpOption,
    required this.onOpenNodeList,
  });

  @override
  Widget build(BuildContext context) {
    final entryNode = story.nodes[block.entryId];
    final isChoice =
        block.kind == _BlockKind.choice &&
        entryNode != null &&
        entryNode.options.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: const BoxDecoration(
        color: Color(0xFF131924),
        border: Border(top: BorderSide(color: Color(0xFF38BDF8), width: 1.2)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  block.dayLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF93C5FD),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  block.headerTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: AppTheme.textSecondary,
                  ),
                ),
                if (block.hasCg) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF22D3EE).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'CG: ${block.cgTags.join(', ')}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF67E8F9),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                InkWell(
                  onTap: onClose,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            if (!isChoice && block.previewLines.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                block.previewLines
                    .map((l) => '${l.tag}: ${l.text}')
                    .join('  /  '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: Colors.white),
              ),
            ],
            if (isChoice) ...[
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (int i = 0; i < entryNode.options.length; i++)
                      Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFBFDBFE),
                            side: const BorderSide(color: Color(0xFF3B82F6)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => onJumpOption(entryNode.options[i]),
                          child: Text(
                            '直选 ${i + 1}: ${entryNode.options[i].text.length > 14 ? '${entryNode.options[i].text.substring(0, 14)}…' : entryNode.options[i].text}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: onJumpBlock,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(
                      isChoice ? '跳到选项前重选' : '跳转到此处（同步解锁前置动态）',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                if (block.nodeIds.length > 1) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Color(0xFF334155)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    onPressed: onOpenNodeList,
                    child: Text(
                      '块内 ${block.nodeIds.length} 节点',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accent = AppTheme.accentBlue,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.22) : AppTheme.inputFill,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? accent : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            color: selected ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}
