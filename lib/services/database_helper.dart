import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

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
    String path = join(await getDatabasesPath(), 'scanner_app.db');
    return await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) {
        return db.execute('''
          CREATE TABLE scanned_images(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            image_path TEXT,
            thumbnail_path TEXT,
            status TEXT,
            created_at INTEGER
          )
          ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE scanned_images ADD COLUMN thumbnail_path TEXT',
          );
        }
      },
    );
  }

  Future<int> insertImage(String path, {String? thumbnailPath}) async {
    debugPrint('DatabaseHelper: Inserting image $path, thumb: $thumbnailPath');
    final db = await database;
    return await db.insert('scanned_images', {
      'image_path': path,
      'thumbnail_path': thumbnailPath,
      'status': 'pending',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getPendingImages() async {
    final db = await database;
    return await db.query(
      'scanned_images',
      where: 'status = ?',
      whereArgs: ['pending'],
      orderBy: 'created_at ASC',
    );
  }

  Future<List<Map<String, dynamic>>> getAllImages() async {
    final db = await database;
    return await db.query('scanned_images', orderBy: 'created_at DESC');
  }

  Future<void> updateImageStatus(int id, String status) async {
    final db = await database;
    await db.update(
      'scanned_images',
      {'status': status},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteImage(int id) async {
    final db = await database;
    await db.delete('scanned_images', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAllImages() async {
    final db = await database;
    await db.delete('scanned_images');
  }
}
