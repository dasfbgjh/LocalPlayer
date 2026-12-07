import 'package:sqflite/sqflite.dart';

// 用户数据（歌单、收藏、黑名单、播放现场、最近播放）统一放进 SQLite：
// 单条增删只影响对应行，不再整表重写，也避免了读-改-写互相覆盖的问题。
class AppDatabase {
  static const String _fileName = 'local_player.db';
  static const int _version = 2;

  static Database? _database;
  static Future<Database>? _opening;

  static Future<Database> get instance {
    final opened = _database;
    if (opened != null) return Future.value(opened);
    final opening = _opening;
    if (opening != null) return opening;

    // 打开失败时清掉缓存的 Future，让后续调用可以重试
    final future = _open();
    _opening = future;
    future.then(
      (_) {},
      onError: (Object error, StackTrace stack) {
        _opening = null;
      },
    );
    return future;
  }

  static Future<Database> _open() async {
    final db = await openDatabase(
      _fileName,
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createTables,
      onUpgrade: _upgradeTables,
    );
    _database = db;
    return db;
  }

  static Future<void> _createTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlist_songs (
        playlist_id TEXT NOT NULL,
        song_id INTEGER NOT NULL,
        position INTEGER NOT NULL,
        data TEXT NOT NULL,
        PRIMARY KEY (playlist_id, song_id),
        FOREIGN KEY (playlist_id) REFERENCES playlists (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE favorites (
        song_id INTEGER PRIMARY KEY,
        added_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE blacklist_songs (
        song_id INTEGER PRIMARY KEY,
        path TEXT NOT NULL UNIQUE,
        data TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playback_queue (
        position INTEGER PRIMARY KEY,
        song_id INTEGER NOT NULL,
        data TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playback_state (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE recently_played (
        song_id INTEGER PRIMARY KEY,
        played_at INTEGER NOT NULL,
        data TEXT NOT NULL
      )
    ''');

    await _createLxSourcesTable(db);
  }

  // 版本 2 新增：自定义音源脚本表
  static Future<void> _upgradeTables(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) await _createLxSourcesTable(db);
  }

  static Future<void> _createLxSourcesTable(Database db) async {
    await db.execute('''
      CREATE TABLE lx_sources (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        url TEXT,
        position INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }
}
