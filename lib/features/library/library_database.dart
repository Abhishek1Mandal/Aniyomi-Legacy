import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class LibraryCategory {
  const LibraryCategory(
      {required this.id,
      required this.name,
      required this.kind,
      required this.sortOrder,
      required this.isHidden,
      required this.isSystem});
  final int id;
  final String name;
  final String kind;
  final int sortOrder;
  final bool isHidden;
  final bool isSystem;
  factory LibraryCategory.fromMap(Map<String, Object?> row) => LibraryCategory(
        id: row['id'] as int,
        name: row['name'] as String,
        kind: row['kind'] as String,
        sortOrder: row['sort_order'] as int,
        isHidden: (row['is_hidden'] as int) == 1,
        isSystem: (row['is_system'] as int) == 1,
      );
}

class LibraryEntry {
  const LibraryEntry(
      {required this.id,
      required this.title,
      required this.kind,
      required this.categoryId,
      required this.status,
      required this.createdAt,
      this.isDownloaded = false,
      this.isBookmarked = false,
      this.progress = 0,
      this.totalItems = 0,
      this.lastReadAt,
      this.lastUpdateAt});
  final int id;
  final String title;
  final String kind;
  final int? categoryId;
  final String status;
  final int createdAt;
  final bool isDownloaded;
  final bool isBookmarked;
  final int progress;
  final int totalItems;
  final int? lastReadAt;
  final int? lastUpdateAt;

  int get unreadCount => totalItems > progress ? totalItems - progress : 0;

  factory LibraryEntry.fromMap(Map<String, Object?> row) => LibraryEntry(
        id: row['id'] as int,
        title: row['title'] as String,
        kind: row['kind'] as String,
        categoryId: row['category_id'] as int?,
        status: row['status'] as String,
        createdAt: row['created_at'] as int,
        isDownloaded: (row['is_downloaded'] as int? ?? 0) == 1,
        isBookmarked: (row['is_bookmarked'] as int? ?? 0) == 1,
        progress: row['progress'] as int? ?? 0,
        totalItems: row['total_items'] as int? ?? 0,
        lastReadAt: row['last_read_at'] as int?,
        lastUpdateAt: row['last_update_at'] as int?,
      );
}

class LibraryDatabase extends ChangeNotifier {
  Database? _db;
  Future<Database>? _opening;
  final Map<String, List<LibraryCategory>> _categoryCache = {};

