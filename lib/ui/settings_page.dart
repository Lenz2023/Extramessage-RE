import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/changelog.dart';
import '../models/chat_models.dart';
import '../services/keep_alive_service.dart';
import '../services/save_file_bridge.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'story_editor_page.dart';
import 'story_tree_page.dart';
import 'widgets/changelog_dialog.dart';
import 'widgets/keep_alive_sheet.dart';
import 'widgets/player_avatar.dart';

const Color _kSettingsBg = Color(0xFF000000);
const Color _kSettingsCard = Color(0xFF18181A);
const Color _kSettingsSearchFill = Color(0xFF1C1C1F);
const Color _kSettingsLabel = Color(0xFF7D8088);
const Color _kSettingsIcon = Color(0xFFE5E7EB);
const Color _kSettingsChevron = Color(0xFF63666F);
const Color _kSettingsDivider = Color(0x12FFFFFF);

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const int _tapsToUnlock = 7;
  static bool _workshopUnlocked = false;
  static const String _communityGroupId = '210972202';

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  int _versionTapCount = 0;
  DateTime? _lastTapTime;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String message, {Color? backgroundColor}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: backgroundColor,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  void _copyGroupId() {
    Clipboard.setData(const ClipboardData(text: _communityGroupId));
    _showSnack('已复制群号：$_communityGroupId');
  }

  String _backupTimestampTag() {
    final now = DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${p2(now.month)}${p2(now.day)}_${p2(now.hour)}${p2(now.minute)}';
  }

  String _formatDateTimeMs(int? ms) {
    if (ms == null || ms <= 0) return '未知时间';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${p2(dt.month)}-${p2(dt.day)} ${p2(dt.hour)}:${p2(dt.minute)}';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _exportArchive({
    required GameController game,
    required bool asZip,
    required bool useSystemPicker,
  }) async {
    try {
      final Uint8List bytes = asZip
          ? await game.exportSaveZipBytes()
          : game.exportSaveJsonBytes();
      final ext = asZip ? 'zip' : 'json';
      final mime = asZip ? 'application/zip' : 'application/json';
      final filename = '异次元通讯_存档_${_backupTimestampTag()}.$ext';

      final outcome = useSystemPicker
          ? await SaveFileBridge.saveWithPicker(
              filename: filename,
              bytes: bytes,
              mimeType: mime,
            )
          : await SaveFileBridge.saveToDownloads(
              filename: filename,
              bytes: bytes,
              mimeType: mime,
            );

      if (!mounted || outcome.cancelled) return;
      if (!outcome.saved) {
        _showSnack(
          outcome.error ?? '导出失败，请重试',
          backgroundColor: AppTheme.dangerRed,
        );
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                color: AppTheme.onlineGreen,
                size: 21,
              ),
              SizedBox(width: 8),
              Text('存档已导出', style: TextStyle(fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '格式：${asZip ? '通用 ZIP 压缩包（含 save.json 与说明文档）' : '通用 JSON 存档文档'} · ${_formatBytes(bytes.length)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  outcome.displayLocation ?? filename,
                  style: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '可直接通过文件管理、QQ/微信或网盘转移到其他设备，再点击「导入存档」选择该文件恢复。',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ),
          actions: [
            if (SaveFileBridge.supportsShare &&
                outcome.shareUri != null &&
                outcome.shareUri!.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () async {
                  await SaveFileBridge.shareExportedUri(
                    uri: outcome.shareUri!,
                    mimeType: mime,
                    subject: filename,
                  );
                },
                icon: const Icon(Icons.share_outlined, size: 16),
                label: const Text('转发 / 分享'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('完成'),
            ),
          ],
        ),
      );
    } catch (e) {
      _showSnack('导出存档失败：$e', backgroundColor: AppTheme.dangerRed);
    }
  }

  void _showExportSaveSheet(BuildContext context, GameController game) {
    final summary =
        '${game.completedChapters.length} 段回忆 · ${game.unlockedGallery.length} 张相册 · '
        '${game.unlockedDict.length} 条词典 · ${game.moments.length} 条动态 · ${game.signalTraces.length} 条信号档案';

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kSettingsCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                '导出存档备份',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '当前包含：$summary',
                style: const TextStyle(fontSize: 12, color: _kSettingsLabel),
              ),
              const SizedBox(height: 14),
              _SettingsGroupCard(
                color: const Color(0xFF222328),
                children: [
                  _SettingsNavRow(
                    icon: Icons.folder_zip_outlined,
                    title: '下载存档压缩包 (.zip)',
                    subtitle: '推荐 · 含 save.json 与说明文档，体积小且跨平台通用',
                    trailingText: '推荐',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _exportArchive(
                        game: game,
                        asZip: true,
                        useSystemPicker: false,
                      );
                    },
                  ),
                  if (SaveFileBridge.supportsSystemPicker) ...[
                    const _InsetDivider(),
                    _SettingsNavRow(
                      icon: Icons.drive_file_move_outlined,
                      title: '自选目录保存 (.zip)',
                      subtitle: '打开系统文件管理器，自由指定保存位置与文件名',
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _exportArchive(
                          game: game,
                          asZip: true,
                          useSystemPicker: true,
                        );
                      },
                    ),
                  ],
                  const _InsetDivider(),
                  _SettingsNavRow(
                    icon: Icons.description_outlined,
                    title: '下载通用文档 (.json)',
                    subtitle: '标准可读 JSON 文档，方便查阅、归档或二创迁移',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _exportArchive(
                        game: game,
                        asZip: false,
                        useSystemPicker: false,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton.icon(
                  onPressed: () async {
                    final code = game.exportSaveCode();
                    await Clipboard.setData(ClipboardData(text: code));
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    _showSnack('已复制兼容备份密钥（共 ${code.length} 字符）');
                  },
                  icon: const Icon(
                    Icons.key_outlined,
                    size: 15,
                    color: _kSettingsLabel,
                  ),
                  label: const Text(
                    '复制旧版文本密钥 (YSJ1) 到剪贴板',
                    style: TextStyle(fontSize: 12.5, color: _kSettingsLabel),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndImportBackupFile(GameController game) async {
    try {
      final picked = await SaveFileBridge.pickBackupFile();
      if (picked == null || !mounted) return;
      final preview = await game.inspectSaveBytes(picked.bytes);
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('确认恢复此存档？', style: TextStyle(fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      picked.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '格式：${preview.formatLabel} · ${_formatBytes(picked.bytes.length)}\n'
                      '导出时间：${_formatDateTimeMs(preview.exportedAtMs)}\n'
                      '内容：${preview.chapterSaveCount} 段章节进度 · '
                      '${preview.completedChaptersCount} 段回忆 · '
                      '${preview.unlockedGalleryCount} 张相册 · '
                      '${preview.momentsCount} 条动态',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '恢复后会覆盖本机当前的聊天记录与进度，建议先导出当前存档作为备份。',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('确认恢复'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) {
        await game.importSaveBytes(picked.bytes);
      }
    } on FormatException catch (e) {
      _showSnack(e.message, backgroundColor: AppTheme.dangerRed);
    } on UnsupportedError catch (e) {
      _showSnack(e.message ?? '当前平台不支持系统文件选择');
    } catch (e) {
      _showSnack('导入存档失败：$e', backgroundColor: AppTheme.dangerRed);
    }
  }

  void _showImportSaveSheet(BuildContext context, GameController game) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kSettingsCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                '导入存档恢复',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                '自动识别 .zip 压缩包、.json 文档与旧版 YSJ1. 备份密钥，恢复前会先展示校验摘要。',
                style: TextStyle(fontSize: 12, color: _kSettingsLabel),
              ),
              const SizedBox(height: 14),
              _SettingsGroupCard(
                color: const Color(0xFF222328),
                children: [
                  _SettingsNavRow(
                    icon: Icons.file_open_outlined,
                    title: '选择存档文件 (.zip / .json / .txt)',
                    subtitle: '从手机下载目录、文件管理或网盘中选取备份文件',
                    trailingText: '推荐',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _pickAndImportBackupFile(game);
                    },
                  ),
                  const _InsetDivider(),
                  _SettingsNavRow(
                    icon: Icons.content_paste_rounded,
                    title: '粘贴旧版密钥或 JSON 文本',
                    subtitle: '向下兼容旧版 YSJ1. 备份密钥，也可直接粘贴 save.json 内容',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _showPasteSaveDialog(context, game);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPasteSaveDialog(BuildContext context, GameController game) {
    final ctrl = TextEditingController();
    String? errorText;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('粘贴文本恢复存档', style: TextStyle(fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '支持粘贴旧版 YSJ1. 备份密钥，或直接粘贴 save.json 全文。恢复会覆盖本机当前记录。',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 4,
                style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: 'YSJ1.xxxx... 或 { "schema": 2, ... }',
                  errorText: errorText,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (data?.text != null && data!.text!.isNotEmpty) {
                      ctrl.text = data.text!;
                      setLocal(() => errorText = null);
                    }
                  },
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text('从剪贴板粘贴'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await game.importSaveCode(ctrl.text);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } on FormatException catch (e) {
                  setLocal(() => errorText = e.message);
                } catch (e) {
                  setLocal(() => errorText = '恢复失败：$e');
                }
              },
              child: const Text('确认恢复'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCommunityGroupDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '加入交流群 · 异次元通讯 RE',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                '群号：$_communityGroupId',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: Image.asset(
                    'assets/images/community_group_qr.jpg',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _copyGroupId,
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('复制群号'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('关闭'),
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

  Future<void> _confirmResetCurrentChapter(
    BuildContext context,
    GameController game,
  ) async {
    final ch = game.activeChapter;
    if (ch == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('重置当前章节进度？', style: TextStyle(fontSize: 16)),
        content: Text(
          '将重新从「${ch.fullTitle}」开头开始连线，不影响其他章节、相册与词典收藏。',
          style: const TextStyle(
            fontSize: 13,
            color: AppTheme.textSecondary,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.dangerRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认重置'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await game.openChapter(ch.id, restart: true);
      if (mounted) {
        Navigator.of(this.context).popUntil((r) => r.isFirst);
      }
    }
  }

  Future<void> _confirmFactoryReset(
    BuildContext context,
    GameController game,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('确认清空全部本地数据？', style: TextStyle(fontSize: 16)),
        content: const Text(
          '此操作会清空本机全部记录，包括：\n'
          '• 所有章节聊天进度与信号状态\n'
          '• 信号档案、全局变量、通讯回忆\n'
          '• 聊天相册、词典备忘、动态记录\n'
          '• 所有自定义章节、角色、图片与词条\n\n'
          '重置后将从第一章开头重新开始，且不可撤销。',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: AppTheme.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.dangerRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认全部清空'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await game.factoryResetAllData();
      if (mounted) {
        Navigator.of(this.context).popUntil((r) => r.isFirst);
      }
    }
  }

  Future<void> _openStoryTree(BuildContext context) async {
    final jumped = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const StoryTreePage()),
    );
    if (jumped == true && mounted) {
      Navigator.of(this.context).maybePop();
    }
  }

  Future<void> _openWorkshop(BuildContext context) async {
    if (_workshopUnlocked) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const StoryEditorPage()),
      );
      return;
    }
    final keyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('输入剧本工坊密钥', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: keyCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: '请输入启动密钥',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop(keyCtrl.text.trim() == '114514'),
            child: const Text('解锁进入'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (ok == true) {
      _workshopUnlocked = true;
      await Navigator.of(this.context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const StoryEditorPage()),
      );
    } else if (ok == false) {
      _showSnack('密钥错误，无法启动剧本编辑器', backgroundColor: AppTheme.dangerRed);
    }
  }

  void _handleVersionTap(BuildContext ctx, GameController game) {
    final now = DateTime.now();
    if (_lastTapTime == null ||
        now.difference(_lastTapTime!) > const Duration(milliseconds: 1200)) {
      _versionTapCount = 1;
    } else {
      _versionTapCount++;
    }
    _lastTapTime = now;

    void toast(String msg, {Duration duration = const Duration(seconds: 2)}) {
      ScaffoldMessenger.of(ctx)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg), duration: duration));
    }

    if (game.settings.developerMode) {
      if (_versionTapCount == 3) {
        toast('已处于开发者模式');
      }
      return;
    }

    final remaining = _tapsToUnlock - _versionTapCount;
    if (remaining <= 0) {
      _versionTapCount = 0;
      game.updateSettings(game.settings.copyWith(developerMode: true));
      toast('已开启开发者设置');
    } else if (_versionTapCount >= 3) {
      toast(
        '再点击 $remaining 次即可开启开发者设置',
        duration: const Duration(milliseconds: 900),
      );
    }
  }

  Future<void> _renamePlayer(BuildContext ctx, GameController game) async {
    var value = game.playerName ?? '';
    final result = await showDialog<String>(
      context: ctx,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, refresh) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('修改昵称', style: TextStyle(fontSize: 16)),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            maxLength: 20,
            decoration: const InputDecoration(hintText: '输入你的昵称'),
            onChanged: (s) => refresh(() => value = s),
            onFieldSubmitted: (s) {
              if (s.trim().isNotEmpty) Navigator.pop(dialogCtx, s.trim());
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: value.trim().isEmpty
                  ? null
                  : () => Navigator.pop(dialogCtx, value.trim()),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result != null && ctx.mounted) {
      await game.setPlayerName(result);
    }
  }

  void _pushSubPage(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => page));
  }

  String _audioSummary(AppSettings s) {
    if (!s.bgmEnabled && !s.notifyEnabled && !s.sfxEnabled && !s.voiceEnabled) {
      return '全部静音';
    }
    final bgmPct = (s.bgmVolume * 100).round();
    if (!s.bgmEnabled) return '音乐静音';
    return s.oldBgm ? '经典 $bgmPct%' : '音乐 $bgmPct%';
  }

  String _devSummary(AppSettings s) {
    final tags = <String>[];
    if (s.fastMode) tags.add('速通');
    if (s.unlockAllChapters) tags.add('全章');
    return tags.isEmpty ? '已启用' : tags.join(' · ');
  }

  List<_SearchEntry> _buildSearchEntries(
    BuildContext context,
    GameController game,
  ) {
    final s = game.settings;
    return [
      _SearchEntry(
        icon: Icons.person_outline_rounded,
        title: '账号与资料',
        keywords: '账号 资料 昵称 头像 个人 profile',
        trailing: game.playerName ?? '未设置',
        onTap: () => _pushSubPage(
          _AccountProfilePage(onRename: (ctx) => _renamePlayer(ctx, game)),
        ),
      ),
      _SearchEntry(
        icon: Icons.notifications_none_rounded,
        title: '消息通知与保活',
        keywords: '消息 通知 后台 保活 权限 离线 震动',
        onTap: () => _pushSubPage(const _NotificationSettingsPage()),
      ),
      _SearchEntry(
        icon: Icons.volume_up_outlined,
        title: '声音与播放',
        keywords: '声音 音量 bgm 背景音乐 经典 旧版 消息 提示音 按键 音效 语音 静音',
        trailing: _audioSummary(s),
        onTap: () => _pushSubPage(const _AudioSettingsPage()),
      ),
      _SearchEntry(
        icon: Icons.tune_rounded,
        title: '通用与章节管理',
        keywords: '通用 章节 重置 当前进度 模式',
        trailing: s.fastMode ? '速通模式' : '标准模式',
        onTap: () => _pushSubPage(
          _GeneralSettingsPage(
            onResetChapter: (ctx, g) => _confirmResetCurrentChapter(ctx, g),
          ),
        ),
      ),
      _SearchEntry(
        icon: Icons.folder_zip_outlined,
        title: '导出存档',
        keywords: '导出 存档 备份 压缩包 zip json 下载 密钥 迁移',
        trailing: 'ZIP / JSON',
        onTap: () => _showExportSaveSheet(context, game),
      ),
      _SearchEntry(
        icon: Icons.unarchive_outlined,
        title: '导入存档',
        keywords: '导入 恢复 存档 压缩包 zip json 密钥 迁移',
        trailing: 'ZIP / JSON / 密钥',
        onTap: () => _showImportSaveSheet(context, game),
      ),
      _SearchEntry(
        icon: Icons.delete_outline_rounded,
        title: '清空本地全部数据',
        keywords: '清空 删除 重置 全部数据 从零开始',
        destructive: true,
        onTap: () => _confirmFactoryReset(context, game),
      ),
      if (s.developerMode) ...[
        _SearchEntry(
          icon: Icons.developer_mode_rounded,
          title: '调试与体验开关',
          keywords: '开发者 速通 打字 耗时 解锁 全部章节 顶栏 等待 miko 头像',
          trailing: _devSummary(s),
          onTap: () => _pushSubPage(const _DeveloperSwitchesPage()),
        ),
        _SearchEntry(
          icon: Icons.account_tree_outlined,
          title: '对话分支流程图',
          keywords: '分支 树 流程图 跳转 进度 选择',
          onTap: () => _openStoryTree(context),
        ),
        _SearchEntry(
          icon: Icons.science_outlined,
          title: '剧本工坊与测试工具',
          keywords: '剧本 工坊 蓝图 测试章 信号 修复 解锁 词典 图鉴 测试通知',
          onTap: () => _pushSubPage(
            _DeveloperToolsPage(
              onOpenWorkshop: () => _openWorkshop(context),
              onOpenTree: () => _openStoryTree(context),
            ),
          ),
        ),
      ],
      _SearchEntry(
        icon: Icons.info_outline_rounded,
        title: '关于异次元通讯与帮助',
        keywords: '关于 帮助 版本 更新日志 交流群 二维码 开发者 感谢 名单 鸣谢',
        trailing: AppChangelog.currentVersion,
        onTap: () => _pushSubPage(
          _AboutHelpPage(
            communityGroupId: _communityGroupId,
            onCopyGroup: _copyGroupId,
            onShowGroupQr: (ctx) => _showCommunityGroupDialog(ctx),
            onVersionTap: (ctx, g) => _handleVersionTap(ctx, g),
          ),
        ),
      ),
      _SearchEntry(
        icon: Icons.favorite_outline_rounded,
        title: '感谢名单',
        keywords: '感谢 鸣谢 致谢 制作人员 维护人员 名单 lenz 次元复苏 credits',
        trailing: '致谢与鸣谢',
        onTap: () => _pushSubPage(const _CreditsPage()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final s = game.settings;
    final trimmedQuery = _query.trim().toLowerCase();
    final filtered = trimmedQuery.isEmpty
        ? const <_SearchEntry>[]
        : _buildSearchEntries(context, game)
              .where(
                (e) =>
                    e.title.toLowerCase().contains(trimmedQuery) ||
                    e.keywords.toLowerCase().contains(trimmedQuery),
              )
              .toList(growable: false);

    return Scaffold(
      backgroundColor: _kSettingsBg,
      appBar: AppBar(
        backgroundColor: _kSettingsBg,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          '设置',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          // Search pill matching clean dark IM settings layout
          Container(
            height: 38,
            decoration: BoxDecoration(
              color: _kSettingsSearchFill,
              borderRadius: BorderRadius.circular(11),
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              textAlignVertical: TextAlignVertical.center,
              style: const TextStyle(fontSize: 14, color: AppTheme.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 19,
                  color: _kSettingsLabel,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 38,
                  minHeight: 38,
                ),
                hintText: '搜索',
                hintStyle: const TextStyle(
                  fontSize: 14,
                  color: _kSettingsLabel,
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: _kSettingsLabel,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (trimmedQuery.isNotEmpty) ...[
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(
                    '未找到匹配的设置项',
                    style: TextStyle(fontSize: 13.5, color: _kSettingsLabel),
                  ),
                ),
              )
            else
              _SettingsGroupCard(
                children: [
                  for (int i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const _InsetDivider(),
                    _SettingsNavRow(
                      icon: filtered[i].icon,
                      title: filtered[i].title,
                      trailingText: filtered[i].trailing,
                      destructive: filtered[i].destructive,
                      onTap: filtered[i].onTap,
                    ),
                  ],
                ],
              ),
          ] else ...[
            // Standalone Account & Profile card (with player avatar thumbnail)
            _SettingsGroupCard(
              children: [
                _SettingsNavRow(
                  icon: Icons.person_outline_rounded,
                  title: '账号与资料',
                  trailingWidget: const IgnorePointer(child: PlayerAvatar(28)),
                  onTap: () => _pushSubPage(
                    _AccountProfilePage(
                      onRename: (ctx) => _renamePlayer(ctx, game),
                    ),
                  ),
                ),
              ],
            ),

            const _SectionLabel('功能'),
            _SettingsGroupCard(
              children: [
                _SettingsNavRow(
                  icon: Icons.notifications_none_rounded,
                  title: '消息通知',
                  trailingText:
                      KeepAliveService.isAndroid && !game.isDraftPlaytest
                      ? '保活与提醒'
                      : (s.storyHaptics ? '震动已开' : '震动已关'),
                  onTap: () => _pushSubPage(const _NotificationSettingsPage()),
                ),
                const _InsetDivider(),
                _SettingsNavRow(
                  icon: Icons.volume_up_outlined,
                  title: '声音与播放',
                  trailingText: _audioSummary(s),
                  onTap: () => _pushSubPage(const _AudioSettingsPage()),
                ),
                const _InsetDivider(),
                _SettingsNavRow(
                  icon: Icons.tune_rounded,
                  title: '通用',
                  trailingText: s.fastMode ? '速通模式' : '标准模式',
                  onTap: () => _pushSubPage(
                    _GeneralSettingsPage(
                      onResetChapter: (ctx, g) =>
                          _confirmResetCurrentChapter(ctx, g),
                    ),
                  ),
                ),
              ],
            ),

            const _SectionLabel('存档与数据'),
            _SettingsGroupCard(
              children: [
                _SettingsNavRow(
                  icon: Icons.folder_zip_outlined,
                  title: '导出存档',
                  trailingText: 'ZIP / JSON',
                  onTap: () => _showExportSaveSheet(context, game),
                ),
                const _InsetDivider(),
                _SettingsNavRow(
                  icon: Icons.unarchive_outlined,
                  title: '导入存档',
                  trailingText: '支持多格式',
                  onTap: () => _showImportSaveSheet(context, game),
                ),
                const _InsetDivider(),
                _SettingsNavRow(
                  icon: Icons.delete_outline_rounded,
                  title: '清空本地全部数据',
                  onTap: () => _confirmFactoryReset(context, game),
                ),
              ],
            ),

            if (s.developerMode) ...[
              const _SectionLabel('开发者'),
              _SettingsGroupCard(
                children: [
                  _SettingsNavRow(
                    icon: Icons.developer_mode_rounded,
                    title: '调试与体验开关',
                    trailingText: _devSummary(s),
                    onTap: () => _pushSubPage(const _DeveloperSwitchesPage()),
                  ),
                  const _InsetDivider(),
                  _SettingsNavRow(
                    icon: Icons.account_tree_outlined,
                    title: '对话分支流程图',
                    onTap: () => _openStoryTree(context),
                  ),
                  const _InsetDivider(),
                  _SettingsNavRow(
                    icon: Icons.science_outlined,
                    title: '剧本工坊与测试工具',
                    onTap: () => _pushSubPage(
                      _DeveloperToolsPage(
                        onOpenWorkshop: () => _openWorkshop(context),
                        onOpenTree: () => _openStoryTree(context),
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 20),
            _SettingsGroupCard(
              children: [
                _SettingsNavRow(
                  icon: Icons.info_outline_rounded,
                  title: '关于异次元通讯与帮助',
                  trailingText: AppChangelog.currentVersion,
                  onTap: () => _pushSubPage(
                    _AboutHelpPage(
                      communityGroupId: _communityGroupId,
                      onCopyGroup: _copyGroupId,
                      onShowGroupQr: (ctx) => _showCommunityGroupDialog(ctx),
                      onVersionTap: (ctx, g) => _handleVersionTap(ctx, g),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SearchEntry {
  final IconData icon;
  final String title;
  final String keywords;
  final String? trailing;
  final bool destructive;
  final VoidCallback onTap;

  const _SearchEntry({
    required this.icon,
    required this.title,
    required this.keywords,
    this.trailing,
    this.destructive = false,
    required this.onTap,
  });
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, color: _kSettingsLabel),
      ),
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  final List<Widget> children;
  final Color color;

  const _SettingsGroupCard({
    required this.children,
    this.color = _kSettingsCard,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Material(
        color: color,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

class _InsetDivider extends StatelessWidget {
  final double indent;

  const _InsetDivider({this.indent = 50});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 0.6,
      thickness: 0.6,
      indent: indent,
      endIndent: 16,
      color: _kSettingsDivider,
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Widget? trailingWidget;
  final bool showChevron;
  final bool destructive;
  final VoidCallback? onTap;

  const _SettingsNavRow({
    this.icon,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailingWidget,
    this.showChevron = true,
    this.destructive = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = destructive ? AppTheme.dangerRed : AppTheme.textPrimary;
    final iconColor = destructive ? AppTheme.dangerRed : _kSettingsIcon;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: subtitle != null ? 12 : 14,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 21, color: iconColor),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w400,
                      color: titleColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _kSettingsLabel,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Text(
                trailingText!,
                style: const TextStyle(fontSize: 13.5, color: _kSettingsLabel),
              ),
            ],
            if (trailingWidget != null) ...[
              const SizedBox(width: 8),
              trailingWidget!,
            ],
            if (showChevron && onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: _kSettingsChevron,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchRow({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, color: AppTheme.textPrimary),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 12,
                color: _kSettingsLabel,
                height: 1.35,
              ),
            ),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _SettingsSubScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsSubScaffold({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kSettingsBg,
      appBar: AppBar(
        backgroundColor: _kSettingsBg,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: children,
      ),
    );
  }
}

class _AccountProfilePage extends StatelessWidget {
  final Future<void> Function(BuildContext) onRename;

  const _AccountProfilePage({required this.onRename});

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    return _SettingsSubScaffold(
      title: '账号与资料',
      children: [
        _SettingsGroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '我的头像',
                          style: TextStyle(
                            fontSize: 15.5,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '点击右侧头像即可更换或恢复默认',
                          style: TextStyle(
                            fontSize: 12,
                            color: _kSettingsLabel,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PlayerAvatar(42),
                ],
              ),
            ),
            const _InsetDivider(indent: 16),
            _SettingsNavRow(
              title: '昵称',
              trailingText: game.playerName ?? '设置昵称',
              onTap: () => onRename(context),
            ),
          ],
        ),
        const _SectionLabel('联络概览'),
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              title: '当前连线章节',
              trailingText: game.activeChapter?.fullTitle ?? '第一章',
              showChevron: false,
            ),
            const _InsetDivider(indent: 16),
            _SettingsNavRow(
              title: '跨次元信号',
              trailingText: game.isSignalLocked
                  ? '信道锁定 (0/${GameController.maxSignalBars})'
                  : '${game.signalBars}/${GameController.maxSignalBars}',
              showChevron: false,
            ),
            const _InsetDivider(indent: 16),
            _SettingsNavRow(
              title: '已留存档案',
              trailingText:
                  '${game.completedChapters.length} 回忆 · ${game.unlockedGallery.length} 相册 · ${game.unlockedDict.length} 词典',
              showChevron: false,
            ),
          ],
        ),
      ],
    );
  }
}

class _AudioSettingsPage extends StatelessWidget {
  const _AudioSettingsPage();

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final s = game.settings;
    return _SettingsSubScaffold(
      title: '声音与播放',
      children: [
        const _SectionLabel('背景音乐'),
        _SettingsGroupCard(
          children: [
            _SettingsVolumeRow(
              title: '背景音乐 (BGM)',
              subtitle: '拖至 0% 静音，实时调节音量',
              value: s.bgmVolume,
              onChanged: (v) => game.updateSettings(s.copyWith(bgmVolume: v)),
            ),
            const _InsetDivider(indent: 16),
            _BgmTrackSelectorRow(
              oldBgm: s.oldBgm,
              onChanged: (v) => game.updateSettings(s.copyWith(oldBgm: v)),
            ),
          ],
        ),
        const _SectionLabel('提示音与音效'),
        _SettingsGroupCard(
          children: [
            _SettingsVolumeRow(
              title: '消息提示音',
              subtitle: '包含新消息到达、信号波动与断联提示音',
              value: s.notifyVolume,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(notifyVolume: v)),
              onChangeEnd: (_) => game.previewNotifySound(),
            ),
            const _InsetDivider(indent: 16),
            _SettingsVolumeRow(
              title: '按键与发送音效',
              subtitle: '虚拟键盘打字、删除与消息发送音效',
              value: s.sfxVolume,
              onChanged: (v) => game.updateSettings(s.copyWith(sfxVolume: v)),
              onChangeEnd: (_) => game.previewSfxSound(),
            ),
            const _InsetDivider(indent: 16),
            _SettingsVolumeRow(
              title: '角色语音',
              subtitle: '剧情中角色语音消息的播放音量',
              value: s.voiceVolume,
              onChanged: (v) => game.updateSettings(s.copyWith(voiceVolume: v)),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsVolumeRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  const _SettingsVolumeRow({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    final pct = (clamped * 100).round();
    final isMuted = pct == 0;
    final accent = Theme.of(context).colorScheme.primary;
    final icon = isMuted
        ? Icons.volume_off_rounded
        : (pct < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: isMuted ? _kSettingsLabel : _kSettingsIcon,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15.5,
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              Text(
                isMuted ? '静音' : '$pct%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isMuted ? _kSettingsLabel : accent,
                ),
              ),
            ],
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(left: 29),
              child: Text(
                subtitle!,
                style: const TextStyle(fontSize: 12, color: _kSettingsLabel),
              ),
            ),
          ],
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3.2,
              activeTrackColor: isMuted ? _kSettingsLabel : accent,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
              thumbColor: isMuted ? _kSettingsLabel : Colors.white,
              overlayColor: accent.withValues(alpha: 0.16),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 15),
            ),
            child: Slider(
              value: clamped,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ],
      ),
    );
  }
}

class _BgmTrackSelectorRow extends StatelessWidget {
  final bool oldBgm;
  final ValueChanged<bool> onChanged;

  const _BgmTrackSelectorRow({
    required this.oldBgm,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.music_note_rounded, size: 19, color: _kSettingsIcon),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              '背景音乐版本',
              style: TextStyle(fontSize: 15.5, color: AppTheme.textPrimary),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TrackChip(
                  label: '新版',
                  selected: !oldBgm,
                  onTap: () => onChanged(false),
                ),
                const SizedBox(width: 2),
                _TrackChip(
                  label: '经典旧版',
                  selected: oldBgm,
                  onTap: () => onChanged(true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TrackChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? Colors.white : _kSettingsLabel,
          ),
        ),
      ),
    );
  }
}

class _NotificationSettingsPage extends StatelessWidget {
  const _NotificationSettingsPage();

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final s = game.settings;
    return _SettingsSubScaffold(
      title: '消息通知',
      children: [
        _SettingsGroupCard(
          children: [
            _SettingsSwitchRow(
              title: '剧情震动',
              subtitle: '包括回复超时和信号变化。系统通知震动由设备设置控制。',
              value: s.storyHaptics,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(storyHaptics: v)),
            ),
            if (KeepAliveService.isAndroid && !game.isDraftPlaytest) ...[
              const _InsetDivider(indent: 16),
              _SettingsNavRow(
                icon: Icons.battery_charging_full_rounded,
                title: '后台保活与通知权限向导',
                subtitle: '配置忽略电池优化、精确闹钟与自启动，防止冻结漏收消息',
                onTap: () => showKeepAliveGuideDialog(context),
              ),
            ],
            if (s.developerMode && !game.isDraftPlaytest) ...[
              const _InsetDivider(indent: 16),
              _SettingsNavRow(
                icon: Icons.notifications_active_outlined,
                title: '发送测试系统通知',
                subtitle: '验证手机通知栏弹出与自定义提示音',
                onTap: () => game.sendTestNotification(),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _GeneralSettingsPage extends StatelessWidget {
  final Future<void> Function(BuildContext, GameController) onResetChapter;

  const _GeneralSettingsPage({required this.onResetChapter});

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    return _SettingsSubScaffold(
      title: '通用',
      children: [
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              title: '当前连线章节',
              trailingText: game.activeChapter?.fullTitle ?? '第一章',
              showChevron: false,
            ),
            const _InsetDivider(indent: 16),
            _SettingsNavRow(
              title: '当前模式',
              trailingText: game.settings.fastMode ? '速通模式' : '标准模式',
              showChevron: false,
            ),
          ],
        ),
        const _SectionLabel('章节维护'),
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              icon: Icons.restart_alt_rounded,
              title: '重置当前章节进度',
              subtitle: game.activeChapter?.fullTitle ?? '',
              destructive: true,
              onTap: () => onResetChapter(context, game),
            ),
          ],
        ),
      ],
    );
  }
}

class _DeveloperSwitchesPage extends StatelessWidget {
  const _DeveloperSwitchesPage();

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final s = game.settings;
    return _SettingsSubScaffold(
      title: '调试与体验开关',
      children: [
        _SettingsGroupCard(
          children: [
            _SettingsSwitchRow(
              title: '速通模式（跳过下线等待）',
              subtitle: '开启后自动跳过原版数分钟～数小时的离线等待',
              value: s.fastMode,
              onChanged: (v) => game.updateSettings(s.copyWith(fastMode: v)),
            ),
            const _InsetDivider(indent: 16),
            _SettingsSwitchRow(
              title: '模拟对方打字耗时',
              subtitle: '关闭后消息极速弹出，适合调试剧本分支',
              value: s.typingDelay,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(typingDelay: v)),
            ),
            const _InsetDivider(indent: 16),
            _SettingsSwitchRow(
              title: '通关自动解锁本章节词典与图鉴',
              value: s.autoUnlockOnClear,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(autoUnlockOnClear: v)),
            ),
            const _InsetDivider(indent: 16),
            _SettingsSwitchRow(
              title: '解锁全部章节（跳过顺序限制）',
              subtitle: '开启后可直接任意切换全部 8 章',
              value: s.unlockAllChapters,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(unlockAllChapters: v)),
            ),
            const _InsetDivider(indent: 16),
            _SettingsSwitchRow(
              title: '聊天顶栏显示快捷调试按钮',
              subtitle: '开启后在聊天顶栏显示「回溯」「分支树」与「时间线」',
              value: s.showDevToolbarButtons,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(showDevToolbarButtons: v)),
            ),
            const _InsetDivider(indent: 16),
            _SettingsSwitchRow(
              title: '显示预计等待时间',
              subtitle: '开启后显示对方离线后的预计上线时间与倒计时',
              value: s.showWaitEta,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(showWaitEta: v)),
            ),
            const _InsetDivider(indent: 16),
            _SettingsSwitchRow(
              title: '显示手动跳过等待按钮',
              subtitle: '开启后在对方离线等待时于输入框右侧显示「跳过」按钮',
              value: s.showSkipWaitButton,
              onChanged: (v) =>
                  game.updateSettings(s.copyWith(showSkipWaitButton: v)),
            ),
          ],
        ),
        const _SectionLabel('Miko 头像覆写'),
        _SettingsGroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '头像选择',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        game.effectiveMikoAvatarIndex == 1
                            ? '默认头像 #1'
                            : '手动指定 #${game.effectiveMikoAvatarIndex}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _kSettingsLabel,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: List.generate(8, (i) {
                      final idx = i + 1;
                      final selected = game.effectiveMikoAvatarIndex == idx;
                      return GestureDetector(
                        onTap: () => game.updateSettings(
                          s.copyWith(mikoAvatarIndex: idx),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? AppTheme.bubbleRight
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/icon/头像$idx.webp',
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              icon: Icons.visibility_off_outlined,
              title: '隐藏开发者设置',
              showChevron: false,
              onTap: () {
                game.updateSettings(
                  s.copyWith(
                    developerMode: false,
                    fastMode: false,
                    typingDelay: true,
                    unlockAllChapters: false,
                    showDevToolbarButtons: false,
                    showWaitEta: false,
                    showSkipWaitButton: false,
                    mikoAvatarIndex: 0,
                  ),
                );
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _DeveloperToolsPage extends StatelessWidget {
  final VoidCallback onOpenWorkshop;
  final VoidCallback onOpenTree;

  const _DeveloperToolsPage({
    required this.onOpenWorkshop,
    required this.onOpenTree,
  });

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    return _SettingsSubScaffold(
      title: '剧本工坊与测试工具',
      children: [
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              icon: Icons.account_tree_outlined,
              title: '选择对话进度（分支流程图）',
              subtitle: '查看当前章节选项、CG、BE 分支树，点击直接跳转',
              onTap: onOpenTree,
            ),
            if (!game.isDraftPlaytest) ...[
              const _InsetDivider(),
              _SettingsNavRow(
                icon: Icons.edit_note_rounded,
                title: '蓝图剧本工坊（可视化画布）',
                subtitle: '单次输入密钥解锁 · 编排对话、CG、BGM 与分支',
                onTap: onOpenWorkshop,
              ),
              const _InsetDivider(),
              _SettingsNavRow(
                icon: Icons.science_outlined,
                title: '启动 2 分钟全场景测试章',
                subtitle: '快速回归变量、信号档案、12 秒离线推送与限时追逐',
                onTap: () async {
                  await game.openChapter('test_sandbox', restart: true);
                  if (context.mounted) {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  }
                },
              ),
              const _InsetDivider(),
              _SettingsNavRow(
                icon: Icons.notifications_active_outlined,
                title: '发送测试系统通知',
                subtitle: '验证手机通知栏弹出与自定义提示音',
                onTap: () => game.sendTestNotification(),
              ),
            ],
          ],
        ),
        const _SectionLabel('状态修复与预览'),
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              icon: Icons.signal_cellular_alt_rounded,
              title: '修复信号并解除信道封锁',
              trailingText:
                  '${game.signalBars}/${GameController.maxSignalBars}',
              showChevron: false,
              onTap: () => game.restoreSignalAndUnlock(),
            ),
            const _InsetDivider(),
            _SettingsNavRow(
              icon: Icons.auto_awesome_outlined,
              title: '一键解锁全部词典与图鉴',
              showChevron: false,
              onTap: () => game.unlockAllForPreview(),
            ),
          ],
        ),
      ],
    );
  }
}

class _AboutHelpPage extends StatelessWidget {
  final String communityGroupId;
  final VoidCallback onCopyGroup;
  final void Function(BuildContext) onShowGroupQr;
  final void Function(BuildContext, GameController) onVersionTap;

  const _AboutHelpPage({
    required this.communityGroupId,
    required this.onCopyGroup,
    required this.onShowGroupQr,
    required this.onVersionTap,
  });

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    return _SettingsSubScaffold(
      title: '关于与帮助',
      children: [
        const SizedBox(height: 10),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onVersionTap(context, game),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset('assets/icon/icon.webp', width: 68),
              ),
              const SizedBox(height: 12),
              const Text(
                '异次元通讯 · 重置版',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '${AppChangelog.currentVersion} · 非商用同人重置与二创引擎',
                style: TextStyle(fontSize: 12.5, color: _kSettingsLabel),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _SettingsGroupCard(
          children: [
            _SettingsNavRow(
              icon: Icons.groups_outlined,
              title: '官方同人交流群',
              trailingText: communityGroupId,
              onTap: () => onShowGroupQr(context),
            ),
            const _InsetDivider(),
            _SettingsNavRow(
              icon: Icons.copy_outlined,
              title: '复制交流群号',
              trailingText: communityGroupId,
              showChevron: false,
              onTap: onCopyGroup,
            ),
            const _InsetDivider(),
            _SettingsNavRow(
              icon: Icons.new_releases_outlined,
              title: '版本更新内容',
              trailingText: AppChangelog.currentVersion,
              onTap: () => showChangelogDialog(context),
            ),
            const _InsetDivider(),
            _SettingsNavRow(
              icon: Icons.favorite_outline_rounded,
              title: '感谢名单',
              trailingText: '致谢与鸣谢',
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const _CreditsPage()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CreditsPage extends StatelessWidget {
  const _CreditsPage();

  static const List<({String name, String role})> _specialTeams = [
    (name: '《异次元通讯》全体制作人员', role: '原作创作与最初的那束跨次元信号'),
    (name: '《次元复苏》全体维护人员', role: '长期守护与同人社区的薪火相传'),
  ];

  static const List<String> _contributors = [
    'Lenz',
    '程陌尘',
    '梦游人',
    '被吃掉的EX',
    '塔菲',
    '莫逍遥',
    '双面人',
  ];

  @override
  Widget build(BuildContext context) {
    return _SettingsSubScaffold(
      title: '感谢名单',
      children: [
        const SizedBox(height: 8),
        Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: _kSettingsCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                  width: 0.6,
                ),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                size: 26,
                color: Color(0xFFFF5C77),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '致谢与鸣谢',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              '每一条跨越次元的信号，都离不开以下同行者的守护与支持',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: _kSettingsLabel),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const _SectionLabel('致敬与特别鸣谢'),
        _SettingsGroupCard(
          children: [
            for (int i = 0; i < _specialTeams.length; i++) ...[
              if (i > 0) const _InsetDivider(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(
                      i == 0
                          ? Icons.auto_awesome_outlined
                          : Icons.shield_outlined,
                      size: 20,
                      color: i == 0
                          ? AppTheme.accentCyan
                          : const Color(0xFF60A5FA),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _specialTeams[i].name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _specialTeams[i].role,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _kSettingsLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
          child: Row(
            children: const [
              Text(
                '共创与同行者',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _kSettingsLabel,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Spacer(),
              Text(
                '排名不分先后',
                style: TextStyle(fontSize: 11.5, color: _kSettingsChevron),
              ),
            ],
          ),
        ),
        _SettingsGroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = (constraints.maxWidth - 10) / 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final name in _contributors)
                        Container(
                          width: tileWidth,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.045),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.06),
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: AppTheme.accentCyan,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '感谢每一位参与剧情打磨、测试反馈与默默陪伴的玩家\n愿跨次元的信号永不断联',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: _kSettingsChevron,
            ),
          ),
        ),
      ],
    );
  }
}
