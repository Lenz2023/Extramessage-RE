class ChangelogEntry {
  final String version;
  final String date;
  final List<String> items;

  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.items,
  });
}

class AppChangelog {
  static const String currentVersion = 'Demo 2';

  static const List<ChangelogEntry> entries = [
    ChangelogEntry(
      version: 'Demo 2',
      date: '2026-12-17',
      items: [
        '解决了 ColorOS 系统首次进入闪退与偶发不播放 BGM 的问题',
        '开放全部 8 个章节内容，新增后台保活引导与离线闹钟级消息提醒',
        '第一章剧情全面重置：扩充多路线分支、紧急限时回复、表情包与跨次元乱码屏蔽演出',
        '新增「信号档案」（记录线索与前后照应）及「聊天记录备份与迁移」',
        '新增隐藏「蓝图剧本工坊」，支持自定义角色、本地导图、自定义词条与二创包导入导出',
      ],
    ),
    ChangelogEntry(
      version: 'Demo 1',
      date: '2026-12-16',
      items: [
        '第一章《路人美术图书馆》跨端试玩版发布',
      ],
    ),
  ];
}
