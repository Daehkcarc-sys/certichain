import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Offline cache of the student's wallet in SQLite (sqflite plugin).
/// Same idea as SQLiteOpenHelper in the course: onCreate / onUpgrade with a version number.
class LocalDb {
  Database? _db;

  Future<Database?> get _database async {
    if (kIsWeb) return null;
    return _db ??= await openDatabase(
      p.join(await getDatabasesPath(), 'certichain_wallet.db'),
      version: 1,
      onCreate: (db, version) => db.execute('''
        CREATE TABLE wallet(
          id INTEGER PRIMARY KEY,
          public_id TEXT NOT NULL,
          owner TEXT NOT NULL,
          json TEXT NOT NULL,
          cached_at INTEGER NOT NULL
        )'''),
      onUpgrade: (db, oldV, newV) async {
        await db.execute('DROP TABLE IF EXISTS wallet');
        await db.execute('CREATE TABLE wallet(id INTEGER PRIMARY KEY, public_id TEXT NOT NULL, owner TEXT NOT NULL, json TEXT NOT NULL, cached_at INTEGER NOT NULL)');
      },
    );
  }

  Future<void> cacheWallet(String owner, List<Map<String, dynamic>> diplomas) async {
    final db = await _database;
    if (db == null) return;
    final batch = db.batch();
    batch.delete('wallet', where: 'owner = ?', whereArgs: [owner]);
    for (final d in diplomas) {
      batch.insert('wallet', {
        'id': d['id'],
        'public_id': d['publicId'],
        'owner': owner,
        'json': jsonEncode(d),
        'cached_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> cachedWallet(String owner) async {
    final db = await _database;
    if (db == null) return [];
    final rows = await db.query('wallet', where: 'owner = ?', whereArgs: [owner], orderBy: 'id DESC');
    return rows.map((r) => jsonDecode(r['json']! as String) as Map<String, dynamic>).toList();
  }

  Future<void> clear() async {
    final db = await _database;
    await db?.delete('wallet');
  }
}
