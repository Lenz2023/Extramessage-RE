import 'dart:collection';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../models/story_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';

enum _BranchOutcomeKind {
  nextChoice,
  endingBe,
  chapterEnd,
  nextDay,
}

class _OptionBranchInfo {
  final int optionIndex;
  final String text;
  final String? targetNodeId;
  final String firstReplyPreview;
  final _BranchOutcomeKind outcomeKind;
  final String? destinationChoiceId;
  final int? destinationChoiceNumber;
  final String? beTitle;
  final List<String> cgTags;
  final Set<String> coveredNodeIds;

  const _OptionBranchInfo({
    required this.optionIndex,
    required this.text,
    required this.targetNodeId,
    required this.firstReplyPreview,
    required this.outcomeKind,
    this.destinationChoiceId,
    this.destinationChoiceNumber,
    this.beTitle,
    this.cgTags = const [],
    this.coveredNodeIds = const {},
  });
}

class _FlowChoiceNode {
  final String nodeId;
  final int number;
  final int dayIndex; // 0-based index in dayGroups
  final String dayLabel;
  final String promptText;
  final List<ChatMessage> contextPreview;
  final List<String> leadingCgTags;
  final Set<String> leadingNodeIds;
  final List<_OptionBranchInfo> options;
  final bool hasBeOutcome;
  final bool hasCgOutcome;
  final bool isBeOnlyBranch;

  const _FlowChoiceNode({
    required this.nodeId,
    required this.number,
    required this.dayIndex,
    required this.dayLabel,
    required this.promptText,
    required this.contextPreview,
    required this.leadingCgTags,
    required this.leadingNodeIds,
    required this.options,
    required this.hasBeOutcome,
    required this.hasCgOutcome,
    required this.isBeOnlyBranch,
  });
}

class _DayGroup {
  final int index;
  final String label;
  final String startNodeId;
  final int choiceCount;
  final int beCount;

  const _DayGroup({
    required this.index,
    required this.label,
    required this.startNodeId,
    required this.choiceCount,
    required this.beCount,
  });
}

class _FlowGraphData {
  final List<_DayGroup> days;
  final List<_FlowChoiceNode> nodes;
  final int totalBes;

  const _FlowGraphData({
    required this.days,
    required this.nodes,
    required this.totalBes,
  });
}

class _WalkResult {
  final StoryNode? stopNode;
  final bool hitAnotherDay;
  final String firstDialogue;
  final String lastDialogue;
  final List<ChatMessage> lastTwoMessages;
  final List<String> cgTags;
  final Set<String> visitedIds;

  const _WalkResult({
    required this.stopNode,
    required this.hitAnotherDay,
    required this.firstDialogue,
    required this.lastDialogue,
    required this.lastTwoMessages,
    required this.cgTags,
    required this.visitedIds,
  });
}

class _FlowGraphBuilder {
  final StoryGraph story;

  _FlowGraphBuilder(this.story);

