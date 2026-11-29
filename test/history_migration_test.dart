import 'dart:io';

import 'package:ai_chat_flutter/models/chat_service.dart';
import 'package:ai_chat_flutter/models/message.dart';
import 'package:ai_chat_flutter/services/database_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('Upgrade retains all old usage and records currency for new replies',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('aichat-migration-');
    await databaseFactory.setDatabasesPath(dir.path);
    final old = await openDatabase(path.join(dir.path, 'chat_cache.db'),
        version: 1,
        onCreate: (db, version) => db.execute('CREATE TABLE messages '
            '(id INTEGER PRIMARY KEY, content TEXT, is_user INTEGER, timestamp TEXT, '
            'model_id TEXT, tokens INTEGER, cost REAL)'));
    final batch = old.batch();
    for (var i = 0; i < 60; i++) {
      batch.insert('messages', {
        'content': 'old',
        'is_user': 0,
        'timestamp': '2025-01-01T12:00:00',
        'model_id': 'A',
        'tokens': 4,
        'cost': 0.1
      });
    }
    await batch.commit(noResult: true);
    await old.close();
    final history = DatabaseService();
    addTearDown(() async {
      await (await history.database).close();
      await dir.delete(recursive: true);
    });
    final rows = await history.getMessages();
    expect(rows, hasLength(60));
    expect(rows.first.service, isNull);
    expect(rows.first.cost, 0.1);
    expect(rows.first.tokens, 4);
    await history.saveMessage(ChatMessage(
        content: 'new',
        isUser: false,
        cost: 0,
        tokens: 2,
        service: ChatService.vseGpt));
    final updated = await history.getMessages();
    expect(updated.last.service, ChatService.vseGpt);
    expect(updated.last.cost, 0);
  }, skip: !(Platform.isWindows || Platform.isLinux));
}
