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
  static const String currentVersion = 'Demo 3';

  static const List<ChangelogEntry> entries = [
    ChangelogEntry(
      version: 'Demo 3',
      date: '2026-12-30',
      items: [
        '第二章剧情全面重构，精修一二章百余处台词并实装 20 余张全新 CG，聊天横图点击放大支持自动横屏满屏查看',
        '「消息」「动态」「我的」及设置页全面焕新为极简深黑分组界面，支持设置项实时搜索，并修复头像与桌面图标截边问题',
        '声音与播放升级为独立音量调节，新增「消息提示音」「按键与发送音效」「背景音乐」「角色语音」滑块与试听',
        '存档备份升级为通用 .zip 压缩包与 .json 文档下载/导入（兼容旧版密钥），支持导入前校验与进度预览',
        '对话分支流程图升级为 2D 分支树样式，支持天数/CG/BE 筛选、点击跳转自动解锁前置动态，大幅优化下滑加载流畅度',
        '重写虚拟键盘触控与低延迟按键音效，解决快速打字卡顿与出字不同步，并提升低版本及 32/64 位机型安装兼容性',
        '「关于与帮助」新增「感谢名单」，致敬原作团队、社区维护者与同行共创伙伴',
      ],
    ),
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