  _WalkResult _walkLinear(
    String? startId,
    Set<String> otherDayIds, {
    bool stopOnCondition = false,
  }) {
    final visited = <String>{};
    final cgTags = <String>[];
    final recent = <ChatMessage>[];
    String firstDialogue = '';
    String lastDialogue = '';
    String? curId = startId;

    while (curId != null && curId.isNotEmpty) {
      if (otherDayIds.contains(curId) && visited.isNotEmpty) {
        return _WalkResult(
          stopNode: null,
          hitAnotherDay: true,
          firstDialogue: firstDialogue,
          lastDialogue: lastDialogue,
          lastTwoMessages: recent,
          cgTags: cgTags,
          visitedIds: visited,
        );
      }
      if (!visited.add(curId)) {
        break;
      }
      final node = story.nodes[curId];
      if (node == null) break;

      if (node.type == 'choice' ||
          node.type == 'ending' ||
          (stopOnCondition && node.type == 'condition')) {
        return _WalkResult(
          stopNode: node,
          hitAnotherDay: false,
          firstDialogue: firstDialogue,
          lastDialogue: lastDialogue,
          lastTwoMessages: recent,
          cgTags: cgTags,
          visitedIds: visited,
        );
      }

      if (node.type == 'message' && node.text.isNotEmpty) {
        if (node.side != 'system') {
          if (firstDialogue.isEmpty) firstDialogue = node.text;
          lastDialogue = node.text;
          recent.add(ChatMessage(
            id: 'ctx_${node.id}',
            kind: node.side == 'right'
                ? ChatMessageKind.right
                : ChatMessageKind.left,
            speaker: node.speaker,
            speakerDisplay: node.speakerDisplay,
            text: node.text,
            timestampMs: 0,
          ));
          if (recent.length > 2) recent.removeAt(0);
        }
      } else if (node.type == 'voice' && node.text.isNotEmpty) {
        final v = '[语音] ${node.text}';
        if (firstDialogue.isEmpty) firstDialogue = v;
        lastDialogue = v;
      } else if ((node.type == 'media' || node.type == 'moment') &&
          node.imageId.isNotEmpty) {
        if (!cgTags.contains(node.imageId)) {
          cgTags.add(node.imageId);
        }
      }

      if (node.type == 'condition') {
        curId = (node.trueNext != null && node.trueNext!.isNotEmpty)
            ? node.trueNext
            : node.falseNext;
      } else {
        curId = node.next;
      }
    }

    return _WalkResult(
      stopNode: null,
      hitAnotherDay: false,
      firstDialogue: firstDialogue,
      lastDialogue: lastDialogue,
      lastTwoMessages: recent,
      cgTags: cgTags,
      visitedIds: visited,
    );
  }

