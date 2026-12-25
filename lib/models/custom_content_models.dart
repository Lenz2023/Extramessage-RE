class CustomCharacter {
  final String id;
  final String displayName;
  final String avatarSource; // assets/... | data:image/... | https://...
  final String bio;

  const CustomCharacter({
    required this.id,
    required this.displayName,
    this.avatarSource = 'assets/icon/未知用户.webp',
    this.bio = '',
  });

  factory CustomCharacter.fromJson(Map<String, dynamic> json) =>
      CustomCharacter(
        id: (json['id'] as String?) ?? '',
        displayName: (json['displayName'] as String?) ?? '',
        avatarSource:
            (json['avatarSource'] as String?) ?? 'assets/icon/未知用户.webp',
        bio: (json['bio'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        'avatarSource': avatarSource,
        if (bio.isNotEmpty) 'bio': bio,
      };
}

class CustomImageAsset {
  final String id;
  final String label;
  final String category; // 'avatar' | 'cg' | 'moment'
  final String source; // data:image/...;base64,... | https://... | assets/...

  const CustomImageAsset({
    required this.id,
    required this.label,
    this.category = 'cg',
    required this.source,
  });

  factory CustomImageAsset.fromJson(Map<String, dynamic> json) =>
      CustomImageAsset(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        category: (json['category'] as String?) ?? 'cg',
        source: (json['source'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'category': category,
        'source': source,
      };
}
