import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/changelog.dart';
import '../services/keep_alive_service.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'story_editor_page.dart';
import 'story_tree_page.dart';
import 'widgets/changelog_dialog.dart';
import 'widgets/keep_alive_sheet.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const int _tapsToUnlock = 7;
  static bool _workshopUnlocked = false;
  int _versionTapCount = 0;
  DateTime? _lastTapTime;

  static const String _communityGroupId = '210972202';

  void _copyGroupId(BuildContext context) {
    Clipboard.setData(const ClipboardData(text: _communityGroupId));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已复制群号：$_communityGroupId'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  void _showExportSaveDialog(BuildContext context, GameController game) {
    final code = game.exportSaveCode();
    final preview = code.length > 96
        ? '${code.substring(0, 56)}...${code.substring(code.length - 28)}'
        : code;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('导出聊天记录', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '已整理：${game.completedChapters.length} 段通讯回忆 · ${game.unlockedDict.length} 条词典备忘 · ${game.unlockedGallery.length} 张相册 · ${game.signalTraces.length} 条信号档案（共 ${code.length} 字符）',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.maxFinite,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.hairline),
              ),
              child: SelectableText(
                preview,
                style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '提示：请点击下方「复制备份密钥」保存到备忘录或收藏夹，更换设备或重装后均可完整找回聊天记录。',
              style: TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) {
                ScaffoldMessenger.of(this.context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(content: Text('备份密钥已复制到剪贴板')),
                  );
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('复制备份密钥'),
          ),
        ],
      ),
    );
  }

  void _showImportSaveDialog(BuildContext context, GameController game) {
    final ctrl = TextEditingController();
    String? errorText;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          title: const Text('恢复聊天记录', style: TextStyle(fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '粘贴之前导出的 YSJ1. 备份密钥。恢复会覆盖本机当前的聊天记录，建议先导出备份。',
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
                  hintText: 'YSJ1.xxxxxxxx....',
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
                      onPressed: () => _copyGroupId(context),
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

  void _handleVersionTap(GameController game) {
    final now = DateTime.now();
    if (_lastTapTime == null ||
        now.difference(_lastTapTime!) > const Duration(milliseconds: 1200)) {
      _versionTapCount = 1;
    } else {
      _versionTapCount++;
    }
    _lastTapTime = now;

    if (game.settings.developerMode) {
      if (_versionTapCount == 3) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('已处于开发者模式')),
          );
      }
      return;
    }

    final remaining = _tapsToUnlock - _versionTapCount;
    if (remaining <= 0) {
      _versionTapCount = 0;
      game.updateSettings(game.settings.copyWith(developerMode: true));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('已开启开发者设置')),
        );
    } else if (_versionTapCount >= 3) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('再点击 $remaining 次即可开启开发者设置'),
            duration: const Duration(milliseconds: 900),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final s = game.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('聊天设置')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '声音与提示',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
          ),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('背景音乐 (BGM)'),
                  value: s.bgmEnabled,
                  onChanged: (v) =>
                      game.updateSettings(s.copyWith(bgmEnabled: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('使用经典旧版 BGM'),
                  value: s.oldBgm,
                  onChanged: (v) => game.updateSettings(s.copyWith(oldBgm: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('消息按键音效'),
                  value: s.sfxEnabled,
                  onChanged: (v) =>
                      game.updateSettings(s.copyWith(sfxEnabled: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('剧情震动'),
                  subtitle: const Text('包括回复超时和信号变化。系统通知震动由设备设置控制。'),
                  value: s.storyHaptics,
                  onChanged: (v) =>
                      game.updateSettings(s.copyWith(storyHaptics: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('角色语音播放'),
                  value: s.voiceEnabled,
                  onChanged: (v) =>
                      game.updateSettings(s.copyWith(voiceEnabled: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '聊天记录备份与迁移',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    radius: 17,
                    backgroundColor: Color(0xFF1E40AF),
                    child: Icon(Icons.upload_file_rounded,
                        color: Colors.white, size: 19),
                  ),
                  title: const Text('导出聊天记录'),
                  subtitle: const Text(
                    '生成一串备份密钥，保存全部对话、相册、备忘与信号档案',
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () => _showExportSaveDialog(context, game),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(
                    radius: 17,
                    backgroundColor: Color(0xFF065F46),
                    child: Icon(Icons.download_for_offline_rounded,
                        color: Colors.white, size: 19),
                  ),
                  title: const Text('恢复聊天记录'),
                  subtitle: const Text(
                    '粘贴备份密钥，在当前或新设备同步找回联络记录',
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () => _showImportSaveDialog(context, game),
                ),
              ],
            ),
          ),
          if (KeepAliveService.isAndroid && !game.isDraftPlaytest) ...[
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                '后台常驻与离线通知',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
            ),
            Card(
              child: ListTile(
                leading: const CircleAvatar(
                  radius: 17,
                  backgroundColor: Color(0xFF0F766E),
                  child: Icon(Icons.battery_charging_full_rounded,
                      color: Colors.white, size: 19),
                ),
                title: const Text('后台保活与通知权限向导'),
                subtitle: const Text(
                  '配置忽略电池优化、精确闹钟与自启动，防止冻结漏收消息',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.textSecondary),
                onTap: () => showKeepAliveGuideDialog(context),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '关于',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    radius: 17,
                    backgroundColor: Color(0xFF1D4ED8),
                    child: Icon(Icons.groups_rounded,
                        color: Colors.white, size: 19),
                  ),
                  title: const Text('官方同人交流群 · 异次元通讯 RE'),
                  subtitle: const Text(
                    '群号：$_communityGroupId · 点击查看入群二维码',
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: IconButton(
                    tooltip: '复制群号',
                    icon: const Icon(Icons.copy_rounded,
                        size: 18, color: AppTheme.accentBlue),
                    onPressed: () => _copyGroupId(context),
                  ),
                  onTap: () => _showCommunityGroupDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(
                    radius: 17,
                    backgroundColor: Color(0xFF0E7490),
                    child: Icon(Icons.new_releases_rounded,
                        color: Colors.white, size: 19),
                  ),
                  title: const Text('版本更新内容'),
                  subtitle: const Text(
                    '查看当前与历史版本的修复及新增功能',
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () => showChangelogDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset('assets/icon/icon.webp', width: 34),
                  ),
                  title: const Text('异次元通讯 · 重置版'),
                  subtitle: const Text('非商用同人重置与二创引擎 · 含全部 8 章节'),
                  trailing: const Text(
                    AppChangelog.currentVersion,
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  onTap: () => _handleVersionTap(game),
                ),
              ],
            ),
          ),
          if (s.developerMode) ...[
            const SizedBox(height: 18),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.developer_mode_rounded,
                      size: 15, color: Colors.amberAccent),
                  SizedBox(width: 6),
                  Text(
                    '开发者设置',
                    style: TextStyle(fontSize: 12.5, color: Colors.amberAccent),
                  ),
                ],
              ),
            ),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('速通模式（跳过下线等待）'),
                    subtitle: const Text('开启后自动跳过原版数分钟～数小时的离线等待'),
                    value: s.fastMode,
                    onChanged: (v) =>
                        game.updateSettings(s.copyWith(fastMode: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('模拟对方打字耗时'),
                    subtitle: const Text('关闭后消息极速弹出，适合调试剧本分支'),
                    value: s.typingDelay,
                    onChanged: (v) =>
                        game.updateSettings(s.copyWith(typingDelay: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('通关自动解锁本章节词典与图鉴'),
                    value: s.autoUnlockOnClear,
                    onChanged: (v) =>
                        game.updateSettings(s.copyWith(autoUnlockOnClear: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('解锁全部章节（跳过顺序限制）'),
                    subtitle: const Text('开启后可直接任意切换全部 8 章'),
                    value: s.unlockAllChapters,
                    onChanged: (v) =>
                        game.updateSettings(s.copyWith(unlockAllChapters: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('聊天顶栏显示快捷调试按钮'),
                    subtitle: const Text('开启后在聊天顶栏显示「回溯上一选择」与「时间线跳转」'),
                    value: s.showDevToolbarButtons,
                    onChanged: (v) => game.updateSettings(
                        s.copyWith(showDevToolbarButtons: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('显示预计等待时间'),
                    subtitle: const Text('开启后显示对方离线后的预计上线时间与倒计时'),
                    value: s.showWaitEta,
                    onChanged: (v) =>
                        game.updateSettings(s.copyWith(showWaitEta: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('显示手动跳过等待按钮'),
                    subtitle: const Text('开启后在对方离线等待时于输入框右侧显示「跳过」按钮'),
                    value: s.showSkipWaitButton,
                    onChanged: (v) =>
                        game.updateSettings(s.copyWith(showSkipWaitButton: v)),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Miko 头像覆写',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              s.mikoAvatarIndex == 0
                                  ? '自动（当前 #${game.autoMikoAvatarIndex}）'
                                  : '手动指定 #${s.mikoAvatarIndex}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          '默认按已解锁 CG 自动切换（S1-05 / S2-01 / S4-02 / S4-04 / S5-02 / S5-04 / S6-01）',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: () => game.updateSettings(
                                  s.copyWith(mikoAvatarIndex: 0)),
                              child: Container(
                                height: 48,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: s.mikoAvatarIndex == 0
                                      ? AppTheme.bubbleRight
                                          .withValues(alpha: 0.2)
                                      : AppTheme.surfaceElevated,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: s.mikoAvatarIndex == 0
                                        ? AppTheme.bubbleRight
                                        : AppTheme.hairline,
                                    width: s.mikoAvatarIndex == 0 ? 2 : 1,
                                  ),
                                ),
                                child: Text(
                                  '自动',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: s.mikoAvatarIndex == 0
                                        ? AppTheme.accentBlue
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                            ...List.generate(8, (i) {
                              final idx = i + 1;
                              final selected = s.mikoAvatarIndex == idx;
                              return GestureDetector(
                                onTap: () => game.updateSettings(
                                    s.copyWith(mikoAvatarIndex: idx)),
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
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.signal_cellular_alt_rounded,
                      color: game.isSignalLocked
                          ? AppTheme.dangerRed
                          : AppTheme.accentCyan,
                    ),
                    title: Text(
                      '修复信号并解除信道封锁（${game.signalBars}/${GameController.maxSignalBars}）',
                    ),
                    subtitle: const Text('恢复满格跨次元信号，解除信号归零导致的全部章节锁死'),
                    onTap: () => game.restoreSignalAndUnlock(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.account_tree_rounded,
                        color: AppTheme.accentBlue),
                    title: const Text('选择对话进度（分支树状图）'),
                    subtitle: const Text('查看当前章节选项与分支树状图，点击即可跳转'),
                    trailing: const Icon(Icons.chevron_right_rounded,
                        color: AppTheme.textSecondary),
                    onTap: () async {
                      final jumped = await Navigator.of(context).push<bool>(
                        MaterialPageRoute<bool>(
                          builder: (_) => const StoryTreePage(),
                        ),
                      );
                      if (jumped == true && context.mounted) {
                        Navigator.of(context).maybePop();
                      }
                    },
                  ),
                  if (!game.isDraftPlaytest) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.edit_note_rounded,
                          color: Colors.amberAccent),
                      title: const Text('蓝图剧本工坊（可视化画布）'),
                      subtitle: const Text('单次输入密钥解锁 · 编排对话、CG、BGM、动态、系统API与变量分支'),
                      trailing: const Icon(Icons.chevron_right_rounded,
                          color: AppTheme.textSecondary),
                      onTap: () async {
                        if (_workshopUnlocked) {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const StoryEditorPage(),
                            ),
                          );
                          return;
                        }
                        final keyCtrl = TextEditingController();
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: AppTheme.surfaceDark,
                            title: const Text('输入剧本工坊密钥'),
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
                                onPressed: () => Navigator.of(ctx)
                                    .pop(keyCtrl.text.trim() == '114514'),
                                child: const Text('解锁进入'),
                              ),
                            ],
                          ),
                        );
                        if (!context.mounted) return;
                        if (ok == true) {
                          _workshopUnlocked = true;
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const StoryEditorPage(),
                            ),
                          );
                        } else if (ok == false) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: AppTheme.dangerRed,
                              content: Text('密钥错误，无法启动剧本编辑器'),
                            ),
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.science_outlined,
                          color: Color(0xFF26A69A)),
                      title: const Text('启动 2 分钟全场景测试章'),
                      subtitle: const Text('快速回归变量、信号档案照应、12秒离线推送、追逐限时与 BE'),
                      onTap: () async {
                        await game.openChapter('test_sandbox', restart: true);
                        if (context.mounted) Navigator.pop(context);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_outlined,
                          color: AppTheme.accentBlue),
                      title: const Text('发送测试系统通知'),
                      subtitle: const Text('验证手机通知栏弹出与自定义提示音'),
                      onTap: () => game.sendTestNotification(),
                    ),
                  ],
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_rounded,
                        color: AppTheme.accentCyan),
                    title: const Text('一键解锁全部词典与图鉴'),
                    onTap: () => game.unlockAllForPreview(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.restart_alt_rounded,
                        color: AppTheme.dangerRed),
                    title: const Text('重置当前章节进度'),
                    subtitle: Text(game.activeChapter?.fullTitle ?? ''),
                    onTap: () async {
                      final id = game.activeChapter?.id;
                      if (id != null) {
                        await game.openChapter(id, restart: true);
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.delete_forever_rounded,
                        color: AppTheme.dangerRed),
                    title: const Text(
                      '完全重置全部数据（从零开始）',
                      style: TextStyle(color: AppTheme.dangerRed),
                    ),
                    subtitle: const Text(
                      '清空所有章节进度、信号档案、相册、回忆、词典、动态与自定义内容',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary),
                    ),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppTheme.surfaceDark,
                          title: const Text('确认完全重置？',
                              style: TextStyle(fontSize: 16)),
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
                        if (context.mounted) {
                          Navigator.of(context).popUntil((r) => r.isFirst);
                        }
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.visibility_off_rounded,
                        color: AppTheme.textSecondary),
                    title: const Text('隐藏开发者设置'),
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
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
