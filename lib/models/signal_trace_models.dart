class SignalTraceEcho {
  final String chapterId;
  final String chapterTitle;
  final String text;
  final int timestampMs;
  final String asset;

  const SignalTraceEcho({
    required this.chapterId,
    required this.chapterTitle,
    required this.text,
    required this.timestampMs,
    this.asset = '',
  });

  factory SignalTraceEcho.fromJson(Map<String, dynamic> json) =>
      SignalTraceEcho(
        chapterId: (json['chapterId'] as String?) ?? '',
        chapterTitle: (json['chapterTitle'] as String?) ?? '',
        text: (json['text'] as String?) ?? '',
        timestampMs: (json['timestampMs'] as num?)?.toInt() ?? 0,
        asset: (json['asset'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
        'chapterId': chapterId,
        'chapterTitle': chapterTitle,
        'text': text,
        'timestampMs': timestampMs,
        if (asset.isNotEmpty) 'asset': asset,
      };
}

class SignalTraceRecord {
  /// Unique archive ID, e.g. `clue_mondrian`, `mem_cake_promise`.
  final String id;

  /// Human-readable terminal title, e.g. `异常标记 · 蒙德里安文身`.
  final String title;

  /// Category: `clue` (线索关联), `choice` (关键抉择), `memory` (特别回忆).
  final String category;

  /// Status: `pending` (存疑/已归档) or `linked` (跨章已照应/已印证).
  final String status;

  /// Chronological entries: first entry is initial discovery, later entries are callbacks.
  final List<SignalTraceEcho> entries;

  final int updatedAtMs;

  const SignalTraceRecord({
    required this.id,
    required this.title,
    this.category = 'clue',
    this.status = 'pending',
    this.entries = const [],
    required this.updatedAtMs,
  });

  bool get isLinked => status == 'linked' || entries.length > 1;

  SignalTraceRecord copyWith({
    String? title,
    String? category,
    String? status,
    List<SignalTraceEcho>? entries,
    int? updatedAtMs,
  }) {
    return SignalTraceRecord(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      status: status ?? this.status,
      entries: entries ?? this.entries,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  factory SignalTraceRecord.fromJson(Map<String, dynamic> json) {
    final rawEntries = (json['entries'] as List<dynamic>?) ?? const [];
    return SignalTraceRecord(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'clue',
      status: (json['status'] as String?) ?? 'pending',
      entries: rawEntries
          .map((e) => SignalTraceEcho.fromJson(e as Map<String, dynamic>))
          .toList(),
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'status': status,
        'entries': entries.map((e) => e.toJson()).toList(growable: false),
        'updatedAtMs': updatedAtMs,
      };
}