  _FlowGraphData build() {
    final dayStarts = story.days.isNotEmpty
        ? story.days
            .map((d) => (label: d.label, nodeId: d.nodeId))
            .toList(growable: false)
        : [(label: story.title, nodeId: story.entryNode)];

    final allDayStartIds = dayStarts.map((d) => d.nodeId).toSet();

    // Pass 1: Discover all reachable choice nodes per day in BFS order,
    // then sort each day's choices by sourceLine so the spine reads top-to-bottom naturally.
    final rawChoiceOrder = <({
      StoryNode node,
      int dayIndex,
      String dayLabel,
      _WalkResult leadingWalk,
    })>[];
    final seenChoiceIds = <String>{};

    for (int dIdx = 0; dIdx < dayStarts.length; dIdx++) {
      final day = dayStarts[dIdx];
      final otherDays = Set<String>.from(allDayStartIds)..remove(day.nodeId);
      final dayDiscovered = <({
        StoryNode node,
        _WalkResult leadingWalk,
        int orderKey,
      })>[];

      final queue = Queue<({String id, int parentOrder})>();
      final queuedStarts = <String>{};

      void enqueueStart(String? id, int parentOrder) {
        if (id == null || id.isEmpty) return;
        if (otherDays.contains(id)) return;
        if (queuedStarts.add(id)) {
          queue.add((id: id, parentOrder: parentOrder));
        }
      }

      enqueueStart(day.nodeId, 0);

      while (queue.isNotEmpty) {
        final item = queue.removeFirst();
        final walk =
            _walkLinear(item.id, otherDays, stopOnCondition: true);
        final stop = walk.stopNode;
        if (stop == null) continue;
        final curOrder =
            stop.sourceLine > 0 ? stop.sourceLine : item.parentOrder;
        if (stop.type == 'choice') {
          if (seenChoiceIds.add(stop.id)) {
            dayDiscovered.add((
              node: stop,
              leadingWalk: walk,
              orderKey: curOrder,
            ));
            for (final opt in stop.options) {
              enqueueStart(opt.next, curOrder);
            }
            enqueueStart(stop.timeoutNext, curOrder);
          }
        } else if (stop.type == 'condition') {
          enqueueStart(stop.trueNext, curOrder);
          enqueueStart(stop.falseNext, curOrder);
        }
      }

      dayDiscovered.sort((a, b) => a.orderKey.compareTo(b.orderKey));
      for (final item in dayDiscovered) {
        rawChoiceOrder.add((
          node: item.node,
          dayIndex: dIdx,
          dayLabel: day.label,
          leadingWalk: item.leadingWalk,
        ));
      }
    }

    // Map choiceId -> 1-based sequential number
    final choiceNumById = <String, int>{};
    for (int i = 0; i < rawChoiceOrder.length; i++) {
      choiceNumById[rawChoiceOrder[i].node.id] = i + 1;
    }

    // Pass 2: Build rich _FlowChoiceNode with option outcomes & destinations
    final flowNodes = <_FlowChoiceNode>[];
    final dayChoiceCounts = List<int>.filled(dayStarts.length, 0);
    final dayBeCounts = List<int>.filled(dayStarts.length, 0);
    final countedBeIds = <String>{};

    for (int i = 0; i < rawChoiceOrder.length; i++) {
      final entry = rawChoiceOrder[i];
      final node = entry.node;
      final dIdx = entry.dayIndex;
      final otherDays = Set<String>.from(allDayStartIds)
        ..remove(dayStarts[dIdx].nodeId);

      dayChoiceCounts[dIdx]++;
      final optInfos = <_OptionBranchInfo>[];
      bool hasBe = false;
      bool hasCg = entry.leadingWalk.cgTags.isNotEmpty;
      int beOptCount = 0;

      for (int oi = 0; oi < node.options.length; oi++) {
        final opt = node.options[oi];
        final walk = _walkLinear(opt.next, otherDays);
        final stop = walk.stopNode;

        _BranchOutcomeKind outcomeKind;
        String? destChoiceId;
        int? destChoiceNum;
        String? beTitle;

        if (stop != null && stop.type == 'choice') {
          outcomeKind = _BranchOutcomeKind.nextChoice;
          destChoiceId = stop.id;
          destChoiceNum = choiceNumById[stop.id];
        } else if (stop != null && stop.type == 'ending') {
          outcomeKind = _BranchOutcomeKind.endingBe;
          beTitle = stop.title;
          hasBe = true;
          beOptCount++;
          if (countedBeIds.add(stop.id)) {
            dayBeCounts[dIdx]++;
          }
        } else if (walk.hitAnotherDay) {
          outcomeKind = _BranchOutcomeKind.nextDay;
        } else {
          outcomeKind = _BranchOutcomeKind.chapterEnd;
        }

        if (walk.cgTags.isNotEmpty) {
          hasCg = true;
        }

        optInfos.add(
          _OptionBranchInfo(
            optionIndex: oi,
            text: opt.text,
            targetNodeId: opt.next ?? node.id,
            firstReplyPreview: walk.firstDialogue,
            outcomeKind: outcomeKind,
            destinationChoiceId: destChoiceId,
            destinationChoiceNumber: destChoiceNum,
            beTitle: beTitle,
            cgTags: walk.cgTags,
            coveredNodeIds: walk.visitedIds,
          ),
        );
      }

      flowNodes.add(
        _FlowChoiceNode(
          nodeId: node.id,
          number: i + 1,
          dayIndex: dIdx,
          dayLabel: entry.dayLabel,
          promptText: entry.leadingWalk.lastDialogue.isNotEmpty
              ? entry.leadingWalk.lastDialogue
              : '对话分支 #${i + 1}',
          contextPreview: entry.leadingWalk.lastTwoMessages,
          leadingCgTags: entry.leadingWalk.cgTags,
          leadingNodeIds: entry.leadingWalk.visitedIds,
          options: optInfos,
          hasBeOutcome: hasBe,
          hasCgOutcome: hasCg,
          isBeOnlyBranch: optInfos.isNotEmpty && beOptCount == optInfos.length,
        ),
      );
    }

    final dayGroups = List.generate(
      dayStarts.length,
      (i) => _DayGroup(
        index: i,
        label: dayStarts[i].label,
        startNodeId: dayStarts[i].nodeId,
        choiceCount: dayChoiceCounts[i],
        beCount: dayBeCounts[i],
      ),
    );

    return _FlowGraphData(
      days: dayGroups,
      nodes: flowNodes,
      totalBes: countedBeIds.length,
    );
  }
}

enum _QuickFilter { all, beOnly, cgOnly }

class StoryTreePage extends StatefulWidget {
  const StoryTreePage({super.key});

  @override
  State<StoryTreePage> createState() => _StoryTreePageState();
}

