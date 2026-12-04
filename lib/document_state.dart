import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'core/export/export_backup_service.dart';
import 'core/imaging/image_engine.dart';
import 'core/pdf/pdf_studio_service.dart';
import 'document_record.dart';
import 'document_services.dart';

final repositoryProvider = Provider<DocumentRepository>(
  (_) => DocumentRepository(),
);
final scannerProvider = Provider<ScannerService>((_) => ScannerService());
final ocrProvider = Provider<OcrService>((_) => OcrService());

final documentsProvider =
    AsyncNotifierProvider<DocumentsController, List<DocumentRecord>>(
      DocumentsController.new,
    );

final documentSearchProvider = FutureProvider.family<Set<String>, String>((
  ref,
  query,
) async {
  await ref.watch(documentsProvider.future);
  return ref.read(repositoryProvider).searchIds(query);
});

class DocumentsController extends AsyncNotifier<List<DocumentRecord>> {
  DocumentRepository get _repository => ref.read(repositoryProvider);

  @override
  Future<List<DocumentRecord>> build() => _repository.load();

  Future<DocumentRecord?> scan({
    int pageLimit = 30,
    String? name,
    String paperSizeId = 'a4',
  }) async {
    final images = await ref.read(scannerProvider).scan(pageLimit: pageLimit);
    if (images.isEmpty) return null;
    return importCaptured(images, name: name, paperSizeId: paperSizeId);
  }

  Future<DocumentRecord> importCaptured(
    List<String> images, {
    String? name,
    String paperSizeId = 'a4',
    String folder = '',
    List<String> tags = const [],
  }) async {
    final document = await _repository.importScan(
      images,
      name: name,
      paperSizeId: paperSizeId,
      folder: folder,
      tags: tags,
    );
    await _commit([document, ...?state.value]);
    return document;
  }

  Future<DocumentRecord?> importFromGallery({
    int pageLimit = 30,
    String paperSizeId = 'a4',
  }) async {
    final images = await ref
        .read(scannerProvider)
        .importFromGallery(pageLimit: pageLimit);
    if (images.isEmpty) return null;
    final document = await _repository.importScan(
      images,
      paperSizeId: paperSizeId,
    );
    await _commit([document, ...?state.value]);
    return document;
  }

  Future<DocumentRecord?> addFile({String paperSizeId = 'a4'}) async {
    final picked = await ref.read(scannerProvider).pickDocumentFile();
    if (picked == null) return null;
    final document = await _repository.importPickedFile(
      picked,
      paperSizeId: paperSizeId,
    );
    await _commit([document, ...?state.value]);
    return document;
  }

  Future<DocumentRecord> createTextPdf({
    required String title,
    required String body,
    TamadPaperSize paperSize = TamadPaperSize.a4,
  }) async {
    final pdfBytes = await PdfStudioService.buildTextPdf(
      title: title,
      body: body,
      paperSize: paperSize,
    );
    final document = await _repository.createFromPdfBytes(
      name: title.trim().isEmpty ? 'Notes' : title.trim(),
      pdfBytes: pdfBytes,
      paperSizeId: paperSize.id,
      ocrText: body.trim(),
      tags: const ['Text PDF'],
    );
    await _commit([document, ...?state.value]);
    return document;
  }

  Future<DocumentRecord> createFromPdfBytes({
    required String name,
    required Uint8List pdfBytes,
    List<Uint8List> pageImages = const [],
    String paperSizeId = 'a4',
    String ocrText = '',
    List<String> tags = const [],
  }) async {
    final document = await _repository.createFromPdfBytes(
      name: name,
      pdfBytes: pdfBytes,
      pageImages: pageImages,
      paperSizeId: paperSizeId,
      ocrText: ocrText,
      tags: tags,
    );
    await _commit([document, ...?state.value]);
    return document;
  }

  Future<DocumentRecord> convertImportedPdfToEditablePages(String id) async {
    final document = _find(id);
    if (!document.isImportedPdf) return document;
    final rendered = await ref
        .read(scannerProvider)
        .renderPdfPages(document.pdfPath);
    final converted = await _repository.importScan(
      rendered,
      name: '${document.name} (Pages)',
      folder: document.folder,
      tags: [...document.tags],
    );
    await _commit([converted, ...?state.value]);
    return converted;
  }

