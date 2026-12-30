import 'signal_trace_models.dart';

enum ChatMessageKind { left, right, system, image, voice }

class ChatMessage {
  final String id;
  final ChatMessageKind kind;
  final String speaker;
  final String speakerDisplay;
  final String text;
  final String asset;
  final String imageId;
  final int timestampMs;
  final String mediaType;
  final String effect;
  final String fallbackText;

  const ChatMessage({
    required this.id,
    required this.kind,
    this.speaker = '',
    this.speakerDisplay = '',
    this.text = '',
    this.asset = '',
    this.imageId = '',
    required this.timestampMs,
    this.mediaType = '',
    this.effect = '',
    this.fallbackText = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'speaker': speaker,
    'speakerDisplay': speakerDisplay,
    'text': text,
    'asset': asset,
    'imageId': imageId,
    'timestampMs': timestampMs,
    if (mediaType.isNotEmpty) 'mediaType': mediaType,
    if (effect.isNotEmpty) 'effect': effect,
    if (fallbackText.isNotEmpty) 'fallbackText': fallbackText,
  };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: (json['id'] as String?) ?? '',
    kind: ChatMessageKind.values.firstWhere(
      (e) => e.name == json['kind'],
      orElse: () => ChatMessageKind.left,
    ),
    speaker: (json['speaker'] as String?) ?? '',
    speakerDisplay: (json['speakerDisplay'] as String?) ?? '',
    text: (json['text'] as String?) ?? '',
    asset: (json['asset'] as String?) ?? '',
    imageId: (json['imageId'] as String?) ?? '',
    timestampMs: (json['timestampMs'] as int?) ?? 0,
    mediaType: (json['mediaType'] as String?) ?? '',
    effect: (json['effect'] as String?) ?? '',
    fallbackText: (json['fallbackText'] as String?) ?? '',
  );
}

class MomentComment {
  final String author;
  final String text;
  final int timestampMs;

  const MomentComment({
    required this.author,
    required this.text,
    required this.timestampMs,
  });

  Map<String, dynamic> toJson() => {
    'author': author,
    'text': text,
    'timestampMs': timestampMs,
  };

  factory MomentComment.fromJson(Map<String, dynamic> json) => MomentComment(
    author: (json['author'] as String?) ?? '我',
    text: (json['text'] as String?) ?? '',
    timestampMs: (json['timestampMs'] as int?) ?? 0,
  );
}

class MomentPost {
  final String id;
  final String chapterId;
  final String speaker;
  final String text;
  final String imageId;
  final String asset;
  final int timestampMs;
  final bool liked;
  final List<MomentComment> comments;

  const MomentPost({
    required this.id,
    required this.chapterId,
    required this.speaker,
    required this.text,
    required this.imageId,
    required this.asset,
    required this.timestampMs,
    this.liked = false,
    this.comments = const [],
  });

  MomentPost copyWith({bool? liked, List<MomentComment>? comments}) =>
      MomentPost(
        id: id,
        chapterId: chapterId,
        speaker: speaker,
        text: text,
        imageId: imageId,
        asset: asset,
        timestampMs: timestampMs,
        liked: liked ?? this.liked,
        comments: comments ?? this.comments,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'chapterId': chapterId,
    'speaker': speaker,
    'text': text,
    'imageId': imageId,
    'asset': asset,
    'timestampMs': timestampMs,
    'liked': liked,
    'comments': comments.map((e) => e.toJson()).toList(growable: false),
  };

