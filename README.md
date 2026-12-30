<div align="center">
  <img src="docs/media/app_icon.png" alt="异次元通讯 Re 图标" width="96" />

  <h1>异次元通讯 Re · Extra Message Re</h1>

  <p>
    以实时聊天推进的跨次元文字冒险 · 《异次元通讯》非官方、非商业同人重制与续写项目
  </p>

  <p>
    <a href="https://github.com/Lenz2023/Extramessage-RE/releases/latest">
      <img src="https://img.shields.io/github/v/release/Lenz2023/Extramessage-RE?style=flat-square&label=Latest&color=007DFC" alt="Latest Release" />
    </a>
    <a href="https://www.bilibili.com/video/BV1a9mmztEyY/">
      <img src="https://img.shields.io/badge/Bilibili-%E5%AE%A3%E4%BC%A0%E8%A7%86%E9%A2%91%20PV-FB7299?style=flat-square&logo=bilibili&logoColor=white" alt="宣传视频 PV" />
    </a>
    <a href="https://crown-crjx.upma.page/">
      <img src="https://img.shields.io/badge/%E5%89%A7%E6%83%85%E8%81%94%E5%8A%A8-%E5%B8%82%E7%AB%8B%E5%9B%BE%E4%B9%A6%E9%A6%86%E9%97%A8%E6%88%B7-34D399?style=flat-square" alt="市立图书馆门户" />
    </a>
    <a href="https://yiciyuantongxun-wiki.pages.dev/">
      <img src="https://img.shields.io/badge/Wiki-%E5%BC%82%E6%AC%A1%E5%85%83%E9%80%9A%E8%AE%AF%E8%B5%84%E6%96%99%E7%AB%99-4CA8FF?style=flat-square" alt="异次元通讯 Wiki" />
    </a>
    <img src="https://img.shields.io/badge/Flutter-3.x%20%7C%20Dart%20%5E3.10-1E1F23?style=flat-square&logo=flutter&logoColor=4CA8FF" alt="Flutter" />
  </p>

  <p>
    <a href="#宣传视频">宣传视频</a> ·
    <a href="#界面预览">界面预览</a> ·
    <a href="#跨次元-arg-联动">ARG 联动</a> ·
    <a href="#相关站点与联动">相关站点</a> ·
    <a href="#历史更新记录">历史更新</a> ·
    <a href="#本地运行">本地运行</a>
  </p>
</div>

---

> 一条来自陌生人的求救消息，让你认识了 Miko。她能发来的只有文字、照片和断断续续的线索。你要从聊天里弄清她遇到了什么，再决定下一条消息怎么回。

《异次元通讯 Re》是《异次元通讯》的非官方、非商业同人重制与续写项目，在《异次元通讯－次元复苏》的基础上，以 Flutter 重构客户端与数据驱动剧情引擎。项目保留实时聊天的叙事方式，并逐步重塑与扩写调查路线、角色对话、全新 CG 与跨章照应。

## 宣传视频

<div align="center">
  <a href="https://www.bilibili.com/video/BV1a9mmztEyY/" target="_blank">
    <img src="docs/media/pv_cover.jpg" alt="异次元通讯Re，找回那份多年前的那份悸动" width="720" />
  </a>
  <br />
  <sub>
    点击封面前往哔哩哔哩观看：
    <a href="https://www.bilibili.com/video/BV1a9mmztEyY/"><strong>异次元通讯Re，找回那份多年前的那份悸动</strong></a>（01:04）
  </sub>
</div>

## 界面预览

<div align="center">
  <table>
    <tr>
      <td align="center" width="33%">
        <img src="docs/screenshots/01_messages.png" alt="消息列表" width="240" /><br />
        <sub><strong>消息列表</strong> · 极简深黑通讯主界面</sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/02_chat.png" alt="实时聊天与 CG 演出" width="240" /><br />
        <sub><strong>实时通讯</strong> · 虚拟键盘输入与 CG 演出</sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/03_moments.png" alt="好友动态" width="240" /><br />
        <sub><strong>好友动态</strong> · 角色图文动态与互动回复</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="33%">
        <img src="docs/screenshots/04_story_tree.png" alt="2D 对话分支流程图" width="240" /><br />
        <sub><strong>2D 分支流程图</strong> · 天数 / CG / BE 筛选与回溯</sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/05_signal_archive.png" alt="信号档案" width="240" /><br />
        <sub><strong>信号档案</strong> · 线索关联与跨章照应</sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/06_workshop.png" alt="蓝图剧本工坊" width="240" /><br />
        <sub><strong>蓝图工坊</strong> · 可视化节点编辑与二创</sub>
      </td>
    </tr>
  </table>
</div>