  Future<void> rename(String id, String name) async {
    final previous = _find(id);
    final renamed = await _repository.renamePdf(previous, name);
    try {
      await _replace(id, (_) => renamed);
    } catch (_) {
      if (renamed.pdfPath != previous.pdfPath) {
        await File(renamed.pdfPath).rename(previous.pdfPath);
      }
      rethrow;
    }
  }

  Future<void> recognizeText(String id) async {
    final document = _find(id);
    final text = await ref.read(ocrProvider).recognize(document.pages);
    final updated = document.copyWith(ocrText: text, updatedAt: DateTime.now());
    // Rebuild PDF embedding the searchable OCR text layer when text was recognized.
    final rebuilt = text.trim().isNotEmpty && !document.isImportedPdf
        ? await _repository.rebuild(updated)
        : updated;
    await _replace(id, (_) => rebuilt);
  }

  Future<void> updateOcrText(String id, String newText) async {
    final document = _find(id);
    final updated = document.copyWith(
      ocrText: newText,
      updatedAt: DateTime.now(),
    );
    final rebuilt = !document.isImportedPdf
        ? await _repository.rebuild(updated)
        : updated;
    await _replace(id, (_) => rebuilt);
  }

  Future<void> toggleFavorite(String id) async {
    await _replace(
      id,
      (item) => item.copyWith(
        isFavorite: !item.isFavorite,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> setFolder(String id, String folder) async {
    await _replace(
      id,
      (item) => item.copyWith(
        folder: folder.trim(),
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> setTags(String id, List<String> tags) async {
    final cleaned = tags
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    await _replace(
      id,
      (item) => item.copyWith(tags: cleaned, updatedAt: DateTime.now()),
    );
  }

  Future<DocumentRecord> duplicate(String id) async {
    final copy = await _repository.duplicateDocument(_find(id));
    await _commit([copy, ...?state.value]);
    return copy;
  }

  Future<void> reorder(String id, int oldIndex, int newIndex) async {
    final document = _find(id);
    final pages = [...document.pages];
    final page = pages.removeAt(oldIndex);
    pages.insert(newIndex, page);
    final rebuilt = await _repository.rebuild(document, pages: pages);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> rotate(
    String id,
    int pageIndex, {
    int quarterTurns = 1,
  }) async {
    final document = _find(id);
    final rebuilt = await _repository.rotate(
      document,
      pageIndex,
      quarterTurns: quarterTurns,
    );
    await _replace(id, (_) => rebuilt);
  }

  Future<void> applyFilter(String id, int pageIndex, PageFilter filter) async {
    final document = _find(id);
    final rebuilt = await _repository.applyFilter(document, pageIndex, filter);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> applyEnhancement(
    String id,
    int pageIndex, {
    required EnhancementPreset preset,
    ImageAdjustments adjustments = ImageAdjustments.identity,
    bool applyToAll = false,
  }) async {
    final document = _find(id);
    final rebuilt = await _repository.applyEnhancement(
      document,
      pageIndex,
      preset: preset,
      adjustments: adjustments,
      applyToAll: applyToAll,
    );
    await _replace(id, (_) => rebuilt);
  }

  Future<void> crop(String id, int pageIndex, CropBounds bounds) async {
    final document = _find(id);
    final rebuilt = await _repository.crop(document, pageIndex, bounds);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> perspectiveCrop(
    String id,
    int pageIndex,
    PerspectiveQuad quad,
  ) async {
    final document = _find(id);
    final rebuilt = await _repository.perspectiveCrop(
      document,
      pageIndex,
      quad,
    );
    await _replace(id, (_) => rebuilt);
  }

  Future<void> restoreOriginalCapture(String id, int pageIndex) async {
    final document = _find(id);
    final rebuilt = await _repository.restoreRawOriginal(document, pageIndex);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> splitBookPage(
    String id,
    int pageIndex, {
    bool rightToLeft = false,
  }) async {
    final document = _find(id);
    final rebuilt = await _repository.splitBookPage(
      document,
      pageIndex,
      rightToLeft: rightToLeft,
    );
    await _replace(id, (_) => rebuilt);
  }

  Future<void> appendPages(String id, List<String> paths) async {
    final document = _find(id);
    final rebuilt = await _repository.appendPages(document, paths);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> removePage(String id, int pageIndex) async {
    final document = _find(id);
    final rebuilt = await _repository.removePage(document, pageIndex);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> duplicatePage(String id, int pageIndex) async {
    final document = _find(id);
    final rebuilt = await _repository.duplicatePage(document, pageIndex);
    await _replace(id, (_) => rebuilt);
  }

  Future<void> rebuildWithOptions(String id, PdfBuildOptions options) async {
    final document = _find(id);
    final rebuilt = await _repository.rebuild(document, options: options);
    await _replace(id, (_) => rebuilt);
  }

  Future<CompressionOutcome> compress(
    String id, {
    required int maxDimension,
    required int jpegQuality,
    required bool saveAsCopy,
  }) async {
    final document = _find(id);
    final outcome = await _repository.compressDocument(
      document,
      maxDimension: maxDimension,
      jpegQuality: jpegQuality,
      saveAsCopy: saveAsCopy,
    );
    if (saveAsCopy) {
      await _commit([outcome.document, ...?state.value]);
    } else {
      await _replace(id, (_) => outcome.document);
    }
    return outcome;
  }

  Future<DocumentRecord> merge(
    List<String> docIds, {
    required String name,
    String paperSizeId = 'a4',
  }) async {
    final sources = docIds.map(_find).toList();
    final merged = await _repository.mergeDocuments(
      sources,
      name: name,
      paperSizeId: paperSizeId,
    );
    await _commit([merged, ...?state.value]);
    return merged;
  }

  Future<DocumentRecord> split(
    String id,
    List<int> pageIndices, {
    required String name,
  }) async {
    final extracted = await _repository.splitDocument(
      _find(id),
      pageIndices,
      name: name,
    );
    await _commit([extracted, ...?state.value]);
    return extracted;
  }

  /// Soft-delete into Trash so documents can be restored before permanent deletion.
  Future<void> moveToTrash(String id) async {
    await _replace(
      id,
      (item) => item.copyWith(
        trashedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> restoreFromTrash(String id) async {
    await _replace(
      id,
      (item) => item.copyWith(
        clearTrashedAt: true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Permanent deletion (removes files on disk and database entry).
  Future<void> delete(String id) async {
    final document = _find(id);
    await _repository.deleteFiles(document);
    await _commit(
      (state.value ?? const <DocumentRecord>[])
          .where((item) => item.id != id)
          .toList(),
    );
  }

  Future<int> emptyTrash() async {
    final all = state.value ?? const <DocumentRecord>[];
    final trashed = all.where((d) => d.isTrashed).toList();
    for (final doc in trashed) {
      await _repository.deleteFiles(doc);
    }
    await _commit(all.where((d) => !d.isTrashed).toList());
    return trashed.length;
  }

  Future<File> exportLocalBackup() async {
    final root = await _repository.getDocumentsRoot();
    final tmp = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final dest = File(path.join(tmp.path, 'tamad-backup-$stamp.zip'));
    return LocalExportAndBackupService.exportLibraryBackupZip(
      documentsRoot: root,
      records: state.value ?? const <DocumentRecord>[],
      destinationFile: dest,
    );
  }

  Future<int> restoreLocalBackup(
    File zipFile,
    BackupConflictMode conflictMode,
  ) async {
    final root = await _repository.getDocumentsRoot();
    final before = state.value ?? const <DocumentRecord>[];
    final restored = await LocalExportAndBackupService.restoreBackupZip(
      zipFile: zipFile,
      documentsRoot: root,
      existing: before,
      conflictMode: conflictMode,
    );
    await _commit(restored);
    return restored.length;
  }

  DocumentRecord _find(String id) {
    return (state.value ?? const <DocumentRecord>[]).firstWhere(
      (item) => item.id == id,
    );
  }

  Future<void> _replace(
    String id,
    DocumentRecord Function(DocumentRecord) update,
  ) async {
    final items = (state.value ?? const <DocumentRecord>[])
        .map((item) => item.id == id ? update(item) : item)
        .toList();
    await _commit(items);
  }

  Future<void> _commit(List<DocumentRecord> items) async {
    await _repository.save(items);
    state = AsyncData(items);
  }
}