  factory MomentPost.fromJson(Map<String, dynamic> json) {
    final rawComments = (json['comments'] as List<dynamic>?) ?? const [];
    return MomentPost(
      id: (json['id'] as String?) ?? '',
      chapterId: (json['chapterId'] as String?) ?? '',
      speaker: (json['speaker'] as String?) ?? 'miko',
      text: (json['text'] as String?) ?? '',
      imageId: (json['imageId'] as String?) ?? '',
      asset: (json['asset'] as String?) ?? '',
      timestampMs: (json['timestampMs'] as int?) ?? 0,
      liked: (json['liked'] as bool?) ?? false,
      comments: rawComments
          .map((e) => MomentComment.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class StoryChoiceCheckpoint {
  final Map<String, dynamic> storyVariables;
  final Map<String, dynamic> chapterGlobals;
  final List<SignalTraceRecord> traces;

  const StoryChoiceCheckpoint({
    required this.storyVariables,
    required this.chapterGlobals,
    required this.traces,
  });

  Map<String, dynamic> toJson() => {
    'storyVariables': storyVariables,
    'chapterGlobals': chapterGlobals,
    'traces': traces.map((trace) => trace.toJson()).toList(),
  };

  factory StoryChoiceCheckpoint.fromJson(Map<String, dynamic> json) =>
      StoryChoiceCheckpoint(
        storyVariables:
            (json['storyVariables'] as Map<String, dynamic>?) ?? const {},
        chapterGlobals:
            (json['chapterGlobals'] as Map<String, dynamic>?) ?? const {},
        traces: ((json['traces'] as List<dynamic>?) ?? const [])
            .map(
              (trace) =>
                  SignalTraceRecord.fromJson(trace as Map<String, dynamic>),
            )
            .toList(),
      );
}

class ChoiceHistoryEntry {
  final String choiceNodeId;
  final String chosenText;
  final int messageCountBefore;
  final StoryChoiceCheckpoint? checkpoint;

  const ChoiceHistoryEntry({
    required this.choiceNodeId,
    required this.chosenText,
    required this.messageCountBefore,
    this.checkpoint,
  });

  Map<String, dynamic> toJson() => {
    'choiceNodeId': choiceNodeId,
    'chosenText': chosenText,
    'messageCountBefore': messageCountBefore,
    if (checkpoint != null) 'checkpoint': checkpoint!.toJson(),
  };

  factory ChoiceHistoryEntry.fromJson(Map<String, dynamic> json) =>
      ChoiceHistoryEntry(
        choiceNodeId: json['choiceNodeId'] as String,
        chosenText: (json['chosenText'] as String?) ?? '',
        messageCountBefore: (json['messageCountBefore'] as int?) ?? 0,
        checkpoint: json['checkpoint'] is Map<String, dynamic>
            ? StoryChoiceCheckpoint.fromJson(
                json['checkpoint'] as Map<String, dynamic>,
              )
            : null,
      );
}

class ChapterSaveState {
  final String chapterId;
  final String? currentNodeId;
  final String activeContactName;
  final int? waitResumeAtMs;
  final String? waitNextNodeId;
  final String? waitLabel;
  final bool reachedBe;
  final String? beTitle;
  final bool completed;
  final List<ChatMessage> messages;
  final List<ChoiceHistoryEntry> choiceHistory;
  final Map<String, dynamic> storyVariables;

  const ChapterSaveState({
    required this.chapterId,
    this.currentNodeId,
    this.activeContactName = 'Miko',
    this.waitResumeAtMs,
    this.waitNextNodeId,
    this.waitLabel,
    this.reachedBe = false,
    this.beTitle,
    this.completed = false,
    this.messages = const [],
    this.choiceHistory = const [],
    this.storyVariables = const {},
  });

  Map<String, dynamic> toJson() => {
    'chapterId': chapterId,
    'currentNodeId': currentNodeId,
    'activeContactName': activeContactName,
    'waitResumeAtMs': waitResumeAtMs,
    'waitNextNodeId': waitNextNodeId,
    'waitLabel': waitLabel,
    'reachedBe': reachedBe,
    'beTitle': beTitle,
    'completed': completed,
    'storyVariables': storyVariables,
    'messages': messages.map((e) => e.toJson()).toList(growable: false),
    'choiceHistory': choiceHistory
        .map((e) => e.toJson())
        .toList(growable: false),
  };

  factory ChapterSaveState.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] as List<dynamic>?) ?? const [];
    final rawChoices = (json['choiceHistory'] as List<dynamic>?) ?? const [];
    return ChapterSaveState(
      chapterId: json['chapterId'] as String,
      currentNodeId: json['currentNodeId'] as String?,
      activeContactName: (json['activeContactName'] as String?) ?? 'Miko',
      waitResumeAtMs: json['waitResumeAtMs'] as int?,
      waitNextNodeId: json['waitNextNodeId'] as String?,
      waitLabel: json['waitLabel'] as String?,
      reachedBe: (json['reachedBe'] as bool?) ?? false,
      beTitle: json['beTitle'] as String?,
      completed: (json['completed'] as bool?) ?? false,
      storyVariables:
          (json['storyVariables'] as Map<String, dynamic>?) ?? const {},
      messages: rawMsgs
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      choiceHistory: rawChoices
          .map((e) => ChoiceHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class AppSettings {
  final bool fastMode;
  final bool typingDelay;
  final double bgmVolume;
  final bool oldBgm;
  final double notifyVolume;
  final double sfxVolume;
  final bool storyHaptics;
  final double voiceVolume;
  final bool autoUnlockOnClear;
  final int mikoAvatarIndex;
  final bool developerMode;
  final bool unlockAllChapters;
  final bool showDevToolbarButtons;
  final bool showWaitEta;
  final bool showSkipWaitButton;

  bool get bgmEnabled => bgmVolume > 0.001;
  bool get notifyEnabled => notifyVolume > 0.001;
  bool get sfxEnabled => sfxVolume > 0.001;
  bool get voiceEnabled => voiceVolume > 0.001;

  const AppSettings({
    this.fastMode = false,
    this.typingDelay = true,
    double? bgmVolume,
    bool bgmEnabled = true,
    this.oldBgm = false,
    double? notifyVolume,
    double? sfxVolume,
    bool sfxEnabled = true,
    this.storyHaptics = true,
    double? voiceVolume,
    bool voiceEnabled = true,
    this.autoUnlockOnClear = true,
    this.mikoAvatarIndex = 0,
    this.developerMode = false,
    this.unlockAllChapters = false,
    this.showDevToolbarButtons = false,
    this.showWaitEta = false,
    this.showSkipWaitButton = false,
  }) : bgmVolume = bgmVolume ?? (bgmEnabled ? 1.0 : 0.0),
       notifyVolume = notifyVolume ?? (sfxEnabled ? 1.0 : 0.0),
       sfxVolume = sfxVolume ?? (sfxEnabled ? 1.0 : 0.0),
       voiceVolume = voiceVolume ?? (voiceEnabled ? 1.0 : 0.0);

  static double _clampVol(double v) => v.clamp(0.0, 1.0).toDouble();

  AppSettings copyWith({
    bool? fastMode,
    bool? typingDelay,
    double? bgmVolume,
    bool? bgmEnabled,
    bool? oldBgm,
    double? notifyVolume,
    double? sfxVolume,
    bool? sfxEnabled,
    bool? storyHaptics,
    double? voiceVolume,
    bool? voiceEnabled,
    bool? autoUnlockOnClear,
    int? mikoAvatarIndex,
    bool? developerMode,
    bool? unlockAllChapters,
    bool? showDevToolbarButtons,
    bool? showWaitEta,
    bool? showSkipWaitButton,
  }) => AppSettings(
    fastMode: fastMode ?? this.fastMode,
    typingDelay: typingDelay ?? this.typingDelay,
    bgmVolume: bgmVolume != null
        ? _clampVol(bgmVolume)
        : (bgmEnabled != null
              ? (bgmEnabled ? (this.bgmVolume > 0.001 ? this.bgmVolume : 1.0) : 0.0)
              : this.bgmVolume),
    oldBgm: oldBgm ?? this.oldBgm,
    notifyVolume: notifyVolume != null
        ? _clampVol(notifyVolume)
        : (sfxEnabled != null
              ? (sfxEnabled ? (this.notifyVolume > 0.001 ? this.notifyVolume : 1.0) : 0.0)
              : this.notifyVolume),
    sfxVolume: sfxVolume != null
        ? _clampVol(sfxVolume)
        : (sfxEnabled != null
              ? (sfxEnabled ? (this.sfxVolume > 0.001 ? this.sfxVolume : 1.0) : 0.0)
              : this.sfxVolume),
    storyHaptics: storyHaptics ?? this.storyHaptics,
    voiceVolume: voiceVolume != null
        ? _clampVol(voiceVolume)
        : (voiceEnabled != null
              ? (voiceEnabled ? (this.voiceVolume > 0.001 ? this.voiceVolume : 1.0) : 0.0)
              : this.voiceVolume),
    autoUnlockOnClear: autoUnlockOnClear ?? this.autoUnlockOnClear,
    mikoAvatarIndex: mikoAvatarIndex ?? this.mikoAvatarIndex,
    developerMode: developerMode ?? this.developerMode,
    unlockAllChapters: unlockAllChapters ?? this.unlockAllChapters,
    showDevToolbarButtons: showDevToolbarButtons ?? this.showDevToolbarButtons,
    showWaitEta: showWaitEta ?? this.showWaitEta,
    showSkipWaitButton: showSkipWaitButton ?? this.showSkipWaitButton,
  );

  Map<String, dynamic> toJson() => {
    'fastMode': fastMode,
    'typingDelay': typingDelay,
    'bgmVolume': bgmVolume,
    'bgmEnabled': bgmEnabled,
    'oldBgm': oldBgm,
    'notifyVolume': notifyVolume,
    'sfxVolume': sfxVolume,
    'sfxEnabled': sfxEnabled,
    'storyHaptics': storyHaptics,
    'voiceVolume': voiceVolume,
    'voiceEnabled': voiceEnabled,
    'autoUnlockOnClear': autoUnlockOnClear,
    'mikoAvatarIndex': mikoAvatarIndex,
    'developerMode': developerMode,
    'unlockAllChapters': unlockAllChapters,
    'showDevToolbarButtons': showDevToolbarButtons,
    'showWaitEta': showWaitEta,
    'showSkipWaitButton': showSkipWaitButton,
  };

  static double _readVol(
    Map<String, dynamic> json,
    String volKey,
    String legacyBoolKey,
  ) {
    final raw = json[volKey];
    if (raw is num) return raw.toDouble().clamp(0.0, 1.0).toDouble();
    final legacy = json[legacyBoolKey];
    if (legacy is bool) return legacy ? 1.0 : 0.0;
    return 1.0;
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    fastMode: (json['fastMode'] as bool?) ?? false,
    typingDelay: (json['typingDelay'] as bool?) ?? true,
    bgmVolume: _readVol(json, 'bgmVolume', 'bgmEnabled'),
    oldBgm: (json['oldBgm'] as bool?) ?? false,
    notifyVolume: _readVol(json, 'notifyVolume', 'sfxEnabled'),
    sfxVolume: _readVol(json, 'sfxVolume', 'sfxEnabled'),
    storyHaptics: (json['storyHaptics'] as bool?) ?? true,
    voiceVolume: _readVol(json, 'voiceVolume', 'voiceEnabled'),
    autoUnlockOnClear: (json['autoUnlockOnClear'] as bool?) ?? true,
    mikoAvatarIndex: (json['mikoAvatarIndex'] as int?) ?? 0,
    developerMode: (json['developerMode'] as bool?) ?? false,
    unlockAllChapters: (json['unlockAllChapters'] as bool?) ?? false,
    showDevToolbarButtons: (json['showDevToolbarButtons'] as bool?) ?? false,
    showWaitEta: (json['showWaitEta'] as bool?) ?? false,
    showSkipWaitButton: (json['showSkipWaitButton'] as bool?) ?? false,
  );
}