class _StoryTreePageState extends State<StoryTreePage> {
  String? _builtChapterId;
  _FlowGraphData? _graph;
  int _selectedDayIndex = -1; // -1 = all days
  _QuickFilter _quickFilter = _QuickFilter.all;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureBuilt(StoryGraph? story) {
    if (story == null) {
      _builtChapterId = null;
      _graph = null;
      return;
    }
    if (_builtChapterId == story.id && _graph != null) return;
    _builtChapterId = story.id;
    _graph = _FlowGraphBuilder(story).build();
    _selectedDayIndex = -1;
    _quickFilter = _QuickFilter.all;
  }

  bool _isCurrentNode(_FlowChoiceNode node, String? currentNodeId) {
    if (currentNodeId == null) return false;
    if (node.nodeId == currentNodeId ||
        node.leadingNodeIds.contains(currentNodeId)) {
      return true;
    }
    return node.options.any((o) =>
        o.targetNodeId == currentNodeId ||
        o.coveredNodeIds.contains(currentNodeId));
  }

  List<_FlowChoiceNode> _filteredNodes() {
    final g = _graph;
    if (g == null) return const [];
    final q = _searchQuery.toLowerCase();

    return g.nodes.where((n) {
      if (_selectedDayIndex >= 0 && n.dayIndex != _selectedDayIndex) {
        return false;
      }
      if (_quickFilter == _QuickFilter.beOnly && !n.hasBeOutcome) {
        return false;
      }
      if (_quickFilter == _QuickFilter.cgOnly && !n.hasCgOutcome) {
        return false;
      }
      if (q.isEmpty) return true;
      if ('#${n.number}'.contains(q) ||
          n.promptText.toLowerCase().contains(q) ||
          n.leadingCgTags.any((c) => c.toLowerCase().contains(q))) {
        return true;
      }
      return n.options.any((o) =>
          o.text.toLowerCase().contains(q) ||
          o.firstReplyPreview.toLowerCase().contains(q) ||
          (o.beTitle?.toLowerCase().contains(q) ?? false) ||
          o.cgTags.any((c) => c.toLowerCase().contains(q)));
    }).toList(growable: false);
  }

