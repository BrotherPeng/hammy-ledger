/// **对话消息模型 (MessageModel)**
///
/// 映射 SQLite 中的 `messages` 表，用于存储和大模型的历史对话记录。
class MessageModel {
  final int? id;
  final String sessionId;
  final String role; // 'user' 或者 'assistant'
  final String content;
  final String? intent;
  final String? parsedData; // JSON 格式的结构化数据缓存
  final int createdAt;

  MessageModel({
    this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    this.intent,
    this.parsedData,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  /// 从 SQLite 查询结果 Map 构建实例
  factory MessageModel.fromMap(Map<String, dynamic> map) {
    return MessageModel(
      id: map['id'],
      sessionId: map['session_id'],
      role: map['role'],
      content: map['content'],
      intent: map['intent'],
      parsedData: map['parsed_data'],
      createdAt: map['created_at'],
    );
  }

  /// 转换为插入 SQLite 的 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'session_id': sessionId,
      'role': role,
      'content': content,
      'intent': intent,
      'parsed_data': parsedData,
      'created_at': createdAt,
    };
  }

  /// 转换为传递给大模型 API 的简练格式
  Map<String, String> toApiMap() {
    return {'role': role, 'content': content};
  }

  /// 判断该消息体是否具有人类阅读的 UI 渲染价值。
  /// （过滤掉所有的隐含沙盒步骤，如纯 SQL 块等）
  bool get isVisible {
    if (role == 'user') return true;

    String masked = content;
    // 扣除掉所有 sql 块
    masked = masked.replaceAll(RegExp(r'```sql[\s\S]*?(?:```|$)'), '');
    // 扣除掉所有 chart 块
    masked = masked.replaceAll(RegExp(r'```chart[\s\S]*?(?:```|$)'), '');

    // 扣完后如果有除了空白字符剩下的，说明有话，可见
    if (masked.trim().isNotEmpty) return true;

    // 如果虽然没话，但是内含了一个合理的图表块，说明要渲染图表，可见
    if (RegExp(
      r'```chart\s*\n([\s\S]*?)\n?\s*```',
      multiLine: true,
    ).hasMatch(content)) {
      return true;
    }

    return false;
  }

  MessageModel copyWith({
    int? id,
    String? sessionId,
    String? role,
    String? content,
    String? intent,
    String? parsedData,
    int? createdAt,
  }) {
    return MessageModel(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      role: role ?? this.role,
      content: content ?? this.content,
      intent: intent ?? this.intent,
      parsedData: parsedData ?? this.parsedData,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
