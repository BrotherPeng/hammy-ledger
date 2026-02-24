class SessionModel {
  final String id;
  final String title;
  final int createdAt;
  final int updatedAt;
  final int messageCount;

  SessionModel({
    required this.id,
    this.title = '当前会话',
    int? createdAt,
    int? updatedAt,
    this.messageCount = 0,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch,
       updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  /// 从 SQLite 查询结果 Map 构建实例
  factory SessionModel.fromMap(Map<String, dynamic> map) {
    return SessionModel(
      id: map['id'],
      title: map['title'] ?? '当前会话',
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
      messageCount: map['message_count'] ?? 0,
    );
  }

  /// 转换为插入 SQLite 的 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'message_count': messageCount,
    };
  }

  SessionModel copyWith({
    String? id,
    String? title,
    int? createdAt,
    int? updatedAt,
    int? messageCount,
  }) {
    return SessionModel(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      messageCount: messageCount ?? this.messageCount,
    );
  }
}
