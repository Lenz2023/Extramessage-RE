import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

Future<void> showWorkshopGuideSheet(
  BuildContext context, {
  VoidCallback? onOpenAssetStudio,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surfaceDark,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.80,
      maxChildSize: 0.94,
      builder: (_, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Row(
            children: [
              const Icon(Icons.auto_stories_outlined,
                  color: AppTheme.accentCyan, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '蓝图剧本工坊 · 快速上手指南',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          const Text(
            '随时可以点击右上角「?」按钮重新查看本指南。',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          _GuideCard(
            step: '01',
            icon: Icons.add_photo_alternate_outlined,
            color: AppTheme.accentCyan,
            title: '如何导入本地图片 & 自定义角色',
            bullets: const [
              '点击右上角「素材库」图标，进入【自定义角色与图片素材库】。',
              '在「自定义图片素材」栏点击【导入图片】→【从本地选择图片】，手机相册或电脑文件都能直接选取，系统会自动压缩并内嵌。',
              '新建自定义角色时，可直接点选素材库里的图片作为头像；编辑「发图片 (media)」或「发动态 (moment)」节点时，点击下方的图片标签即可一键填入，不需要手写路径。',
            ],
            actionLabel: onOpenAssetStudio != null ? '立即打开角色与素材库' : null,
            onAction: onOpenAssetStudio == null
                ? null
                : () {
                    Navigator.of(ctx).pop();
                    onOpenAssetStudio();
                  },
          ),
          const SizedBox(height: 10),
          const _GuideCard(
            step: '02',
            icon: Icons.account_tree_outlined,
            color: AppTheme.accentBlue,
            title: '画布操作、连线与节点编辑',
            bullets: [
              '双指捏合缩放画布，拖拽空白处平移，直接拖动节点卡片可自由排版。',
              '点击任意节点后，顶部浮条可一键【属性】、【试玩】、【连线】、【复制】或【删除】；顶部还支持 30 步撤销 / 重做。',
              '底部面板可按「基础剧情 / 演出与系统API / 变量与逻辑」快速添加新节点，选中节点后再添加会自动连线。',
            ],
          ),
          const SizedBox(height: 10),
          const _GuideCard(
            step: '03',
            icon: Icons.play_circle_outline_rounded,
            color: Color(0xFF4CAF50),
            title: '节点一键试玩 & 剧本自动体检',
            bullets: [
              '选中任意节点后点【试玩】，会自动保存当前改动并直接进入聊天界面从该节点开始运行，方便边写边看演出效果。',
              '点击右上角「体检」图标，可一键扫描悬空跳转、孤立节点、空白选项或缺失的自定义图片，点任意条目立即定位到问题节点。',
            ],
          ),
          const SizedBox(height: 10),
          const _GuideCard(
            step: '04',
            icon: Icons.share_outlined,
            color: Color(0xFFFFB74D),
            title: '整包导出 & 分享自制 MOD',
            bullets: [
              '点击右上角【导出】，会生成包含本章节剧本、所有自定义角色与本地内嵌图片的完整 MOD JSON 包。',
              '群友在自己的蓝图工坊里点【导入】粘贴该 JSON，即可完整游玩你的剧情与图片，无需额外传输图片文件。',
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('我知道了，开始创作'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.step,
    required this.icon,
    required this.color,
    required this.title,
    required this.bullets,
    this.actionLabel,
    this.onAction,
  });

  final String step;
  final IconData icon;
  final Color color;
  final String title;
  final List<String> bullets;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  step,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: color, fontSize: 12)),
                  Expanded(
                    child: Text(
                      b,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onAction,
                icon: Icon(icon, size: 15),
                label: Text(actionLabel!, style: const TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
