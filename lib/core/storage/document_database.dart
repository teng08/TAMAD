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
        final searchableTags = [
          ...record.tags,
          if (record.folder.isNotEmpty) record.folder,
        ].join(' ');
        await into(storedDocuments).insert(
          StoredDocumentsCompanion.insert(
            id: record.id,
            name: record.name,
            tags: searchableTags,
            ocrText: record.ocrText,
            payload: record.toJsonString(),
          ),
        );
        await customStatement(
          'INSERT INTO document_search '
          '(document_id, name, tags, ocr_text) VALUES (?, ?, ?, ?)',
          [record.id, record.name, searchableTags, record.ocrText],
        );
      }
    });
  }

  Future<Set<String>> searchIds(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return {};
    final safeTerms = RegExp(
      r'[\p{L}\p{N}]+',
      unicode: true,
    ).allMatches(trimmed).map((m) => m.group(0)!).toList();
    if (safeTerms.isEmpty) {
      // Fallback for punctuation-only queries without risking an FTS5 syntax error.
      final needle = trimmed.toLowerCase();
      final rows = await select(storedDocuments).get();
      return rows
          .where(
            (row) =>
                row.name.toLowerCase().contains(needle) ||
                row.tags.toLowerCase().contains(needle) ||
                row.ocrText.toLowerCase().contains(needle),
          )
          .map((row) => row.id)
          .toSet();
    }
    final match = safeTerms
        .map((term) => '"${term.replaceAll('"', '""')}"*')
        .join(' ');
    try {
      final rows = await customSelect(
        'SELECT document_id FROM document_search '
        'WHERE document_search MATCH ? ORDER BY bm25(document_search)',
        variables: [Variable.withString(match)],
      ).get();
      return rows.map((row) => row.read<String>('document_id')).toSet();
    } catch (_) {
      final needle = trimmed.toLowerCase();
      final rows = await select(storedDocuments).get();
      return rows
          .where(
            (row) =>
                row.name.toLowerCase().contains(needle) ||
                row.tags.toLowerCase().contains(needle) ||
                row.ocrText.toLowerCase().contains(needle),
          )
          .map((row) => row.id)
          .toSet();
    }
  }
}
