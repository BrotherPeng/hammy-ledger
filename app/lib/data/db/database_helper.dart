import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../models/session_model.dart';
import '../../core/utils/time_util.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;

  factory DatabaseHelper() => _instance;

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, 'hammy_ledger.db');

    return await openDatabase(
      path,
      version: 4,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // 从旧版本升级：为旧版本的 sessions 表补充缺失的 message_count 字段
      try {
        await db.execute(
          'ALTER TABLE sessions ADD COLUMN message_count INTEGER DEFAULT 0',
        );
      } catch (e) {
        // 表或列可能已被重建，静默忽略
      }
    }

    if (oldVersion < 3) {
      // 为旧版本的 transactions 表补充缺失的 tags 字段
      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN tags TEXT');
      } catch (e) {
        // 静默忽略
      }
    }

    if (oldVersion < 4) {
      // 升级构建长效记忆库表
      try {
        await db.execute('''
          CREATE TABLE ai_memories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type TEXT NOT NULL,
            content TEXT NOT NULL,
            status TEXT DEFAULT 'active',
            created_at INTEGER,
            completed_at INTEGER,
            deadline INTEGER,
            metadata TEXT
          )
        ''');
      } catch (e) {
        // 静默忽略
      }
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. Transactions Table
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        category_id INTEGER,
        type TEXT NOT NULL,
        date INTEGER NOT NULL,
        description TEXT,
        status TEXT DEFAULT 'confirmed',
        raw_text TEXT,
        created_at INTEGER,
        confirmed_at INTEGER,
        sync_status TEXT DEFAULT 'local',
        tags TEXT
      )
    ''');

    // 2. Categories Table
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT,
        color TEXT,
        type TEXT NOT NULL,
        status TEXT DEFAULT 'confirmed',
        created_at INTEGER
      )
    ''');

    // 3. Settings Table
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');

    // 4. Daily Counts Table
    await db.execute('''
      CREATE TABLE daily_counts (
        date TEXT PRIMARY KEY,
        count INTEGER DEFAULT 0
      )
    ''');

    // 5. Messages Table
    await db.execute('''
      CREATE TABLE messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id TEXT NOT NULL,
        role TEXT NOT NULL,
        content TEXT,
        intent TEXT,
        parsed_data TEXT,
        created_at INTEGER
      )
    ''');

    // 6. Sessions Table
    await db.execute('''
      CREATE TABLE sessions (
        id TEXT PRIMARY KEY,
        title TEXT,
        created_at INTEGER,
        updated_at INTEGER,
        message_count INTEGER DEFAULT 0
      )
    ''');

    // 7. AI Memories Table
    await db.execute('''
      CREATE TABLE ai_memories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        content TEXT NOT NULL,
        status TEXT DEFAULT 'active',
        created_at INTEGER,
        completed_at INTEGER,
        deadline INTEGER,
        metadata TEXT
      )
    ''');

    // Insert Seed Data for Categories
    await _seedCategories(db);
  }

  Future<void> _seedCategories(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    final expenseCategories = [
      '餐饮',
      '购物',
      '交通',
      '住宿',
      '通信',
      '娱乐',
      '教育',
      '医疗',
      '其他',
    ];
    for (var name in expenseCategories) {
      await db.insert('categories', {
        'name': name,
        'type': 'expense',
        'created_at': now,
        // Optional: you can add specific icon/color here later
      });
    }

    final incomeCategories = ['工资', '兼职', '投资', '礼金', '其他'];
    for (var name in incomeCategories) {
      await db.insert('categories', {
        'name': name,
        'type': 'income',
        'created_at': now,
      });
    }
  }

  // --- Session 相关的核心操作 ---

  /// 获取数据库中最后（最新）创建的那个 Session
  Future<SessionModel?> getLatestSession() async {
    final db = await database;
    final maps = await db.query(
      'sessions',
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (maps.isNotEmpty) {
      return SessionModel.fromMap(maps.first);
    }
    return null;
  }

  /// 插入一个崭新的会话记录
  Future<void> insertSession(SessionModel session) async {
    final db = await database;
    await db.insert(
      'sessions',
      session.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 更新会话标题（用于 AI 总结完给对话起名后）
  Future<void> updateSessionTitle(String id, String newTitle) async {
    final db = await database;
    await db.update(
      'sessions',
      {'title': newTitle},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 物理删除僵尸会话（无消息记录的空会话）
  Future<void> deleteEmptySessions() async {
    final db = await database;
    await db.delete('sessions', where: 'message_count <= 1');
  }

  /// 物理删除指定会话（以及连带清理其下的消息记录）
  Future<void> deleteSession(String sessionId) async {
    final db = await database;
    await db.delete(
      'messages',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );
    await db.delete('sessions', where: 'id = ?', whereArgs: [sessionId]);
  }

  /// 获取带分页的侧边栏会话列表（按活跃时间倒排）
  Future<List<SessionModel>> getSessionsPaged(int limit, int offset) async {
    final db = await database;
    final maps = await db.query(
      'sessions',
      orderBy: 'updated_at DESC',
      limit: limit,
      offset: offset,
    );
    return List.generate(maps.length, (i) => SessionModel.fromMap(maps[i]));
  }

  /// 获取处于活跃状态（未彻底完结/归档）的长效记忆，提供给 AI 上下文注入
  Future<List<Map<String, dynamic>>> getActiveMemories({int limit = 5}) async {
    final db = await database;
    try {
      final results = await db.query(
        'ai_memories',
        where: 'status = ?',
        whereArgs: ['active'],
        orderBy: 'created_at DESC', // 最新的重要记忆在前面
        limit: limit,
      );
      return results;
    } catch (e) {
      // 容错：如果版本未更新导致表不存在，也不至于闪退
      return [];
    }
  }

  Future<dynamic> executeRawSql(String sql, [List<dynamic>? arguments]) async {
    final db = await database;
    try {
      sql = sql.trim();
      if (sql.toUpperCase().startsWith('SELECT')) {
        final results = await db.rawQuery(sql, arguments);

        // --- Added for AI LLM Anti-Hallucination ---
        // automatically stringify `date` fields so AI mathematically-blind inference won't guess time.
        final List<Map<String, dynamic>> formattedResults = [];
        for (var row in results) {
          final newRow = Map<String, dynamic>.from(row);
          if (newRow.containsKey('date') && newRow['date'] is int) {
            newRow['date_str'] = TimeUtil.formatContextTime(newRow['date']);
          }
          formattedResults.add(newRow);
        }
        return formattedResults;
      } else if (sql.toUpperCase().startsWith('INSERT')) {
        final id = await db.rawInsert(sql, arguments);
        return {"rowsAffected": id > 0 ? 1 : 0, "lastInsertRowId": id};
      } else if (sql.toUpperCase().startsWith('UPDATE')) {
        final count = await db.rawUpdate(sql, arguments);
        return {"rowsAffected": count};
      } else if (sql.toUpperCase().startsWith('DELETE')) {
        final count = await db.rawDelete(sql, arguments);
        return {"rowsAffected": count};
      } else {
        await db.execute(sql, arguments);
        return {"status": "executed"};
      }
    } catch (e) {
      return {"error": e.toString()};
    }
  }

  Future<void> flushDatabase() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, 'hammy_ledger.db');
    await deleteDatabase(path);
    _database = null;
  }
}
