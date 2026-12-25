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

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tabIndex = 0;
  int _lastShownBannerSeq = 0;
  bool _checkedStartupDialogs = false;
  static const _websiteChannel = MethodChannel('yishijie/website');
  bool _checkedInitialWebsiteLink = false;
  bool _drainingWebsiteLink = false;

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
    if (!mounted || !_supportsWebsiteLinks || _drainingWebsiteLink) return;
    final game = context.read<GameController>();
    if (!game.initialized) return;
    _drainingWebsiteLink = true;
    try {
      // Drain any queued links, including those arriving while a save is pending.
      while (mounted) {
        final link = await _websiteChannel.invokeMethod<String>('takeLink');
        if (link == null || !mounted) break;
        final accepted = await game.applyWebsiteLink(link);
        if (!accepted || !mounted || game.isChatPageOpen) continue;
        final navigator = Navigator.of(context);
        navigator.popUntil((route) => route.isFirst);
        _switchTab(0, game);
        navigator.push(MaterialPageRoute<void>(
          builder: (ctx) => ChatPage(onOpenMoments: () {
            Navigator.of(ctx).pop();
            _switchTab(1, game);
          }),
        ));
      }
    } catch (e) {
      debugPrint('Website link: $e');
    } finally {
      _drainingWebsiteLink = false;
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
      report = '$report\n=== DART ERRORS ===\n${diagDartErrors.join('\n---\n')}';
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
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('诊断日志已复制到剪贴板')),
                );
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

    // If user is already viewing Moments tab when a new moment arrives, mark read
    if (_tabIndex == 1 && game.unreadMomentsCount > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) game.markMomentsAsRead();
      });
    }

    if (game.bannerSeq != _lastShownBannerSeq && game.lastBannerText != null) {
      _lastShownBannerSeq = game.bannerSeq;
      final text = game.lastBannerText!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(text),
              duration: const Duration(seconds: 2),
            ),
          );
      });
    }

    if (!game.initialized) {
      return Scaffold(
        backgroundColor: AppTheme.bgDark,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset('assets/icon/icon.webp', width: 72),
              ),
              const SizedBox(height: 16),
              const Text(
                '异次元通讯',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2.5,
                ),
              ),
              const SizedBox(height: 14),
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ),
        ),
      );
    }

    if (!_checkedStartupDialogs) {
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
      ProfilePage(onReturnToChat: () => _switchTab(0, game)),
    ];

    final unreadCount = game.unreadMomentsCount;
    final unreadChat = game.unreadChatCount;

    final content = Scaffold(
      body: IndexedStack(index: _tabIndex, children: pages),
      floatingActionButton: kEnableDiagnostics
          ? FloatingActionButton.extended(
              heroTag: 'diag_fab',
              backgroundColor: const Color(0xFFD97706),
              foregroundColor: Colors.white,
              onPressed: _openDiagDialog,
              icon: const Icon(Icons.bug_report_rounded, size: 18),
              label: const Text('诊断日志', style: TextStyle(fontSize: 12)),
            )
          : null,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppTheme.chromeDark,
          border: Border(top: BorderSide(color: AppTheme.hairline, width: 0.7)),
        ),
        child: BottomNavigationBar(
          currentIndex: _tabIndex,
          onTap: (i) => _switchTab(i, game),
          type: BottomNavigationBarType.fixed,
          backgroundColor: AppTheme.chromeDark,
          selectedItemColor: AppTheme.bubbleRight,
          unselectedItemColor: AppTheme.textSecondary,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          elevation: 0,
          items: [
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: unreadChat > 0,
                backgroundColor: AppTheme.dangerRed,
                label: Text('$unreadChat',
                    style: const TextStyle(fontSize: 10)),
                child: const Icon(Icons.chat_bubble_outline_rounded, size: 22),
              ),
              activeIcon: Badge(
                isLabelVisible: unreadChat > 0,
                backgroundColor: AppTheme.dangerRed,
                label: Text('$unreadChat',
                    style: const TextStyle(fontSize: 10)),
                child: const Icon(Icons.chat_bubble_rounded, size: 22),
              ),
              label: '消息',
            ),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: unreadCount > 0,
                backgroundColor: AppTheme.dangerRed,
                label: Text('$unreadCount',
                    style: const TextStyle(fontSize: 10)),
                child: const Icon(Icons.star_outline_rounded, size: 23),
              ),
              activeIcon: const Icon(Icons.star_rounded, size: 23),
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
                child: const Icon(Icons.person_rounded, size: 23),
              ),
              label: '我的',
            ),
          ],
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
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.1),
                ),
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
