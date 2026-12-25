import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../models/story_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'gallery_page.dart';
import 'settings_page.dart';
import 'story_tree_page.dart';
import 'widgets/im_virtual_keyboard.dart';
import 'widgets/signal_widgets.dart';
import 'widgets/smart_asset_image.dart';

class ChatPage extends StatefulWidget {
  final VoidCallback onOpenMoments;

  const ChatPage({super.key, required this.onOpenMoments});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _keyboardFocusNode = FocusNode();

  int _lastItemCount = 0;
  int _lastSignalDropSeq = -1;
  int _lastCh1ClearNoticeSeq = -1;

  // Built-in IME state for the active choice node
  String? _activeChoiceNodeId;
  int _optionIndex = 0;
  int _typedLength = 0;
  bool _imeOpen = false;
  bool _cursorVisible = true;
  final Set<int> _discoveredOptions = {};
  final Set<int> _fullyTypedOptions = {};
  Timer? _cursorTimer;

  GameController? _gameRef;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _gameRef = context.read<GameController>();
      _lastSignalDropSeq = _gameRef?.signalDropSeq ?? 0;
      _lastCh1ClearNoticeSeq = _gameRef?.ch1ClearNoticeSeq ?? 0;
      _gameRef?.setChatPageOpen(true);
    });
    _cursorTimer = Timer.periodic(const Duration(milliseconds: 520), (_) {
      if (!mounted) return;
      if (_imeOpen || _typedLength > 0) {
        setState(() => _cursorVisible = !_cursorVisible);
      }
    });
  }

  @override
  void dispose() {
    _gameRef?.setChatPageOpen(false);
    _cursorTimer?.cancel();
    _keyboardFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _syncChoiceState(StoryNode? choice) {
    final nextId = choice?.id;
    if (nextId == _activeChoiceNodeId) return;
    _activeChoiceNodeId = nextId;
    _optionIndex = 0;
    _typedLength = 0;
    _discoveredOptions.clear();
    _fullyTypedOptions.clear();
    if (choice != null) {
      _imeOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _keyboardFocusNode.requestFocus();
          _scrollToBottom();
        }
      });
    } else {
      _imeOpen = false;
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onAnyCharKey(GameController game, StoryNode choice) {
    if (choice.options.isEmpty) return;
    final currentText = choice.options[_optionIndex].text;
    if (_typedLength >= currentText.length) {
      // Already full; gentle audio cue
      return;
    }
    game.playKeyClick();
    // Smart chunking: 1 char for short replies, 2 chars for longer ones so typing feels snappy
    final step = currentText.length <= 8 ? 1 : 2;
    setState(() {
      _imeOpen = true;
      _cursorVisible = true;
      _typedLength = math.min(currentText.length, _typedLength + step);
      _discoveredOptions.add(_optionIndex);
      if (_typedLength >= currentText.length) {
        _fullyTypedOptions.add(_optionIndex);
      }
    });
  }

  void _onBackspace(GameController game, StoryNode choice) {
    if (choice.options.isEmpty) return;
    game.playKeyDelete();
    if (_typedLength > 0) {
      final currentText = choice.options[_optionIndex].text;
      final step = currentText.length <= 8 ? 1 : 2;
      final nextLen = math.max(0, _typedLength - step);
      setState(() {
        _cursorVisible = true;
        _typedLength = nextLen;
        // The moment the input box is cleared back to empty, switch to the next option!
        if (_typedLength == 0 && choice.options.length > 1) {
          _optionIndex = (_optionIndex + 1) % choice.options.length;
        }
      });
    } else if (choice.options.length > 1) {
      // Pressing backspace when already empty also cycles to next option
      setState(() {
        _cursorVisible = true;
        _optionIndex = (_optionIndex + 1) % choice.options.length;
      });
    }
  }

  void _onClearAndSwitch(GameController game, StoryNode choice) {
    if (choice.options.isEmpty) return;
    game.playKeyDelete();
    setState(() {
      _imeOpen = true;
      _cursorVisible = true;
      _typedLength = 0;
      if (choice.options.length > 1) {
        _optionIndex = (_optionIndex + 1) % choice.options.length;
      }
    });
  }

  void _onSendOrComplete(GameController game, StoryNode choice) {
    if (choice.options.isEmpty) return;
    final opt = choice.options[_optionIndex];
    if (_typedLength < opt.text.length) {
      // First press completes the rest of the reply so player always sees full text before sending
      game.playKeyClick();
      setState(() {
        _typedLength = opt.text.length;
        _discoveredOptions.add(_optionIndex);
        _fullyTypedOptions.add(_optionIndex);
      });
      return;
    }
    // Full reply typed -> send!
    setState(() {
      _typedLength = 0;
      _imeOpen = false;
    });
    game.selectChoice(opt);
  }

  void _handleHardwareKey(KeyEvent event, GameController game) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;
    final choice = game.pendingManualChoice;
    if (choice == null || choice.options.isEmpty) return;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _onBackspace(game, choice);
      return;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_typedLength > 0) {
        _onSendOrComplete(game, choice);
      } else {
        _onAnyCharKey(game, choice);
      }
      return;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_imeOpen) setState(() => _imeOpen = false);
      return;
    }
    if (key == LogicalKeyboardKey.tab) {
      _onClearAndSwitch(game, choice);
      return;
    }
    // Ignore pure modifier keys
    if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight) {
      return;
    }
    // Any printable character or space advances the predetermined reply
    final ch = event.character;
    if ((ch != null && ch.isNotEmpty) || key == LogicalKeyboardKey.space) {
      _onAnyCharKey(game, choice);
    }
  }

  String _formatDuration(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatClock(int timestampMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _avatarForSpeaker(String speaker, GameController game) {
    final custom = game.findCustomCharacter(speaker);
    if (custom != null) {
      return game.resolveImageSource(custom.avatarSource);
    }
    switch (speaker) {
      case 'unknown':
        return 'assets/icon/未知用户.webp';
      case 'lily':
        return 'assets/icon/Lily.webp';
      case 'iris':
        return 'assets/icon/头像6.webp';
      default:
        final idx = game.effectiveMikoAvatarIndex.clamp(1, 8);
        return 'assets/icon/头像$idx.webp';
    }
  }

  void _showDictionarySheet(BuildContext context, DictionaryEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_rounded,
                    color: AppTheme.accentBlue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.term,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Chip(
                  label: Text(entry.chapterName,
                      style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              entry.definition,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.65,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showJumpDaySheet(BuildContext context, GameController game) {
    final days = game.story?.days ?? const <DayMarker>[];
    if (days.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前章节没有按天分段标记')),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${game.activeChapter?.fullTitle ?? ''} · 时间节点',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: days
                  .map(
                    (d) => FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        game.jumpToDay(d);
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 17),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showCh1ClearNoticeDialog() {
    const groupId = '210972202';
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.campaign_outlined,
                      color: AppTheme.accentCyan, size: 22),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '第一章重置版通关说明',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                '感谢体验《异次元通讯》重置版第一章！\n\n'
                '目前仅完成了第一章的剧情重构、新分支与演出重置；第二章及后续章节暂时还是原版内容（尚未重置，不过仍可直接继续游玩）。\n\n'
                '欢迎加入同人交流群（群号：$groupId），第一时间查看后续章节重置进度与最新消息！',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: Image.asset(
                      'assets/images/community_group_qr.jpg',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(const ClipboardData(text: groupId));
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text('已复制群号：$groupId'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('复制群号'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('我知道了'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final choice = game.pendingManualChoice;
    _syncChoiceState(choice);

    final messages = game.messages;
    final showTypingBubble = game.isTyping;
    final totalItems = messages.length + (showTypingBubble ? 1 : 0);

    if (totalItems != _lastItemCount) {
      _lastItemCount = totalItems;
      _scrollToBottom();
    }

    if (_lastSignalDropSeq >= 0 && game.signalDropSeq != _lastSignalDropSeq) {
      _lastSignalDropSeq = game.signalDropSeq;
      final fromBars = game.signalDropFrom;
      final toBars = game.signalDropTo;
      final onPulse = game.signalFeedbackForCurrentRun();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showSignalDropOverlay(
          context,
          onPulse: onPulse,
          fromBars: fromBars,
          toBars: toBars,
        );
      });
    }

    if (_lastCh1ClearNoticeSeq >= 0 &&
        game.ch1ClearNoticeSeq != _lastCh1ClearNoticeSeq) {
      _lastCh1ClearNoticeSeq = game.ch1ClearNoticeSeq;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showCh1ClearNoticeDialog();
      });
    }

    final chapterDict = game.dictionaryForCurrentChapter();
    final isDev = game.settings.developerMode;

    Color statusDotColor;
    String statusText;
    if (game.isTyping) {
      statusDotColor = AppTheme.onlineGreen;
      statusText = '对方正在输入...';
    } else if (game.isWaiting) {
      statusDotColor = AppTheme.textSecondary;
      statusText = (isDev && game.settings.showWaitEta)
          ? '离线 · 预计 ${_formatDuration(game.remainingWaitSeconds)} 后上线'
          : '离线';
    } else if (game.reachedBe || game.isSignalLocked) {
      statusDotColor = AppTheme.dangerRed;
      statusText = game.isSignalLocked ? 'NO SIGNAL' : 'ERR · 连接中断';
    } else if (game.chapterCompleted) {
      statusDotColor = AppTheme.accentCyan;
      statusText = '本次通讯已结束';
    } else {
      statusDotColor = AppTheme.onlineGreen;
      statusText = '在线 - WiFi';
    }

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: (e) => _handleHardwareKey(e, game),
      child: Scaffold(
        backgroundColor: AppTheme.bgDark,
        appBar: AppBar(
          backgroundColor: game.isOriginalThemeUnlocked
              ? AppTheme.chromeDark.withValues(alpha: 0.9)
              : AppTheme.chromeDark,
          titleSpacing: 6,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(0.6),
            child: Divider(height: 0.6),
          ),
          leading: IconButton(
            tooltip: '返回消息列表',
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          // Left-aligned IM header: Name + green dot "在线 - WiFi"
          title: GestureDetector(
            onTap: widget.onOpenMoments,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlitchableText(
                      game.activeContactName,
                      signalBars: game.signalBars,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (isDev && (game.activeChapter?.title.isNotEmpty ?? false)) ...[
                      const SizedBox(width: 6),
                      Text(
                        game.activeChapter!.title,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                    if (game.isMemoryReplayMode) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppTheme.accentCyan.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '回忆',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppTheme.accentCyan,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusDotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    GlitchableText(
                      statusText,
                      signalBars: game.signalBars,
                      style: TextStyle(
                        fontSize: 11,
                        color: game.isTyping
                            ? AppTheme.accentBlue
                            : (game.reachedBe || game.isSignalLocked)
                                ? AppTheme.dangerRed
                                : AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    SignalBarsIcon(bars: game.signalBars, height: 11,
                      interference: game.signalInterference),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            if (isDev &&
                game.settings.showDevToolbarButtons &&
                game.choiceHistory.isNotEmpty)
              IconButton(
                tooltip: '[DEV] 回溯上一选择',
                icon: const Icon(Icons.undo_rounded, size: 20),
                onPressed: () => game.rewindToLastChoice(),
              ),
            if (isDev && game.settings.showDevToolbarButtons)
              IconButton(
                tooltip: '[DEV] 选择对话进度（分支树状图）',
                icon: const Icon(Icons.account_tree_rounded, size: 20),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (_) => const StoryTreePage(),
                    ),
                  );
                },
              ),
            if (isDev && game.settings.showDevToolbarButtons)
              IconButton(
                tooltip: '[DEV] 章节时间线',
                icon: const Icon(Icons.history_rounded, size: 21),
                onPressed: () => _showJumpDaySheet(context, game),
              ),
            IconButton(
              tooltip: '聊天设置',
              icon: const Icon(Icons.menu_rounded, size: 24),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
                );
              },
            ),
          ],
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 600),
                  opacity: game.isOriginalThemeUnlocked ? 1.0 : 0.0,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/聊天背景.webp',
                        fit: BoxFit.cover,
                      ),
                      ColoredBox(
                        color: Colors.black.withValues(alpha: 0.56),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (_imeOpen) setState(() => _imeOpen = false);
                },
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  itemCount: totalItems,
                  itemBuilder: (context, index) {
                    if (showTypingBubble && index == messages.length) {
                      return _TypingIndicatorRow(
                        avatarAsset:
                            _avatarForSpeaker(game.typingSpeaker, game),
                      );
                    }
                    final msg = messages[index];
                    final showTimePill = index == 0 ||
                        (msg.timestampMs - messages[index - 1].timestampMs) >
                            180000;
                    return Column(
                      children: [
                        if (showTimePill &&
                            msg.kind != ChatMessageKind.system &&
                            msg.timestampMs > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 12),
                            child: Text(
                              _formatClock(msg.timestampMs),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        _AnimatedMessageEntry(
                          key: ValueKey(msg.id),
                          child: _buildMessageItem(
                              context, game, msg, chapterDict),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
                _buildBottomArea(context, game, choice),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    GameController game,
    ChatMessage msg,
    List<DictionaryEntry> chapterDict,
  ) {
    if (msg.kind == ChatMessageKind.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              msg.text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    if (msg.kind == ChatMessageKind.right) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: msg.mediaType == 'sticker' && msg.asset.isNotEmpty
                  ? Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SmartAssetImage(
                          game.resolveImageSource(msg.asset),
                          width: 88,
                          height: 88,
                          fit: BoxFit.contain,
                        ),
                      ),
                    )
                  : Container(
                constraints: const BoxConstraints(maxWidth: 276),
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppTheme.bubbleRightTop, AppTheme.bubbleRight],
                  ),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(14),
                    topRight: Radius.circular(4),
                    bottomLeft: Radius.circular(14),
                    bottomRight: Radius.circular(14),
                  ),
                ),
                child: Text(
                  msg.text,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.42,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF242834),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: const Icon(Icons.person_rounded,
                  size: 21, color: Colors.white70),
            ),
          ],
        ),
      );
    }

    final avatarAsset = _avatarForSpeaker(msg.speaker, game);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: msg.speaker == 'unknown' ? null : widget.onOpenMoments,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: ClipOval(
                child: SmartAssetImage(
                  avatarAsset,
                  width: 38,
                  height: 38,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (msg.speakerDisplay.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 3),
                    child: Text(
                      msg.speakerDisplay,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                if (msg.kind == ChatMessageKind.image)
                  msg.mediaType == 'sticker'
                      ? Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SmartAssetImage(
                              game.resolveImageSource(msg.asset),
                              width: 88,
                              height: 88,
                              fit: BoxFit.contain,
                            ),
                          ),
                        )
                      : GestureDetector(
                          onTap: () => openPhotoViewer(
                              context, game.resolveImageSource(msg.asset), msg.imageId),
                          child: Container(
                            width: 200,
                            height: 267,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B1F2A),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  const Center(
                                    child: Icon(Icons.image_outlined,
                                        size: 28, color: Colors.white24),
                                  ),
                                  SmartAssetImage(
                                    game.resolveImageSource(msg.asset),
                                    width: 200,
                                    height: 267,
                                    fit: BoxFit.cover,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                else if (msg.kind == ChatMessageKind.voice)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => game.playVoice(msg.asset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.bubbleLeft,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(4),
                          topRight: Radius.circular(14),
                          bottomLeft: Radius.circular(14),
                          bottomRight: Radius.circular(14),
                        ),
                        border: Border.all(
                          color: AppTheme.accentBlue.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.graphic_eq_rounded,
                              color: AppTheme.accentBlue, size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              msg.text,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    constraints: const BoxConstraints(maxWidth: 276),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 10),
                    decoration: const BoxDecoration(
                      color: AppTheme.bubbleLeft,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(4),
                        topRight: Radius.circular(14),
                        bottomLeft: Radius.circular(14),
                        bottomRight: Radius.circular(14),
                      ),
                    ),
                    child: msg.effect == 'glitch_vanish'
                        ? _GlitchVanishText(
                            key: ValueKey('gv_${msg.id}'),
                            originalText: msg.text,
                            fallbackText: msg.fallbackText.isNotEmpty
                                ? msg.fallbackText
                                : '消息未送达',
                            timestampMs: msg.timestampMs,
                          )
                        : (msg.effect == 'recall'
                            ? _RecallMessageText(
                                key: ValueKey('rc_${msg.id}'),
                                originalText: msg.text,
                                recalledText: msg.fallbackText.isNotEmpty
                                    ? msg.fallbackText
                                    : '${msg.speakerDisplay.isNotEmpty ? msg.speakerDisplay : game.activeContactName} 撤回了一条消息',
                                timestampMs: msg.timestampMs,
                              )
                            : _buildRichTextWithDict(
                                context,
                                msg.text,
                                chapterDict,
                                game.signalBars,
                              )),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRichTextWithDict(
    BuildContext context,
    String text,
    List<DictionaryEntry> chapterDict,
    int signalBars,
  ) {
    const baseStyle = TextStyle(
      fontSize: 15,
      height: 1.42,
      color: AppTheme.textPrimary,
    );

    final uri = Uri.tryParse(text.trim());
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !RegExp(r'\s').hasMatch(text.trim())) {
      return InkWell(
        onTap: () async {
          final opened = await const MethodChannel('yishijie/website')
              .invokeMethod<bool>('openWebsite', uri.toString());
          if (opened != true && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('无法打开浏览器')),
            );
          }
        },
        child: Text(
          text,
          style: baseStyle.copyWith(
            color: AppTheme.accentBlue,
            decoration: TextDecoration.underline,
          ),
        ),
      );
    }

    if (chapterDict.isEmpty) {
      return GlitchableText(
        text,
        signalBars: signalBars,
        style: baseStyle,
      );
    }

    final matches = <_TermMatch>[];
    for (final entry in chapterDict) {
      final idx = text.indexOf(entry.term);
      if (idx >= 0) {
        matches.add(_TermMatch(idx, idx + entry.term.length, entry));
      }
    }
    if (matches.isEmpty) {
      return GlitchableText(
        text,
        signalBars: signalBars,
        style: baseStyle,
      );
    }
    matches.sort((a, b) => a.start.compareTo(b.start));

    final links = <GlitchLinkRange>[];
    int cursor = 0;
    for (final m in matches) {
      if (m.start < cursor) continue;
      links.add(
        GlitchLinkRange(
          start: m.start,
          end: m.end,
          onTap: () => _showDictionarySheet(context, m.entry),
        ),
      );
      cursor = m.end;
    }

    return GlitchableText(
      text,
      signalBars: signalBars,
      style: baseStyle,
      links: links,
    );
  }

  Widget _buildBottomArea(
    BuildContext context,
    GameController game,
    StoryNode? choice,
  ) {
    final isDev = game.settings.developerMode;

    if (game.reachedBe || game.isSignalLocked) {
      final locked = game.isSignalLocked;
      final inMemory = game.isMemoryReplayMode && !locked;
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: locked ? const Color(0xFF1A0C10) : const Color(0xFF1D1216),
          border: Border(
            top: BorderSide(
              color: AppTheme.dangerRed.withValues(alpha: locked ? 0.45 : 0.25),
              width: 0.8,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                SignalBarsIcon(bars: game.signalBars, height: 15),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    locked
                        ? 'NO SIGNAL · 信道锁定'
                        : inMemory
                            ? '回忆分支中断 · 未影响当前信号'
                            : 'ERR 0x04 · 连接中断',
                    style: TextStyle(
                      fontSize: 13,
                      letterSpacing: 0.6,
                      color: locked ? AppTheme.dangerRed : AppTheme.textPrimary,
                    ),
                  ),
                ),
                if (!locked) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () => game.rewindFromBe(),
                    child: const Text('重连'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (game.chapterCompleted) {
      final nextCh = game.nextChapterAfterActive;
      return Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Color(0xFF101F1A),
          border: Border(top: BorderSide(color: AppTheme.hairline, width: 0.7)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.sensors_rounded,
                    color: AppTheme.accentCyan, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    nextCh != null
                        ? '本次通讯已结束 · 检测到新信号'
                        : '本次通讯已结束 · 已收录至回忆',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                if (nextCh != null) ...[
                  FilledButton.tonal(
                    onPressed: () => game.openChapter(nextCh.id),
                    child: const Text('接入新信号'),
                  ),
                  const SizedBox(width: 4),
                ],
                TextButton(
                  onPressed: () {
                    final id = game.activeChapter?.id;
                    if (id != null) game.openChapter(id, restart: true);
                  },
                  child: const Text('重温'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // IM input bar (works both when idle/waiting and when typing via built-in keyboard)
    final hasChoice = choice != null && choice.options.isNotEmpty;
    final currentFullText =
        hasChoice ? choice.options[_optionIndex].text : '';
    final typedText = hasChoice
        ? currentFullText.substring(
            0, math.min(_typedLength, currentFullText.length))
        : '';
    final chaseLeft = game.choiceRemainingSec;
    final chaseTotal = game.choiceTotalTimeoutSec;
    final isTimedChoice = hasChoice && chaseLeft != null && chaseTotal > 0;
    final allOptionsExplored =
        hasChoice && _fullyTypedOptions.length >= choice.options.length;
    final previewEnabled = allOptionsExplored || isTimedChoice;
    final remainingPreviewText = (previewEnabled &&
            typedText.length < currentFullText.length)
        ? currentFullText.substring(typedText.length)
        : '';
    final canSend = hasChoice &&
        typedText.length == currentFullText.length &&
        typedText.isNotEmpty;

    String idlePlaceholder;
    if (hasChoice) {
      idlePlaceholder = '点击此处或敲键盘回复...';
    } else if (game.isWaiting) {
      idlePlaceholder = (isDev && game.settings.showWaitEta)
          ? '${game.waitLabel}（${_formatDuration(game.remainingWaitSeconds)}）'
          : '对方已离线';
    } else if (game.isTyping) {
      idlePlaceholder = '对方正在输入中...';
    } else {
      idlePlaceholder = '';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isTimedChoice)
          Container(
            width: double.infinity,
            color: chaseLeft <= 3
                ? AppTheme.dangerRed.withValues(alpha: 0.24)
                : Colors.amber.withValues(alpha: 0.16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 15,
                      color: chaseLeft <= 3
                          ? AppTheme.dangerRed
                          : Colors.amberAccent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '紧急限时回复 · 剩余 $chaseLeft 秒',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: chaseLeft <= 3
                            ? AppTheme.dangerRed
                            : Colors.amberAccent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: (chaseLeft / chaseTotal).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: Colors.white12,
                    color: chaseLeft <= 3
                        ? AppTheme.dangerRed
                        : Colors.amberAccent,
                  ),
                ),
              ],
            ),
          ),
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: AppTheme.chromeDark,
            border:
                Border(top: BorderSide(color: AppTheme.hairline, width: 0.7)),
          ),
          child: SafeArea(
            top: false,
            bottom: !(hasChoice && _imeOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Icon(Icons.mic_none_rounded,
                    color: AppTheme.textSecondary, size: 25),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (hasChoice) {
                      _keyboardFocusNode.requestFocus();
                      setState(() => _imeOpen = true);
                      _scrollToBottom();
                    }
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppTheme.inputFill,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: hasChoice && _imeOpen
                            ? AppTheme.bubbleRight.withValues(alpha: 0.55)
                            : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    child: hasChoice &&
                            (typedText.isNotEmpty || _imeOpen || isTimedChoice)
                        ? Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: typedText,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                if (typedText.isNotEmpty || _imeOpen)
                                  TextSpan(
                                    text: _cursorVisible ? '|' : ' ',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      color: AppTheme.bubbleRight,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (remainingPreviewText.isNotEmpty)
                                  TextSpan(
                                    text: remainingPreviewText,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: AppTheme.textSecondary
                                          .withValues(alpha: 0.48),
                                    ),
                                  )
                                else if (typedText.isEmpty)
                                  TextSpan(
                                    text: '随意打字输入回复',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: AppTheme.textSecondary
                                          .withValues(alpha: 0.65),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : Text(
                            idlePlaceholder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: hasChoice
                                  ? AppTheme.accentBlue.withValues(alpha: 0.85)
                                  : AppTheme.textSecondary,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (hasChoice && typedText.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: canSend
                          ? AppTheme.bubbleRight
                          : AppTheme.bubbleRight.withValues(alpha: 0.7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: () => _onSendOrComplete(game, choice),
                    child: Text(
                      canSend ? '发送' : '补全',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                )
              else if (game.isWaiting &&
                  isDev &&
                  game.settings.showSkipWaitButton)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                  ),
                  onPressed: () => game.skipCurrentWait(),
                  child: const Text('跳过', style: TextStyle(fontSize: 12.5)),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sentiment_satisfied_alt_outlined,
                          color: AppTheme.textSecondary, size: 25),
                      SizedBox(width: 8),
                      Icon(Icons.add_circle_outline_rounded,
                          color: AppTheme.textSecondary, size: 25),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (hasChoice && _imeOpen)
        ImVirtualKeyboard(
          currentOptionIndex: _optionIndex,
          totalOptions: choice.options.length,
          discoveredOptions: _discoveredOptions,
          allOptionsExplored: previewEnabled,
          canSend: canSend,
          hasText: typedText.isNotEmpty,
          onAnyCharKey: () => _onAnyCharKey(game, choice),
          onBackspace: () => _onBackspace(game, choice),
          onClearAndSwitch: () => _onClearAndSwitch(game, choice),
          onSendOrComplete: () => _onSendOrComplete(game, choice),
          onHide: () => setState(() => _imeOpen = false),
        ),
      ],
    );
  }
}

class _AnimatedMessageEntry extends StatelessWidget {
  final Widget child;

  const _AnimatedMessageEntry({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 8),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _TypingIndicatorRow extends StatefulWidget {
  final String avatarAsset;

  const _TypingIndicatorRow({required this.avatarAsset});

  @override
  State<_TypingIndicatorRow> createState() => _TypingIndicatorRowState();
}

class _TypingIndicatorRowState extends State<_TypingIndicatorRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipOval(
            child: SmartAssetImage(
              widget.avatarAsset,
              width: 38,
              height: 38,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: AppTheme.bubbleLeft,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
            ),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, _) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final phase = (_controller.value * 2 * math.pi) - i * 0.9;
                    final dy = math.sin(phase) * 2.5;
                    final alpha = 0.45 + 0.55 * ((math.sin(phase) + 1) / 2);
                    return Transform.translate(
                      offset: Offset(0, -dy),
                      child: Container(
                        width: 6,
                        height: 6,
                        margin: EdgeInsets.only(right: i < 2 ? 5 : 0),
                        decoration: BoxDecoration(
                          color: AppTheme.textSecondary.withValues(alpha: alpha),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TermMatch {
  final int start;
  final int end;
  final DictionaryEntry entry;

  _TermMatch(this.start, this.end, this.entry);
}

class _GlitchVanishText extends StatefulWidget {
  final String originalText;
  final String fallbackText;
  final int timestampMs;

  const _GlitchVanishText({
    super.key,
    required this.originalText,
    required this.fallbackText,
    required this.timestampMs,
  });

  @override
  State<_GlitchVanishText> createState() => _GlitchVanishTextState();
}

class _GlitchVanishTextState extends State<_GlitchVanishText> {
  static const _glitchGlyphs = '▓▒░█#@%&?!*¥§∆≈≠';
  Timer? _phaseTimer;
  Timer? _tickTimer;
  int _phase = 0; // 0: original, 1: glitching, 2: vanished fallback
  String _glitched = '';

  @override
  void initState() {
    super.initState();
    final ageMs = DateTime.now().millisecondsSinceEpoch - widget.timestampMs;
    if (ageMs > 3000 || ageMs < -1000) {
      _phase = 2;
      return;
    }
    _phase = 0;
    _phaseTimer = Timer(const Duration(milliseconds: 450), _startGlitch);
  }

  void _startGlitch() {
    if (!mounted) return;
    final rng = math.Random();
    setState(() {
      _phase = 1;
      _glitched = _scramble(widget.originalText, rng);
    });
    _tickTimer = Timer.periodic(const Duration(milliseconds: 70), (_) {
      if (!mounted) return;
      setState(() {
        _glitched = _scramble(widget.originalText, rng);
      });
    });
    _phaseTimer = Timer(const Duration(milliseconds: 650), () {
      _tickTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _phase = 2;
      });
    });
  }

  String _scramble(String src, math.Random rng) {
    final buf = StringBuffer();
    for (var i = 0; i < src.length; i++) {
      buf.write(_glitchGlyphs[rng.nextInt(_glitchGlyphs.length)]);
    }
    return buf.toString();
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == 0) {
      return Text(
        widget.originalText,
        style: const TextStyle(
          fontSize: 15,
          height: 1.45,
          color: AppTheme.textPrimary,
        ),
      );
    }
    if (_phase == 1) {
      return Text(
        _glitched,
        style: const TextStyle(
          fontSize: 15,
          height: 1.45,
          color: AppTheme.dangerRed,
          fontFamily: 'monospace',
          letterSpacing: 1.0,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.error_outline_rounded,
          size: 14,
          color: AppTheme.textSecondary,
        ),
        const SizedBox(width: 5),
        Text(
          widget.fallbackText,
          style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            color: AppTheme.textSecondary,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

class _RecallMessageText extends StatefulWidget {
  final String originalText;
  final String recalledText;
  final int timestampMs;

  const _RecallMessageText({
    super.key,
    required this.originalText,
    required this.recalledText,
    required this.timestampMs,
  });

  @override
  State<_RecallMessageText> createState() => _RecallMessageTextState();
}

class _RecallMessageTextState extends State<_RecallMessageText> {
  Timer? _timer;
  bool _recalled = false;

  @override
  void initState() {
    super.initState();
    final ageMs = DateTime.now().millisecondsSinceEpoch - widget.timestampMs;
    if (ageMs > 3000 || ageMs < -1000) {
      _recalled = true;
      return;
    }
    _timer = Timer(const Duration(milliseconds: 1250), () {
      if (!mounted) return;
      setState(() => _recalled = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _recalled
          ? Row(
              key: const ValueKey('recalled'),
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.undo_rounded,
                  size: 14,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    widget.recalledText,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppTheme.textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            )
          : Text(
              widget.originalText,
              key: const ValueKey('original'),
              style: const TextStyle(
                fontSize: 15,
                height: 1.45,
                color: AppTheme.textPrimary,
              ),
            ),
    );
  }
}
