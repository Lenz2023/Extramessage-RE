import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../main.dart' show diagDartErrors, kEnableDiagnostics;
import '../models/changelog.dart';
import '../services/keep_alive_service.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'messages_list_page.dart';
import 'chat_page.dart';
import 'moments_page.dart';
import 'profile_page.dart';
import 'widgets/changelog_dialog.dart';
import 'widgets/keep_alive_sheet.dart';
import 'widgets/signal_launch.dart';
import 'widgets/signal_widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tabIndex = 0;
  bool _draggingTabs = false;
  int _lastShownBannerSeq = 0;
  bool _checkedStartupDialogs = false;
  bool _launchDone = false;
  int _lastDrop = 0;
  static const _websiteChannel = MethodChannel('yishijie/website');
  bool _checkedInitialWebsiteLink = false;
  bool _drainingWebsiteLink = false;
  bool _linkRequested = false;

  bool get _supportsWebsiteLinks =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_supportsWebsiteLinks) {
      _websiteChannel.setMethodCallHandler((call) async {
        if (call.method == 'linkReady' && mounted) {
          await _drainWebsiteLink();
        }
      });
    }
  }

  @override
  void dispose() {
    if (_supportsWebsiteLinks) {
      _websiteChannel.setMethodCallHandler(null);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final game = context.read<GameController>();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      game.setAppInBackground(true);
    } else if (state == AppLifecycleState.resumed) {
      game.setAppInBackground(false);
      if (_supportsWebsiteLinks) {
        _drainWebsiteLink();
      }
    }
  }

  Future<void> _drainWebsiteLink() async {
    if (!mounted || !_supportsWebsiteLinks) return;
    if (_drainingWebsiteLink) {
      _linkRequested = true;
      return;
    }
    final game = context.read<GameController>();
    if (!game.initialized) return;
    _drainingWebsiteLink = true;
    try {
      // Drain any queued links, including those arriving while a save is pending.
      while (mounted) {
        final link = await _websiteChannel.invokeMethod<String>('takeLink');
        if (link == null || !mounted) break;
        final accepted = await game.receiveBook(link);
        if (!mounted) return;
        if (!accepted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('当前无法分享这条馆藏记录')));
          continue;
        }
        if (!_launchDone) {
          setState(() => _launchDone = true);
          game.finishLaunchAudio();
        }
        _checkedStartupDialogs = true;
        if (game.isChatPageOpen) continue;
        final navigator = Navigator.of(context);
        navigator.popUntil((route) => route.isFirst);
        _switchTab(0, game);
        navigator.push(
          MaterialPageRoute<void>(
            builder: (ctx) => ChatPage(
              onOpenMoments: () {
                Navigator.of(ctx).pop();
                _switchTab(1, game);
              },
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Website link: $e');
    } finally {
      _drainingWebsiteLink = false;
      if (_linkRequested && mounted) {
        _linkRequested = false;
        _drainWebsiteLink();
      }
    }
  }

  void _switchTab(int index, GameController game) {
    setState(() => _tabIndex = index);
    if (index == 1) {
      game.markMomentsAsRead();
    }
  }

  Future<void> _maybeShowStartupDialogs(GameController game) async {
    if (_checkedStartupDialogs) return;
    _checkedStartupDialogs = true;
    if (game.isDraftPlaytest) return;

    if (game.lastSeenChangelogVersion != AppChangelog.currentVersion) {
      await game.markChangelogSeen(AppChangelog.currentVersion);
      if (!mounted) return;
      await showChangelogDialog(context, latestOnly: true);
      if (!mounted) return;
    }

    if (!KeepAliveService.isAndroid || game.hasSeenKeepAlivePrompt) return;
    final status = await KeepAliveService.getStatus();
    if (!mounted) return;
    if (!status.allRecommendedGranted) {
      await game.markKeepAlivePromptSeen();
      if (!mounted) return;
      await showKeepAliveGuideDialog(context);
    }
  }

  Future<void> _openDiagDialog() async {
    String report;
    try {
      const ch = MethodChannel('yishijie/diag');
      report = await ch.invokeMethod<String>('getDiagReport') ?? '(empty)';
    } catch (e) {
      report = 'Channel error: $e';
    }
    if (diagDartErrors.isNotEmpty) {
      report =
          '$report\n=== DART ERRORS ===\n${diagDartErrors.join('\n---\n')}';
    } else {
      report = '$report\n=== DART ERRORS ===\n(none)';
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceElevated,
        title: const Text('诊断日志（点击下方复制发给开发者）', style: TextStyle(fontSize: 14)),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: SingleChildScrollView(
            child: SelectableText(
              report,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('诊断日志已复制到剪贴板')));
              }
            },
            child: const Text('一键复制日志'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    if (game.isDraftPlaytest) _launchDone = true;
    // A fatal drop can also arrive while the player is on another route.
    if (_lastDrop != game.signalDropSeq) {
      _lastDrop = game.signalDropSeq;
      if (_launchDone &&
          game.initialized &&
          game.isSignalLocked &&
          game.signalDropFrom > 0 &&
          game.signalDropTo == 0) {
        final seq = _lastDrop;
        final from = game.signalDropFrom;
        final pulse = game.signalFeedbackForCurrentRun();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || game.signalDropSeq != seq || !game.isSignalLocked) {
            return;
          }
          showSignalDropOverlay(
            context,
            onPulse: pulse,
            fromBars: from,
            toBars: 0,
          );
        });
      }
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (game.initialized)
          _home(game)
        else
          const ColoredBox(color: Colors.black),
        if (!_launchDone)
          SignalLaunch(
            ready: game.initialized,
            returning: game.hasSeenLaunch,
            locked: game.isSignalLocked,
            onScan: game.startLaunchScan,
            onDone: () async {
              if (!mounted) return;
              setState(() => _launchDone = true);
              game.finishLaunchAudio();
              if (!game.hasSeenLaunch) {
                try {
                  await game.markLaunchSeen();
                } catch (error) {
                  debugPrint('Saving launch preference: $error');
                }
              }
            },
          ),
      ],
    );
  }

  Widget _home(GameController game) {
    // If user is already viewing Moments tab when a new moment arrives, mark read
    if (!_draggingTabs && _tabIndex == 1 && game.unreadMomentsCount > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_draggingTabs && _tabIndex == 1) {
          game.markMomentsAsRead();
        }
      });
    }

    if (_launchDone &&
        game.bannerSeq != _lastShownBannerSeq &&
        game.lastBannerText != null) {
      _lastShownBannerSeq = game.bannerSeq;
      final text = game.lastBannerText!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
          );
      });
    }

    if (_launchDone && !_checkedStartupDialogs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !game.isChatPageOpen) _maybeShowStartupDialogs(game);
      });
    }

    if (_supportsWebsiteLinks && !_checkedInitialWebsiteLink) {
      _checkedInitialWebsiteLink = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _drainWebsiteLink();
      });
    }

    final pages = [
      MessagesListPage(onOpenMoments: () => _switchTab(1, game)),
      const MomentsPage(),
      ProfilePage(
        onDiagnostics: kEnableDiagnostics ? _openDiagDialog : null,
        onReturnToChat: () => _switchTab(0, game),
      ),
    ];

    final unreadCount = game.unreadMomentsCount;
    final unreadChat = game.unreadChatCount;

    final content = Scaffold(
      body: ContactTabPages(
        index: _tabIndex,
        pages: pages,
        onPageChanged: (i) {
          if (i != _tabIndex) {
            _switchTab(i, game);
          }
        },
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF000000),
          border: Border(
            top: BorderSide(color: Color(0x16FFFFFF), width: 0.5),
          ),
        ),
        child: SlidingTabBar(
          onPreview: (index) {
            if (!_draggingTabs || index != _tabIndex) {
              setState(() {
                _draggingTabs = true;
                _tabIndex = index;
              });
            }
          },
          onFinish: () {
            _draggingTabs = false;
            _switchTab(_tabIndex, game);
          },
          child: BottomNavigationBar(
            currentIndex: _tabIndex,
            onTap: (i) => _switchTab(i, game),
            type: BottomNavigationBarType.fixed,
            backgroundColor: const Color(0xFF000000),
            selectedItemColor: const Color(0xFF0099FF),
            unselectedItemColor: const Color(0xFF8C8F98),
            selectedFontSize: 10.5,
            unselectedFontSize: 10.5,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
            elevation: 0,
            items: [
              BottomNavigationBarItem(
                icon: Badge(
                  isLabelVisible: unreadChat > 0,
                  backgroundColor: AppTheme.dangerRed,
                  label: Text(
                    '$unreadChat',
                    style: const TextStyle(fontSize: 10),
                  ),
                  child: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 22,
                  ),
                ),
                activeIcon: Badge(
                  isLabelVisible: unreadChat > 0,
                  backgroundColor: AppTheme.dangerRed,
                  label: Text(
                    '$unreadChat',
                    style: const TextStyle(fontSize: 10),
                  ),
                  child: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 22,
                  ),
                ),
                label: '消息',
              ),
              BottomNavigationBarItem(
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  backgroundColor: AppTheme.dangerRed,
                  label: Text(
                    '$unreadCount',
                    style: const TextStyle(fontSize: 10),
                  ),
                  child: const Icon(Icons.star_outline_rounded, size: 23),
                ),
                activeIcon: const Icon(Icons.star_outline_rounded, size: 23),
                label: '动态',
              ),
              BottomNavigationBarItem(
                icon: Badge(
                  isLabelVisible: game.hasUnreadSignalTraces,
                  backgroundColor: AppTheme.accentCyan,
                  smallSize: 7,
                  child: const Icon(Icons.person_outline_rounded, size: 23),
                ),
                activeIcon: Badge(
                  isLabelVisible: game.hasUnreadSignalTraces,
                  backgroundColor: AppTheme.accentCyan,
                  smallSize: 7,
                  child: const Icon(Icons.person_outline_rounded, size: 23),
                ),
                label: '我的',
              ),
            ],
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 620) {
          return content;
        }
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A0C10), Color(0xFF151922)],
            ),
          ),
          child: Center(
            child: Container(
              width: 440,
              height: constraints.maxHeight > 900
                  ? 860
                  : constraints.maxHeight - 24,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 36,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: content,
            ),
          ),
        );
      },
    );
  }
}

