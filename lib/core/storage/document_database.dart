import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as path;

import '../../document_record.dart';

part 'document_database.g.dart';

class StoredDocuments extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get tags => text()();
  TextColumn get ocrText => text()();
  TextColumn get payload => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [StoredDocuments])
class DocumentDatabase extends _$DocumentDatabase {
  DocumentDatabase(Directory root)
    : super(
        NativeDatabase.createInBackground(
          File(path.join(root.path, 'TAMAD', 'library.sqlite')),
        ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await customStatement(
        'CREATE VIRTUAL TABLE document_search USING fts5('
        'document_id UNINDEXED, name, tags, ocr_text)',
      );
    },
  );

  Future<List<String>> allPayloads() async {
    final rows = await select(storedDocuments).get();
    return rows.map((row) => row.payload).toList();
  }

  Future<void> replaceRecords(List<DocumentRecord> records) async {
    await transaction(() async {
      await customStatement('DELETE FROM document_search');
      await delete(storedDocuments).go();
      for (final record in records) {
        await into(storedDocuments).insert(
          StoredDocumentsCompanion.insert(
            id: record.id,
            name: record.name,
            tags: record.tags.join(' '),
            ocrText: record.ocrText,
            payload: record.toJsonString(),
          ),
        );
        await customStatement(
          'INSERT INTO document_search '
          '(document_id, name, tags, ocr_text) VALUES (?, ?, ?, ?)',
          [record.id, record.name, record.tags.join(' '), record.ocrText],
        );
      }
    });
  }

  Future<Set<String>> searchIds(String text) async {
    final terms = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty);
    if (terms.isEmpty) return {};
    final match = terms
        .map((term) => '"${term.replaceAll('"', '""')}"*')
        .join(' ');
    final rows = await customSelect(
      'SELECT document_id FROM document_search '
      'WHERE document_search MATCH ? ORDER BY bm25(document_search)',
      variables: [Variable.withString(match)],
    ).get();
    return rows.map((row) => row.read<String>('document_id')).toSet();
  }
}
