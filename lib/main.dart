import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'state/game_controller.dart';
import 'services/asset_repository.dart';
import 'theme/app_theme.dart';
import 'ui/home_shell.dart';
import 'ui/widgets/signal_widgets.dart';

/// Enabled on non-official / beta builds by default; pass
/// `--dart-define=ENABLE_DIAG=false` when building an official release.
const bool kEnableDiagnostics = bool.fromEnvironment(
  'ENABLE_DIAG',
  defaultValue: true,
);

final List<String> diagDartErrors = [];

void main() => runYishijie();

void runYishijie({AssetRepository? repository, String chapter = 'chapter_01'}) {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    if (diagDartErrors.length < 20) {
      diagDartErrors.add(
        '[FlutterError] ${details.exceptionAsString()}\n${details.stack}',
      );
    }
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (diagDartErrors.length < 20) {
      diagDartErrors.add('[PlatformError] $error\n$stack');
    }
    return false;
  };
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  runApp(YishijieApp(repository: repository, chapter: chapter));
}

class YishijieApp extends StatelessWidget {
  const YishijieApp({super.key, this.repository, this.chapter = 'chapter_01'});

  final AssetRepository? repository;
  final String chapter;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) =>
          GameController(repo: repository, initialChapterId: chapter)
            ..init(withLaunch: true),
      child: MaterialApp(
        title: '异次元通讯 · 重置版',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.buildDarkTheme(),
        builder: (context, child) {
          final bars = context.select<GameController, int>((g) => g.signalBars);
          return SignalScreenEffectOverlay(
            signalBars: bars,
            child: repository?.isDraftPlaytest == true
                ? Column(
                    children: [
                      const _DraftStatus(),
                      Expanded(child: child ?? const SizedBox.shrink()),
                    ],
                  )
                : child ?? const SizedBox.shrink(),
          );
        },
        home: const HomeShell(),
      ),
    );
  }
}

class _DraftStatus extends StatelessWidget {
  const _DraftStatus();

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final source = game.assets.drafts[game.activeChapter?.id];
    final label = source == null
        ? '草稿试玩 · 正在加载'
        : '草稿试玩 · ${source.fileName} · ${source.version.substring(0, 12)}'
              ' · 节点 ${game.currentNodeId ?? '—'}';
    return Material(
      color: const Color(0xff302a42),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
        ),
      ),
    );
  }
}