class SlidingTabBar extends StatelessWidget {
  const SlidingTabBar({
    super.key,
    required this.child,
    required this.onPreview,
    required this.onFinish,
  });
  final BottomNavigationBar child;
  final ValueChanged<int> onPreview;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void preview(Offset point) {
        final count = child.items.length;
        final i = (point.dx / box.maxWidth * count).floor().clamp(0, count - 1);
        onPreview(
          Directionality.of(context) == TextDirection.rtl ? count - 1 - i : i,
        );
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (e) => preview(e.localPosition),
        onHorizontalDragUpdate: (e) => preview(e.localPosition),
        onHorizontalDragEnd: (_) => onFinish(),
        onHorizontalDragCancel: onFinish,
        child: child,
      );
    },
  );
}

class ContactTabPages extends StatefulWidget {
  const ContactTabPages({
    super.key,
    required this.index,
    required this.pages,
    this.onPageChanged,
  });

  final int index;
  final List<Widget> pages;
  final ValueChanged<int>? onPageChanged;

  @override
  State<ContactTabPages> createState() => _ContactTabPagesState();
}

class _ContactTabPagesState extends State<ContactTabPages> {
  late final PageController _pageController;
  int? _animatingTarget;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.index);
  }

  @override
  void didUpdateWidget(covariant ContactTabPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && _pageController.hasClients) {
      final current = _pageController.page?.round();
      if (current != widget.index) {
        final disableAnim = MediaQuery.disableAnimationsOf(context);
        if (disableAnim || (widget.index - (current ?? widget.index)).abs() > 2) {
          _animatingTarget = null;
          _pageController.jumpToPage(widget.index);
        } else {
          final target = widget.index;
          _animatingTarget = target;
          _pageController
              .animateToPage(
                target,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() {
                if (_animatingTarget == target) {
                  _animatingTarget = null;
                }
              });
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _pageController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      itemCount: widget.pages.length,
      onPageChanged: (i) {
        if (_animatingTarget != null && i != _animatingTarget) {
          return;
        }
        _animatingTarget = null;
        widget.onPageChanged?.call(i);
      },
      itemBuilder: (_, i) => _KeepAliveTabPage(child: widget.pages[i]),
    );
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  final Widget child;
  const _KeepAliveTabPage({required this.child});

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
