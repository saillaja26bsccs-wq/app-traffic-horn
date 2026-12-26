import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

import 'local_storage.dart';

/// SQLite-backed [LocalDatabase] for Android/iOS.
///
/// One JSON document is stored per (collection, id) row, so feature schemas
/// stay inside their own repositories rather than leaking into a global DAO.
class SqfliteLocalDatabase implements LocalDatabase {
  static const _dbName = 'honkless.db';
  static const _dbVersion = 1;
  static const _table = 'records';

  sqflite.Database? _db;

  Future<sqflite.Database> _open() async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;
    final directory = await sqflite.getDatabasesPath();
    final opened = await sqflite.openDatabase(
      p.join(directory, _dbName),
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE $_table ('
          'collection TEXT NOT NULL, '
          'id TEXT NOT NULL, '
          'payload TEXT NOT NULL, '
          'PRIMARY KEY (collection, id))',
        );
      },
    );
    _db = opened;
    return opened;
  }

  @override
  Future<void> initialize() => _open();

  @override
  Future<void> put(String collection, String id, Map<String, Object?> values) async {
    final db = await _open();
    await db.insert(
      _table,
      <String, Object?>{
        'collection': collection,
        'id': id,
        'payload': jsonEncode(values),
      },
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<Map<String, Object?>>> getAll(String collection) async {
    final db = await _open();
    final rows = await db.query(
      _table,
      where: 'collection = ?',
      whereArgs: <Object?>[collection],
    );
    return rows.map((row) {
      final id = row['id'];
      final payload = row['payload'];
      if (payload is! String) {
        throw FormatException(
          'Corrupt local record in $collection ($id): payload is not text',
        );
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(payload);
      } on FormatException catch (error) {
        throw FormatException(
          'Corrupt JSON in $collection ($id): ${error.message}',
        );
      }
      if (decoded is! Map) {
        throw FormatException(
          'Corrupt local record in $collection ($id): expected a JSON object',
        );
      }
      return decoded.map(
        (key, value) => MapEntry<String, Object?>(key.toString(), value),
      );
    }).toList(growable: false);
  }

  @override
  Future<void> delete(String collection, String id) async {
    final db = await _open();
    await db.delete(
      _table,
      where: 'collection = ? AND id = ?',
      whereArgs: <Object?>[collection, id],
    );
  }

  @override
  Future<void> clear() async {
    final db = await _open();
    await db.delete(_table);
  }
}

LocalDatabase createLocalDatabase() => SqfliteLocalDatabase();