  Future<void> _jumpToChoice(
    GameController game,
    _FlowChoiceNode node,
  ) async {
    await game.jumpToNode(
      node.nodeId,
      label: '分支 #${node.number}',
      previewMessages: node.contextPreview,
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _jumpToOption(
    GameController game,
    _FlowChoiceNode node,
    _OptionBranchInfo opt,
  ) async {
    final target = opt.targetNodeId;
    if (target == null || target.isEmpty) return;
    final short =
        opt.text.length > 14 ? '${opt.text.substring(0, 14)}…' : opt.text;
    await game.jumpToNode(
      target,
      label: '#${node.number}「$short」',
      chosenOptionText: opt.text,
      previewMessages: node.contextPreview,
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _jumpToDayStart(GameController game, _DayGroup day) async {
    await game.jumpToNode(day.startNodeId, label: day.label);
    if (mounted) Navigator.of(context).pop(true);
  }

  void _scrollToCurrent(List<_FlowChoiceNode> visible, String? currentNodeId) {
    if (currentNodeId == null) return;
    final idx = visible.indexWhere((n) => _isCurrentNode(n, currentNodeId));
    if (idx < 0) return;
    final estimatedOffset = (idx * 230.0).clamp(
      0.0,
      _scrollController.hasClients
          ? _scrollController.position.maxScrollExtent
          : 0.0,
    );
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        estimatedOffset,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final story = game.story;
    _ensureBuilt(story);

    final graph = _graph;
    final currentNodeId = game.currentNodeId;
    final visible = _filteredNodes();
    final hasCurrentInVisible = currentNodeId != null &&
        visible.any((n) => _isCurrentNode(n, currentNodeId));

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('对话分支流程图'),
            Text(
              '${game.activeChapter?.fullTitle ?? ''} · ${graph?.nodes.length ?? 0} 处分支 / ${graph?.totalBes ?? 0} 个 BE',
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          if (hasCurrentInVisible)
            TextButton.icon(
              onPressed: () => _scrollToCurrent(visible, currentNodeId),
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('定位', style: TextStyle(fontSize: 12.5)),
            ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.6),
          child: Divider(height: 0.6),
        ),
      ),
      body: story == null || graph == null
          ? const Center(child: Text('当前未加载章节剧本'))
          : Column(
              children: [
                // Top filter & search panel
                Container(
                  color: AppTheme.chromeDark,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _searchController,
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                        style: const TextStyle(fontSize: 13.5),
                        decoration: InputDecoration(
                          hintText: '搜索台词、选项、分支编号(#12)或 CG(S1-05)...',
                          hintStyle: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                          prefixIcon: const Icon(Icons.search_rounded,
                              size: 19, color: AppTheme.textSecondary),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: AppTheme.inputFill,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (graph.days.length > 1) ...[
                              _FilterPill(
                                label: '全部 (${graph.nodes.length})',
                                selected: _selectedDayIndex == -1,
                                onTap: () =>
                                    setState(() => _selectedDayIndex = -1),
                              ),
                              for (final d in graph.days)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: _FilterPill(
                                    label: '${d.label} (${d.choiceCount})',
                                    selected: _selectedDayIndex == d.index,
                                    onTap: () => setState(
                                        () => _selectedDayIndex = d.index),
                                  ),
                                ),
                              const SizedBox(width: 10),
                            ],
                            _FilterPill(
                              label: '仅 BE 分支',
                              accent: AppTheme.dangerRed,
                              selected: _quickFilter == _QuickFilter.beOnly,
                              onTap: () => setState(() {
                                _quickFilter =
                                    _quickFilter == _QuickFilter.beOnly
                                        ? _QuickFilter.all
                                        : _QuickFilter.beOnly;
                              }),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: '仅含 CG',
                              accent: AppTheme.accentCyan,
                              selected: _quickFilter == _QuickFilter.cgOnly,
                              onTap: () => setState(() {
                                _quickFilter =
                                    _quickFilter == _QuickFilter.cgOnly
                                        ? _QuickFilter.all
                                        : _QuickFilter.cgOnly;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 0.6),
                // Usage hint strip
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  color: const Color(0xFF0A0B0E),
                  child: const Text(
                    '点上方对话节点：回到选项前重选  ·  点下方选项卡片：直接进入该分支',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                const Divider(height: 0.6),
                // Flowchart spine list
                Expanded(
                  child: visible.isEmpty
                      ? const Center(
                          child: Text(
                            '没有符合条件的对话分支',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final node = visible[index];
                            final prevNode =
                                index > 0 ? visible[index - 1] : null;
                            final showDayHeader = prevNode == null ||
                                prevNode.dayIndex != node.dayIndex;
                            final dayGroup = graph.days[node.dayIndex];
                            final isCurrent =
                                _isCurrentNode(node, currentNodeId);
                            final isLastInList = index == visible.length - 1;

                            return Column(
                              children: [
                                if (showDayHeader && graph.days.length > 1)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: index == 0 ? 0 : 12,
                                      bottom: 10,
                                    ),
                                    child: _DayDividerBanner(
                                      day: dayGroup,
                                      onJump: () =>
                                          _jumpToDayStart(game, dayGroup),
                                    ),
                                  ),
                                _FlowChoiceBlock(
                                  node: node,
                                  isCurrent: isCurrent,
                                  currentNodeId: currentNodeId,
                                  showBottomSpine: !isLastInList,
                                  onJumpChoice: () =>
                                      _jumpToChoice(game, node),
                                  onJumpOption: (opt) =>
                                      _jumpToOption(game, node, opt),
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _DayDividerBanner extends StatelessWidget {
  final _DayGroup day;
  final VoidCallback onJump;

  const _DayDividerBanner({required this.day, required this.onJump});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF141A24),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onJump,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AppTheme.accentBlue.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_today_rounded,
                  size: 16, color: AppTheme.accentBlue),
              const SizedBox(width: 8),
              Text(
                day.label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${day.choiceCount} 处分支${day.beCount > 0 ? ' · ${day.beCount} 个 BE' : ''}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                ),
              ),
              const Spacer(),
              const Text(
                '从此天开始',
                style: TextStyle(fontSize: 11.5, color: AppTheme.accentBlue),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded,
                  size: 16, color: AppTheme.accentBlue),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlowChoiceBlock extends StatelessWidget {
  final _FlowChoiceNode node;
  final bool isCurrent;
  final String? currentNodeId;
  final bool showBottomSpine;
  final VoidCallback onJumpChoice;
  final ValueChanged<_OptionBranchInfo> onJumpOption;

  const _FlowChoiceBlock({
    required this.node,
    required this.isCurrent,
    required this.currentNodeId,
    required this.showBottomSpine,
    required this.onJumpChoice,
    required this.onJumpOption,
  });

  @override
  Widget build(BuildContext context) {
    final optCount = node.options.length;
    final useRowLayout = optCount >= 2 && optCount <= 3;

    return Column(
      children: [
        // 1. Decision prompt card (full width on center spine)
        Material(
          color: AppTheme.surfaceDark,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onJumpChoice,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCurrent
                      ? AppTheme.bubbleRight
                      : node.hasBeOutcome
                          ? AppTheme.dangerRed.withValues(alpha: 0.4)
                          : AppTheme.hairline,
                  width: isCurrent ? 1.6 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.bubbleRight.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '分支 #${node.number}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentBlue,
                          ),
                        ),
                      ),
                      if (isCurrent) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.bubbleRight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '当前进度',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                      if (node.hasBeOutcome) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.dangerRed.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '含 BE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.dangerRed,
                            ),
                          ),
                        ),
                      ],
                      for (final cg in node.leadingCgTags) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.accentCyan.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'CG $cg',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppTheme.accentCyan,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      const Icon(Icons.play_arrow_rounded,
                          size: 16, color: AppTheme.textSecondary),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    node.promptText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.38,
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 2. Visual fork connector lines from center spine to option cards
        SizedBox(
          height: 22,
          width: double.infinity,
          child: CustomPaint(
            painter: _BranchConnectorPainter(
              branchCount: useRowLayout ? optCount : 1,
              isFork: true,
              color: const Color(0xFF343A48),
            ),
          ),
        ),

        // 3. Side-by-side option branch cards (or stacked if >3 options)
        if (useRowLayout)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < optCount; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _OptionBranchCard(
                      option: node.options[i],
                      currentChoiceNumber: node.number,
                      isActiveBranch: currentNodeId != null &&
                          (node.options[i].targetNodeId == currentNodeId ||
                              node.options[i].coveredNodeIds
                                  .contains(currentNodeId)),
                      onTap: () => onJumpOption(node.options[i]),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          Column(
            children: [
              for (int i = 0; i < optCount; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: i == optCount - 1 ? 0 : 8),
                  child: _OptionBranchCard(
                    option: node.options[i],
                    currentChoiceNumber: node.number,
                    isActiveBranch: currentNodeId != null &&
                        (node.options[i].targetNodeId == currentNodeId ||
                            node.options[i].coveredNodeIds
                                .contains(currentNodeId)),
                    onTap: () => onJumpOption(node.options[i]),
                  ),
                ),
            ],
          ),

        // 4. Visual merge connector lines back into center spine
        if (showBottomSpine)
          SizedBox(
            height: 26,
            width: double.infinity,
            child: CustomPaint(
              painter: _BranchConnectorPainter(
                branchCount: useRowLayout ? optCount : 1,
                isFork: false,
                color: const Color(0xFF2B303C),
              ),
            ),
          ),
      ],
    );
  }
}

class _OptionBranchCard extends StatelessWidget {
  final _OptionBranchInfo option;
  final int currentChoiceNumber;
  final bool isActiveBranch;
  final VoidCallback onTap;

  const _OptionBranchCard({
    required this.option,
    required this.currentChoiceNumber,
    required this.isActiveBranch,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isBe = option.outcomeKind == _BranchOutcomeKind.endingBe;
    final isEnd = option.outcomeKind == _BranchOutcomeKind.chapterEnd;

    Color borderColor;
    Color bgColor;
    if (isActiveBranch) {
      borderColor = AppTheme.bubbleRight;
      bgColor = const Color(0xFF131D2D);
    } else if (isBe) {
      borderColor = AppTheme.dangerRed.withValues(alpha: 0.45);
      bgColor = const Color(0xFF201316);
    } else if (isEnd) {
      borderColor = AppTheme.accentCyan.withValues(alpha: 0.45);
      bgColor = const Color(0xFF10201A);
    } else {
      borderColor = const Color(0xFF2A2D3A);
      bgColor = const Color(0xFF14151D);
    }

    String destLabel;
    Color destColor;
    switch (option.outcomeKind) {
      case _BranchOutcomeKind.endingBe:
        destLabel = option.beTitle != null && option.beTitle!.isNotEmpty
            ? 'BE · ${option.beTitle}'
            : '进入 BE 结局';
        destColor = AppTheme.dangerRed;
        break;
      case _BranchOutcomeKind.chapterEnd:
        destLabel = '章节终点';
        destColor = AppTheme.accentCyan;
        break;
      case _BranchOutcomeKind.nextDay:
        destLabel = '进入下一天';
        destColor = AppTheme.accentBlue;
        break;
      case _BranchOutcomeKind.nextChoice:
        final dst = option.destinationChoiceNumber;
        if (dst == null) {
          destLabel = '继续剧情';
          destColor = AppTheme.textSecondary;
        } else if (dst == currentChoiceNumber + 1) {
          destLabel = '↳ 汇入 #$dst';
          destColor = AppTheme.textSecondary;
        } else {
          destLabel = '↳ 转向 #$dst';
          destColor = const Color(0xFF818CF8);
        }
        break;
    }

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: borderColor,
              width: isActiveBranch ? 1.5 : 0.9,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '选项 ${option.optionIndex + 1}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isBe
                          ? AppTheme.dangerRed
                          : const Color(0xFF818CF8),
                    ),
                  ),
                  const Spacer(),
                  if (option.cgTags.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppTheme.accentCyan.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        option.cgTags.first,
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: AppTheme.accentCyan,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                option.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary,
                  height: 1.32,
                ),
              ),
              if (option.firstReplyPreview.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '→ ${option.firstReplyPreview}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
              const Spacer(),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: destColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  destLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: destColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws clean orthogonal fork/merge connector lines between the center spine
/// and 1–3 side-by-side option cards.
class _BranchConnectorPainter extends CustomPainter {
  final int branchCount;
  final bool isFork;
  final Color color;

  const _BranchConnectorPainter({
    required this.branchCount,
    required this.isFork,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final midY = size.height / 2;

    if (branchCount <= 1) {
      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), paint);
      if (!isFork) {
        _drawArrowDown(canvas, cx, size.height - 2, paint);
      }
      return;
    }

    // Centers of each equal-width column
    final centers = List<double>.generate(
      branchCount,
      (i) => size.width * (i + 0.5) / branchCount,
    );

    if (isFork) {
      // Trunk down from center to midY
      canvas.drawLine(Offset(cx, 0), Offset(cx, midY), paint);
      // Horizontal bar across columns
      canvas.drawLine(
        Offset(centers.first, midY),
        Offset(centers.last, midY),
        paint,
      );
      // Drops into each column card
      for (final x in centers) {
        canvas.drawLine(Offset(x, midY), Offset(x, size.height), paint);
      }
    } else {
      // Drops from each column card to midY
      for (final x in centers) {
        canvas.drawLine(Offset(x, 0), Offset(x, midY), paint);
      }
      // Horizontal merge bar
      canvas.drawLine(
        Offset(centers.first, midY),
        Offset(centers.last, midY),
        paint,
      );
      // Trunk down to next choice with small arrow
      canvas.drawLine(Offset(cx, midY), Offset(cx, size.height), paint);
      _drawArrowDown(canvas, cx, size.height - 2, paint);
    }
  }

  void _drawArrowDown(Canvas canvas, double x, double y, Paint paint) {
    canvas.drawLine(Offset(x - 3.5, y - 4), Offset(x, y), paint);
    canvas.drawLine(Offset(x + 3.5, y - 4), Offset(x, y), paint);
  }

  @override
  bool shouldRepaint(covariant _BranchConnectorPainter oldDelegate) =>
      oldDelegate.branchCount != branchCount ||
      oldDelegate.isFork != isFork ||
      oldDelegate.color != color;
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? accent;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = accent ?? AppTheme.bubbleRight;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.2)
              : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? activeColor : AppTheme.hairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected
                ? (accent ?? AppTheme.accentBlue)
                : AppTheme.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