  Future<Database> get database async {
    if (_db != null) return _db!;
    final opening = _opening ??= _open();
    try {
      _db = await opening;
      return _db!;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<Database> _open() async {
    final directory = await getApplicationDocumentsDirectory();
    final path = p.join(directory.path, 'aniyomi_legacy_library.db');
    return openDatabase(
      path,
      version: 2,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
              'ALTER TABLE library_entries ADD COLUMN is_downloaded INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE library_entries ADD COLUMN is_bookmarked INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE library_entries ADD COLUMN progress INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE library_entries ADD COLUMN total_items INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE library_entries ADD COLUMN last_read_at INTEGER');
          await db.execute(
              'ALTER TABLE library_entries ADD COLUMN last_update_at INTEGER');
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE categories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            kind TEXT NOT NULL CHECK(kind IN ('anime','manga')),
            sort_order INTEGER NOT NULL DEFAULT 0,
            is_hidden INTEGER NOT NULL DEFAULT 0,
            is_system INTEGER NOT NULL DEFAULT 0,
            UNIQUE(kind, name)
          )
        ''');
        await db.execute('''
          CREATE TABLE library_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            kind TEXT NOT NULL CHECK(kind IN ('anime','manga')),
            category_id INTEGER,
            status TEXT NOT NULL DEFAULT 'active',
            created_at INTEGER NOT NULL,
            is_downloaded INTEGER NOT NULL DEFAULT 0,
            is_bookmarked INTEGER NOT NULL DEFAULT 0,
            progress INTEGER NOT NULL DEFAULT 0,
            total_items INTEGER NOT NULL DEFAULT 0,
            last_read_at INTEGER,
            last_update_at INTEGER,
            FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE SET NULL
          )
        ''');
        await _seed(db, 'manga');
        await _seed(db, 'anime');
      },
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
  }

  Future<void> _seed(DatabaseExecutor db, String kind) async {
    await db.insert(
        'categories',
        {
          'id': 0,
          'name': 'Uncategorized',
          'kind': kind,
          'sort_order': 0,
          'is_system': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<Map<String, int>> migrateLegacyPreferences(
      Map<String, Object?> legacy) async {
    final db = await database;
    final migratedDefaults = <String, int>{};
    await db.transaction((txn) async {
      for (final kind in ['manga', 'anime']) {
        final legacyKey = kind == 'manga'
            ? 'library.manga_categories'
            : 'library.anime_categories';
        final names = legacy[legacyKey];
        if (names is List<String>) {
          for (final name in names) {
            final clean = name.trim();
            if (clean.isEmpty) continue;
            final existing = await txn.query('categories',
                columns: ['id'],
                where: 'kind = ? AND name = ?',
                whereArgs: [kind, clean],
                limit: 1);
            if (existing.isEmpty) {
              final maxRows = await txn.query('categories',
                  columns: ['MAX(sort_order) AS max_order'],
                  where: 'kind = ?',
                  whereArgs: [kind]);
              final next = ((maxRows.first['max_order'] as int?) ?? -1) + 1;
              await txn.insert('categories', {
                'name': clean,
                'kind': kind,
                'sort_order': next,
                'is_system': 0
              });
            }
          }
        }
        final oldDefaultKey = kind == 'manga'
            ? 'library.default_manga_category'
            : 'library.default_anime_category';
        final oldDefault = legacy[oldDefaultKey]?.toString();
        final defaultName = switch (oldDefault) {
          'reading' => 'Reading',
          'watching' => 'Watching',
          'planned' => kind == 'manga' ? 'Plan to read' : 'Plan to watch',
          'completed' => 'Completed',
          'on_hold' => 'On hold',
          _ => null,
        };
        if (defaultName != null) {
          final match = await txn.query('categories',
              columns: ['id'],
              where: 'kind = ? AND name = ?',
              whereArgs: [kind, defaultName],
              limit: 1);
          if (match.isNotEmpty)
            migratedDefaults[kind == 'manga'
                ? 'default_category'
                : 'default_anime_category'] = match.first['id'] as int;
        }
      }
    });
    if (migratedDefaults.isNotEmpty) notifyListeners();
    _invalidateCategories();
    return migratedDefaults;
  }

  Future<List<LibraryCategory>> categories(String kind,
      {bool includeHidden = true}) async {
    final all = await _allCategories(kind);
    if (includeHidden) return all;
    return all.where((c) => !c.isHidden).toList();
  }

  Future<List<LibraryCategory>> _allCategories(String kind) async {
    final cached = _categoryCache[kind];
    if (cached != null) return cached;
    final db = await database;
    final rows = await db.query('categories',
        where: 'kind = ?',
        whereArgs: [kind],
        orderBy: 'sort_order ASC, id ASC');
    return _categoryCache[kind] = rows.map(LibraryCategory.fromMap).toList();
  }

  void _invalidateCategories() => _categoryCache.clear();

  Future<int> addCategory(String kind, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name cannot be empty.');
    final db = await database;
    final rows = await db.query('categories',
        columns: ['MAX(sort_order) AS max_order'],
        where: 'kind = ?',
        whereArgs: [kind]);
    final next = ((rows.first['max_order'] as int?) ?? -1) + 1;
    final id = await db.insert(
        'categories', {'name': clean, 'kind': kind, 'sort_order': next});
    _invalidateCategories();
    notifyListeners();
    return id;
  }

  Future<void> renameCategory(int id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name cannot be empty.');
    final db = await database;
    await db.update('categories', {'name': clean},
        where: 'id = ?', whereArgs: [id]);
    _invalidateCategories();
    notifyListeners();
  }

  Future<void> setCategoryHidden(int id, bool hidden) async {
    final db = await database;
    await db.update('categories', {'is_hidden': hidden ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    _invalidateCategories();
    notifyListeners();
  }

  Future<void> reorderCategories(String kind, List<int> ids) async {
    final db = await database;
    await db.transaction((txn) async {
      for (var i = 0; i < ids.length; i++) {
        await txn.update('categories', {'sort_order': i},
            where: 'id = ? AND kind = ?', whereArgs: [ids[i], kind]);
      }
    });
    _invalidateCategories();
    notifyListeners();
  }

  Future<void> deleteCategory(int id) async {
    final db = await database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
    _invalidateCategories();
    notifyListeners();
  }

  Future<int> addEntry(
      {required String title,
      required String kind,
      int? categoryId,
      String status = 'active',
      int progress = 0,
      int totalItems = 0,
      bool isDownloaded = false,
      bool isBookmarked = false}) async {
    final clean = title.trim();
    if (clean.isEmpty) throw ArgumentError('Title cannot be empty.');
    final db = await database;
    final id = await db.insert('library_entries', {
      'title': clean,
      'kind': kind,
      'category_id': categoryId,
      'status': status,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'is_downloaded': isDownloaded ? 1 : 0,
      'is_bookmarked': isBookmarked ? 1 : 0,
      'progress': progress,
      'total_items': totalItems,
    });
    notifyListeners();
    return id;
  }

  Future<void> updateEntry(LibraryEntry entry) async {
    final db = await database;
    await db.update(
        'library_entries',
        {
          'title': entry.title,
          'kind': entry.kind,
          'category_id': entry.categoryId,
          'status': entry.status,
          'created_at': entry.createdAt,
          'is_downloaded': entry.isDownloaded ? 1 : 0,
          'is_bookmarked': entry.isBookmarked ? 1 : 0,
          'progress': entry.progress,
          'total_items': entry.totalItems,
          'last_read_at': entry.lastReadAt,
          'last_update_at': entry.lastUpdateAt,
        },
        where: 'id = ?',
        whereArgs: [entry.id]);
    notifyListeners();
  }

  Future<List<LibraryEntry>> entries(String kind, {int? categoryId}) async {
    final db = await database;
    final where =
        categoryId == null ? 'kind = ?' : 'kind = ? AND category_id = ?';
    final args = categoryId == null ? [kind] : [kind, categoryId];
    final rows = await db.query('library_entries',
        where: where, whereArgs: args, orderBy: 'created_at DESC');
    return rows.map(LibraryEntry.fromMap).toList();
  }

  Future<void> deleteEntry(int id) async {
    final db = await database;
    await db.delete('library_entries', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  @override
  void dispose() {
    _db?.close();
    super.dispose();
  }
}