## 相关站点与联动

| 站点 / 入口 | 说明 |
| --- | --- |
| **[市立图书馆 · 公共文献与阅览服务门户](https://crown-crjx.upma.page/)** | 第二章剧情联动的虚构复古馆藏检索门户（圣心教堂旧址）。支持按书名、责任者、原架位与馆藏条码检索馆藏书目、查阅本馆公告与旧架位索引，并可通过应用联动回传馆藏号推进调查。 |
| **[异次元通讯 Wiki](https://yiciyuantongxun-wiki.pages.dev/)** | 民间非营利《异次元通讯》系列数字化资料站，收录全系列六章剧情纪事、世界观时间线、核心人物档案、运营与社区编年及衍生重制企划资料。 |
| **[宣传视频（Bilibili）](https://www.bilibili.com/video/BV1a9mmztEyY/)** | 《异次元通讯Re，找回那份多年前的那份悸动》实机演出与重置展示 PV。 |
| **[Releases 安装包下载](https://github.com/Lenz2023/Extramessage-RE/releases/latest)** | 获取最新测试版 Android APK 与完整版本更新记录。 |
| **玩家交流群（QQ：`210972202`）** | 试玩反馈、更新通知、剧情讨论与二创交流。 |

## 跨次元 ARG 联动

本作在重制过程中尝试引入轻度 **ARG（侵入式现实联动解谜）** 玩法，让“跨次元通讯”不只停留在聊天窗口之内：

- **真实可访问的剧情外部网站**：在第二章调查中，Miko 发来的不再只是不可点击的台词网址，而是真实部署、可直接在手机或电脑浏览器中打开的复古馆藏站——**[市立图书馆 · 公共文献与阅览服务门户](https://crown-crjx.upma.page/)**（圣心教堂旧址 OPAC 检索系统）。
- **跨应用双向线索回传**：玩家需要结合聊天里的只言片语，在网站中检索书目、翻阅旧架位索引与馆内公告，再通过 **深链（Deep Link）直接唤起通讯应用** 或复制馆藏条码，将查到的馆藏记录带回对话框交给 Miko，直接影响后续对话与调查走向。
- **无障碍离线兜底**：考虑到不同设备与网络环境，客户端同步内置了备用检索面板；即便无法跳转外部浏览器，也能完整体验调查流程而不卡关。
- **持续拓展**：后续章节的深化重制与原创续篇也将继续探索更多贴合世界观的跨端线索与现实交互演出。

## 游戏体验

- **像聊天一样推进剧情。** 对方会打字、下线，也会在自己的时间里再次上线。内置低延迟模拟虚拟键盘，支持真实时间戳等待与离线推送提醒，也可随时开启加速模式重温剧情。
- **跨次元 ARG 与真实抉择。** 回复态度、调查路线与外部网站查得的馆藏线索都会真正改变后续对话与演出，并引入限时抉择与信号异常演出。「信号档案」会自动沉淀一路上的关键抉择与跨章照应。
- **2D 分支图与自由回溯。** 通过 2D 对话分支流程图按天数、CG 或 BE 筛选并跳转重选，轻松探索不同分岔。聊天相册（支持横图满屏与连看缩放）、词典备忘与好友动态均随剧情逐步解锁。
- **独立音效与无损存档迁移。** 支持消息提示音、按键与发送音效、背景音乐、角色语音独立滑块调节与试听；支持 `.zip` / `.json` 存档导出与校验导入，换机或跨版本升级均可保留进度。
- **用蓝图工坊写自己的故事。** 内置可视化节点编辑器，支持对话、分支、限时选项、等待、条件变量、演出与自定义角色/图片，提供剧本自动体检、导入导出与一键试玩。

## 下载与开发进度

项目仍在持续开发中，欢迎前往 **[Releases 页面](https://github.com/Lenz2023/Extramessage-RE/releases/latest)** 下载最新体验版（当前最新：**Demo 3 · v0.3.0**，支持 Android 7.0+ 及 HarmonyOS 2–4.2，覆盖安装自动保留旧版 Demo 存档）。

- **已有内容**：客户端内置六章主线与两篇番外的既有剧情框架。
- **重制进度**：第一、二章已完成深度重构与台词精修，并实装 20 余张全新 CG、深黑分组界面、2D 分支流程图与第二章市立图书馆 ARG 联动调查。
- **后续计划**：持续推进后续章节的深化重置、跨章伏笔回收与更多 ARG 交互尝试，并逐步展开第六章之后的同人续写。

## 历史更新记录

### Demo 3（`v0.3.0` · 2026-12-30）— [下载本版本](https://github.com/Lenz2023/Extramessage-RE/releases/tag/v0.3.0-demo3)

- **第二章全面重构与全新 CG**：大幅重写第二章多路线调查与角色对话，精修一二章百余处台词并实装 20 余张全新 CG；聊天内横版图片点击放大支持自动横屏满屏查看。
- **新增跨次元 ARG 联动调查**：正式上线第二章联动站点 [市立图书馆 · 公共文献与阅览服务门户](https://crown-crjx.upma.page/)，打通「浏览器检索馆藏 → 深链唤起 App / 馆藏号回传 → 推进剧情分支」完整链路，并提供客户端内备用检索兜底。
- **深黑极简界面全面焕新**：「消息」页重做为深色聊天列表样式，「动态」「我的」及设置页升级为极简深黑分组界面（支持设置项实时搜索），首页三栏支持左右跟手滑切；相册、聊天、动态全应用看图支持左右连看与双击缩放，修复头像与桌面图标截边问题。
- **2D 对话分支流程图**：升级为可缩放 2D 分支树样式，支持天数 / CG / BE 筛选、节点搜索与跳转自动解锁前置动态，大幅优化长流程加载流畅度。
- **独立音量与存档迁移升级**：声音设置拆分为「消息提示音」「按键与发送音效」「背景音乐」「角色语音」独立滑块与试听；存档备份升级为通用 `.zip` 与 `.json` 导入导出（兼容旧版密钥），支持导入前校验与进度预览。
- **输入手感与细节打磨**：重写虚拟键盘触控与低延迟按键音效，解决快速打字卡顿与出字不同步；「通讯回忆」重温/重新连线加入二次确认弹窗；提升低版本及 32/64 位机型兼容性；「关于与帮助」新增「感谢名单」。

### Demo 2（2026-12-17）

- **全 8 章开放与第一章全面重置**：开放全部 6 章主线与 2 篇番外内容；第一章《路人美术图书馆》深度重构，扩充多路线调查分支、追逐戏限时回复、表情包消息与跨次元乱码屏蔽演出。
- **信号档案与存档迁移**：新增去游戏化的「信号档案」系统（记录关键线索、抉择与跨章前后照应）及初代「聊天记录备份与迁移」功能。
- **可视化蓝图剧本工坊**：新增隐藏「蓝图剧本工坊」，支持可视化节点画布、自定义角色与本地导图、自定义词条、剧本自动体检及二创包导入导出。
- **真机稳定性与离线提醒**：修复 ColorOS 首次进入闪退（R8 混淆规则）与偶发不播放 BGM 问题，新增后台保活权限向导与闹钟级离线消息预排程。

### Demo 1（2026-12-16）

- **首次跨端试玩发布**：推出第一章《路人美术图书馆》Flutter 跨端试玩版，落地数据驱动 JSON 剧本引擎、拟真聊天与内置虚拟键盘、真实时间戳离线等待、蓝字词典及 4 格跨次元信号系统。

## 本地运行

需要 Flutter SDK，所用 Dart 版本需满足 [pubspec.yaml](pubspec.yaml) 中的 SDK 约束（当前为 `^3.10.0`）。克隆仓库后，在仓库根目录运行：

```sh
flutter pub get
flutter run -d chrome
```

Android 调试需要 Android SDK、JDK 17 和可用的模拟器或真机。连接设备后，用 `flutter devices` 查找设备，再以 `flutter run` 启动。仓库包含 Android、Web 和 Windows 的工程入口；正式 Android 分发需要自行配置签名。

## 工程结构

| 路径 | 内容 |
| --- | --- |
| [lib/story](lib/story) | 剧情节点图、运行时、章节记忆与演出能力 |
| [lib/ui](lib/ui) | 聊天、消息列表、动态、相册、词典、信号档案、2D 分支图与蓝图工坊 |
| [assets](assets) | 随客户端载入的剧情数据、图片、字体与其他资源 |
| [test](test) | 客户端、剧情状态与存档相关测试 |
| [tools](tools) | 素材校验、草稿试玩与发布演练工具 |
| [docs](docs) | README 展示用截图与宣传视频封面资源（不打入应用包） |

独立克隆可以运行 `flutter analyze`，以及 `flutter test test/chapter_memory_test.dart test/widget_test.dart`。部分草稿测试、协议校验和发布演练依赖完整开发工作区中的审稿台及草稿目录。

## 致谢与资源

感谢《异次元通讯》原作团队（广州睿果信息科技 / 原次元社），以及 [《异次元通讯－次元复苏》](https://www.taptap.cn/app/378027) 的维护者与各位社区同行伙伴。原作相关角色、剧情与素材的权利归各自权利人所有。公开仓库不附带原作及第三方背景配乐，也不包含正式发布签名。
