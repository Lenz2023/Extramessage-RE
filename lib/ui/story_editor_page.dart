import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/custom_content_models.dart';
import '../models/story_models.dart';
import '../services/node_registry.dart';
import '../services/story_linter.dart';
import '../services/workshop_image_importer.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'chat_page.dart';
import 'widgets/smart_asset_image.dart';
import 'widgets/workshop_guide_dialog.dart';

class StoryEditorPage extends StatefulWidget {
  const StoryEditorPage({super.key});

  @override
  State<StoryEditorPage> createState() => _StoryEditorPageState();
}

class _StoryEditorPageState extends State<StoryEditorPage> {
  static const double _nodeWidth = 236;
  static const double _baseNodeHeight = 104;
  static const double _choiceOptionHeight = 28;
  static const double _hGap = 56;
  static const double _vGap = 80;
  static const double _canvasPad = 240;
  static const int _pageSize = 70;

  final TransformationController _transformCtrl = TransformationController();

  ChapterMeta? _selectedChapter;
  Map<String, dynamic>? _rawJson;
  bool _loading = true;
  bool _isCustom = false;
  bool _isCustomChapterMeta = false;
  bool _dirty = false;

  final List<String> _undoStack = [];
  final List<String> _redoStack = [];
  static const int _maxHistory = 30;

  List<String> _allFlowIds = [];
  int _sliceIndex = 0;

  final Map<String, Offset> _positions = {};
  Size _canvasSize = const Size(1600, 1800);

  String? _selectedNodeId;
  String? _connectingFromId;
  String _connectingPort = 'next';

