import 'package:material_ui/material_ui.dart';

import '../../services/keep_alive_service.dart';
import '../../theme/app_theme.dart';

Future<void> showKeepAliveGuideDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const _KeepAliveGuideDialog(),
  );
}

class _KeepAliveGuideDialog extends StatefulWidget {
  const _KeepAliveGuideDialog();

  @override
  State<_KeepAliveGuideDialog> createState() => _KeepAliveGuideDialogState();
}

class _KeepAliveGuideDialogState extends State<_KeepAliveGuideDialog>
    with WidgetsBindingObserver {
  KeepAliveStatus? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final s = await KeepAliveService.getStatus();
    if (mounted) {
      setState(() => _status = s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    return Dialog(
      backgroundColor: AppTheme.surfaceDark,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.notifications_active_rounded,
                    color: AppTheme.accentCyan, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '后台常驻与离线通知权限',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '为防止手机冻结后台导致漏收 Miko 的离线/延时消息，建议开启以下正规系统权限（不会读取屏幕或隐私数据）：',
              style: TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            if (s == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else ...[
              _PermissionRow(
                title: '1. 忽略电池优化（后台无限制）',
                subtitle: '允许在后台持续运行，减少系统冻结',
                granted: s.ignoringBatteryOptimizations,
                onTap: () async {
                  await KeepAliveService.requestIgnoreBatteryOptimizations();
                },
              ),
              const SizedBox(height: 8),
              _PermissionRow(
                title: '2. 通知提醒权限',
                subtitle: '收到新消息时在通知栏弹出并播放提示音',
                granted: s.notificationsEnabled,
                onTap: () async {
                  await KeepAliveService.openNotificationSettings();
                },
              ),
              const SizedBox(height: 8),
              _PermissionRow(
                title: '3. 精确闹钟权限',
                subtitle: '离线等待结束时准时唤醒并推送消息',
                granted: s.canScheduleExactAlarms,
                onTap: () async {
                  await KeepAliveService.openExactAlarmSettings();
                },
              ),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () async {
                  await KeepAliveService.openManufacturerAutoStart();
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.hairline),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.tune_rounded,
                          size: 18, color: AppTheme.accentBlue),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.manufacturer.isNotEmpty
                                  ? '打开 ${s.manufacturer} 后台/自启动设置（推荐）'
                                  : '打开系统应用详情（自启动/省电策略）',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              '小米/一加/OPPO/vivo 请在省电策略中选「无限制」',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          size: 18, color: AppTheme.textSecondary),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.accentBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.accentBlue.withValues(alpha: 0.35),
                  ),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline_rounded,
                        size: 17, color: AppTheme.accentBlue),
                    SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '防一键清除：建议在多任务界面锁定卡片',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '上滑进入多任务界面后，点本应用右上角「⋮ → 锁定」（小米/华为为长按或下拉加锁），可防止点「清除」时中断离线消息提醒。',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('刷新状态'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    s?.allRecommendedGranted == true ? '全部已就绪' : '稍后设置',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool granted;
  final VoidCallback onTap;

  const _PermissionRow({
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: granted
              ? AppTheme.onlineGreen.withValues(alpha: 0.45)
              : AppTheme.hairline,
        ),
      ),
      child: Row(
        children: [
          Icon(
            granted
                ? Icons.check_circle_rounded
                : Icons.error_outline_rounded,
            size: 19,
            color: granted ? AppTheme.onlineGreen : Colors.amberAccent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (granted)
            const Text(
              '已开启',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.onlineGreen,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(0, 30),
              ),
              child: const Text('去开启', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
