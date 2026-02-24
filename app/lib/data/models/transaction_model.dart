/// **账单模型 (TransactionModel)**
///
/// 映射 SQLite 中的 `transactions` 表，用于存储记录用户记账的核心领域类。
class TransactionModel {
  final int? id;
  final double amount;
  final int categoryId;
  final String type; // 'expense' 或 'income'
  final int date; // 发生时间的 Unix 毫秒时间戳
  final String? description;
  final String status; // 'confirmed', 'pending', 等
  final String? rawText; // 语音识别或文本输入的原始记录
  final int createdAt;
  final int? confirmedAt;
  final String syncStatus; // 'local', 'syncing', 'synced'
  final String? tags; // 新增：供AI填写的子分类/多维度标签，例如 "餐饮,面包"

  TransactionModel({
    this.id,
    required this.amount,
    required this.categoryId,
    required this.type,
    required this.date,
    this.description,
    this.status = 'confirmed',
    this.rawText,
    int? createdAt,
    this.confirmedAt,
    this.syncStatus = 'local',
    this.tags,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  /// 从 SQLite 结果映射创建实例
  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    return TransactionModel(
      id: map['id'],
      amount: map['amount'],
      categoryId: map['category_id'],
      type: map['type'],
      date: map['date'],
      description: map['description'],
      status: map['status'] ?? 'confirmed',
      rawText: map['raw_text'],
      createdAt: map['created_at'],
      confirmedAt: map['confirmed_at'],
      syncStatus: map['sync_status'] ?? 'local',
      tags: map['tags'],
    );
  }

  /// 转换回 SQLite Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'amount': amount,
      'category_id': categoryId,
      'type': type,
      'date': date,
      'description': description,
      'status': status,
      'raw_text': rawText,
      'created_at': createdAt,
      'confirmed_at': confirmedAt,
      'sync_status': syncStatus,
      'tags': tags,
    };
  }
}