  NodeCategory _paletteCategory = NodeCategory.dialogue;
  double _currentScale = 1.0;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _initLoad());
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final s = _transformCtrl.value.getMaxScaleOnAxis();
    if ((s - _currentScale).abs() > 0.01 && mounted) {
      setState(() => _currentScale = s);
    }
  }

  Future<void> _initLoad() async {
    final game = context.read<GameController>();
    final chapter = game.activeChapter ??
        (game.chapters.isNotEmpty ? game.chapters.first : null);
    if (chapter == null) {
      setState(() => _loading = false);
      return;
    }
    await _loadChapter(chapter);
    if (mounted && !game.hasSeenWorkshopGuide) {
      await game.markWorkshopGuideSeen();
      if (!mounted) return;
      await showWorkshopGuideSheet(
        context,
        onOpenAssetStudio: _openCustomAssetStudioSheet,
      );
    }
  }

  Future<void> _loadChapter(ChapterMeta chapter) async {
    setState(() {
      _loading = true;
      _selectedChapter = chapter;
      _selectedNodeId = null;
      _connectingFromId = null;
      _sliceIndex = 0;
    });
    final repo = context.read<GameController>().assets;
    final raw = await repo.loadRawStoryJson(chapter);
    final custom = await repo.hasCustomStory(chapter.id);
    final isCustomCh = await repo.isCustomChapter(chapter.id);
    if (!mounted) return;
    _rawJson = Map<String, dynamic>.from(raw);
    _isCustom = custom;
    _isCustomChapterMeta = isCustomCh;
    _dirty = false;
    _undoStack.clear();
    _redoStack.clear();
    _rebuildFlowAndLayout(resetCamera: true);
    setState(() => _loading = false);
  }

  void _pushUndoSnapshot() {
    if (_rawJson == null) return;
    _undoStack.add(jsonEncode(_rawJson));
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty || _rawJson == null) return;
    _redoStack.add(jsonEncode(_rawJson));
    final prev = _undoStack.removeLast();
    _rawJson = Map<String, dynamic>.from(jsonDecode(prev) as Map);
    _dirty = true;
    _rebuildFlowAndLayout(keepPositions: true);
    setState(() {});
  }

  void _redo() {
    if (_redoStack.isEmpty || _rawJson == null) return;
    _undoStack.add(jsonEncode(_rawJson));
    final next = _redoStack.removeLast();
    _rawJson = Map<String, dynamic>.from(jsonDecode(next) as Map);
    _dirty = true;
    _rebuildFlowAndLayout(keepPositions: true);
    setState(() {});
  }

  void _duplicateNode(String sourceId) {
    final src = _nodesMap[sourceId];
    if (src is! Map<String, dynamic>) return;
    _pushUndoSnapshot();
    final newId = _nextAutoNodeId();
    final cloned =
        Map<String, dynamic>.from(jsonDecode(jsonEncode(src)) as Map);
    cloned['sourceLine'] = _nextSourceLine();
    cloned['next'] = null;
    if (cloned['type'] == 'condition') {
      cloned['trueNext'] = null;
      cloned['falseNext'] = null;
    } else if (cloned['type'] == 'choice' && cloned['options'] is List) {
      for (final o in cloned['options'] as List) {
        if (o is Map) o['next'] = null;
      }
      cloned['timeoutNext'] = null;
    }
    _nodesMap[newId] = cloned;
    final srcPos = _positions[sourceId];
    _dirty = true;
    _rebuildFlowAndLayout(keepPositions: true);
    if (srcPos != null) {
      _positions[newId] = Offset(srcPos.dx + _nodeWidth + 32, srcPos.dy + 20);
    }
    setState(() => _selectedNodeId = newId);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制节点 $sourceId → $newId'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _renameCurrentCustomChapter() async {
    final ch = _selectedChapter;
    if (ch == null || !_isCustomChapterMeta) return;
    final titleCtrl = TextEditingController(text: ch.title);
    final subCtrl = TextEditingController(text: ch.subtitle);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('重命名自定义章节'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: '章节标题'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: subCtrl,
              decoration: const InputDecoration(labelText: '副标题'),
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
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final newTitle = titleCtrl.text.trim();
    if (newTitle.isEmpty) return;
    final game = context.read<GameController>();
    await game.assets.renameCustomChapter(ch.id, newTitle, subCtrl.text.trim());
    await game.reloadChapters();
    if (!mounted) return;
    final updated = game.chapters.firstWhere(
      (c) => c.id == ch.id,
      orElse: () => game.chapters.first,
    );
    await _loadChapter(updated);
  }

  Future<void> _deleteCurrentCustomChapter() async {
    final ch = _selectedChapter;
    if (ch == null || !_isCustomChapterMeta) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('删除自定义章节'),
        content: Text('确定要永久删除自定义章节「${ch.fullTitle}」吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final game = context.read<GameController>();
    await game.assets.deleteCustomChapter(ch.id);
    await game.reloadChapters();
    if (!mounted || game.chapters.isEmpty) return;
    await _loadChapter(game.chapters.first);
  }

  Future<void> _openCustomAssetStudioSheet() async {
    final game = context.read<GameController>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final chars = game.customCharacters;
          final imgs = game.customImages;
          final customDicts = game.customDictionary;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            maxChildSize: 0.94,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                Row(
                  children: [
                    const Icon(Icons.perm_media_outlined,
                        color: AppTheme.accentCyan, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '自定义角色与图片素材库',
                        style: TextStyle(
                            fontSize: 15.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentCyan.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppTheme.accentCyan.withValues(alpha: 0.28)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.tips_and_updates_outlined,
                          size: 16, color: AppTheme.accentCyan),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '怎么用图片？先在下方点「导入图片 → 从本地选择图片」自动压缩内嵌；之后新建角色头像，或在发图 (media) / 发动态 (moment) 节点属性里点标签即可直接选用。导出 MOD 时所有图片会自动一起打包。',
                          style: TextStyle(
                              fontSize: 11.5,
                              height: 1.45,
                              color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text('自定义角色',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final idCtrl = TextEditingController(
                            text: 'char_${chars.length + 1}');
                        final nameCtrl = TextEditingController();
                        final avatarCtrl = TextEditingController(
                            text: 'assets/icon/未知用户.webp');
                        String? pickedInfo;
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (dCtx) => StatefulBuilder(
                            builder: (dCtx, setD) => AlertDialog(
                              backgroundColor: AppTheme.surfaceElevated,
                              title: const Text('新增自定义角色',
                                  style: TextStyle(fontSize: 15)),
                              content: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        ClipOval(
                                          child: SmartAssetImage(
                                            game.resolveImageSource(
                                              avatarCtrl.text.trim().isEmpty
                                                  ? 'assets/icon/未知用户.webp'
                                                  : avatarCtrl.text.trim(),
                                            ),
                                            width: 48,
                                            height: 48,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () async {
                                              final picked =
                                                  await WorkshopImageImporter
                                                      .pickAndEncodeImage(
                                                maxDimension: 256,
                                                jpegQuality: 80,
                                              );
                                              if (picked == null) return;
                                              setD(() {
                                                avatarCtrl.text =
                                                    picked.dataUrl;
                                                pickedInfo =
                                                    '已从本地导入头像（${picked.readableSize}）';
                                              });
                                            },
                                            icon: const Icon(
                                                Icons.photo_library_outlined,
                                                size: 16),
                                            label: const Text('从本地选择头像',
                                                style: TextStyle(fontSize: 12)),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (pickedInfo != null) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        pickedInfo!,
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.accentCyan),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: idCtrl,
                                      decoration: const InputDecoration(
                                          labelText: '角色 ID（如 iris_alt）'),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: nameCtrl,
                                      decoration: const InputDecoration(
                                          labelText: '显示名称（如 神秘联络员）'),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: avatarCtrl,
                                      onChanged: (_) => setD(() {}),
                                      decoration: const InputDecoration(
                                          labelText:
                                              '头像来源（支持本地导入、素材库标签或链接）'),
                                    ),
                                    if (imgs.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      const Text(
                                        '或直接点选已导入的图片素材：',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.textSecondary),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          for (final img in imgs)
                                            ActionChip(
                                              label: Text(img.label,
                                                  style: const TextStyle(
                                                      fontSize: 11)),
                                              onPressed: () => setD(() {
                                                avatarCtrl.text =
                                                    'custom_img:${img.id}';
                                                pickedInfo =
                                                    '已关联素材「${img.label}」';
                                              }),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dCtx).pop(false),
                                  child: const Text('取消'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(dCtx).pop(true),
                                  child: const Text('添加'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (ok == true &&
                            idCtrl.text.trim().isNotEmpty &&
                            nameCtrl.text.trim().isNotEmpty) {
                          await game.upsertCustomCharacter(CustomCharacter(
                            id: idCtrl.text.trim(),
                            displayName: nameCtrl.text.trim(),
                            avatarSource: avatarCtrl.text.trim().isEmpty
                                ? 'assets/icon/未知用户.webp'
                                : avatarCtrl.text.trim(),
                          ));
                          setSheet(() {});
                        }
                      },
                      icon: const Icon(Icons.person_add_alt_1_rounded,
                          size: 16),
                      label: const Text('新增角色', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (chars.isEmpty)
                  const Text('暂无自定义角色',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary))
                else
                  for (final c in chars)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: ClipOval(
                        child: SmartAssetImage(
                          game.resolveImageSource(c.avatarSource),
                          width: 36,
                          height: 36,
                        ),
                      ),
                      title: Text('${c.displayName} (${c.id})',
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                        c.avatarSource,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11, color: AppTheme.textSecondary),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: AppTheme.dangerRed),
                        onPressed: () async {
                          await game.deleteCustomCharacter(c.id);
                          setSheet(() {});
                        },
                      ),
                    ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Expanded(
                      child: Text('自定义图片素材',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final idCtrl = TextEditingController(
                            text: 'img_${imgs.length + 1}');
                        final labelCtrl = TextEditingController();
                        final srcCtrl = TextEditingController();
                        var cat = 'cg';
                        String? pickedInfo;
                        var picking = false;
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (dCtx) => StatefulBuilder(
                            builder: (dCtx, setD) => AlertDialog(
                              backgroundColor: AppTheme.surfaceElevated,
                              title: const Text('导入图片素材',
                                  style: TextStyle(fontSize: 15)),
                              content: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.tonalIcon(
                                        onPressed: picking
                                            ? null
                                            : () async {
                                                setD(() => picking = true);
                                                try {
                                                  final picked =
                                                      await WorkshopImageImporter
                                                          .pickAndEncodeImage(
                                                    maxDimension:
                                                        cat == 'avatar'
                                                            ? 256
                                                            : 720,
                                                    jpegQuality: 78,
                                                  );
                                                  if (picked != null) {
                                                    setD(() {
                                                      srcCtrl.text =
                                                          picked.dataUrl;
                                                      if (labelCtrl.text
                                                          .trim()
                                                          .isEmpty) {
                                                        labelCtrl.text = picked
                                                            .suggestedName;
                                                      }
                                                      pickedInfo =
                                                          '已选本地图片 · ${picked.readableSize}（导出 MOD 将自动内嵌）';
                                                    });
                                                  }
                                                } finally {
                                                  setD(() => picking = false);
                                                }
                                              },
                                        icon: picking
                                            ? const SizedBox(
                                                width: 14,
                                                height: 14,
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2),
                                              )
                                            : const Icon(
                                                Icons.photo_library_outlined,
                                                size: 18),
                                        label: Text(
                                          picking
                                              ? '正在压缩编码...'
                                              : '从本地选择图片（推荐）',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                    ),
                                    if (pickedInfo != null) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        pickedInfo!,
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.accentCyan),
                                      ),
                                    ],
                                    if (srcCtrl.text.trim().isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Center(
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: SmartAssetImage(
                                            srcCtrl.text.trim(),
                                            width: 140,
                                            height: 96,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: idCtrl,
                                      decoration: const InputDecoration(
                                          labelText:
                                              '素材 ID（节点里可点标签一键引用）'),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: labelCtrl,
                                      decoration: const InputDecoration(
                                          labelText: '素材名称（方便识别）'),
                                    ),
                                    const SizedBox(height: 8),
                                    DropdownButtonFormField<String>(
                                      initialValue: cat,
                                      decoration: const InputDecoration(
                                          labelText: '用途', isDense: true),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'avatar',
                                            child: Text('角色头像')),
                                        DropdownMenuItem(
                                            value: 'cg',
                                            child: Text('聊天/相册 CG')),
                                        DropdownMenuItem(
                                            value: 'moment',
                                            child: Text('动态配图')),
                                      ],
                                      onChanged: (v) {
                                        if (v != null) setD(() => cat = v);
                                      },
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: srcCtrl,
                                      maxLines: 2,
                                      onChanged: (_) => setD(() {}),
                                      decoration: const InputDecoration(
                                        labelText:
                                            '高级：也可手动粘贴图片链接 (https://) 或 DataURL',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dCtx).pop(false),
                                  child: const Text('取消'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(dCtx).pop(true),
                                  child: const Text('保存'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (ok == true &&
                            idCtrl.text.trim().isNotEmpty &&
                            srcCtrl.text.trim().isNotEmpty) {
                          await game.upsertCustomImage(CustomImageAsset(
                            id: idCtrl.text.trim(),
                            label: labelCtrl.text.trim().isEmpty
                                ? idCtrl.text.trim()
                                : labelCtrl.text.trim(),
                            category: cat,
                            source: srcCtrl.text.trim(),
                          ));
                          setSheet(() {});
                        }
                      },
                      icon: const Icon(Icons.add_photo_alternate_outlined,
                          size: 16),
                      label: const Text('导入图片', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (imgs.isEmpty)
                  const Text('暂无自定义图片素材',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary))
                else
                  for (final img in imgs)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SmartAssetImage(img.source,
                            width: 40, height: 40),
                      ),
                      title: Text('${img.label} (custom_img:${img.id})',
                          style: const TextStyle(fontSize: 12.5)),
                      subtitle: Text('用途：${img.category}',
                          style: const TextStyle(
                              fontSize: 11, color: AppTheme.textSecondary)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: AppTheme.dangerRed),
                        onPressed: () async {
                          await game.deleteCustomImage(img.id);
                          setSheet(() {});
                        },
                      ),
                    ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Expanded(
                      child: Text('自定义词典词条',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final termCtrl = TextEditingController();
                        final defCtrl = TextEditingController();
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            backgroundColor: AppTheme.surfaceElevated,
                            title: const Text('新增自定义词条',
                                style: TextStyle(fontSize: 15)),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: termCtrl,
                                  decoration: const InputDecoration(
                                      labelText: '词条名称（聊天里出现该词会自动蓝字高亮）'),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: defCtrl,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                      labelText: '词条释义'),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(dCtx).pop(false),
                                child: const Text('取消'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.of(dCtx).pop(true),
                                child: const Text('保存'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && termCtrl.text.trim().isNotEmpty) {
                          final term = termCtrl.text.trim();
                          await game.upsertCustomDictionary(DictionaryEntry(
                            id: 'custom_dict_${DateTime.now().millisecondsSinceEpoch % 100000}',
                            term: term,
                            chapterId: '',
                            chapterName: _selectedChapter?.title ?? '自定义',
                            definition: defCtrl.text.trim().isEmpty
                                ? '（暂无释义）'
                                : defCtrl.text.trim(),
                          ));
                          setSheet(() {});
                        }
                      },
                      icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                      label: const Text('新增词条', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (customDicts.isEmpty)
                  const Text('暂无自定义词条（添加后，对话里出现该词会自动蓝字高亮，也可用词典节点触发解锁）',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary))
                else
                  for (final d in customDicts)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.bookmark_border_rounded,
                          color: AppTheme.accentCyan, size: 20),
                      title: Text(d.term, style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                        d.definition,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11, color: AppTheme.textSecondary),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: AppTheme.dangerRed),
                        onPressed: () async {
                          await game.deleteCustomDictionary(d.term);
                          setSheet(() {});
                        },
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Map<String, dynamic> get _nodesMap {
    final raw = _rawJson;
    if (raw == null) return <String, dynamic>{};
    return (raw['nodes'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  int get _totalSlices =>
      _allFlowIds.isEmpty ? 1 : ((_allFlowIds.length - 1) ~/ _pageSize) + 1;

  List<String> get _visibleIds {
    if (_allFlowIds.isEmpty) return const [];
    final start = (_sliceIndex * _pageSize).clamp(0, _allFlowIds.length);
    final end = math.min(start + _pageSize, _allFlowIds.length);
    return _allFlowIds.sublist(start, end);
  }

  double _estimateNodeHeight(Map<String, dynamic> node) {
    final type = (node['type'] as String?) ?? 'message';
    if (type == 'choice') {
      final opts = (node['options'] as List<dynamic>?) ?? const [];
      final hasTimer = ((node['timeoutSec'] as num?)?.toInt() ?? 0) > 0;
      return 64 +
          math.max(1, opts.length) * _choiceOptionHeight +
          (hasTimer ? 28 : 0);
    }
    if (type == 'condition') return 124;
    return _baseNodeHeight;
  }

  String _nextAutoNodeId() {
    final nodes = _nodesMap;
    var maxNum = 0;
    for (final key in nodes.keys) {
      final m = RegExp(r'^n_(\d+)$').firstMatch(key);
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    return 'n_${(maxNum + 1).toString().padLeft(4, '0')}';
  }

  int _nextSourceLine() {
    var maxLine = 0;
    for (final v in _nodesMap.values) {
      if (v is Map<String, dynamic>) {
        final line = (v['sourceLine'] as num?)?.toInt() ?? 0;
        if (line > maxLine) maxLine = line;
      }
    }
    return maxLine + 1;
  }

  List<String> _computeFlowOrder() {
    final nodes = _nodesMap;
    final entry = (_rawJson?['entryNode'] as String?) ?? 'n_0001';
    final visited = <String>{};
    final order = <String>[];
    final queue = <String>[if (nodes.containsKey(entry)) entry];

    while (queue.isNotEmpty) {
      final id = queue.removeAt(0);
      if (!visited.add(id)) continue;
      final node = nodes[id];
      if (node is! Map<String, dynamic>) continue;
      order.add(id);

      for (final target in NodeRegistry.outgoingTargets(node)) {
        if (nodes.containsKey(target) && !visited.contains(target)) {
          queue.add(target);
        }
      }
    }
    for (final k in nodes.keys) {
      if (!visited.contains(k)) order.add(k);
    }
    return order;
  }

  void _rebuildFlowAndLayout(
      {bool resetCamera = false, bool keepPositions = false}) {
    _allFlowIds = _computeFlowOrder();
    if (_sliceIndex >= _totalSlices) {
      _sliceIndex = math.max(0, _totalSlices - 1);
    }
    final vis = _visibleIds;
    final visSet = vis.toSet();
    final nodes = _nodesMap;

    if (!keepPositions) {
      _positions.clear();
    }

    final depthOf = <String, int>{};
    final inDegree = <String, int>{for (final id in vis) id: 0};
    for (final id in vis) {
      final node = nodes[id];
      if (node is! Map<String, dynamic>) continue;
      for (final target in NodeRegistry.outgoingTargets(node)) {
        if (visSet.contains(target) && target != id) {
          inDegree[target] = (inDegree[target] ?? 0) + 1;
        }
      }
    }

    final roots = vis.where((id) => (inDegree[id] ?? 0) == 0).toList();
    if (roots.isEmpty && vis.isNotEmpty) roots.add(vis.first);

    final queue = <String>[];
    for (final r in roots) {
      depthOf[r] = 0;
      queue.add(r);
    }
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      final curD = depthOf[cur] ?? 0;
      final node = nodes[cur];
      if (node is! Map<String, dynamic>) continue;
      for (final target in NodeRegistry.outgoingTargets(node)) {
        if (!visSet.contains(target) || target == cur) continue;
        if (!depthOf.containsKey(target)) {
          depthOf[target] = curD + 1;
          queue.add(target);
        }
      }
    }
    var fallbackDepth =
        depthOf.values.isEmpty ? 0 : depthOf.values.reduce(math.max) + 1;
    for (final id in vis) {
      if (!depthOf.containsKey(id)) {
        depthOf[id] = fallbackDepth++;
      }
    }

    final layers = <int, List<String>>{};
    for (final id in vis) {
      layers.putIfAbsent(depthOf[id] ?? 0, () => []).add(id);
    }

    final sortedDepths = layers.keys.toList()..sort();
    var maxLayerWidth = _nodeWidth;
    for (final d in sortedDepths) {
      final count = layers[d]!.length;
      final w = count * _nodeWidth + math.max(0, count - 1) * _hGap;
      if (w > maxLayerWidth) maxLayerWidth = w;
    }

    final centerX = math.max(800.0, maxLayerWidth / 2 + _canvasPad);
    var curY = 120.0;
    for (final d in sortedDepths) {
      final row = layers[d]!;
      final rowW =
          row.length * _nodeWidth + math.max(0, row.length - 1) * _hGap;
      final startX = centerX - rowW / 2;
      var maxRowH = _baseNodeHeight;
      for (var i = 0; i < row.length; i++) {
        final id = row[i];
        final node = nodes[id] as Map<String, dynamic>;
        final h = _estimateNodeHeight(node);
        if (h > maxRowH) maxRowH = h;
        if (!keepPositions || !_positions.containsKey(id)) {
          _positions[id] = Offset(startX + i * (_nodeWidth + _hGap), curY);
        }
      }
      curY += maxRowH + _vGap;
    }

    var maxX = centerX * 2;
    var maxY = curY + _canvasPad;
    for (final entry in _positions.entries) {
      final node = nodes[entry.key];
      final h = node is Map<String, dynamic>
          ? _estimateNodeHeight(node)
          : _baseNodeHeight;
      if (entry.value.dx + _nodeWidth + _canvasPad > maxX) {
        maxX = entry.value.dx + _nodeWidth + _canvasPad;
      }
      if (entry.value.dy + h + _canvasPad > maxY) {
        maxY = entry.value.dy + h + _canvasPad;
      }
    }
    _canvasSize = Size(math.max(1400, maxX), math.max(1200, maxY));

    if (resetCamera && vis.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusOnNode(vis.first, scale: 0.85);
      });
    }
  }

  void _focusOnNode(String nodeId, {double? scale}) {
    final pos = _positions[nodeId];
    if (pos == null) return;
    final viewSize = MediaQuery.of(context).size;
    final targetScale = (scale ?? _currentScale).clamp(0.3, 1.8);
    final tx = viewSize.width / 2 - (pos.dx + _nodeWidth / 2) * targetScale;
    final ty = 130.0 - pos.dy * targetScale;
    final m = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(targetScale, targetScale, 1, 1);
    _transformCtrl.value = m;
    setState(() => _currentScale = targetScale);
  }

  void _zoomBy(double factor) {
    final viewSize = MediaQuery.of(context).size;
    final newScale = (_currentScale * factor).clamp(0.25, 2.2);
    final ratio = newScale / _currentScale;
    final cur = _transformCtrl.value.clone();
    final cx = viewSize.width / 2;
    final cy = viewSize.height / 2;
    final tx = cx - (cx - cur.storage[12]) * ratio;
    final ty = cy - (cy - cur.storage[13]) * ratio;
    final m = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(newScale, newScale, 1, 1);
    _transformCtrl.value = m;
    setState(() => _currentScale = newScale);
  }

  Future<void> _addNodeOfType(String type, {String? connectFromId}) async {
    _pushUndoSnapshot();
    final newId = _nextAutoNodeId();
    final newNode =
        NodeRegistry.createDefaultJson(type, newId, _nextSourceLine());
    _nodesMap[newId] = newNode;

    Offset? desiredPos;
    if (connectFromId != null &&
        _nodesMap[connectFromId] is Map<String, dynamic>) {
      final parent = _nodesMap[connectFromId] as Map<String, dynamic>;
      final parentPos = _positions[connectFromId];
      if (parent['type'] == 'choice') {
        final opts = (parent['options'] as List<dynamic>?) ?? <dynamic>[];
        var wired = false;
        for (final o in opts) {
          if (o is Map<String, dynamic> && o['next'] == null) {
            o['next'] = newId;
            wired = true;
            break;
          }
        }
        if (!wired) {
          opts.add({'text': '新分支选项', 'next': newId});
          parent['options'] = opts;
        }
      } else if (parent['type'] == 'condition') {
        if (parent['trueNext'] == null) {
          parent['trueNext'] = newId;
        } else {
          parent['falseNext'] = newId;
        }
      } else if (parent['type'] != 'ending') {
        final oldNext = parent['next'];
        parent['next'] = newId;
        if (type != 'choice' && type != 'condition' && type != 'ending') {
          newNode['next'] = oldNext;
        }
      }
      if (parentPos != null) {
        desiredPos = Offset(
            parentPos.dx, parentPos.dy + _estimateNodeHeight(parent) + _vGap);
      }
    } else if (_selectedNodeId != null &&
        _positions.containsKey(_selectedNodeId)) {
      final p = _positions[_selectedNodeId!]!;
      desiredPos = Offset(p.dx + _nodeWidth + _hGap, p.dy);
    }

    _dirty = true;
    _rebuildFlowAndLayout(keepPositions: true);
    if (desiredPos != null) _positions[newId] = desiredPos;
    final idx = _allFlowIds.indexOf(newId);
    if (idx >= 0) {
      _sliceIndex = idx ~/ _pageSize;
      _rebuildFlowAndLayout(keepPositions: true);
      if (desiredPos != null) _positions[newId] = desiredPos;
    }
    setState(() => _selectedNodeId = newId);
    _focusOnNode(newId);
    await _openNodeInspectorSheet(newId);
  }

  void _startConnectMode(String fromId, {String port = 'next'}) {
    setState(() {
      _connectingFromId = fromId;
      _connectingPort = port;
      _selectedNodeId = fromId;
    });
  }

  void _completeConnection(String targetId) {
    final fromId = _connectingFromId;
    if (fromId == null || fromId == targetId) {
      setState(() => _connectingFromId = null);
      return;
    }
    final src = _nodesMap[fromId];
    if (src is Map<String, dynamic>) {
      _pushUndoSnapshot();
      if (_connectingPort == 'true') {
        src['trueNext'] = targetId;
      } else if (_connectingPort == 'false') {
        src['falseNext'] = targetId;
      } else if (_connectingPort == 'timeout') {
        src['timeoutNext'] = targetId;
      } else if (_connectingPort.startsWith('opt_')) {
        final idx = int.tryParse(_connectingPort.substring(4)) ?? 0;
        final opts = (src['options'] as List<dynamic>?) ?? <dynamic>[];
        if (idx >= 0 && idx < opts.length && opts[idx] is Map<String, dynamic>) {
          (opts[idx] as Map<String, dynamic>)['next'] = targetId;
        }
      } else {
        src['next'] = targetId;
      }
      _dirty = true;
    }
    setState(() {
      _connectingFromId = null;
      _selectedNodeId = targetId;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已建立连线：$fromId ($_connectingPort) → $targetId'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _deleteNode(String nodeId) {
    final entry = (_rawJson?['entryNode'] as String?) ?? 'n_0001';
    if (nodeId == entry) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('不能删除章节入口起点节点')),
      );
      return;
    }
    _nodesMap.remove(nodeId);
    for (final v in _nodesMap.values) {
      if (v is Map<String, dynamic>) {
        if (v['next'] == nodeId) v['next'] = null;
        if (v['trueNext'] == nodeId) v['trueNext'] = null;
        if (v['falseNext'] == nodeId) v['falseNext'] = null;
        if (v['timeoutNext'] == nodeId) v['timeoutNext'] = null;
        final opts = v['options'] as List<dynamic>?;
        if (opts != null) {
          for (final o in opts) {
            if (o is Map<String, dynamic> && o['next'] == nodeId) {
              o['next'] = null;
            }
          }
        }
      }
    }
    _positions.remove(nodeId);
    _selectedNodeId = null;
    _dirty = true;
    _rebuildFlowAndLayout(keepPositions: true);
    setState(() {});
  }

  Future<void> _createNewChapter() async {
    final titleCtrl = TextEditingController(text: '自制章节');
    final subCtrl = TextEditingController(text: '新的跨次元信号');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('新增自定义章节'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration:
                  const InputDecoration(labelText: '章节标题（如：第七章 / 番外三）'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: subCtrl,
              decoration: const InputDecoration(labelText: '副标题'),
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
            child: const Text('创建并编辑'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final game = context.read<GameController>();
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final title =
        titleCtrl.text.trim().isEmpty ? '自制章节' : titleCtrl.text.trim();
    final subtitle = subCtrl.text.trim();
    final meta = ChapterMeta(
      id: id,
      title: title,
      subtitle: subtitle,
      order: game.chapters.length + 1,
      isExtra: true,
      cover: 'assets/chapter/第一章.webp',
      storyFile: '$id.json',
      daysCount: 1,
      nodeCount: 4,
      choiceCount: 1,
      waitCount: 0,
      beCount: 0,
    );
    final initialStory = <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'isExtra': true,
      'entryNode': 'n_0001',
      'days': const <dynamic>[],
      'nodes': <String, dynamic>{
        'n_0001': <String, dynamic>{
          'type': 'message',
          'side': 'left',
          'speaker': 'miko',
          'speakerDisplay': 'Miko',
          'text': '莫西莫西～这里是新章节的起点！',
          'next': 'n_0002',
          'sourceLine': 1,
        },
        'n_0002': <String, dynamic>{
          'type': 'choice',
          'timeoutSec': 0,
          'timeoutNext': null,
          'options': <Map<String, dynamic>>[
            {'text': '你好呀 Miko', 'next': 'n_0003'},
            {'text': '发生什么事了？', 'next': 'n_0004'},
          ],
          'sourceLine': 2,
        },
        'n_0003': <String, dynamic>{
          'type': 'message',
          'side': 'left',
          'speaker': 'miko',
          'speakerDisplay': 'Miko',
          'text': '嘿嘿，信号终于接通啦！',
          'next': null,
          'sourceLine': 3,
        },
        'n_0004': <String, dynamic>{
          'type': 'message',
          'side': 'left',
          'speaker': 'miko',
          'speakerDisplay': 'Miko',
          'text': '说来话长，我慢慢跟你说...',
          'next': null,
          'sourceLine': 4,
        },
      },
    };

    await game.assets.addCustomChapter(meta, initialStory);
    await game.reloadChapters();
    if (!mounted) return;
    await _loadChapter(meta);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已创建新章节「$title」')),
    );
  }

  Future<void> _saveChanges() async {
    final chapter = _selectedChapter;
    final raw = _rawJson;
    if (chapter == null || raw == null) return;
    final game = context.read<GameController>();
    await game.assets.saveCustomStory(chapter.id, raw);
    if (game.activeChapter?.id == chapter.id) {
      await game.openChapter(chapter.id);
    }
    if (!mounted) return;
    setState(() {
      _isCustom = true;
      _dirty = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已保存并同步至「选择对话进度」树状图'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _resetToOriginal() async {
    final chapter = _selectedChapter;
    if (chapter == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('重置为原版剧情'),
        content: Text('确定要清除「${chapter.fullTitle}」的自定义修改并恢复内置原版剧情吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认重置'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final game = context.read<GameController>();
    await game.assets.resetCustomStory(chapter.id);
    if (game.activeChapter?.id == chapter.id) {
      await game.openChapter(chapter.id);
    }
    await _loadChapter(chapter);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已恢复为原版剧情')),
    );
  }

  Future<void> _exportJson() async {
    final raw = _rawJson;
    final ch = _selectedChapter;
    if (raw == null || ch == null) return;
    final game = context.read<GameController>();
    final pack = <String, dynamic>{
      'packFormat': 'yishijie_mod_v1',
      'chapterMeta': {
        'id': ch.id,
        'title': ch.title,
        'subtitle': ch.subtitle,
        'isExtra': ch.isExtra,
        'cover': ch.cover,
      },
      'story': raw,
      'customCharacters':
          game.customCharacters.map((c) => c.toJson()).toList(growable: false),
      'customImages':
          game.customImages.map((i) => i.toJson()).toList(growable: false),
      'customDictionary':
          game.customDictionary.map((d) => d.toJson()).toList(growable: false),
    };
    final pretty = const JsonEncoder.withIndent('  ').convert(pack);
    await Clipboard.setData(ClipboardData(text: pretty));
    if (!mounted) return;
    final preview = pretty.length > 6000
        ? '${pretty.substring(0, 6000)}\n...（共 ${pretty.length} 字符，完整内容已复制到剪贴板）'
        : pretty;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('导出便携二创包 (JSON)'),
        content: SizedBox(
          width: double.maxFinite,
          height: 340,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '已打包：本章节点图 + ${game.customCharacters.length} 个自定义角色 + ${game.customImages.length} 张自定义图片 + ${game.customDictionary.length} 条自定义词典，对方导入即可直接游玩。',
                style: const TextStyle(
                    fontSize: 12, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    preview,
                    style: const TextStyle(
                        fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('已复制到剪贴板'),
          ),
        ],
      ),
    );
  }

  Future<void> _importJson() async {
    final chapter = _selectedChapter;
    if (chapter == null) return;
    final controller = TextEditingController();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (clip?.text != null && clip!.text!.trim().startsWith('{')) {
      controller.text = clip.text!;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('导入二创包 / 剧本 JSON'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: controller,
            maxLines: 12,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            decoration: const InputDecoration(
              hintText: '在此粘贴完整的 yishijie_mod_v1 二创包或章节 JSON...',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('校验并导入'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final decoded = jsonDecode(controller.text) as Map<String, dynamic>;
      final game = context.read<GameController>();
      Map<String, dynamic> storyJson;
      int importedChars = 0;
      int importedImgs = 0;
      int importedDicts = 0;

      if (decoded['packFormat'] == 'yishijie_mod_v1' &&
          decoded['story'] is Map<String, dynamic>) {
        storyJson = Map<String, dynamic>.from(
          decoded['story'] as Map<String, dynamic>,
        );
        final rawChars = (decoded['customCharacters'] as List<dynamic>?) ?? [];
        for (final c in rawChars) {
          if (c is Map<String, dynamic>) {
            await game.upsertCustomCharacter(CustomCharacter.fromJson(c));
            importedChars++;
          }
        }
        final rawImgs = (decoded['customImages'] as List<dynamic>?) ?? [];
        for (final img in rawImgs) {
          if (img is Map<String, dynamic>) {
            await game.upsertCustomImage(CustomImageAsset.fromJson(img));
            importedImgs++;
          }
        }
        final rawDicts = (decoded['customDictionary'] as List<dynamic>?) ?? [];
        for (final d in rawDicts) {
          if (d is Map<String, dynamic>) {
            await game.upsertCustomDictionary(DictionaryEntry.fromJson(d));
            importedDicts++;
          }
        }
      } else {
        storyJson = decoded;
      }

      StoryGraph.fromJson(storyJson);
      _pushUndoSnapshot();
      _rawJson = storyJson;
      _dirty = true;
      _sliceIndex = 0;
      _rebuildFlowAndLayout(resetCamera: true);
      setState(() {});
      await _saveChanges();
      if (!mounted) return;
      if (importedChars > 0 || importedImgs > 0 || importedDicts > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '二创包导入成功：同步 $importedChars 个角色、$importedImgs 张图片、$importedDicts 条词典'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.dangerRed,
          content: Text('JSON 格式校验失败：$e'),
        ),
      );
    }
  }

  void _jumpToNodeOnCanvas(String targetId) {
    final matchIndex = _allFlowIds.indexOf(targetId);
    if (matchIndex >= 0) {
      final targetSlice = matchIndex ~/ _pageSize;
      if (targetSlice != _sliceIndex) {
        _sliceIndex = targetSlice;
        _rebuildFlowAndLayout(resetCamera: false);
      }
    }
    setState(() => _selectedNodeId = targetId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusOnNode(targetId, scale: 1.0);
    });
  }

  Future<void> _playtestFromNode(String nodeId) async {
    final chapter = _selectedChapter;
    final raw = _rawJson;
    if (chapter == null || raw == null) return;
    final game = context.read<GameController>();
    if (_dirty || _isCustom) {
      await game.assets.saveCustomStory(chapter.id, raw);
      if (mounted) {
        setState(() {
          _isCustom = true;
          _dirty = false;
        });
      }
    }
    await game.openChapter(chapter.id);
    await game.jumpToNode(nodeId, label: '工坊试玩 · $nodeId');
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatPage(
          onOpenMoments: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Future<void> _openLintSheet() async {
    final raw = _rawJson;
    if (raw == null) return;
    final game = context.read<GameController>();
    final issues = StoryLinter.lint(
      raw,
      customImageIds: game.customImages.map((e) => e.id).toSet(),
    );
    if (issues.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('剧本一键体检通过：未发现断链、孤立节点或缺失素材'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final errCount =
        issues.where((e) => e.severity == LintSeverity.error).length;
    final warnCount = issues.length - errCount;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
              child: Row(
                children: [
                  Icon(
                    errCount > 0
                        ? Icons.error_outline_rounded
                        : Icons.warning_amber_rounded,
                    color: errCount > 0
                        ? AppTheme.dangerRed
                        : Colors.amberAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '剧本一键体检 · $errCount 错误 / $warnCount 提醒',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '点击任意条目即可直接定位并选中对应节点：',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
              ),
            ),
            const Divider(height: 16),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemCount: issues.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final issue = issues[idx];
                  final isErr = issue.severity == LintSeverity.error;
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      isErr
                          ? Icons.cancel_outlined
                          : Icons.warning_amber_rounded,
                      color: isErr ? AppTheme.dangerRed : Colors.amberAccent,
                      size: 20,
                    ),
                    title: Text(
                      issue.nodeId.isEmpty
                          ? issue.title
                          : '[${issue.nodeId}] ${issue.title}',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      issue.detail,
                      style: const TextStyle(
                          fontSize: 11.5, color: AppTheme.textSecondary),
                    ),
                    trailing: issue.nodeId.isNotEmpty
                        ? const Icon(Icons.my_location_rounded, size: 16)
                        : null,
                    onTap: issue.nodeId.isEmpty
                        ? null
                        : () {
                            Navigator.of(ctx).pop();
                            _jumpToNodeOnCanvas(issue.nodeId);
                          },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _searchAndJump() async {
    final ctrl = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('搜索并定位节点'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入节点 ID（如 n_0015）或台词关键词',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('定位'),
          ),
        ],
      ),
    );
    if (query == null || query.trim().isEmpty || !mounted) return;
    final q = query.trim().toLowerCase();
    final nodes = _nodesMap;
    final matchIndex = _allFlowIds.indexWhere((id) =>
        id.toLowerCase().contains(q) ||
        jsonEncode(nodes[id]).toLowerCase().contains(q));
    if (matchIndex < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('未找到包含「$query」的节点')),
      );
      return;
    }
    final targetId = _allFlowIds[matchIndex];
    final targetSlice = matchIndex ~/ _pageSize;
    if (targetSlice != _sliceIndex) {
      _sliceIndex = targetSlice;
      _rebuildFlowAndLayout(resetCamera: false);
    }
    setState(() => _selectedNodeId = targetId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusOnNode(targetId, scale: 1.0);
    });
  }

  Future<void> _openVarTraceManagerSheet() async {
    final game = context.read<GameController>();
    // Scan variable names & trace IDs referenced in the current chapter graph
    final referencedLocal = <String>{};
    final referencedGlobal = <String>{};
    final referencedTraces = <String, String>{};
    for (final raw in _nodesMap.values) {
      if (raw is! Map) continue;
      final vn = (raw['varName'] as String?)?.trim() ?? '';
      if (vn.isNotEmpty) {
        if (vn.startsWith('global.')) {
          referencedGlobal.add(vn);
        } else {
          referencedLocal.add(vn);
        }
      }
      if (raw['type'] == 'trace') {
        final tid = (raw['traceId'] as String?)?.trim() ?? '';
        final ttl = (raw['traceTitle'] as String?)?.trim() ?? tid;
        if (tid.isNotEmpty) referencedTraces[tid] = ttl;
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final gVars = game.globalVariables;
          final lVars = game.storyVariables;
          final traces = game.signalTraces;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                Row(
                  children: [
                    const Icon(Icons.hub_outlined,
                        color: Color(0xFF26A69A), size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '变量与信号档案管理面板',
                        style: TextStyle(
                            fontSize: 15.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(),
                const Text(
                  '跨章节全局变量（global.* · 持久化）',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accentCyan),
                ),
                const SizedBox(height: 6),
                if (gVars.isEmpty && referencedGlobal.isEmpty)
                  const Text('暂无全局变量（在变量节点中以 global. 开头命名即可）',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary))
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final k in {...gVars.keys, ...referencedGlobal})
                        InputChip(
                          label: Text('$k = ${gVars[k] ?? '(未赋值)'}',
                              style: const TextStyle(fontSize: 12)),
                          onDeleted: gVars.containsKey(k)
                              ? () async {
                                  await game.deleteVariable(k);
                                  setSheet(() {});
                                }
                              : null,
                        ),
                    ],
                  ),
                const SizedBox(height: 14),
                const Text(
                  '当前章节局部变量（仅本章运行期有效）',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accentBlue),
                ),
                const SizedBox(height: 6),
                if (lVars.isEmpty && referencedLocal.isEmpty)
                  const Text('暂无局部变量',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary))
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final k in {...lVars.keys, ...referencedLocal})
                        InputChip(
                          label: Text('$k = ${lVars[k] ?? '(未赋值)'}',
                              style: const TextStyle(fontSize: 12)),
                          onDeleted: lVars.containsKey(k)
                              ? () async {
                                  await game.deleteVariable(k);
                                  setSheet(() {});
                                }
                              : null,
                        ),
                    ],
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '已收录信号档案（跨章节）',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF26A69A)),
                      ),
                    ),
                    if (traces.isNotEmpty)
                      TextButton(
                        onPressed: () async {
                          await game.clearSignalTraces();
                          setSheet(() {});
                        },
                        child: const Text('清空测试档案',
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.dangerRed)),
                      ),
                  ],
                ),
                if (traces.isEmpty && referencedTraces.isEmpty)
                  const Text('暂无信号档案（使用「档案」节点归档线索或追加跨章照应）',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary))
                else ...[
                  for (final t in traces)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        t.isLinked ? Icons.link_rounded : Icons.hub_outlined,
                        size: 18,
                        color: t.isLinked
                            ? AppTheme.accentCyan
                            : AppTheme.textSecondary,
                      ),
                      title: Text('${t.title} (${t.id})',
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                        '${t.entries.length} 条记录 · ${t.isLinked ? '跨章已照应' : '已归档'}',
                        style: const TextStyle(
                            fontSize: 11.5, color: AppTheme.textSecondary),
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openNodeInspectorSheet(String nodeId) async {
    final node = Map<String, dynamic>.from(
      (_nodesMap[nodeId] as Map<String, dynamic>?) ?? {},
    );
    var type = (node['type'] as String?) ?? 'message';
    var speaker = (node['speaker'] as String?) ?? 'miko';
    var endingType = (node['endingType'] as String?) ?? 'BE';
    var actionType = (node['actionType'] as String?) ??
        (type == 'audio' ? 'bgm_play' : 'notify');
    var varOp = (node['varOp'] as String?) ??
        (type == 'condition' ? '==' : 'set');
    var traceCategory = (node['traceCategory'] as String?) ?? 'clue';
    var traceMode = (node['traceMode'] as String?) ?? 'record';
    var msgEffect = (node['effect'] as String?) ?? '';
    var mediaType = (node['mediaType'] as String?) == 'sticker'
        ? 'sticker'
        : 'image';

    final textCtrl =
        TextEditingController(text: (node['text'] as String?) ?? '');
    final titleCtrl =
        TextEditingController(text: (node['title'] as String?) ?? '');
    final traceIdCtrl =
        TextEditingController(text: (node['traceId'] as String?) ?? 'clue_sample');
    final traceTitleCtrl = TextEditingController(
      text: (node['traceTitle'] as String?) ?? '异常标记 · 蒙德里安文身',
    );
    final nextCtrl =
        TextEditingController(text: (node['next'] as String?) ?? '');
    final waitCtrl = TextEditingController(
      text: ((node['durationSec'] as num?)?.toInt() ?? 15).toString(),
    );
    final timeoutCtrl = TextEditingController(
      text: ((node['timeoutSec'] as num?)?.toInt() ?? 0).toString(),
    );
    final timeoutNextCtrl =
        TextEditingController(text: (node['timeoutNext'] as String?) ?? '');
    final rawImgId = (node['imageId'] as String?)?.trim() ?? '';
    final rawAsset = (node['asset'] as String?)?.trim() ?? '';
    final imageIdCtrl = TextEditingController(
      text: rawImgId.isNotEmpty
          ? rawImgId
          : (rawAsset.isNotEmpty ? rawAsset : 'S1-01'),
    );
    final fallbackTextCtrl = TextEditingController(
      text: (node['fallbackText'] as String?) ?? '',
    );
    final dictTermCtrl = TextEditingController(
      text: (node['term'] as String?) ?? '',
    );
    final actionParamCtrl = TextEditingController(
        text: (node['actionParam'] as String?) ??
            (type == 'audio' ? 'bgm' : (node['text'] as String?) ?? ''));
    final pulseCaption = TextEditingController(
        text: actionType == 'vibrate'
            ? (actionParamCtrl.text.isEmpty
                ? (node['text'] as String?) ?? ''
                : actionParamCtrl.text)
            : '');
    final varNameCtrl =
        TextEditingController(text: (node['varName'] as String?) ?? 'has_key');
    final varValCtrl = TextEditingController(
        text: node['varValue'] != null ? '${node['varValue']}' : 'true');
    final trueNextCtrl =
        TextEditingController(text: (node['trueNext'] as String?) ?? '');
    final falseNextCtrl =
        TextEditingController(text: (node['falseNext'] as String?) ?? '');

    final rawOptions = (node['options'] as List<dynamic>?) ?? <dynamic>[];
    final options = rawOptions
        .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>))
        .toList();
    if (type == 'choice' && options.isEmpty) {
      options.add({'text': '选项 1', 'next': null});
      options.add({'text': '选项 2', 'next': null});
    }

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final spec = NodeRegistry.specOf(type);
          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(spec.icon, color: spec.color, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        '属性面板 · $nodeId',
                        style: const TextStyle(
                            fontSize: 15.5, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('应用'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: NodeRegistry.all.any((s) => s.type == type)
                        ? type
                        : 'message',
                    decoration: const InputDecoration(
                        labelText: '节点类型', isDense: true),
                    items: NodeRegistry.all
                        .map((s) => DropdownMenuItem(
                              value: s.type,
                              child: Text('${s.label} (${s.type})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setLocal(() {
                        type = v;
                        if (type == 'choice' && options.isEmpty) {
                          options.add({'text': '选项 1', 'next': null});
                          options.add({'text': '选项 2', 'next': null});
                        } else if (type == 'audio' &&
                            !const ['bgm_play', 'bgm_stop', 'sfx']
                                .contains(actionType)) {
                          actionType = 'bgm_play';
                        } else if (type == 'system_action' &&
                            !const ['notify', 'vibrate', 'signal_drop', 'signal_glitch', 'toast']
                                .contains(actionType)) {
                          actionType = 'notify';
                        } else if (type == 'condition' &&
                            !const ['==', '!=', '>=', '<=', '>', '<', 'exists']
                                .contains(varOp)) {
                          varOp = '==';
                        } else if (type == 'set_var' &&
                            !const ['set', 'add', 'sub'].contains(varOp)) {
                          varOp = 'set';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  if (type == 'message') ...[
                    Builder(
                      builder: (_) {
                        final customChars =
                            context.read<GameController>().customCharacters;
                        final builtInKeys = const [
                          'miko',
                          'unknown',
                          'iris',
                          'lily',
                          'system'
                        ];
                        final allKeys = [
                          ...builtInKeys,
                          ...customChars.map((c) => c.id),
                        ];
                        return DropdownButtonFormField<String>(
                          initialValue:
                              allKeys.contains(speaker) ? speaker : 'miko',
                          decoration: const InputDecoration(
                              labelText: '发言人（含自定义角色）', isDense: true),
                          items: [
                            const DropdownMenuItem(
                                value: 'miko', child: Text('Miko')),
                            const DropdownMenuItem(
                                value: 'unknown', child: Text('未知用户')),
                            const DropdownMenuItem(
                                value: 'iris', child: Text('Iris')),
                            const DropdownMenuItem(
                                value: 'lily', child: Text('Lily')),
                            const DropdownMenuItem(
                                value: 'system', child: Text('系统提示')),
                            for (final c in customChars)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text('${c.displayName} (自定义)'),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setLocal(() => speaker = v);
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: textCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: '对话内容'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue:
                          const ['glitch_vanish', 'recall'].contains(msgEffect)
                              ? msgEffect
                              : '',
                      decoration: const InputDecoration(
                          labelText: '特殊演出效果', isDense: true),
                      items: const [
                        DropdownMenuItem(value: '', child: Text('无（普通消息）')),
                        DropdownMenuItem(
                          value: 'glitch_vanish',
                          child: Text('乱码后消失 (glitch_vanish)'),
                        ),
                        DropdownMenuItem(
                          value: 'recall',
                          child: Text('对方撤回消息 (recall)'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => msgEffect = v);
                      },
                    ),
                    if (msgEffect == 'glitch_vanish' ||
                        msgEffect == 'recall') ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: fallbackTextCtrl,
                        decoration: InputDecoration(
                          labelText: msgEffect == 'recall'
                              ? '撤回后提示（留空默认：对方撤回了一条消息）'
                              : '消失后提示文案（留空默认：消息未送达）',
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration:
                          const InputDecoration(labelText: '下一节点 ID（留空结束）'),
                    ),
                  ] else if (type == 'wait') ...[
                    TextField(
                      controller: waitCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: '离线等待秒数 (durationSec)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '结束后跳转节点 ID'),
                    ),
                  ] else if (type == 'media') ...[
                    DropdownButtonFormField<String>(
                      initialValue: mediaType,
                      decoration: const InputDecoration(
                          labelText: '发送形式', isDense: true),
                      items: const [
                        DropdownMenuItem(
                            value: 'image', child: Text('普通图片 / CG（记入相册）')),
                        DropdownMenuItem(
                            value: 'sticker', child: Text('表情包小图（白底方图，不进相册）')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => mediaType = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: imageIdCtrl,
                      decoration: const InputDecoration(
                        labelText:
                            'CG ID / 表情包路径或自定义素材（如 S1-01 / custom_img:img_1）',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.add_photo_alternate_outlined,
                              size: 15, color: AppTheme.accentCyan),
                          label: const Text('从本地导入新图片',
                              style: TextStyle(
                                  fontSize: 11.5, color: AppTheme.accentCyan)),
                          onPressed: () async {
                            final picked =
                                await WorkshopImageImporter.pickAndEncodeImage(
                              maxDimension: 720,
                              jpegQuality: 78,
                            );
                            if (picked == null || !ctx.mounted) return;
                            final game = ctx.read<GameController>();
                            final newId =
                                'img_${DateTime.now().millisecondsSinceEpoch % 100000}';
                            await game.upsertCustomImage(CustomImageAsset(
                              id: newId,
                              label: picked.suggestedName.isEmpty
                                  ? newId
                                  : picked.suggestedName,
                              category: 'cg',
                              source: picked.dataUrl,
                            ));
                            setLocal(() => imageIdCtrl.text = 'custom_img:$newId');
                          },
                        ),
                        for (final img
                            in context.read<GameController>().customImages)
                          ActionChip(
                            label: Text(img.label,
                                style: const TextStyle(fontSize: 11.5)),
                            onPressed: () => setLocal(
                                () => imageIdCtrl.text = 'custom_img:${img.id}'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'audio') ...[
                    DropdownButtonFormField<String>(
                      initialValue: const ['bgm_play', 'bgm_stop', 'sfx']
                              .contains(actionType)
                          ? actionType
                          : 'bgm_play',
                      decoration:
                          const InputDecoration(labelText: '音频操作', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'bgm_play', child: Text('切换 / 播放 BGM')),
                        DropdownMenuItem(value: 'bgm_stop', child: Text('停止 BGM')),
                        DropdownMenuItem(value: 'sfx', child: Text('播放音效 (SFX)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => actionType = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: actionParamCtrl,
                      decoration: const InputDecoration(
                        labelText: '音轨名（bgm / oldBgm / signal_drop / msg_notify）',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'moment') ...[
                    TextField(
                      controller: textCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: '动态正文内容'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: imageIdCtrl,
                      decoration: const InputDecoration(
                          labelText: '附带配图（如 S1-01 / custom_img:img_1，可留空）'),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.add_photo_alternate_outlined,
                              size: 15, color: AppTheme.accentCyan),
                          label: const Text('从本地导入配图',
                              style: TextStyle(
                                  fontSize: 11.5, color: AppTheme.accentCyan)),
                          onPressed: () async {
                            final picked =
                                await WorkshopImageImporter.pickAndEncodeImage(
                              maxDimension: 720,
                              jpegQuality: 78,
                            );
                            if (picked == null || !ctx.mounted) return;
                            final game = ctx.read<GameController>();
                            final newId =
                                'img_${DateTime.now().millisecondsSinceEpoch % 100000}';
                            await game.upsertCustomImage(CustomImageAsset(
                              id: newId,
                              label: picked.suggestedName.isEmpty
                                  ? newId
                                  : picked.suggestedName,
                              category: 'moment',
                              source: picked.dataUrl,
                            ));
                            setLocal(() => imageIdCtrl.text = 'custom_img:$newId');
                          },
                        ),
                        for (final img
                            in context.read<GameController>().customImages)
                          ActionChip(
                            label: Text(img.label,
                                style: const TextStyle(fontSize: 11.5)),
                            onPressed: () => setLocal(
                                () => imageIdCtrl.text = 'custom_img:${img.id}'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'dictionary') ...[
                    TextField(
                      controller: dictTermCtrl,
                      decoration: const InputDecoration(
                        labelText: '要解锁的词条名（需与词典或自定义词条一致）',
                      ),
                    ),
                    if (context.read<GameController>().customDictionary.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final d
                              in context.read<GameController>().customDictionary)
                            ActionChip(
                              label: Text(d.term,
                                  style: const TextStyle(fontSize: 11.5)),
                              onPressed: () =>
                                  setLocal(() => dictTermCtrl.text = d.term),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'system_action') ...[
                    DropdownButtonFormField<String>(
                      initialValue: const [
                        'notify',
                        'vibrate',
                        'signal_drop',
                        'signal_glitch',
                        'toast'
                      ].contains(actionType)
                          ? actionType
                          : 'notify',
                      decoration: const InputDecoration(
                          labelText: '调用系统 API / 行为', isDense: true),
                      items: const [
                        DropdownMenuItem(
                            value: 'notify', child: Text('发送手机系统通知栏推送')),
                        DropdownMenuItem(value: 'vibrate', child: Text('触发手机震动')),
                        DropdownMenuItem(
                            value: 'signal_glitch', child: Text('信号图标干扰（不扣格）')),
                        DropdownMenuItem(
                            value: 'signal_drop', child: Text('扣除一格信号（回忆除外）')),
                        DropdownMenuItem(value: 'toast', child: Text('弹出系统横幅与提示')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => actionType = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    if (actionType == 'signal_glitch')
                      const Text('图标短暂变色 1.2 秒，不扣信号，不触发震动。')
                    else if (actionType == 'signal_drop')
                      const Text('扣减会写入存档。最后一格用完后将锁定信号。')
                    else if (actionType == 'vibrate')
                      TextField(
                        controller: pulseCaption,
                        decoration: const InputDecoration(
                          labelText: '附加系统消息（留空只震动）'),
                      )
                    else
                      TextField(
                        controller: actionParamCtrl,
                        decoration: const InputDecoration(labelText: '通知/提示文案'),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'set_var') ...[
                    TextField(
                      controller: varNameCtrl,
                      decoration: const InputDecoration(
                          labelText: '变量名（局部如 has_key；跨章全局以 global. 开头）'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue:
                          const ['set', 'add', 'sub'].contains(varOp)
                              ? varOp
                              : 'set',
                      decoration:
                          const InputDecoration(labelText: '操作类型', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'set', child: Text('赋值 (=)')),
                        DropdownMenuItem(value: 'add', child: Text('数值增加 (+)')),
                        DropdownMenuItem(value: 'sub', child: Text('数值减少 (-)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => varOp = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: varValCtrl,
                      decoration: const InputDecoration(
                          labelText: '目标值（如 true / 1 / 钥匙）'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'condition') ...[
                    TextField(
                      controller: varNameCtrl,
                      decoration: const InputDecoration(
                          labelText: '判断变量名（局部或 global.* 全局变量）'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: const [
                        '==',
                        '!=',
                        '>=',
                        '<=',
                        '>',
                        '<',
                        'exists'
                      ].contains(varOp)
                          ? varOp
                          : '==',
                      decoration:
                          const InputDecoration(labelText: '判断条件', isDense: true),
                      items: const [
                        DropdownMenuItem(value: '==', child: Text('等于 (==)')),
                        DropdownMenuItem(value: '!=', child: Text('不等于 (!=)')),
                        DropdownMenuItem(value: '>=', child: Text('大于等于 (>=)')),
                        DropdownMenuItem(value: '<=', child: Text('小于等于 (<=)')),
                        DropdownMenuItem(value: 'exists', child: Text('已拥有/为真')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => varOp = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: varValCtrl,
                      decoration: const InputDecoration(labelText: '比较值'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: trueNextCtrl,
                      decoration:
                          const InputDecoration(labelText: '条件成立 (True) 跳转 ID'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: falseNextCtrl,
                      decoration:
                          const InputDecoration(labelText: '条件不成立 (False) 跳转 ID'),
                    ),
                  ] else if (type == 'trace') ...[
                    TextField(
                      controller: traceIdCtrl,
                      decoration: const InputDecoration(
                        labelText: '档案 ID（跨章照应时填相同 ID，如 clue_mondrian）',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: traceTitleCtrl,
                      decoration: const InputDecoration(
                        labelText: '档案标题（如 异常标记 · 蒙德里安文身）',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: const ['clue', 'choice', 'memory']
                                    .contains(traceCategory)
                                ? traceCategory
                                : 'clue',
                            decoration: const InputDecoration(
                                labelText: '分类', isDense: true),
                            items: const [
                              DropdownMenuItem(value: 'clue', child: Text('线索关联')),
                              DropdownMenuItem(value: 'choice', child: Text('关键抉择')),
                              DropdownMenuItem(value: 'memory', child: Text('特别回忆')),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => traceCategory = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                const ['record', 'echo'].contains(traceMode)
                                    ? traceMode
                                    : 'record',
                            decoration: const InputDecoration(
                                labelText: '模式', isDense: true),
                            items: const [
                              DropdownMenuItem(
                                  value: 'record', child: Text('首次归档')),
                              DropdownMenuItem(
                                  value: 'echo', child: Text('跨章照应')),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => traceMode = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: textCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: '记录内容（简述线索或跨章呼应点）',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: varNameCtrl,
                      decoration: const InputDecoration(
                        labelText: '可选：顺带写入变量（如 global.saw_tattoo，留空不写）',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nextCtrl,
                      decoration: const InputDecoration(labelText: '下一节点 ID'),
                    ),
                  ] else if (type == 'ending') ...[
                    DropdownButtonFormField<String>(
                      initialValue: const ['BE', 'TE', 'NE'].contains(endingType)
                          ? endingType
                          : 'BE',
                      decoration:
                          const InputDecoration(labelText: '结局类型', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'BE', child: Text('BE (Bad Ending)')),
                        DropdownMenuItem(value: 'TE', child: Text('TE (True Ending)')),
                        DropdownMenuItem(value: 'NE', child: Text('NE (Normal Ending)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => endingType = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: '结局标题'),
                    ),
                  ] else if (type == 'choice') ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: timeoutCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: '追逐限时秒数（0=不限时）',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: timeoutNextCtrl,
                            decoration: const InputDecoration(
                              labelText: '超时跳转节点 ID',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text('分支选项列表：', style: TextStyle(fontSize: 12.5)),
                    const SizedBox(height: 6),
                    ...List.generate(options.length, (i) {
                      final opt = options[i];
                      return Card(
                        color: AppTheme.surfaceElevated,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            children: [
                              TextFormField(
                                initialValue: (opt['text'] as String?) ?? '',
                                decoration: InputDecoration(
                                  labelText: '选项 ${i + 1} 文案',
                                  isDense: true,
                                ),
                                onChanged: (v) => opt['text'] = v,
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      initialValue:
                                          (opt['next'] as String?) ?? '',
                                      decoration: const InputDecoration(
                                        labelText: '指向节点 ID',
                                        isDense: true,
                                      ),
                                      onChanged: (v) => opt['next'] =
                                          v.trim().isEmpty ? null : v.trim(),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '自动新建分支节点',
                                    icon: const Icon(Icons.add_circle_outline,
                                        size: 20, color: AppTheme.accentCyan),
                                    onPressed: () {
                                      final autoId = _nextAutoNodeId();
                                      _nodesMap[autoId] =
                                          NodeRegistry.createDefaultJson(
                                        'message',
                                        autoId,
                                        _nextSourceLine(),
                                      );
                                      setLocal(() => opt['next'] = autoId);
                                    },
                                  ),
                                  if (options.length > 1)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline,
                                          size: 20, color: AppTheme.dangerRed),
                                      onPressed: () =>
                                          setLocal(() => options.removeAt(i)),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    TextButton.icon(
                      onPressed: () => setLocal(() {
                        options.add({'text': '新选项', 'next': null});
                      }),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('添加选项'),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );

    if (saved != true || !mounted) return;
    _pushUndoSnapshot();
    final game = context.read<GameController>();
    final updated = <String, dynamic>{
      'type': type,
      'sourceLine': node['sourceLine'] ?? _nextSourceLine(),
    };
    final nextVal = nextCtrl.text.trim().isEmpty ? null : nextCtrl.text.trim();
    String resolveAssetField(String raw) {
      if (raw.isEmpty) return '';
      if (raw.startsWith('custom_img:') ||
          raw.startsWith('data:image/') ||
          raw.startsWith('http://') ||
          raw.startsWith('https://') ||
          raw.startsWith('assets/')) {
        return raw;
      }
      return 'assets/photo/$raw.webp';
    }

    switch (type) {
      case 'message':
        updated['side'] = speaker == 'system' ? 'system' : 'left';
        updated['speaker'] = speaker;
        final customChar = game.findCustomCharacter(speaker);
        updated['speakerDisplay'] = customChar != null
            ? customChar.displayName
            : (speaker == 'unknown'
                ? '未知用户'
                : (speaker == 'miko' ? 'Miko' : speaker));
        updated['text'] = textCtrl.text;
        if (msgEffect == 'glitch_vanish' || msgEffect == 'recall') {
          updated['effect'] = msgEffect;
          final fb = fallbackTextCtrl.text.trim();
          if (fb.isNotEmpty) {
            updated['fallbackText'] = fb;
          } else if (msgEffect == 'glitch_vanish') {
            updated['fallbackText'] = '消息未送达';
          }
        }
        updated['next'] = nextVal;
        break;
      case 'wait':
        final sec = int.tryParse(waitCtrl.text.trim()) ?? 15;
        updated['durationSec'] = sec;
        updated['label'] = '等待 $sec 秒';
        updated['next'] = nextVal;
        break;
      case 'media':
        final imgId = imageIdCtrl.text.trim().isEmpty
            ? 'S1-01'
            : imageIdCtrl.text.trim();
        updated['mediaType'] = mediaType;
        if (mediaType == 'sticker') {
          updated['imageId'] = '';
          updated['asset'] = resolveAssetField(imgId);
          updated['showInChat'] = true;
          updated['unlockGallery'] = false;
        } else {
          updated['imageId'] = imgId;
          updated['asset'] = resolveAssetField(imgId);
          updated['showInChat'] = true;
          updated['unlockGallery'] = true;
        }
        updated['next'] = nextVal;
        break;
      case 'audio':
        updated['actionType'] = actionType;
        updated['actionParam'] = actionParamCtrl.text.trim();
        updated['next'] = nextVal;
        break;
      case 'moment':
        final imgId = imageIdCtrl.text.trim();
        updated['text'] = textCtrl.text;
        updated['imageId'] = imgId;
        updated['asset'] = resolveAssetField(imgId);
        updated['next'] = nextVal;
        break;
      case 'dictionary':
        updated['term'] = dictTermCtrl.text.trim();
        updated['next'] = nextVal;
        break;
      case 'system_action':
        updated['actionType'] = actionType;
        if (actionType == 'vibrate') {
          if (pulseCaption.text.trim().isNotEmpty) {
            updated['actionParam'] = pulseCaption.text.trim();
          }
        } else if (actionType == 'signal_drop' || actionType == 'signal_glitch') {
          if (node['actionType'] == actionType) {
            for (final key in ['actionParam', 'text']) {
              if (node.containsKey(key)) updated[key] = node[key];
            }
          }
        } else {
          updated['actionParam'] = actionParamCtrl.text.trim();
          updated['text'] = actionParamCtrl.text.trim();
        }
        updated['next'] = nextVal;
        break;
      case 'set_var':
        updated['varName'] = varNameCtrl.text.trim();
        updated['varOp'] = varOp;
        updated['varValue'] = varValCtrl.text.trim();
        updated['next'] = nextVal;
        break;
      case 'condition':
        updated['varName'] = varNameCtrl.text.trim();
        updated['varOp'] = varOp;
        updated['varValue'] = varValCtrl.text.trim();
        updated['trueNext'] = trueNextCtrl.text.trim().isEmpty
            ? null
            : trueNextCtrl.text.trim();
        updated['falseNext'] = falseNextCtrl.text.trim().isEmpty
            ? null
            : falseNextCtrl.text.trim();
        break;
      case 'trace':
        updated['traceId'] = traceIdCtrl.text.trim();
        updated['traceTitle'] = traceTitleCtrl.text.trim();
        updated['traceCategory'] = traceCategory;
        updated['traceMode'] = traceMode;
        updated['text'] = textCtrl.text.trim();
        updated['varName'] = varNameCtrl.text.trim();
        updated['varValue'] = true;
        updated['next'] = nextVal;
        break;
      case 'ending':
        updated['endingType'] = endingType;
        updated['title'] = titleCtrl.text.trim().isEmpty
            ? '结局 ($endingType)'
            : titleCtrl.text.trim();
        updated['next'] = null;
        break;
      case 'choice':
        updated['timeoutSec'] = int.tryParse(timeoutCtrl.text.trim()) ?? 0;
        updated['timeoutNext'] = timeoutNextCtrl.text.trim().isEmpty
            ? null
            : timeoutNextCtrl.text.trim();
        updated['options'] = options;
        break;
    }

    _nodesMap[nodeId] = updated;
    _dirty = true;
    _rebuildFlowAndLayout(keepPositions: true);
    setState(() {});
  }

  Widget _buildCanvasNode(String id, Map<String, dynamic> node, Offset pos) {
    final type = (node['type'] as String?) ?? 'message';
    final spec = NodeRegistry.specOf(type);
    final isSelected = _selectedNodeId == id;
    final isConnectSource = _connectingFromId == id;
    final isConnectTargetCandidate =
        _connectingFromId != null && _connectingFromId != id;
    final height = _estimateNodeHeight(node);

    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: _nodeWidth,
      child: GestureDetector(
        onTap: () {
          if (_connectingFromId != null) {
            _completeConnection(id);
          } else {
            setState(() => _selectedNodeId = id);
          }
        },
        onDoubleTap: () => _openNodeInspectorSheet(id),
        onPanUpdate: (details) {
          final scale = _transformCtrl.value.getMaxScaleOnAxis();
          setState(() {
            final cur = _positions[id] ?? pos;
            _positions[id] = Offset(
              (cur.dx + details.delta.dx / scale)
                  .clamp(20, _canvasSize.width - _nodeWidth - 20),
              (cur.dy + details.delta.dy / scale)
                  .clamp(20, _canvasSize.height - height - 20),
            );
          });
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: _nodeWidth,
              constraints: BoxConstraints(minHeight: height),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1E29),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isConnectSource
                      ? Colors.amberAccent
                      : (isSelected
                          ? spec.color
                          : (isConnectTargetCandidate
                              ? AppTheme.accentCyan.withValues(alpha: 0.7)
                              : spec.color.withValues(alpha: 0.38))),
                  width: isSelected || isConnectSource ? 2.2 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isSelected ? spec.color : Colors.black)
                        .withValues(alpha: isSelected ? 0.32 : 0.45),
                    blurRadius: isSelected ? 14 : 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: spec.color.withValues(alpha: 0.16),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(10)),
                    ),
                    child: Row(
                      children: [
                        Icon(spec.icon, size: 14, color: spec.color),
                        const SizedBox(width: 6),
                        Text(
                          id,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: spec.color,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            type == 'message'
                                ? '${node['speakerDisplay'] ?? node['speaker'] ?? 'Miko'}'
                                : spec.shortLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => _duplicateNode(id),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(Icons.copy_rounded,
                                size: 14, color: AppTheme.textSecondary),
                          ),
                        ),
                        InkWell(
                          onTap: () => _openNodeInspectorSheet(id),
                          child: const Icon(Icons.tune_rounded,
                              size: 15, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: type == 'choice'
                        ? _buildChoiceBody(id, node)
                        : (type == 'condition'
                            ? _buildConditionBody(id, node)
                            : Text(
                                NodeRegistry.summarizeNode(node),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12.5, height: 1.35),
                              )),
                  ),
                ],
              ),
            ),
            Positioned(
              top: -6,
              left: _nodeWidth / 2 - 6,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF12151E),
                  shape: BoxShape.circle,
                  border: Border.all(color: spec.color, width: 2),
                ),
              ),
            ),
            if (type != 'choice' && type != 'condition' && type != 'ending')
              Positioned(
                bottom: -7,
                left: _nodeWidth / 2 - 7,
                child: GestureDetector(
                  onTap: () => _startConnectMode(id, port: 'next'),
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: isConnectSource ? Colors.amberAccent : spec.color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildConditionBody(String nodeId, Map<String, dynamic> node) {
    final tNext = node['trueNext'] as String?;
    final fNext = node['falseNext'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          NodeRegistry.summarizeNode(node),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _startConnectMode(nodeId, port: 'true'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border:
                        Border.all(color: Colors.green.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'True → ${tNext ?? 'END'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 10.5, color: Colors.lightGreenAccent),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: GestureDetector(
                onTap: () => _startConnectMode(nodeId, port: 'false'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border:
                        Border.all(color: Colors.orange.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'False → ${fNext ?? 'END'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 10.5, color: Colors.orangeAccent),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildChoiceBody(String nodeId, Map<String, dynamic> node) {
    final opts = (node['options'] as List<dynamic>?) ?? const [];
    final timeoutSec = (node['timeoutSec'] as num?)?.toInt() ?? 0;
    final timeoutNext = node['timeoutNext'] as String?;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (timeoutSec > 0)
          GestureDetector(
            onTap: () => _startConnectMode(nodeId, port: 'timeout'),
            child: Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.dangerRed.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6),
                border:
                    Border.all(color: AppTheme.dangerRed.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined,
                      size: 13, color: AppTheme.dangerRed),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '限时 ${timeoutSec}s → ${timeoutNext ?? '超时'}',
                      style: const TextStyle(
                          fontSize: 10.5, color: AppTheme.dangerRed),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ...List.generate(opts.length, (i) {
          final opt = opts[i] as Map<String, dynamic>;
          final target = opt['next'] as String?;
          final isSourcePort =
              _connectingFromId == nodeId && _connectingPort == 'opt_$i';
          return Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isSourcePort
                    ? Colors.amberAccent
                    : AppTheme.accentBlue.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${i + 1}. ${opt['text'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  target ?? 'END',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => _startConnectMode(nodeId, port: 'opt_$i'),
                  child: Icon(
                    Icons.arrow_circle_right_outlined,
                    size: 16,
                    color:
                        isSourcePort ? Colors.amberAccent : AppTheme.accentBlue,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final visIds = _visibleIds;
    final nodes = _nodesMap;
    final paletteSpecs =
        NodeRegistry.all.where((s) => s.category == _paletteCategory).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('蓝图剧本工坊', style: TextStyle(fontSize: 15.5)),
            Text(
              '${_selectedChapter?.fullTitle ?? ''} · ${_allFlowIds.length} 节点 · ${_isCustom ? '已自定义' : '原版'}',
              style:
                  const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '撤销',
            icon: const Icon(Icons.undo_rounded, size: 20),
            onPressed: _undoStack.isNotEmpty ? _undo : null,
          ),
          IconButton(
            tooltip: '重做',
            icon: const Icon(Icons.redo_rounded, size: 20),
            onPressed: _redoStack.isNotEmpty ? _redo : null,
          ),
          IconButton(
            tooltip: '自定义角色与图片素材库',
            icon: const Icon(Icons.perm_media_outlined,
                color: AppTheme.accentCyan, size: 20),
            onPressed: _openCustomAssetStudioSheet,
          ),
          IconButton(
            tooltip: '剧本一键体检',
            icon: const Icon(Icons.fact_check_outlined,
                color: Color(0xFF4CAF50), size: 20),
            onPressed: _openLintSheet,
          ),
          IconButton(
            tooltip: '上手指南（如何导入图片等）',
            icon: const Icon(Icons.help_outline_rounded, size: 20),
            onPressed: () => showWorkshopGuideSheet(
              context,
              onOpenAssetStudio: _openCustomAssetStudioSheet,
            ),
          ),
          IconButton(
            tooltip: '保存并同步',
            icon: Icon(
              Icons.save_rounded,
              color: _dirty ? AppTheme.accentCyan : AppTheme.textSecondary,
            ),
            onPressed: _saveChanges,
          ),
          PopupMenuButton<String>(
            tooltip: '更多工具',
            color: AppTheme.surfaceElevated,
            onSelected: (value) {
              switch (value) {
                case 'vars':
                  _openVarTraceManagerSheet();
                  break;
                case 'search':
                  _searchAndJump();
                  break;
                case 'import':
                  _importJson();
                  break;
                case 'export':
                  _exportJson();
                  break;
                case 'reset':
                  _resetToOriginal();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'vars',
                child: Row(
                  children: [
                    Icon(Icons.hub_outlined,
                        size: 18, color: Color(0xFF26A69A)),
                    SizedBox(width: 10),
                    Text('变量与信号档案管理'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'search',
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('搜索并定位节点'),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(Icons.file_open_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('导入 JSON / MOD 整包'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'export',
                child: Row(
                  children: [
                    Icon(Icons.share_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('导出 JSON / MOD 整包'),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'reset',
                child: Row(
                  children: [
                    Icon(Icons.restore_rounded,
                        size: 18, color: AppTheme.dangerRed),
                    SizedBox(width: 10),
                    Text('重置当前章节为原版',
                        style: TextStyle(color: AppTheme.dangerRed)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  color: AppTheme.surfaceDark,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        DropdownButton<String>(
                          value: game.chapters
                                  .any((c) => c.id == _selectedChapter?.id)
                              ? _selectedChapter?.id
                              : (game.chapters.isNotEmpty
                                  ? game.chapters.first.id
                                  : null),
                          underline: const SizedBox.shrink(),
                          dropdownColor: AppTheme.surfaceDark,
                          items: game.chapters
                              .map((c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Text(c.title,
                                        style: const TextStyle(fontSize: 13)),
                                  ))
                              .toList(),
                          onChanged: (id) {
                            if (id == null) return;
                            final target =
                                game.chapters.firstWhere((c) => c.id == id);
                            _loadChapter(target);
                          },
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _createNewChapter,
                          icon: const Icon(Icons.create_new_folder_outlined,
                              size: 15),
                          label:
                              const Text('新增章节', style: TextStyle(fontSize: 12)),
                        ),
                        if (_isCustomChapterMeta) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: '重命名当前自定义章节',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.drive_file_rename_outline,
                                size: 18),
                            onPressed: _renameCurrentCustomChapter,
                          ),
                          IconButton(
                            tooltip: '删除当前自定义章节',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: AppTheme.dangerRed),
                            onPressed: _deleteCurrentCustomChapter,
                          ),
                        ],
                        if (_totalSlices > 1) ...[
                          const SizedBox(width: 10),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.chevron_left_rounded,
                                size: 20),
                            onPressed: _sliceIndex > 0
                                ? () {
                                    _sliceIndex--;
                                    _rebuildFlowAndLayout(resetCamera: true);
                                    setState(() {});
                                  }
                                : null,
                          ),
                          Text(
                            '分段 ${_sliceIndex + 1}/$_totalSlices',
                            style: const TextStyle(
                                fontSize: 12, color: AppTheme.textSecondary),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.chevron_right_rounded,
                                size: 20),
                            onPressed: _sliceIndex < _totalSlices - 1
                                ? () {
                                    _sliceIndex++;
                                    _rebuildFlowAndLayout(resetCamera: true);
                                    setState(() {});
                                  }
                                : null,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_connectingFromId != null)
                  Container(
                    width: double.infinity,
                    color: Colors.amber.withValues(alpha: 0.18),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.timeline_rounded,
                            size: 16, color: Colors.amberAccent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '连线模式：从 $_connectingFromId ($_connectingPort) 引出箭头，请点击目标节点',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.amberAccent),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              setState(() => _connectingFromId = null),
                          child: const Text('取消'),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _selectedNodeId = null),
                        child: InteractiveViewer(
                          transformationController: _transformCtrl,
                          constrained: false,
                          boundaryMargin: const EdgeInsets.all(500),
                          minScale: 0.25,
                          maxScale: 2.2,
                          child: SizedBox(
                            width: _canvasSize.width,
                            height: _canvasSize.height,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _GridCanvasPainter(),
                                  ),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _EdgesPainter(
                                      visibleIds: visIds,
                                      nodes: nodes,
                                      positions: _positions,
                                      selectedNodeId: _selectedNodeId,
                                      nodeWidth: _nodeWidth,
                                      estimateHeight: _estimateNodeHeight,
                                    ),
                                  ),
                                ),
                                for (final id in visIds)
                                  if (_positions.containsKey(id) &&
                                      nodes[id] is Map<String, dynamic>)
                                    _buildCanvasNode(
                                      id,
                                      nodes[id] as Map<String, dynamic>,
                                      _positions[id]!,
                                    ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (_selectedNodeId != null &&
                          nodes[_selectedNodeId] is Map<String, dynamic>)
                        Positioned(
                          top: 10,
                          left: 12,
                          right: 12,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceDark
                                    .withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                    color: AppTheme.accentBlue
                                        .withValues(alpha: 0.5)),
                              ),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '已选 $_selectedNodeId',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.accentCyan,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact),
                                      onPressed: () =>
                                          _openNodeInspectorSheet(
                                              _selectedNodeId!),
                                      icon: const Icon(Icons.tune_rounded,
                                          size: 15),
                                      label: const Text('属性'),
                                    ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor:
                                            const Color(0xFF4CAF50),
                                      ),
                                      onPressed: () =>
                                          _playtestFromNode(_selectedNodeId!),
                                      icon: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 16),
                                      label: const Text('试玩'),
                                    ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact),
                                      onPressed: () =>
                                          _startConnectMode(_selectedNodeId!),
                                      icon: const Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 15),
                                      label: const Text('连线'),
                                    ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact),
                                      onPressed: () =>
                                          _duplicateNode(_selectedNodeId!),
                                      icon: const Icon(Icons.copy_rounded,
                                          size: 14),
                                      label: const Text('复制'),
                                    ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor: AppTheme.dangerRed,
                                      ),
                                      onPressed: () =>
                                          _deleteNode(_selectedNodeId!),
                                      icon: const Icon(Icons.delete_outline,
                                          size: 15),
                                      label: const Text('删除'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 12,
                        right: 68,
                        bottom: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceDark.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppTheme.hairline),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _catTab(NodeCategory.dialogue, '基础剧情'),
                                  const SizedBox(width: 6),
                                  _catTab(NodeCategory.action, '演出与系统API'),
                                  const SizedBox(width: 6),
                                  _catTab(NodeCategory.logic, '变量与逻辑'),
                                ],
                              ),
                              const SizedBox(height: 6),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: paletteSpecs
                                      .map((s) => _paletteBtn(
                                            icon: s.icon,
                                            label: s.shortLabel,
                                            color: s.color,
                                            onTap: () => _addNodeOfType(
                                              s.type,
                                              connectFromId: _selectedNodeId,
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        bottom: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceDark.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppTheme.hairline),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '放大',
                                visualDensity: VisualDensity.compact,
                                icon:
                                    const Icon(Icons.zoom_in_rounded, size: 19),
                                onPressed: () => _zoomBy(1.2),
                              ),
                              Text(
                                '${(_currentScale * 100).round()}%',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              IconButton(
                                tooltip: '缩小',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.zoom_out_rounded,
                                    size: 19),
                                onPressed: () => _zoomBy(0.82),
                              ),
                              IconButton(
                                tooltip: '自动整理树状排布',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.auto_fix_high_rounded,
                                    size: 18, color: AppTheme.accentCyan),
                                onPressed: () {
                                  _rebuildFlowAndLayout(
                                    resetCamera: true,
                                    keepPositions: false,
                                  );
                                  setState(() {});
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _catTab(NodeCategory cat, String label) {
    final active = _paletteCategory == cat;
    return GestureDetector(
      onTap: () => setState(() => _paletteCategory = cat),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.accentBlue.withValues(alpha: 0.25)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? AppTheme.accentBlue : AppTheme.hairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: active ? Colors.white : AppTheme.textSecondary,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _paletteBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10.5, color: color)),
          ],
        ),
      ),
    );
  }
}

class _GridCanvasPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0E1117));
    final dotPaint = Paint()..color = const Color(0xFF232938);
    const step = 32.0;
    for (var x = 0.0; x < size.width; x += step) {
      for (var y = 0.0; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridCanvasPainter oldDelegate) => false;
}

class _EdgesPainter extends CustomPainter {
  final List<String> visibleIds;
  final Map<String, dynamic> nodes;
  final Map<String, Offset> positions;
  final String? selectedNodeId;
  final double nodeWidth;
  final double Function(Map<String, dynamic>) estimateHeight;

  const _EdgesPainter({
    required this.visibleIds,
    required this.nodes,
    required this.positions,
    required this.selectedNodeId,
    required this.nodeWidth,
    required this.estimateHeight,
  });

  void _drawArrowCurve(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color,
    double strokeWidth, {
    String? label,
  }) {
    final dy = (end.dy - start.dy).abs();
    final ctrlOffset = math.max(42.0, dy * 0.45);
    final c1 = Offset(start.dx, start.dy + ctrlOffset);
    final c2 = Offset(end.dx, end.dy - ctrlOffset);

    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke,
    );

    final tangent = Offset(end.dx - c2.dx, end.dy - c2.dy);
    final angle = math.atan2(tangent.dy, tangent.dx);
    const arrowLen = 10.0;
    const arrowAngle = 0.46;
    final p1 = Offset(
      end.dx - arrowLen * math.cos(angle - arrowAngle),
      end.dy - arrowLen * math.sin(angle - arrowAngle),
    );
    final p2 = Offset(
      end.dx - arrowLen * math.cos(angle + arrowAngle),
      end.dy - arrowLen * math.sin(angle + arrowAngle),
    );
    canvas.drawPath(
      Path()
        ..moveTo(end.dx, end.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close(),
      Paint()..color = color,
    );

    if (label != null && label.isNotEmpty) {
      final mid = Offset(
        0.125 * start.dx + 0.375 * c1.dx + 0.375 * c2.dx + 0.125 * end.dx,
        0.125 * start.dy + 0.375 * c1.dy + 0.375 * c2.dy + 0.125 * end.dy,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
              fontSize: 10, color: color, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 90);
      final rect = Rect.fromCenter(
        center: mid,
        width: tp.width + 10,
        height: tp.height + 4,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()..color = const Color(0xFF141822),
      );
      tp.paint(canvas, Offset(rect.left + 5, rect.top + 2));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final visSet = visibleIds.toSet();
    for (final id in visibleIds) {
      final pos = positions[id];
      final node = nodes[id];
      if (pos == null || node is! Map<String, dynamic>) continue;
      final h = estimateHeight(node);
      final type = (node['type'] as String?) ?? 'message';

      if (type == 'choice') {
        final opts = (node['options'] as List<dynamic>?) ?? const [];
        for (var i = 0; i < opts.length; i++) {
          final opt = opts[i];
          if (opt is! Map<String, dynamic>) continue;
          final targetId = opt['next'] as String?;
          if (targetId == null || !visSet.contains(targetId)) continue;
          final tPos = positions[targetId];
          if (tPos == null) continue;
          final startX = pos.dx + nodeWidth * (i + 1) / (opts.length + 1);
          final highlighted =
              selectedNodeId == id || selectedNodeId == targetId;
          final targetNode = nodes[targetId];
          final isBe = targetNode is Map<String, dynamic> &&
              targetNode['endingType'] == 'BE';
          _drawArrowCurve(
            canvas,
            Offset(startX, pos.dy + h),
            Offset(tPos.dx + nodeWidth / 2, tPos.dy - 6),
            isBe
                ? AppTheme.dangerRed.withValues(alpha: highlighted ? 1.0 : 0.75)
                : AppTheme.accentBlue
                    .withValues(alpha: highlighted ? 1.0 : 0.72),
            highlighted ? 2.4 : 1.7,
            label: '选项${i + 1}',
          );
        }
        final tNext = node['timeoutNext'] as String?;
        if (tNext != null && visSet.contains(tNext) && positions[tNext] != null) {
          final tPos = positions[tNext]!;
          _drawArrowCurve(
            canvas,
            Offset(pos.dx + nodeWidth - 16, pos.dy + h),
            Offset(tPos.dx + nodeWidth / 2, tPos.dy - 6),
            AppTheme.dangerRed.withValues(alpha: 0.85),
            2.0,
            label: '超时',
          );
        }
      } else if (type == 'condition') {
        final tNext = node['trueNext'] as String?;
        if (tNext != null && visSet.contains(tNext) && positions[tNext] != null) {
          final tPos = positions[tNext]!;
          _drawArrowCurve(
            canvas,
            Offset(pos.dx + nodeWidth * 0.28, pos.dy + h),
            Offset(tPos.dx + nodeWidth / 2, tPos.dy - 6),
            Colors.lightGreenAccent.withValues(alpha: 0.85),
            2.0,
            label: 'True',
          );
        }
        final fNext = node['falseNext'] as String?;
        if (fNext != null && visSet.contains(fNext) && positions[fNext] != null) {
          final tPos = positions[fNext]!;
          _drawArrowCurve(
            canvas,
            Offset(pos.dx + nodeWidth * 0.72, pos.dy + h),
            Offset(tPos.dx + nodeWidth / 2, tPos.dy - 6),
            Colors.orangeAccent.withValues(alpha: 0.85),
            2.0,
            label: 'False',
          );
        }
      } else {
        final targetId = node['next'] as String?;
        if (targetId == null || !visSet.contains(targetId)) continue;
        final tPos = positions[targetId];
        if (tPos == null) continue;
        final highlighted = selectedNodeId == id || selectedNodeId == targetId;
        final spec = NodeRegistry.specOf(type);
        _drawArrowCurve(
          canvas,
          Offset(pos.dx + nodeWidth / 2, pos.dy + h),
          Offset(tPos.dx + nodeWidth / 2, tPos.dy - 6),
          spec.color.withValues(alpha: highlighted ? 0.95 : 0.55),
          highlighted ? 2.4 : 1.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgesPainter oldDelegate) => true;
}
